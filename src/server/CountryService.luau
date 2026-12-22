--!strict

local DataStoreService = game:GetService("DataStoreService")
local LocalizationService = game:GetService("LocalizationService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CountryData = require(ReplicatedStorage.Shared.CountryData)
local RemoteSetup = require(ReplicatedStorage.Shared.RemoteSetup)

type ProfileData = {
	CountryCode: string?,
	ContinentCode: string?,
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

	local savedContinent: string? = nil
	local legacyIsoCode: string? = nil
	local store = profileStore

	if store ~= nil then
		local ok, result = pcall(function(): any
			return store:GetAsync(getProfileKey(player.UserId))
		end)
		if ok and typeof(result) == "table" then
			local data = result :: ProfileData
			local rawSaved = data.ContinentCode or data.CountryCode
			-- Only auto-accept if the saved code is one of the 6 valid continent codes.
			savedContinent = CountryData.NormalizeCode(rawSaved)
			-- If an older test profile held a legacy ISO code (e.g. "US"), map it as the pre-selected suggestion.
			if savedContinent == nil and typeof(rawSaved) == "string" then
				legacyIsoCode = CountryData.getContinentForIso(rawSaved)
			end
		elseif not ok then
			warn("[CountryService] Failed to load profile for", player.UserId, result)
		end
	end

	-- Player may have left while DataStore yielded.
	if player.Parent ~= Players then
		return
	end

	if savedContinent ~= nil then
		confirmedByPlayer[player] = true
		detectedByPlayer[player] = savedContinent
		player:SetAttribute("Country", savedContinent)
		player:SetAttribute("CountryConfirmed", true)
		remotes.CountryPrompt:FireClient(player, {
			detectedCode = savedContinent,
			isConfirmed = true,
			errorMessage = nil,
		})
		return
	end

	-- New player (or legacy ISO profile): detect region and map to continent via getContinentForIso.
	local validDetected: string? = legacyIsoCode
	if validDetected == nil then
		local regionOk, regionResult = pcall(
			LocalizationService.GetCountryRegionForPlayerAsync,
			LocalizationService,
			player
		)
		if player.Parent ~= Players then
			return
		end
		if regionOk and typeof(regionResult) == "string" then
			validDetected = CountryData.getContinentForIso(regionResult)
		elseif not regionOk then
			warn("[CountryService] LocalizationService region lookup failed for", player.UserId, regionResult)
		end
	end

	confirmedByPlayer[player] = false
	detectedByPlayer[player] = validDetected
	player:SetAttribute("Country", validDetected or "")
	player:SetAttribute("CountryConfirmed", false)

	remotes.CountryPrompt:FireClient(player, {
		detectedCode = validDetected,
		isConfirmed = false,
		errorMessage = if validDetected == nil
			then "Could not auto-detect your continent. Pick any of the 6 factions below."
			else nil,
	})
end

local function onConfirmCountry(player: Player, rawCode: any)
	local remotes = remotesRef
	if remotes == nil then
		return
	end

	-- Already permanently confirmed with a valid 6-continent code.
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
			errorMessage = "Please choose one of the 6 continents.",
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
				ContinentCode = normalized,
				ConfirmedAt = os.time(),
			})
		end)
		if not ok then
			saveOk = false
			warn("[CountryService] Could not persist continent for", player.UserId, err)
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
	local factionCount = 0

	for _, player in Players:GetPlayers() do
		local code = CountryService.GetCountry(player)
		if code ~= nil then
			playerCount += 1
			if counts[code] == nil then
				counts[code] = 0
				factionCount += 1
			end
			counts[code] += 1
		end
	end

	return playerCount, factionCount, counts
end

return CountryService
