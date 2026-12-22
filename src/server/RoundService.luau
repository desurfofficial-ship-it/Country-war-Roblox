--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CountryData = require(ReplicatedStorage.Shared.CountryData)
local RemoteSetup = require(ReplicatedStorage.Shared.RemoteSetup)
local GreyboxMapBuilder = require(script.Parent.GreyboxMapBuilder)

export type PlayerKillEntry = {
	name: string,
	country: string,
	kills: number,
}

local ROUND_DURATION = 300 -- 5 minutes
local INTERMISSION_DURATION = 15 -- 15 seconds
local RESPAWN_DELAY = 2.5 -- 2.5 seconds
local VICTORY_BONUS_POINTS = 5
local MIN_PLAYERS_FOR_BONUS = 4
local MIN_COUNTRIES_FOR_BONUS = 2

local RoundService = {}

local remotesRef: RemoteSetup.Remotes? = nil
local mapRefs: GreyboxMapBuilder.MapRefs? = nil
local countryServiceRef: any = nil
local leaderboardServiceRef: any = nil
local onPlayerRespawnedCallback: ((Player) -> ())? = nil

local phase: string = "Active"
local timeRemaining: number = ROUND_DURATION
local lastTopCountry: string? = nil
local lastTopCountryPoints: number = 0
local lastTopPlayers: { PlayerKillEntry } = {}
local lastVictoryBonusAwarded = false

local roundKillsByUserId: { [number]: number } = {}
local roundCountryPoints: { [string]: number } = {}
local activePlayersInRound: { [number]: boolean } = {}
local activeCountriesInRound: { [string]: boolean } = {}
local roundRobinSpawnIndex = 1

local deathConnections: { [Player]: RBXScriptConnection } = {}
local charConnections: { [Player]: RBXScriptConnection } = {}
local countryAttrConnections: { [Player]: RBXScriptConnection } = {}
local respawnPending: { [Player]: boolean } = {}

local function countMapKeys(tbl: { [any]: boolean }): number
	local n = 0
	for _ in tbl do
		n += 1
	end
	return n
end

local function trackActiveParticipant(player: Player)
	local country = countryServiceRef.GetCountry(player)
	if country ~= nil then
		activePlayersInRound[player.UserId] = true
		activeCountriesInRound[country] = true
	end
end

local function computeCurrentActiveCounts(): (number, number)
	local pCount, cCount = countryServiceRef.GetActiveCountryCounts()
	return pCount, cCount
end

local function pickSafeSpawnPad(player: Player): BasePart?
	local refs = mapRefs
	if refs == nil or #refs.Spawns == 0 then
		return nil
	end

	local playerCountry = countryServiceRef.GetCountry(player)
	local enemyPositions: { Vector3 } = {}

	for _, other in Players:GetPlayers() do
		if other ~= player then
			local otherCountry = countryServiceRef.GetCountry(other)
			if playerCountry == nil or otherCountry == nil or otherCountry ~= playerCountry then
				local char = other.Character
				if char ~= nil then
					local hum = char:FindFirstChildOfClass("Humanoid")
					local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
					if hum ~= nil and hum.Health > 0 and root ~= nil then
						table.insert(enemyPositions, root.Position)
					end
				end
			end
		end
	end

	if #enemyPositions == 0 then
		local pad = refs.Spawns[((roundRobinSpawnIndex - 1) % #refs.Spawns) + 1]
		roundRobinSpawnIndex += 1
		return pad
	end

	-- Pick the spawn pad whose nearest living enemy is furthest away (LOS-safe distance heuristic).
	local bestPad: BasePart = refs.Spawns[1]
	local bestMinDist = -1

	for _, pad in refs.Spawns do
		local minDist = math.huge
		for _, enemyPos in enemyPositions do
			local dist = (pad.Position - enemyPos).Magnitude
			if dist < minDist then
				minDist = dist
			end
		end
		if minDist > bestMinDist then
			bestMinDist = minDist
			bestPad = pad
		end
	end

	return bestPad
end

local function attachOverheadBadge(character: Model, player: Player)
	local head = character:WaitForChild("Head", 3)
	if head == nil or not head:IsA("BasePart") or character.Parent == nil or player.Parent ~= Players then
		return
	end

	local existing = head:FindFirstChild("CountryBadgeGui")
	if existing ~= nil then
		existing:Destroy()
	end

	-- AlwaysOnTop MUST remain false and MaxDistance = 85.
	local gui = Instance.new("BillboardGui")
	gui.Name = "CountryBadgeGui"
	gui.Adornee = head
	gui.AlwaysOnTop = false
	gui.MaxDistance = 85
	gui.Size = UDim2.fromOffset(64, 22)
	gui.StudsOffset = Vector3.new(0, 2.2, 0)
	gui.Parent = head

	local frame = Instance.new("Frame")
	frame.Name = "BadgeFrame"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.fromRGB(22, 26, 34)
	frame.BackgroundTransparency = 0.2
	frame.BorderSizePixel = 0
	frame.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 4)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Name = "TeamStroke"
	stroke.Thickness = 1.5
	stroke.Color = Color3.fromRGB(160, 170, 185)
	stroke.Parent = frame

	local dot = Instance.new("Frame")
	dot.Name = "TeamDot"
	dot.Size = UDim2.fromOffset(7, 7)
	dot.Position = UDim2.new(0, 6, 0.5, -3.5)
	dot.BackgroundColor3 = Color3.fromRGB(160, 170, 185)
	dot.BorderSizePixel = 0
	dot.Parent = frame

	local dotCorner = Instance.new("UICorner")
	dotCorner.CornerRadius = UDim.new(1, 0)
	dotCorner.Parent = dot

	local codeLabel = Instance.new("TextLabel")
	codeLabel.Name = "CodeLabel"
	codeLabel.Size = UDim2.new(1, -18, 1, 0)
	codeLabel.Position = UDim2.fromOffset(16, 0)
	codeLabel.BackgroundTransparency = 1
	codeLabel.Font = Enum.Font.GothamBold
	codeLabel.TextSize = 11
	codeLabel.TextColor3 = Color3.fromRGB(240, 244, 248)
	codeLabel.TextXAlignment = Enum.TextXAlignment.Center
	codeLabel.Text = CountryData.GetBadgeText(player:GetAttribute("Country"))
	codeLabel.Parent = frame
end

local function spawnPlayer(player: Player)
	if player.Parent ~= Players then
		return
	end

	local spawnPad = pickSafeSpawnPad(player)
	player:LoadCharacter()
	if player.Parent ~= Players then
		return
	end

	local char = player.Character
	if char == nil then
		return
	end

	if spawnPad ~= nil then
		local root = char:WaitForChild("HumanoidRootPart", 3)
		if player.Parent ~= Players or player.Character ~= char then
			return
		end
		if root ~= nil and root:IsA("BasePart") then
			char:PivotTo(spawnPad.CFrame + Vector3.new(0, 3.5, 0))
		end
	end

	-- Remove any existing ForceField and apply a clean spawn ForceField (broken immediately on fire).
	for _, child in char:GetChildren() do
		if child:IsA("ForceField") then
			child:Destroy()
		end
	end
	local ff = Instance.new("ForceField")
	ff.Visible = true
	ff.Parent = char

	task.spawn(attachOverheadBadge, char, player)
	trackActiveParticipant(player)

	if onPlayerRespawnedCallback ~= nil then
		onPlayerRespawnedCallback(player)
	end
end

local function scheduleRespawn(player: Player)
	if respawnPending[player] == true then
		return
	end
	respawnPending[player] = true

	task.spawn(function()
		task.wait(RESPAWN_DELAY)
		respawnPending[player] = nil
		if player.Parent == Players then
			spawnPlayer(player)
		end
	end)
end

local function bindCharacter(player: Player, character: Model)
	if deathConnections[player] ~= nil then
		deathConnections[player]:Disconnect()
		deathConnections[player] = nil
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 3)
	if player.Parent ~= Players or player.Character ~= character then
		return
	end
	if humanoid ~= nil and humanoid:IsA("Humanoid") then
		deathConnections[player] = humanoid.Died:Connect(function()
			scheduleRespawn(player)
		end)
	end
end

local function computeTopCountry(): (string?, number)
	local bestCode: string? = nil
	local bestScore = 0
	for code, score in roundCountryPoints do
		if score > bestScore then
			bestScore = score
			bestCode = code
		end
	end
	return bestCode, bestScore
end

local function computeTop3Players(): { PlayerKillEntry }
	local entries: { PlayerKillEntry } = {}
	for _, player in Players:GetPlayers() do
		local kills = roundKillsByUserId[player.UserId] or 0
		local code = countryServiceRef.GetCountry(player) or ""
		table.insert(entries, {
			name = player.DisplayName,
			country = code,
			kills = kills,
		})
	end

	table.sort(entries, function(a: PlayerKillEntry, b: PlayerKillEntry): boolean
		if a.kills ~= b.kills then
			return a.kills > b.kills
		end
		return a.name < b.name
	end)

	local top3: { PlayerKillEntry } = {}
	for i = 1, math.min(3, #entries) do
		table.insert(top3, entries[i])
	end
	return top3
end

local function broadcastRoundState()
	local remotes = remotesRef
	if remotes == nil then
		return
	end

	local activePlayers, activeCountries = computeCurrentActiveCounts()
	local soloFallback = activeCountries < 2

	remotes.RoundState:FireAllClients({
		phase = phase,
		timeRemaining = math.max(0, math.floor(timeRemaining)),
		soloFallback = soloFallback,
		activePlayers = activePlayers,
		activeCountries = activeCountries,
		topCountry = lastTopCountry,
		topCountryPoints = lastTopCountryPoints,
		topPlayers = lastTopPlayers,
		victoryBonusAwarded = lastVictoryBonusAwarded,
	})
end

local function resetRoundData()
	roundKillsByUserId = {}
	roundCountryPoints = {}
	activePlayersInRound = {}
	activeCountriesInRound = {}
	lastTopCountry = nil
	lastTopCountryPoints = 0
	lastTopPlayers = {}
	lastVictoryBonusAwarded = false

	for _, player in Players:GetPlayers() do
		trackActiveParticipant(player)
	end
end

local function finishRound()
	local topCountry, topPoints = computeTopCountry()
	local topPlayers = computeTop3Players()

	local peakPlayers = countMapKeys(activePlayersInRound)
	local peakCountries = countMapKeys(activeCountriesInRound)

	local bonusAwarded = false
	local isPrivate = game.PrivateServerId ~= ""
	if
		not isPrivate
		and topCountry ~= nil
		and topPoints > 0
		and peakPlayers >= MIN_PLAYERS_FOR_BONUS
		and peakCountries >= MIN_COUNTRIES_FOR_BONUS
	then
		leaderboardServiceRef.AddPoints(topCountry, VICTORY_BONUS_POINTS)
		bonusAwarded = true
	end

	lastTopCountry = topCountry
	lastTopCountryPoints = topPoints
	lastTopPlayers = topPlayers
	lastVictoryBonusAwarded = bonusAwarded
	phase = "Intermission"
	timeRemaining = INTERMISSION_DURATION
	broadcastRoundState()
end

function RoundService.SetOnPlayerRespawned(cb: (Player) -> ())
	onPlayerRespawnedCallback = cb
end

function RoundService.RecordKill(killer: Player, _victim: Player)
	roundKillsByUserId[killer.UserId] = (roundKillsByUserId[killer.UserId] or 0) + 1
	trackActiveParticipant(killer)
end

function RoundService.AddRoundCountryPoint(countryCode: string, amount: number)
	local normalized = CountryData.NormalizeCode(countryCode)
	if normalized == nil or amount <= 0 then
		return
	end
	roundCountryPoints[normalized] = (roundCountryPoints[normalized] or 0) + amount
end

function RoundService.GetPhase(): string
	return phase
end

function RoundService.Init(
	remotes: RemoteSetup.Remotes,
	refs: GreyboxMapBuilder.MapRefs,
	countryService: any,
	leaderboardService: any
)
	remotesRef = remotes
	mapRefs = refs
	countryServiceRef = countryService
	leaderboardServiceRef = leaderboardService

	Players.CharacterAutoLoads = false

	local function hookPlayer(player: Player)
		charConnections[player] = player.CharacterAdded:Connect(function(char: Model)
			bindCharacter(player, char)
		end)
		countryAttrConnections[player] = player:GetAttributeChangedSignal("Country"):Connect(function()
			trackActiveParticipant(player)
			broadcastRoundState()
		end)
		task.spawn(function()
			task.wait(0.25)
			if player.Parent == Players then
				spawnPlayer(player)
				broadcastRoundState()
			end
		end)
	end

	Players.PlayerAdded:Connect(hookPlayer)

	Players.PlayerRemoving:Connect(function(player: Player)
		if deathConnections[player] ~= nil then
			deathConnections[player]:Disconnect()
			deathConnections[player] = nil
		end
		if charConnections[player] ~= nil then
			charConnections[player]:Disconnect()
			charConnections[player] = nil
		end
		if countryAttrConnections[player] ~= nil then
			countryAttrConnections[player]:Disconnect()
			countryAttrConnections[player] = nil
		end
		respawnPending[player] = nil
		broadcastRoundState()
	end)

	for _, existing in Players:GetPlayers() do
		hookPlayer(existing)
	end

	-- Main continuous 5m round -> 15s intermission -> instant restart loop.
	task.spawn(function()
		resetRoundData()
		phase = "Active"
		timeRemaining = ROUND_DURATION
		broadcastRoundState()

		while true do
			task.wait(1)
			timeRemaining -= 1

			if phase == "Active" then
				for _, player in Players:GetPlayers() do
					trackActiveParticipant(player)
				end
				if timeRemaining <= 0 then
					finishRound()
				else
					broadcastRoundState()
				end
			else
				if timeRemaining <= 0 then
					resetRoundData()
					phase = "Active"
					timeRemaining = ROUND_DURATION
					for _, player in Players:GetPlayers() do
						spawnPlayer(player)
					end
					broadcastRoundState()
				else
					broadcastRoundState()
				end
			end
		end
	end)
end

return RoundService
