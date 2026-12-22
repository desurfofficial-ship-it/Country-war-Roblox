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

local LeaderboardService = {}

local remotesRef: RemoteSetup.Remotes? = nil
local orderedStore: OrderedDataStore? = nil
local currentWeekKey = ""
local pendingCountryDeltas: { [string]: number } = {}
local cachedTop10: { LeaderboardEntry } = {}
local worldRows: { TextLabel } = {}
local worldSubtitle: TextLabel? = nil
local initialized = false
local isPrivateServer = false

local function computeWeekKey(): string
	return string.format("CountryWar_Weekly_%s", os.date("!%Y_W%W") :: string)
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

	for i = 1, 10 do
		local label = worldRows[i]
		if label ~= nil then
			local entry = cachedTop10[i]
			if entry ~= nil then
				local badge = CountryData.GetBadgeText(entry.code)
				label.Text = string.format("  %02d. %-6s %8d", i, badge, entry.score)
				label.TextColor3 = Color3.fromRGB(235, 240, 248)
			else
				label.Text = string.format("  %02d. ---           0", i)
				label.TextColor3 = Color3.fromRGB(130, 140, 158)
			end
		end
	end
end

local function broadcastTop10()
	updateWorldBoard()
	local remotes = remotesRef
	if remotes ~= nil then
		remotes.LeaderboardUpdate:FireAllClients(cachedTop10, currentWeekKey)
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

	for code, delta in snapshot do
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
	end
end

function LeaderboardService.RefreshTop10()
	local store = ensureOrderedStore()
	if store == nil then
		broadcastTop10()
		return
	end

	local ok, pagesOrErr = pcall(function(): DataStorePages
		return store:GetSortedAsync(false, 10)
	end)
	if not ok then
		warn("[LeaderboardService] GetSortedAsync failed:", pagesOrErr)
		broadcastTop10()
		return
	end

	local pageOk, items = pcall(function(): { any }
		return pagesOrErr:GetCurrentPage()
	end)
	if not pageOk or typeof(items) ~= "table" then
		warn("[LeaderboardService] GetCurrentPage failed:", items)
		broadcastTop10()
		return
	end

	local top: { LeaderboardEntry } = {}
	for _, item in items do
		if typeof(item) == "table" and typeof(item.key) == "string" and typeof(item.value) == "number" then
			table.insert(top, {
				code = item.key,
				score = item.value,
			})
		end
	end

	cachedTop10 = top
	broadcastTop10()
end

function LeaderboardService.GetCachedTop10(): { LeaderboardEntry }
	return cachedTop10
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
		remotes.LeaderboardUpdate:FireClient(player, cachedTop10, currentWeekKey)
	end)

	game:BindToClose(function()
		LeaderboardService.FlushPending()
	end)

	-- Initial read shortly after boot.
	task.spawn(function()
		task.wait(2)
		LeaderboardService.RefreshTop10()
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
			LeaderboardService.RefreshTop10()
		end
	end)
end

return LeaderboardService
