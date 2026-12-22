--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local CountryData = require(ReplicatedStorage.Shared.CountryData)
local RemoteSetup = require(ReplicatedStorage.Shared.RemoteSetup)
local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)
local HudClient = require(script.Parent.HudClient)

local CombatClient = {}

local localPlayer = Players.LocalPlayer
local remotesRef: RemoteSetup.Remotes? = nil

local currentWeaponId = WeaponConfig.DefaultWeaponId
local ammo = 30
local magSize = 30
local isReloading = false
local lastShotTime = 0
local holdingFire = false

-- Smooth local recoil spring state.
local recoilPitch = 0
local recoilYaw = 0

local function playOptionalSound(assetId: string, volume: number)
	if assetId == "" then
		return
	end
	local s = Instance.new("Sound")
	s.SoundId = assetId
	s.Volume = volume
	s.Parent = SoundService
	s:Play()
	task.spawn(function()
		task.wait(1.5)
		s:Destroy()
	end)
end

local function spawnBeamTracer(origin: Vector3, endPos: Vector3, color: Color3)
	local distance = (endPos - origin).Magnitude
	if distance < 0.2 then
		return
	end

	local anchor = Instance.new("Part")
	anchor.Name = "ClientTracer"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.1, 0.1, 0.1)
	anchor.CFrame = CFrame.new(origin)
	anchor.Parent = Workspace

	local a0 = Instance.new("Attachment")
	a0.WorldPosition = origin
	a0.Parent = anchor

	local a1 = Instance.new("Attachment")
	a1.WorldPosition = endPos
	a1.Parent = anchor

	local beam = Instance.new("Beam")
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.Width0 = 0.11
	beam.Width1 = 0.05
	beam.FaceCamera = true
	beam.Color = ColorSequence.new(color)
	beam.LightEmission = 0.8
	beam.Transparency = NumberSequence.new(0.15)
	beam.Parent = anchor

	task.spawn(function()
		local steps = 4
		for i = 1, steps do
			task.wait(0.022)
			if beam.Parent ~= nil then
				local alpha = 0.15 + (i / steps) * 0.85
				beam.Transparency = NumberSequence.new(alpha)
			end
		end
		if anchor.Parent ~= nil then
			anchor:Destroy()
		end
	end)
end

local function spawnMuzzleFlash(position: Vector3, color: Color3)
	local flashPart = Instance.new("Part")
	flashPart.Name = "ClientMuzzleFlash"
	flashPart.Anchored = true
	flashPart.CanCollide = false
	flashPart.CanQuery = false
	flashPart.CanTouch = false
	flashPart.Shape = Enum.PartType.Ball
	flashPart.Material = Enum.Material.Neon
	flashPart.Color = color
	flashPart.Size = Vector3.new(0.38, 0.38, 0.38)
	flashPart.CFrame = CFrame.new(position)
	flashPart.Parent = Workspace

	local light = Instance.new("PointLight")
	light.Color = color
	light.Brightness = 3
	light.Range = 8
	light.Parent = flashPart

	task.spawn(function()
		task.wait(0.045)
		if flashPart.Parent ~= nil then
			flashPart:Destroy()
		end
	end)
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

local function isEnemyOrDummyModel(model: Model): boolean
	local localChar = localPlayer.Character
	if model == localChar then
		return false
	end

	local hum = model:FindFirstChildOfClass("Humanoid")
	if hum == nil or hum.Health <= 0 then
		return false
	end

	if model:GetAttribute("IsDummy") == true then
		return true
	end

	local otherPlayer = Players:GetPlayerFromCharacter(model)
	if otherPlayer == nil or otherPlayer == localPlayer then
		return false
	end

	local myCountry = CountryData.NormalizeCode(localPlayer:GetAttribute("Country"))
	local theirCountry = CountryData.NormalizeCode(otherPlayer:GetAttribute("Country"))
	if myCountry ~= nil and theirCountry ~= nil and myCountry == theirCountry then
		return false
	end

	return true
end

local function buildLocalRaycastParams(): RaycastParams
	local exclude: { Instance } = {}
	local char = localPlayer.Character
	if char ~= nil then
		table.insert(exclude, char)
	end

	local myCountry = CountryData.NormalizeCode(localPlayer:GetAttribute("Country"))
	if myCountry ~= nil then
		for _, other in Players:GetPlayers() do
			if other ~= localPlayer then
				local theirCountry = CountryData.NormalizeCode(other:GetAttribute("Country"))
				if theirCountry == myCountry and other.Character ~= nil then
					table.insert(exclude, other.Character)
				end
			end
		end
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	params.RespectCanCollide = false
	return params
end

local function getCenterAimRay(): (Vector3, Vector3)?
	local camera = Workspace.CurrentCamera
	local char = localPlayer.Character
	if camera == nil or char == nil then
		return nil
	end
	local head = char:FindFirstChild("Head")
	if head == nil or not head:IsA("BasePart") then
		return nil
	end

	local vp = camera.ViewportSize
	local screenRay = camera:ViewportPointToRay(vp.X * 0.5, vp.Y * 0.5)
	local params = buildLocalRaycastParams()
	local targetHit = Workspace:Raycast(screenRay.Origin, screenRay.Direction * 500, params)
	local aimPoint = if targetHit ~= nil then targetHit.Position else (screenRay.Origin + screenRay.Direction * 300)

	-- Start origin slightly ahead of Head so server's 8-stud origin check always passes.
	local toAim = aimPoint - head.Position
	if toAim.Magnitude < 0.05 then
		return head.Position, screenRay.Direction.Unit
	end
	local dir = toAim.Unit
	local origin = head.Position + dir * 1.1
	return origin, dir
end

function CombatClient.GetCurrentWeaponDef(): WeaponConfig.WeaponDef?
	return WeaponConfig.Get(currentWeaponId)
end

function CombatClient.RequestReload()
	local remotes = remotesRef
	if remotes == nil or isReloading or ammo >= magSize then
		return
	end
	local def = WeaponConfig.Get(currentWeaponId)
	if def ~= nil then
		playOptionalSound(def.ReloadSoundId, 0.5)
	end
	remotes.ReloadRequest:FireServer(currentWeaponId)
end

function CombatClient.SelectWeapon(weaponId: string)
	local remotes = remotesRef
	if remotes == nil or not WeaponConfig.IsValid(weaponId) then
		return
	end
	HudClient.SetSelectedWeapon(weaponId)
	remotes.SelectWeapon:FireServer(weaponId)
end

function CombatClient.CycleWeapon()
	local order = WeaponConfig.Order
	local currentIdx = 1
	for i, id in order do
		if id == currentWeaponId then
			currentIdx = i
			break
		end
	end
	local nextIdx = (currentIdx % #order) + 1
	CombatClient.SelectWeapon(order[nextIdx])
end

function CombatClient.IsEnemyUnderCrosshair(maxRange: number): boolean
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return false
	end
	local vp = camera.ViewportSize
	local screenRay = camera:ViewportPointToRay(vp.X * 0.5, vp.Y * 0.5)
	local params = buildLocalRaycastParams()
	local result = Workspace:Raycast(screenRay.Origin, screenRay.Direction * maxRange, params)
	if result == nil or result.Instance == nil then
		return false
	end
	local model = findCharacterModel(result.Instance)
	if model == nil then
		return false
	end
	return isEnemyOrDummyModel(model)
end

function CombatClient.IsEnemyNearCrosshair(maxRange: number, coneDegrees: number): boolean
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return false
	end
	local camPos = camera.CFrame.Position
	local camLook = camera.CFrame.LookVector
	local minDot = math.cos(math.rad(coneDegrees))

	local arena = Workspace:FindFirstChild("CountryWarArena")
	if arena ~= nil then
		local dummies = arena:FindFirstChild("Dummies")
		if dummies ~= nil then
			for _, dummy in dummies:GetChildren() do
				if dummy:IsA("Model") and isEnemyOrDummyModel(dummy) then
					local torso = dummy:FindFirstChild("Torso") or dummy:FindFirstChild("Head")
					if torso ~= nil and torso:IsA("BasePart") then
						local offset = torso.Position - camPos
						if offset.Magnitude > 0.001 and offset.Magnitude <= maxRange and camLook:Dot(offset.Unit) >= minDot then
							return true
						end
					end
				end
			end
		end
	end

	for _, other in Players:GetPlayers() do
		if other ~= localPlayer and other.Character ~= nil and isEnemyOrDummyModel(other.Character) then
			local torso = other.Character:FindFirstChild("HumanoidRootPart") or other.Character:FindFirstChild("Head")
			if torso ~= nil and torso:IsA("BasePart") then
				local offset = torso.Position - camPos
				if offset.Magnitude > 0.001 and offset.Magnitude <= maxRange and camLook:Dot(offset.Unit) >= minDot then
					return true
				end
			end
		end
	end

	return false
end

function CombatClient.TryFire(): boolean
	if HudClient.IsCountryModalOpen() then
		return false
	end
	local remotes = remotesRef
	if remotes == nil then
		return false
	end

	local char = localPlayer.Character
	if char == nil then
		return false
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum == nil or hum.Health <= 0 then
		return false
	end

	local def = WeaponConfig.Get(currentWeaponId)
	if def == nil then
		return false
	end

	if isReloading then
		return false
	end
	if ammo <= 0 then
		CombatClient.RequestReload()
		return false
	end

	local now = os.clock()
	if (now - lastShotTime) < def.FireRate then
		return false
	end

	local origin, dir = getCenterAimRay()
	if origin == nil or dir == nil then
		return false
	end

	lastShotTime = now
	ammo = math.max(0, ammo - 1)
	HudClient.OnAmmoState(currentWeaponId, ammo, magSize, isReloading)

	-- Local visual preview hitscan tracer.
	local params = buildLocalRaycastParams()
	local previewHit = Workspace:Raycast(origin, dir * def.Range, params)
	local endPos = if previewHit ~= nil then previewHit.Position else (origin + dir * def.Range)

	spawnMuzzleFlash(origin + dir * 0.4, def.TracerColor)
	spawnBeamTracer(origin, endPos, def.TracerColor)
	playOptionalSound(def.FireSoundId, 0.45)

	-- Local recoil / camera kick.
	recoilPitch += def.RecoilPitch
	recoilYaw += (math.random() - 0.5) * 2 * def.RecoilYaw

	-- Send to server for authoritative validation, damage, and tracer replication.
	remotes.FireRequest:FireServer(origin, dir, currentWeaponId)

	-- Auto-reload immediately when magazine reaches 0.
	if ammo <= 0 then
		CombatClient.RequestReload()
	end

	return true
end

function CombatClient.Init(remotes: RemoteSetup.Remotes)
	remotesRef = remotes

	remotes.AmmoState.OnClientEvent:Connect(function(wId: string, newAmmo: number, newMag: number, reloading: boolean)
		currentWeaponId = wId
		ammo = newAmmo
		magSize = newMag
		isReloading = reloading
		HudClient.SetSelectedWeapon(wId)
		HudClient.OnAmmoState(wId, newAmmo, newMag, reloading)
	end)

	remotes.TracerEvent.OnClientEvent:Connect(
		function(origin: Vector3, endPos: Vector3, weaponId: string, shooterUserId: number)
			if shooterUserId == localPlayer.UserId then
				return
			end
			local def = WeaponConfig.Get(weaponId)
			local color = if def ~= nil then def.TracerColor else Color3.fromRGB(255, 224, 130)
			spawnBeamTracer(origin, endPos, color)
		end
	)

	-- PC inputs.
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			holdingFire = true
			CombatClient.TryFire()
		elseif input.KeyCode == Enum.KeyCode.R then
			CombatClient.RequestReload()
		elseif input.KeyCode == Enum.KeyCode.One then
			CombatClient.SelectWeapon("AR")
		elseif input.KeyCode == Enum.KeyCode.Two then
			CombatClient.SelectWeapon("SMG")
		elseif input.KeyCode == Enum.KeyCode.Three then
			CombatClient.SelectWeapon("Marksman")
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			holdingFire = false
		end
	end)

	-- Continuous automatic fire & smooth recoil recovery.
	RunService.RenderStepped:Connect(function(dt: number)
		local def = WeaponConfig.Get(currentWeaponId)
		if holdingFire and def ~= nil and def.Automatic then
			CombatClient.TryFire()
		end

		local camera = Workspace.CurrentCamera
		if camera ~= nil and (math.abs(recoilPitch) > 0.0002 or math.abs(recoilYaw) > 0.0002) then
			local stepPitch = recoilPitch * math.min(1, dt * 18)
			local stepYaw = recoilYaw * math.min(1, dt * 18)
			recoilPitch -= stepPitch
			recoilYaw -= stepYaw
			camera.CFrame = camera.CFrame * CFrame.Angles(stepPitch, stepYaw, 0)
		end
	end)
end

return CombatClient
