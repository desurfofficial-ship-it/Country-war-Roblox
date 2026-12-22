--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CountryData = require(ReplicatedStorage.Shared.CountryData)
local RemoteSetup = require(ReplicatedStorage.Shared.RemoteSetup)

export type LeaderboardEntry = {
	code: string,
	score: number,
}

local FLUSH_INTERVAL_SECONDS = 60
local READ_INTERVAL_SECONDS = 90
local BIND_TO_CLOSE_TIMEOUT_SECONDS = 8
local MAX_CONTINENTS = 6

local LeaderboardService = {}

local remotesRef: RemoteSetup.Remotes? = nil
local orderedStore: OrderedDataStore? = nil
local currentWeekKey = ""
local pendingCountryDeltas: { [string]: number } = {}
local cachedTop6: { LeaderboardEntry } = {}
local worldRows: { TextLabel } = {}
local worldSubtitle: TextLabel? = nil
local initialized = false
local isPrivateServer = false

local function computeWeekKey(): string
	return string.format("ContinentWar_Weekly_%s", os.date("!%Y_W%W") :: string)
end

local function ensureOrderedStore(): OrderedDataStore?
	local weekKey = computeWeekKey()
	if weekKey ~= currentWeekKey or orderedStore == nil then
		currentWeekKey = weekKey
		local ok, storeOrErr = pcall(function(): OrderedDataStore
			return DataStoreService:GetOrderedDataStore(weekKey)
		end)
		if ok then
			orderedStore = storeOrErr
		else
			warn("[LeaderboardService] OrderedDataStore unavailable:", storeOrErr)
			orderedStore = nil
		end
	end
	return orderedStore
end

local function updateWorldBoard()
	if worldSubtitle ~= nil then
		local statusSuffix = if isPrivateServer then " (Private Server - Read Only)" else ""
		worldSubtitle.Text = currentWeekKey .. statusSuffix
	end

	for i = 1, MAX_CONTINENTS do
		local label = worldRows[i]
		if label ~= nil then
			local entry = cachedTop6[i]
			if entry ~= nil then
				local badge = CountryData.GetBadgeText(entry.code)
				local info = CountryData.Get(entry.code)
				local name = if info ~= nil then info.Name else entry.code
				label.Text = string.format("  %d. %-4s %-13s %6d", i, badge, name, entry.score)
				label.TextColor3 = CountryData.GetTeamColor(entry.code)
			else
				label.Text = string.format("  %d. [??] —                  0", i)
				label.TextColor3 = Color3.fromRGB(130, 140, 158)
			end
		end
	end
end

local function broadcastTop6()
	updateWorldBoard()
	local remotes = remotesRef
	if remotes ~= nil then
		remotes.LeaderboardUpdate:FireAllClients(cachedTop6, currentWeekKey)
	end
end

function LeaderboardService.AddPoints(countryCode: string, amount: number)
	if isPrivateServer then
		return
	end
	local normalized = CountryData.NormalizeCode(countryCode)
	if normalized == nil or amount <= 0 then
		return
	end
	pendingCountryDeltas[normalized] = (pendingCountryDeltas[normalized] or 0) + amount
end

function LeaderboardService.FlushPending()
	if isPrivateServer then
		return
	end

	-- Snapshot and reset non-zero deltas BEFORE yielding to prevent double-writes or lost kills.
	local snapshot: { [string]: number } = {}
	local hasAny = false
	for code, delta in pendingCountryDeltas do
		if delta > 0 then
			snapshot[code] = delta
			pendingCountryDeltas[code] = nil
			hasAny = true
		end
	end

	if not hasAny then
		return
	end

	local store = ensureOrderedStore()
	if store == nil then
		for code, delta in snapshot do
			pendingCountryDeltas[code] = (pendingCountryDeltas[code] or 0) + delta
		end
		return
	end

	local pendingCount = 0
	for code, delta in snapshot do
		pendingCount += 1
		task.spawn(function()
			local ok, err = pcall(function()
				store:UpdateAsync(code, function(oldValue: any): number
					local base = if typeof(oldValue) == "number" then oldValue else 0
					return base + delta
				end)
			end)
			if not ok then
				warn("[LeaderboardService] UpdateAsync failed for", code, err)
				-- Re-add delta so the next flush retries safely.
				pendingCountryDeltas[code] = (pendingCountryDeltas[code] or 0) + delta
			end
			pendingCount -= 1
		end)
	end

	local deadline = os.clock() + BIND_TO_CLOSE_TIMEOUT_SECONDS
	while pendingCount > 0 and os.clock() < deadline do
		task.wait(0.05)
	end
end

function LeaderboardService.RefreshTop6()
	local store = ensureOrderedStore()
	if store == nil then
		broadcastTop6()
		return
	end

	local ok, pagesOrErr = pcall(function(): DataStorePages
		return store:GetSortedAsync(false, MAX_CONTINENTS)
	end)
	if not ok then
		warn("[LeaderboardService] GetSortedAsync failed:", pagesOrErr)
		broadcastTop6()
		return
	end

	local pageOk, items = pcall(function(): { any }
		return pagesOrErr:GetCurrentPage()
	end)
	if not pageOk or typeof(items) ~= "table" then
		warn("[LeaderboardService] GetCurrentPage failed:", items)
		broadcastTop6()
		return
	end

	local top: { LeaderboardEntry } = {}
	for _, item in items do
		if
			typeof(item) == "table"
			and typeof(item.key) == "string"
			and typeof(item.value) == "number"
			and CountryData.IsValid(item.key)
		then
			table.insert(top, {
				code = item.key,
				score = item.value,
			})
		end
	end

	cachedTop6 = top
	broadcastTop6()
end

function LeaderboardService.GetCachedTop6(): { LeaderboardEntry }
	return cachedTop6
end

function LeaderboardService.Init(
	remotes: RemoteSetup.Remotes,
	rows: { TextLabel },
	subtitle: TextLabel
)
	if initialized then
		return
	end
	initialized = true

	remotesRef = remotes
	worldRows = rows
	worldSubtitle = subtitle
	isPrivateServer = game.PrivateServerId ~= ""
	currentWeekKey = computeWeekKey()
	ensureOrderedStore()
	updateWorldBoard()

	Players.PlayerAdded:Connect(function(player: Player)
		remotes.LeaderboardUpdate:FireClient(player, cachedTop6, currentWeekKey)
	end)

	for _, existing in Players:GetPlayers() do
		remotes.LeaderboardUpdate:FireClient(existing, cachedTop6, currentWeekKey)
	end

	game:BindToClose(function()
		LeaderboardService.FlushPending()
	end)

	-- Initial read shortly after boot.
	task.spawn(function()
		task.wait(2)
		LeaderboardService.RefreshTop6()
	end)

	-- Flush loop every 60 seconds.
	task.spawn(function()
		while true do
			task.wait(FLUSH_INTERVAL_SECONDS)
			LeaderboardService.FlushPending()
		end
	end)

	-- Read loop every 90 seconds.
	task.spawn(function()
		while true do
			task.wait(READ_INTERVAL_SECONDS)
			LeaderboardService.RefreshTop6()
		end
	end)
end

return LeaderboardService
