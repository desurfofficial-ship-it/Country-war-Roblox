--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local RemoteSetup = require(ReplicatedStorage.Shared.RemoteSetup)
local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)

type PlayerCombatState = {
	weaponId: string,
	selectedSpawnWeaponId: string,
	ammo: number,
	isReloading: boolean,
	reloadToken: number,
	lastShotTime: number,
	killHistory: { [number]: { number } },
}

local ANTI_FARM_WINDOW_SECONDS = 20
local ANTI_FARM_MAX_KILLS = 3
local DUMMY_RESET_SECONDS = 3

local CombatService = {}

local remotesRef: RemoteSetup.Remotes? = nil
local countryServiceRef: any = nil
local leaderboardServiceRef: any = nil
local roundServiceRef: any = nil

local states: { [Player]: PlayerCombatState } = {}
local dummyResetting: { [Model]: boolean } = {}

local function getOrCreateState(player: Player): PlayerCombatState
	local existing = states[player]
	if existing ~= nil then
		return existing
	end
	local defaultWeapon = WeaponConfig.Get(WeaponConfig.DefaultWeaponId)
	local mag = if defaultWeapon ~= nil then defaultWeapon.MagSize else 30
	local created: PlayerCombatState = {
		weaponId = WeaponConfig.DefaultWeaponId,
		selectedSpawnWeaponId = WeaponConfig.DefaultWeaponId,
		ammo = mag,
		isReloading = false,
		reloadToken = 0,
		lastShotTime = 0,
		killHistory = {},
	}
	states[player] = created
	return created
end

local function sendAmmoState(player: Player, state: PlayerCombatState)
	local remotes = remotesRef
	if remotes == nil or player.Parent ~= Players then
		return
	end
	local def = WeaponConfig.Get(state.weaponId)
	local mag = if def ~= nil then def.MagSize else 0
	remotes.AmmoState:FireClient(player, state.weaponId, state.ammo, mag, state.isReloading)
end

local function breakForceField(character: Model)
	for _, child in character:GetChildren() do
		if child:IsA("ForceField") then
			child:Destroy()
		end
	end
end

local function startReload(player: Player, state: PlayerCombatState)
	if state.isReloading then
		return
	end
	local def = WeaponConfig.Get(state.weaponId)
	if def == nil or state.ammo >= def.MagSize then
		return
	end

	state.isReloading = true
	state.reloadToken += 1
	local token = state.reloadToken
	sendAmmoState(player, state)

	task.spawn(function()
		task.wait(def.ReloadTime)
		local current = states[player]
		if current == nil or player.Parent ~= Players or current.reloadToken ~= token then
			return
		end
		current.isReloading = false
		current.ammo = def.MagSize
		sendAmmoState(player, current)
	end)
end

local function isValidFiniteVector(v: Vector3): boolean
	if v.X ~= v.X or v.Y ~= v.Y or v.Z ~= v.Z then
		return false
	end
	local mag = v.Magnitude
	return mag < 1e6
end

local function findCharacterModel(hitPart: Instance): Model?
	local current: Instance? = hitPart
	while current ~= nil and current ~= Workspace do
		if current:IsA("Model") and current:FindFirstChildOfClass("Humanoid") ~= nil then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function scheduleDummyReset(dummy: Model, humanoid: Humanoid)
	if dummyResetting[dummy] == true then
		return
	end
	dummyResetting[dummy] = true

	-- Visually dim parts while knocked down before resetting cleanly.
	for _, part in dummy:GetDescendants() do
		if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
			part.Transparency = 0.65
		end
	end

	task.spawn(function()
		task.wait(DUMMY_RESET_SECONDS)
		if dummy.Parent ~= nil and humanoid.Parent ~= nil then
			humanoid.Health = humanoid.MaxHealth
			for _, part in dummy:GetDescendants() do
				if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
					part.Transparency = 0
				end
			end
		end
		dummyResetting[dummy] = nil
	end)
end

local function isKillFarmed(killerState: PlayerCombatState, victimUserId: number): boolean
	local now = os.clock()
	local history = killerState.killHistory[victimUserId]
	if history == nil then
		history = {}
		killerState.killHistory[victimUserId] = history
	end

	-- Keep only kill timestamps inside the 20s sliding window.
	local fresh: { number } = {}
	for _, ts in history do
		if (now - ts) <= ANTI_FARM_WINDOW_SECONDS then
			table.insert(fresh, ts)
		end
	end
	table.insert(fresh, now)
	killerState.killHistory[victimUserId] = fresh

	return #fresh > ANTI_FARM_MAX_KILLS
end

local function buildRaycastParams(shooter: Player, shooterChar: Model, shooterCountry: string?): RaycastParams
	local excludeList: { Instance } = { shooterChar }

	-- Friendly fire OFF: exclude teammates with the same Country attribute.
	if shooterCountry ~= nil then
		for _, other in Players:GetPlayers() do
			if other ~= shooter then
				local otherCountry = countryServiceRef.GetCountry(other)
				if otherCountry ~= nil and otherCountry == shooterCountry then
					local otherChar = other.Character
					if otherChar ~= nil then
						table.insert(excludeList, otherChar)
					end
				end
			end
		end
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excludeList
	params.RespectCanCollide = false
	return params
end

local function onFireRequest(player: Player, origin: any, direction: any, weaponId: any)
	local remotes = remotesRef
	if remotes == nil then
		return
	end

	if typeof(origin) ~= "Vector3" or typeof(direction) ~= "Vector3" or typeof(weaponId) ~= "string" then
		return
	end
	if not isValidFiniteVector(origin) or not isValidFiniteVector(direction) then
		return
	end
	if direction.Magnitude <= 0.001 then
		return
	end

	local weapon = WeaponConfig.Get(weaponId)
	if weapon == nil then
		return
	end

	local character = player.Character
	if character == nil then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local head = character:FindFirstChild("Head")
	if humanoid == nil or humanoid.Health <= 0 or head == nil or not head:IsA("BasePart") then
		return
	end

	if not countryServiceRef.IsConfirmed(player) then
		return
	end

	local state = getOrCreateState(player)
	if state.weaponId ~= weaponId then
		return
	end
	if state.isReloading or state.ammo <= 0 then
		return
	end

	-- Rate-limit with 15% jitter tolerance; drop silently if spammed.
	local now = os.clock()
	if (now - state.lastShotTime) < (weapon.FireRate * WeaponConfig.FireRateJitterTolerance) then
		return
	end

	-- Origin sanity check (within 8 studs of shooter's Head).
	if (origin - head.Position).Magnitude > WeaponConfig.MaxOriginOffsetStuds then
		return
	end

	local unitDir = direction.Unit
	state.lastShotTime = now
	state.ammo -= 1

	-- Break shooter's spawn ForceField immediately upon firing.
	breakForceField(character)

	if state.ammo <= 0 then
		startReload(player, state)
	else
		sendAmmoState(player, state)
	end

	local shooterCountry = countryServiceRef.GetCountry(player)
	local rayParams = buildRaycastParams(player, character, shooterCountry)
	local result = Workspace:Raycast(origin, unitDir * weapon.Range, rayParams)
	local endPos = if result ~= nil then result.Position else (origin + unitDir * weapon.Range)

	-- Replicate cosmetic bullet tracer via UnreliableRemoteEvent (zero server Part debris).
	for _, other in Players:GetPlayers() do
		if other ~= player then
			remotes.TracerEvent:FireClient(other, origin, endPos, weaponId, player.UserId)
		end
	end

	if result == nil then
		return
	end

	local hitInstance = result.Instance
	if hitInstance == nil then
		return
	end

	local targetModel = findCharacterModel(hitInstance)
	if targetModel == nil or targetModel == character then
		return
	end

	local targetHumanoid = targetModel:FindFirstChildOfClass("Humanoid")
	if targetHumanoid == nil or targetHumanoid.Health <= 0 then
		return
	end

	local isHeadshot = hitInstance.Name == "Head"
	local damage = if isHeadshot
		then (weapon.HeadDamage or math.round(weapon.BodyDamage * WeaponConfig.HeadshotMultiplier))
		else weapon.BodyDamage

	-- Target Dummy handling: takes damage, shows hitmarker, resets after 3s, NEVER awards country points.
	if targetModel:GetAttribute("IsDummy") == true then
		if dummyResetting[targetModel] == true then
			return
		end
		targetHumanoid:TakeDamage(damage)
		local killedDummy = targetHumanoid.Health <= 0
		remotes.HitConfirm:FireClient(player, {
			isHeadshot = isHeadshot,
			isKill = killedDummy,
			isDummy = true,
			damage = damage,
		})
		if killedDummy then
			scheduleDummyReset(targetModel, targetHumanoid)
		end
		return
	end

	local victimPlayer = Players:GetPlayerFromCharacter(targetModel)
	if victimPlayer == nil or victimPlayer == player then
		return
	end

	-- Extra friendly-fire guard before applying damage.
	local victimCountry = countryServiceRef.GetCountry(victimPlayer)
	if shooterCountry ~= nil and victimCountry ~= nil and shooterCountry == victimCountry then
		return
	end

	-- Respect victim's spawn ForceField.
	if targetModel:FindFirstChildOfClass("ForceField") ~= nil then
		return
	end

	local healthBefore = targetHumanoid.Health
	targetHumanoid:TakeDamage(damage)
	local killed = healthBefore > 0 and targetHumanoid.Health <= 0

	remotes.HitConfirm:FireClient(player, {
		isHeadshot = isHeadshot,
		isKill = killed,
		isDummy = false,
		damage = damage,
	})

	if killed then
		roundServiceRef.RecordKill(player, victimPlayer)

		remotes.KillfeedEvent:FireAllClients({
			killerName = player.DisplayName,
			killerCountry = shooterCountry or "",
			victimName = victimPlayer.DisplayName,
			victimCountry = victimCountry or "",
			weaponId = weaponId,
			isHeadshot = isHeadshot,
		})

		-- Anti-farm + private server check before awarding global country point.
		local farmed = isKillFarmed(state, victimPlayer.UserId)
		local isPrivate = game.PrivateServerId ~= ""
		if not farmed and not isPrivate and shooterCountry ~= nil then
			leaderboardServiceRef.AddPoints(shooterCountry, 1)
			roundServiceRef.AddRoundCountryPoint(shooterCountry, 1)
		elseif not farmed and isPrivate and shooterCountry ~= nil then
			-- Still track local round scoreboard winner inside private servers without touching global leaderboard.
			roundServiceRef.AddRoundCountryPoint(shooterCountry, 1)
		end
	end
end

local function onReloadRequest(player: Player, _weaponId: any)
	local state = states[player]
	if state == nil then
		return
	end
	local char = player.Character
	if char == nil then
		return
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum == nil or hum.Health <= 0 then
		return
	end
	startReload(player, state)
end

local function onSelectWeapon(player: Player, weaponId: any)
	local def = WeaponConfig.Get(weaponId)
	if def == nil then
		return
	end
	local state = getOrCreateState(player)
	state.selectedSpawnWeaponId = def.Id

	-- Apply immediately if player has an active spawn ForceField or is dead (spawn/respawn selection).
	local char = player.Character
	local canSwapNow = false
	if char == nil then
		canSwapNow = true
	else
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum == nil or hum.Health <= 0 or char:FindFirstChildOfClass("ForceField") ~= nil then
			canSwapNow = true
		end
	end

	if canSwapNow then
		state.weaponId = def.Id
		state.ammo = def.MagSize
		state.isReloading = false
		state.reloadToken += 1
		sendAmmoState(player, state)
	end
end

function CombatService.OnPlayerRespawned(player: Player)
	local state = getOrCreateState(player)
	local def = WeaponConfig.Get(state.selectedSpawnWeaponId) or WeaponConfig.Get(WeaponConfig.DefaultWeaponId)
	if def ~= nil then
		state.weaponId = def.Id
		state.ammo = def.MagSize
	end
	state.isReloading = false
	state.reloadToken += 1
	sendAmmoState(player, state)
end

function CombatService.Init(
	remotes: RemoteSetup.Remotes,
	countryService: any,
	leaderboardService: any,
	roundService: any
)
	remotesRef = remotes
	countryServiceRef = countryService
	leaderboardServiceRef = leaderboardService
	roundServiceRef = roundService

	remotes.FireRequest.OnServerEvent:Connect(onFireRequest)
	remotes.ReloadRequest.OnServerEvent:Connect(onReloadRequest)
	remotes.SelectWeapon.OnServerEvent:Connect(onSelectWeapon)

	Players.PlayerAdded:Connect(function(player: Player)
		getOrCreateState(player)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		local leavingUserId = player.UserId
		states[player] = nil
		for _, otherState in states do
			otherState.killHistory[leavingUserId] = nil
		end
	end)

	for _, existing in Players:GetPlayers() do
		getOrCreateState(existing)
	end
end

return CombatService
