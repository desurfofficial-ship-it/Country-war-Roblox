--!strict

local DataStoreService = game:GetService("DataStoreService")
local LocalizationService = game:GetService("LocalizationService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CountryData = require(ReplicatedStorage.Shared.CountryData)
local RemoteSetup = require(ReplicatedStorage.Shared.RemoteSetup)

type ProfileData = {
	CountryCode: string?,
	ConfirmedAt: number?,
}

local PROFILE_STORE_NAME = "PlayerProfiles_v1"

local CountryService = {}

local profileStore: GlobalDataStore? = nil
local remotesRef: RemoteSetup.Remotes? = nil

local confirmedByPlayer: { [Player]: boolean } = {}
local detectedByPlayer: { [Player]: string? } = {}
local savingByPlayer: { [Player]: boolean } = {}
local connections: { RBXScriptConnection } = {}

local function getProfileKey(userId: number): string
	return "player_" .. tostring(userId)
end

local function loadPlayerProfile(player: Player)
	local remotes = remotesRef
	if remotes == nil then
		return
	end

	local savedCode: string? = nil
	local store = profileStore
	if store ~= nil then
		local ok, result = pcall(function(): any
			return store:GetAsync(getProfileKey(player.UserId))
		end)
		if ok and typeof(result) == "table" then
			local data = result :: ProfileData
			savedCode = CountryData.NormalizeCode(data.CountryCode)
		elseif not ok then
			warn("[CountryService] Failed to load profile for", player.UserId, result)
		end
	end

	-- Player may have left while DataStore yielded.
	if player.Parent ~= Players then
		return
	end

	if savedCode ~= nil then
		confirmedByPlayer[player] = true
		detectedByPlayer[player] = savedCode
		player:SetAttribute("Country", savedCode)
		player:SetAttribute("CountryConfirmed", true)
		remotes.CountryPrompt:FireClient(player, {
			detectedCode = savedCode,
			isConfirmed = true,
			errorMessage = nil,
		})
		return
	end

	-- New player: auto-detect region via LocalizationService and validate against CountryData.
	local regionOk, regionResult = pcall(
		LocalizationService.GetCountryRegionForPlayerAsync,
		LocalizationService,
		player
	)

	if player.Parent ~= Players then
		return
	end

	local validDetected: string? = nil
	if regionOk then
		validDetected = CountryData.NormalizeCode(regionResult)
	else
		warn("[CountryService] LocalizationService region lookup failed for", player.UserId, regionResult)
	end

	confirmedByPlayer[player] = false
	detectedByPlayer[player] = validDetected
	player:SetAttribute("Country", validDetected or "")
	player:SetAttribute("CountryConfirmed", false)

	remotes.CountryPrompt:FireClient(player, {
		detectedCode = validDetected,
		isConfirmed = false,
		errorMessage = if validDetected == nil
			then "Could not auto-detect your region. Please select your country."
			else nil,
	})
end

local function onConfirmCountry(player: Player, rawCode: any)
	local remotes = remotesRef
	if remotes == nil then
		return
	end

	-- Already permanently confirmed (no 7-day switch or repeated overwrite).
	if confirmedByPlayer[player] == true then
		return
	end

	if savingByPlayer[player] == true then
		return
	end

	local normalized = CountryData.NormalizeCode(rawCode)
	if normalized == nil then
		remotes.CountryPrompt:FireClient(player, {
			detectedCode = detectedByPlayer[player],
			isConfirmed = false,
			errorMessage = "Please select a valid country from the list.",
		})
		return
	end

	savingByPlayer[player] = true
	local saveOk = true
	local store = profileStore
	if store ~= nil then
		local ok, err = pcall(function()
			store:SetAsync(getProfileKey(player.UserId), {
				CountryCode = normalized,
				ConfirmedAt = os.time(),
			})
		end)
		if not ok then
			saveOk = false
			warn("[CountryService] Could not persist country for", player.UserId, err)
		end
	end
	savingByPlayer[player] = nil

	if player.Parent ~= Players then
		return
	end

	confirmedByPlayer[player] = true
	detectedByPlayer[player] = normalized
	player:SetAttribute("Country", normalized)
	player:SetAttribute("CountryConfirmed", true)

	remotes.CountryPrompt:FireClient(player, {
		detectedCode = normalized,
		isConfirmed = true,
		errorMessage = if saveOk then nil else "Saved for this session (DataStore unavailable).",
	})
end

function CountryService.Init(remotes: RemoteSetup.Remotes)
	remotesRef = remotes

	local dsOk, dsResult = pcall(function(): GlobalDataStore
		return DataStoreService:GetDataStore(PROFILE_STORE_NAME)
	end)
	if dsOk then
		profileStore = dsResult
	else
		warn("[CountryService] DataStoreService unavailable (enable Studio API Services):", dsResult)
		profileStore = nil
	end

	table.insert(connections, remotes.ConfirmCountry.OnServerEvent:Connect(onConfirmCountry))

	table.insert(connections, Players.PlayerAdded:Connect(function(player: Player)
		task.spawn(loadPlayerProfile, player)
	end))

	table.insert(connections, Players.PlayerRemoving:Connect(function(player: Player)
		confirmedByPlayer[player] = nil
		detectedByPlayer[player] = nil
		savingByPlayer[player] = nil
	end))

	for _, existing in Players:GetPlayers() do
		task.spawn(loadPlayerProfile, existing)
	end
end

function CountryService.GetCountry(player: Player): string?
	local attr = player:GetAttribute("Country")
	return CountryData.NormalizeCode(attr)
end

function CountryService.IsConfirmed(player: Player): boolean
	return confirmedByPlayer[player] == true
end

function CountryService.GetActiveCountryCounts(): (number, number, { [string]: number })
	local counts: { [string]: number } = {}
	local playerCount = 0
	local countryCount = 0

	for _, player in Players:GetPlayers() do
		local code = CountryService.GetCountry(player)
		if code ~= nil then
			playerCount += 1
			if counts[code] == nil then
				counts[code] = 0
				countryCount += 1
			end
			counts[code] += 1
		end
	end

	return playerCount, countryCount, counts
end

return CountryService
