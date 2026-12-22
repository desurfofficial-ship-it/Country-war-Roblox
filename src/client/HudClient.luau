--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CountryData = require(ReplicatedStorage.Shared.CountryData)
local RemoteSetup = require(ReplicatedStorage.Shared.RemoteSetup)
local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)

export type RoundPayload = {
	phase: string,
	timeRemaining: number,
	soloFallback: boolean,
	activePlayers: number,
	activeCountries: number,
	topCountry: string?,
	topCountryPoints: number,
	topPlayers: { { name: string, country: string, kills: number } },
	victoryBonusAwarded: boolean,
}

export type HitPayload = {
	isHeadshot: boolean,
	isKill: boolean,
	isDummy: boolean,
	damage: number,
}

export type KillfeedPayload = {
	killerName: string,
	killerCountry: string,
	victimName: string,
	victimCountry: string,
	weaponId: string,
	isHeadshot: boolean,
}

export type LeaderboardEntry = {
	code: string,
	score: number,
}

local TEAM_GREEN = Color3.fromRGB(58, 206, 118)
local ENEMY_RED = Color3.fromRGB(235, 76, 76)
local NEUTRAL_SLATE = Color3.fromRGB(160, 170, 185)
local MAX_KILLFEED_ROWS = 4
local KILLFEED_DURATION = 5.5

local HudClient = {}

local localPlayer = Players.LocalPlayer
local screenGui: ScreenGui? = nil
local remotesRef: RemoteSetup.Remotes? = nil
local onSelectWeaponCb: ((string) -> ())? = nil

-- HUD refs
local timerLabel: TextLabel? = nil
local phaseLabel: TextLabel? = nil
local soloBanner: Frame? = nil
local ammoValueLabel: TextLabel? = nil
local weaponNameLabel: TextLabel? = nil
local reloadStatusLabel: TextLabel? = nil
local crosshairRoot: Frame? = nil
local hitmarkerRoot: Frame? = nil
local headshotFlashLabel: TextLabel? = nil
local killfeedContainer: Frame? = nil
local leaderboardDrawer: Frame? = nil
local leaderboardRows: { TextLabel } = {}
local leaderboardWeekLabel: TextLabel? = nil
local leaderboardOpen = false

-- Weapon picker refs
local weaponPickerFrame: Frame? = nil
local weaponButtons: { [string]: TextButton } = {}
local selectedWeaponId = WeaponConfig.DefaultWeaponId
local pickerManuallyToggled = false
local isIntermission = false
local isRespawning = false

-- Intermission overlay refs
local intermissionOverlay: Frame? = nil
local intermissionCountryLabel: TextLabel? = nil
local intermissionBonusLabel: TextLabel? = nil
local intermissionPlayerLabels: { TextLabel } = {}

-- Country confirmation modal refs
local countryModalBackdrop: Frame? = nil
local modalBadgeFrame: Frame? = nil
local modalDetectedLabel: TextLabel? = nil
local modalErrorLabel: TextLabel? = nil
local modalConfirmBtn: TextButton? = nil
local modalListHolder: Frame? = nil
local modalSearchBox: TextBox? = nil
local modalScroll: ScrollingFrame? = nil
local modalSelectedCode: string = CountryData.DEFAULT_FALLBACK_CODE
local countryConfirmedLocal = false

local hitmarkerToken = 0
local killfeedEntries: { { frame: Frame, expiresAt: number } } = {}
local activeHighlights: { [Player]: Highlight } = {}

local function addCorner(parent: GuiObject, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function addStroke(parent: GuiObject, color: Color3, thickness: number, transparency: number?)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.Transparency = transparency or 0
	s.Parent = parent
end

local function formatTime(seconds: number): string
	local clamped = math.max(0, math.floor(seconds))
	local m = math.floor(clamped / 60)
	local s = clamped % 60
	return string.format("%02d:%02d", m, s)
end

local function renderFlagOrBadge(parent: Frame, code: string)
	for _, child in parent:GetChildren() do
		if child.Name == "FlagAsset" or child.Name == "FlagText" then
			child:Destroy()
		end
	end

	local assetId = CountryData.GetFlagAssetId(code)
	if assetId ~= "" then
		local img = Instance.new("ImageLabel")
		img.Name = "FlagAsset"
		img.Size = UDim2.fromScale(1, 1)
		img.BackgroundTransparency = 1
		img.Image = assetId
		img.ScaleType = Enum.ScaleType.Fit
		img.Parent = parent
	else
		local txt = Instance.new("TextLabel")
		txt.Name = "FlagText"
		txt.Size = UDim2.fromScale(1, 1)
		txt.BackgroundTransparency = 1
		txt.Font = Enum.Font.GothamBold
		txt.TextSize = 13
		txt.TextColor3 = Color3.fromRGB(242, 245, 250)
		txt.Text = CountryData.GetBadgeText(code)
		txt.Parent = parent
	end
end

local function updateWeaponPickerVisibility()
	if weaponPickerFrame == nil then
		return
	end
	local char = localPlayer.Character
	local hasForceField = false
	if char ~= nil then
		hasForceField = char:FindFirstChildOfClass("ForceField") ~= nil
	end
	weaponPickerFrame.Visible = (isIntermission or isRespawning or hasForceField or pickerManuallyToggled)
		and not (countryModalBackdrop ~= nil and countryModalBackdrop.Visible)
end

local function updateWeaponButtonHighlight()
	for id, btn in weaponButtons do
		local active = id == selectedWeaponId
		btn.BackgroundColor3 = if active
			then Color3.fromRGB(48, 82, 128)
			else Color3.fromRGB(28, 34, 44)
		btn.TextColor3 = if active
			then Color3.fromRGB(255, 255, 255)
			else Color3.fromRGB(190, 200, 214)
		local stroke = btn:FindFirstChildOfClass("UIStroke")
		if stroke ~= nil then
			stroke.Color = if active
				then Color3.fromRGB(112, 168, 240)
				else Color3.fromRGB(58, 66, 80)
		end
	end
end

local function buildCrosshair(parent: ScreenGui)
	local root = Instance.new("Frame")
	root.Name = "Crosshair"
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.fromScale(0.5, 0.5)
	root.Size = UDim2.fromOffset(32, 32)
	root.BackgroundTransparency = 1
	root.Parent = parent
	crosshairRoot = root

	local color = Color3.fromRGB(245, 248, 252)
	local bars = {
		{ pos = UDim2.new(0.5, -1, 0, 4), size = UDim2.fromOffset(2, 7) },
		{ pos = UDim2.new(0.5, -1, 1, -11), size = UDim2.fromOffset(2, 7) },
		{ pos = UDim2.new(0, 4, 0.5, -1), size = UDim2.fromOffset(7, 2) },
		{ pos = UDim2.new(1, -11, 0.5, -1), size = UDim2.fromOffset(7, 2) },
	}
	for _, b in bars do
		local bar = Instance.new("Frame")
		bar.Position = b.pos
		bar.Size = b.size
		bar.BackgroundColor3 = color
		bar.BorderSizePixel = 0
		bar.Parent = root
		addStroke(bar, Color3.fromRGB(0, 0, 0), 1, 0.45)
	end

	local dot = Instance.new("Frame")
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.Size = UDim2.fromOffset(2, 2)
	dot.BackgroundColor3 = color
	dot.BorderSizePixel = 0
	dot.Parent = root

	-- Hitmarker X ticks (flashes on hit / headshot).
	local hm = Instance.new("Frame")
	hm.Name = "Hitmarker"
	hm.AnchorPoint = Vector2.new(0.5, 0.5)
	hm.Position = UDim2.fromScale(0.5, 0.5)
	hm.Size = UDim2.fromOffset(36, 36)
	hm.BackgroundTransparency = 1
	hm.Visible = false
	hm.Parent = parent
	hitmarkerRoot = hm

	local diag = {
		{ pos = UDim2.fromOffset(6, 6), rot = 45 },
		{ pos = UDim2.fromOffset(22, 6), rot = -45 },
		{ pos = UDim2.fromOffset(6, 22), rot = -45 },
		{ pos = UDim2.fromOffset(22, 22), rot = 45 },
	}
	for _, d in diag do
		local tick = Instance.new("Frame")
		tick.Name = "Tick"
		tick.Position = d.pos
		tick.Size = UDim2.fromOffset(8, 2)
		tick.Rotation = d.rot
		tick.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		tick.BorderSizePixel = 0
		tick.Parent = hm
	end

	local hsLabel = Instance.new("TextLabel")
	hsLabel.Name = "HeadshotFlash"
	hsLabel.AnchorPoint = Vector2.new(0.5, 0)
	hsLabel.Position = UDim2.new(0.5, 0, 0.5, 24)
	hsLabel.Size = UDim2.fromOffset(120, 20)
	hsLabel.BackgroundTransparency = 1
	hsLabel.Font = Enum.Font.GothamBold
	hsLabel.TextSize = 12
	hsLabel.TextColor3 = Color3.fromRGB(255, 198, 72)
	hsLabel.TextStrokeTransparency = 0.3
	hsLabel.Text = "HEADSHOT"
	hsLabel.Visible = false
	hsLabel.Parent = parent
	headshotFlashLabel = hsLabel
end

local function buildTopBar(parent: ScreenGui)
	local timerFrame = Instance.new("Frame")
	timerFrame.Name = "RoundTimerBox"
	timerFrame.AnchorPoint = Vector2.new(0.5, 0)
	timerFrame.Position = UDim2.new(0.5, 0, 0, 12)
	timerFrame.Size = UDim2.fromOffset(146, 44)
	timerFrame.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
	timerFrame.BackgroundTransparency = 0.2
	timerFrame.BorderSizePixel = 0
	timerFrame.Parent = parent
	addCorner(timerFrame, 6)
	addStroke(timerFrame, Color3.fromRGB(56, 66, 82), 1, 0.2)

	local pLabel = Instance.new("TextLabel")
	pLabel.Size = UDim2.new(1, 0, 0, 15)
	pLabel.Position = UDim2.fromOffset(0, 4)
	pLabel.BackgroundTransparency = 1
	pLabel.Font = Enum.Font.GothamBold
	pLabel.TextSize = 10
	pLabel.TextColor3 = Color3.fromRGB(168, 180, 198)
	pLabel.Text = "ROUND"
	pLabel.Parent = timerFrame
	phaseLabel = pLabel

	local tLabel = Instance.new("TextLabel")
	tLabel.Size = UDim2.new(1, 0, 0, 24)
	tLabel.Position = UDim2.fromOffset(0, 17)
	tLabel.BackgroundTransparency = 1
	tLabel.Font = Enum.Font.Code
	tLabel.TextSize = 19
	tLabel.TextColor3 = Color3.fromRGB(245, 248, 252)
	tLabel.Text = "05:00"
	tLabel.Parent = timerFrame
	timerLabel = tLabel

	-- Subtle solo / same-country fallback banner right below timer.
	local banner = Instance.new("Frame")
	banner.Name = "SoloFallbackBanner"
	banner.AnchorPoint = Vector2.new(0.5, 0)
	banner.Position = UDim2.new(0.5, 0, 0, 62)
	banner.Size = UDim2.fromOffset(360, 28)
	banner.BackgroundColor3 = Color3.fromRGB(48, 36, 18)
	banner.BackgroundTransparency = 0.15
	banner.BorderSizePixel = 0
	banner.Visible = false
	banner.Parent = parent
	addCorner(banner, 5)
	addStroke(banner, Color3.fromRGB(214, 158, 66), 1, 0.25)

	local bText = Instance.new("TextLabel")
	bText.Size = UDim2.fromScale(1, 1)
	bText.BackgroundTransparency = 1
	bText.Font = Enum.Font.GothamMedium
	bText.TextSize = 12
	bText.TextColor3 = Color3.fromRGB(250, 214, 134)
	bText.Text = "Waiting for rival countries — dummy hits don't count"
	bText.Parent = banner
	soloBanner = banner
end

local function buildLeaderboardDrawer(parent: ScreenGui)
	local toggle = Instance.new("TextButton")
	toggle.Name = "LeaderboardToggle"
	toggle.Position = UDim2.fromOffset(14, 12)
	toggle.Size = UDim2.fromOffset(112, 34)
	toggle.BackgroundColor3 = Color3.fromRGB(18, 22, 30)
	toggle.BackgroundTransparency = 0.15
	toggle.BorderSizePixel = 0
	toggle.Font = Enum.Font.GothamBold
	toggle.TextSize = 12
	toggle.TextColor3 = Color3.fromRGB(238, 242, 248)
	toggle.Text = "Top 10"
	toggle.Parent = parent
	addCorner(toggle, 6)
	addStroke(toggle, Color3.fromRGB(66, 78, 96), 1, 0.15)

	local drawer = Instance.new("Frame")
	drawer.Name = "LeaderboardDrawer"
	drawer.Position = UDim2.fromOffset(14, 52)
	drawer.Size = UDim2.fromOffset(230, 290)
	drawer.BackgroundColor3 = Color3.fromRGB(15, 19, 26)
	drawer.BackgroundTransparency = 0.08
	drawer.BorderSizePixel = 0
	drawer.Visible = false
	drawer.Parent = parent
	addCorner(drawer, 6)
	addStroke(drawer, Color3.fromRGB(62, 72, 88), 1, 0.2)
	leaderboardDrawer = drawer

	local title = Instance.new("TextLabel")
	title.Position = UDim2.fromOffset(12, 10)
	title.Size = UDim2.new(1, -24, 0, 18)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.TextSize = 12
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextColor3 = Color3.fromRGB(242, 245, 250)
	title.Text = "Weekly Top 10 Countries"
	title.Parent = drawer

	local week = Instance.new("TextLabel")
	week.Position = UDim2.fromOffset(12, 27)
	week.Size = UDim2.new(1, -24, 0, 14)
	week.BackgroundTransparency = 1
	week.Font = Enum.Font.Code
	week.TextSize = 10
	week.TextXAlignment = Enum.TextXAlignment.Left
	week.TextColor3 = Color3.fromRGB(145, 158, 178)
	week.Text = "Syncing..."
	week.Parent = drawer
	leaderboardWeekLabel = week

	for i = 1, 10 do
		local row = Instance.new("TextLabel")
		row.Position = UDim2.fromOffset(12, 46 + (i - 1) * 23)
		row.Size = UDim2.new(1, -24, 0, 20)
		row.BackgroundColor3 = Color3.fromRGB(24, 30, 40)
		row.BackgroundTransparency = 0.35
		row.BorderSizePixel = 0
		row.Font = Enum.Font.Code
		row.TextSize = 12
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.TextColor3 = Color3.fromRGB(218, 226, 238)
		row.Text = string.format(" %02d. ---          0", i)
		row.Parent = drawer
		addCorner(row, 3)
		table.insert(leaderboardRows, row)
	end

	toggle.Activated:Connect(function()
		leaderboardOpen = not leaderboardOpen
		drawer.Visible = leaderboardOpen
	end)
end

local function buildKillfeed(parent: ScreenGui)
	local container = Instance.new("Frame")
	container.Name = "Killfeed"
	container.AnchorPoint = Vector2.new(1, 0)
	container.Position = UDim2.new(1, -14, 0, 12)
	container.Size = UDim2.fromOffset(300, 120)
	container.BackgroundTransparency = 1
	container.Parent = parent

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.Padding = UDim.new(0, 4)
	layout.Parent = container

	killfeedContainer = container
end

local function buildAmmoPanel(parent: ScreenGui)
	local panel = Instance.new("Frame")
	panel.Name = "AmmoPanel"
	panel.AnchorPoint = Vector2.new(1, 1)
	panel.Position = UDim2.new(1, -18, 1, -18)
	panel.Size = UDim2.fromOffset(162, 62)
	panel.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
	panel.BackgroundTransparency = 0.18
	panel.BorderSizePixel = 0
	panel.Parent = parent
	addCorner(panel, 6)
	addStroke(panel, Color3.fromRGB(60, 70, 86), 1, 0.2)

	local wName = Instance.new("TextLabel")
	wName.Position = UDim2.fromOffset(12, 8)
	wName.Size = UDim2.fromOffset(80, 18)
	wName.BackgroundTransparency = 1
	wName.Font = Enum.Font.GothamBold
	wName.TextSize = 13
	wName.TextXAlignment = Enum.TextXAlignment.Left
	wName.TextColor3 = Color3.fromRGB(184, 198, 218)
	wName.Text = "AR"
	wName.Parent = panel
	weaponNameLabel = wName

	local rStatus = Instance.new("TextLabel")
	rStatus.AnchorPoint = Vector2.new(1, 0)
	rStatus.Position = UDim2.new(1, -12, 0, 9)
	rStatus.Size = UDim2.fromOffset(72, 16)
	rStatus.BackgroundTransparency = 1
	rStatus.Font = Enum.Font.GothamBold
	rStatus.TextSize = 10
	rStatus.TextXAlignment = Enum.TextXAlignment.Right
	rStatus.TextColor3 = Color3.fromRGB(245, 196, 84)
	rStatus.Text = ""
	rStatus.Parent = panel
	reloadStatusLabel = rStatus

	local ammoTxt = Instance.new("TextLabel")
	ammoTxt.Position = UDim2.fromOffset(12, 26)
	ammoTxt.Size = UDim2.new(1, -24, 0, 28)
	ammoTxt.BackgroundTransparency = 1
	ammoTxt.Font = Enum.Font.Code
	ammoTxt.TextSize = 24
	ammoTxt.TextXAlignment = Enum.TextXAlignment.Left
	ammoTxt.TextColor3 = Color3.fromRGB(246, 249, 252)
	ammoTxt.Text = "30 / 30"
	ammoTxt.Parent = panel
	ammoValueLabel = ammoTxt

	-- Small button beside ammo panel to toggle next-respawn weapon picker.
	local loadoutBtn = Instance.new("TextButton")
	loadoutBtn.Name = "WeaponPickerToggle"
	loadoutBtn.AnchorPoint = Vector2.new(1, 1)
	loadoutBtn.Position = UDim2.new(1, -188, 1, -18)
	loadoutBtn.Size = UDim2.fromOffset(92, 34)
	loadoutBtn.BackgroundColor3 = Color3.fromRGB(18, 22, 30)
	loadoutBtn.BackgroundTransparency = 0.18
	loadoutBtn.BorderSizePixel = 0
	loadoutBtn.Font = Enum.Font.GothamBold
	loadoutBtn.TextSize = 11
	loadoutBtn.TextColor3 = Color3.fromRGB(216, 224, 236)
	loadoutBtn.Text = "Weapons"
	loadoutBtn.Parent = parent
	addCorner(loadoutBtn, 6)
	addStroke(loadoutBtn, Color3.fromRGB(60, 70, 86), 1, 0.2)

	loadoutBtn.Activated:Connect(function()
		pickerManuallyToggled = not pickerManuallyToggled
		updateWeaponPickerVisibility()
	end)
end

local function buildWeaponPicker(parent: ScreenGui)
	local frame = Instance.new("Frame")
	frame.Name = "WeaponPicker"
	frame.AnchorPoint = Vector2.new(0.5, 1)
	frame.Position = UDim2.new(0.5, 0, 1, -24)
	frame.Size = UDim2.fromOffset(396, 86)
	frame.BackgroundColor3 = Color3.fromRGB(14, 18, 25)
	frame.BackgroundTransparency = 0.12
	frame.BorderSizePixel = 0
	frame.Visible = false
	frame.Parent = parent
	addCorner(frame, 8)
	addStroke(frame, Color3.fromRGB(66, 78, 96), 1, 0.15)
	weaponPickerFrame = frame

	local heading = Instance.new("TextLabel")
	heading.Position = UDim2.fromOffset(12, 6)
	heading.Size = UDim2.new(1, -24, 0, 16)
	heading.BackgroundTransparency = 1
	heading.Font = Enum.Font.GothamBold
	heading.TextSize = 11
	heading.TextXAlignment = Enum.TextXAlignment.Left
	heading.TextColor3 = Color3.fromRGB(168, 180, 198)
	heading.Text = "Select weapon (applies on spawn / respawn)"
	heading.Parent = frame

	for idx, weaponId in WeaponConfig.Order do
		local def = WeaponConfig.Get(weaponId)
		if def ~= nil then
			local btn = Instance.new("TextButton")
			btn.Name = "Pick_" .. weaponId
			btn.Position = UDim2.fromOffset(12 + (idx - 1) * 126, 26)
			btn.Size = UDim2.fromOffset(120, 48)
			btn.BackgroundColor3 = Color3.fromRGB(28, 34, 44)
			btn.BorderSizePixel = 0
			btn.Font = Enum.Font.GothamBold
			btn.TextSize = 13
			btn.TextColor3 = Color3.fromRGB(220, 228, 240)
			btn.Text = string.format("%s\n%d/%d · %d mag", def.DisplayName, def.BodyDamage, def.HeadDamage, def.MagSize)
			btn.Parent = frame
			addCorner(btn, 5)
			addStroke(btn, Color3.fromRGB(58, 66, 80), 1, 0.1)

			btn.Activated:Connect(function()
				selectedWeaponId = weaponId
				updateWeaponButtonHighlight()
				if onSelectWeaponCb ~= nil then
					onSelectWeaponCb(weaponId)
				end
			end)

			weaponButtons[weaponId] = btn
		end
	end

	updateWeaponButtonHighlight()
end

local function buildIntermissionOverlay(parent: ScreenGui)
	local overlay = Instance.new("Frame")
	overlay.Name = "IntermissionOverlay"
	overlay.AnchorPoint = Vector2.new(0.5, 0.5)
	overlay.Position = UDim2.fromScale(0.5, 0.44)
	overlay.Size = UDim2.fromOffset(360, 224)
	overlay.BackgroundColor3 = Color3.fromRGB(14, 18, 25)
	overlay.BackgroundTransparency = 0.08
	overlay.BorderSizePixel = 0
	overlay.Visible = false
	overlay.Parent = parent
	addCorner(overlay, 8)
	addStroke(overlay, Color3.fromRGB(78, 92, 114), 1, 0.1)
	intermissionOverlay = overlay

	local heading = Instance.new("TextLabel")
	heading.Position = UDim2.fromOffset(16, 14)
	heading.Size = UDim2.new(1, -32, 0, 22)
	heading.BackgroundTransparency = 1
	heading.Font = Enum.Font.GothamBold
	heading.TextSize = 16
	heading.TextXAlignment = Enum.TextXAlignment.Left
	heading.TextColor3 = Color3.fromRGB(245, 248, 252)
	heading.Text = "Round Complete"
	heading.Parent = overlay

	local topC = Instance.new("TextLabel")
	topC.Position = UDim2.fromOffset(16, 42)
	topC.Size = UDim2.new(1, -32, 0, 22)
	topC.BackgroundTransparency = 1
	topC.Font = Enum.Font.GothamBold
	topC.TextSize = 14
	topC.TextXAlignment = Enum.TextXAlignment.Left
	topC.TextColor3 = Color3.fromRGB(245, 200, 92)
	topC.Text = "Top Country: —"
	topC.Parent = overlay
	intermissionCountryLabel = topC

	local bonus = Instance.new("TextLabel")
	bonus.Position = UDim2.fromOffset(16, 64)
	bonus.Size = UDim2.new(1, -32, 0, 16)
	bonus.BackgroundTransparency = 1
	bonus.Font = Enum.Font.GothamMedium
	bonus.TextSize = 11
	bonus.TextXAlignment = Enum.TextXAlignment.Left
	bonus.TextColor3 = Color3.fromRGB(152, 168, 188)
	bonus.Text = ""
	bonus.Parent = overlay
	intermissionBonusLabel = bonus

	local sub = Instance.new("TextLabel")
	sub.Position = UDim2.fromOffset(16, 92)
	sub.Size = UDim2.new(1, -32, 0, 18)
	sub.BackgroundTransparency = 1
	sub.Font = Enum.Font.GothamBold
	sub.TextSize = 12
	sub.TextXAlignment = Enum.TextXAlignment.Left
	sub.TextColor3 = Color3.fromRGB(186, 198, 214)
	sub.Text = "Top 3 Players (Kills)"
	sub.Parent = overlay

	for i = 1, 3 do
		local row = Instance.new("TextLabel")
		row.Position = UDim2.fromOffset(16, 114 + (i - 1) * 30)
		row.Size = UDim2.new(1, -32, 0, 25)
		row.BackgroundColor3 = Color3.fromRGB(24, 30, 40)
		row.BorderSizePixel = 0
		row.Font = Enum.Font.Code
		row.TextSize = 12
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.TextColor3 = Color3.fromRGB(228, 236, 246)
		row.Text = string.format("  %d. —", i)
		row.Parent = overlay
		addCorner(row, 4)
		table.insert(intermissionPlayerLabels, row)
	end
end

local function populateCountryList(filterText: string)
	local scroll = modalScroll
	if scroll == nil then
		return
	end

	for _, child in scroll:GetChildren() do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end

	local needle = string.lower(string.gsub(filterText, "^%s*(.-)%s*$", "%1"))
	local list = CountryData.GetSortedList()
	local visibleCount = 0

	for _, entry in list do
		local hay = string.lower(entry.Code .. " " .. entry.Name)
		if needle == "" or string.find(hay, needle, 1, true) ~= nil then
			visibleCount += 1
			local btn = Instance.new("TextButton")
			btn.Name = "Country_" .. entry.Code
			btn.Size = UDim2.new(1, -6, 0, 28)
			btn.BackgroundColor3 = if entry.Code == modalSelectedCode
				then Color3.fromRGB(48, 82, 128)
				else Color3.fromRGB(26, 32, 42)
			btn.BorderSizePixel = 0
			btn.Font = Enum.Font.GothamMedium
			btn.TextSize = 12
			btn.TextXAlignment = Enum.TextXAlignment.Left
			btn.TextColor3 = Color3.fromRGB(232, 238, 246)
			btn.Text = string.format("  %s  %s", CountryData.GetBadgeText(entry.Code), entry.Name)
			btn.Parent = scroll
			addCorner(btn, 4)

			btn.Activated:Connect(function()
				modalSelectedCode = entry.Code
				if modalBadgeFrame ~= nil then
					renderFlagOrBadge(modalBadgeFrame, entry.Code)
				end
				if modalDetectedLabel ~= nil then
					modalDetectedLabel.Text = entry.Name
				end
				if modalConfirmBtn ~= nil then
					modalConfirmBtn.Text = "Confirm " .. CountryData.GetBadgeText(entry.Code)
				end
				populateCountryList(if modalSearchBox ~= nil then modalSearchBox.Text else "")
			end)
		end
	end

	scroll.CanvasSize = UDim2.fromOffset(0, visibleCount * 32 + 4)
end

local function buildCountryModal(parent: ScreenGui)
	local backdrop = Instance.new("Frame")
	backdrop.Name = "CountryModalBackdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.fromRGB(6, 8, 12)
	backdrop.BackgroundTransparency = 0.35
	backdrop.BorderSizePixel = 0
	backdrop.Visible = false
	backdrop.ZIndex = 20
	backdrop.Parent = parent
	countryModalBackdrop = backdrop

	local card = Instance.new("Frame")
	card.Name = "CountryModalCard"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.fromOffset(360, 260)
	card.BackgroundColor3 = Color3.fromRGB(18, 22, 30)
	card.BorderSizePixel = 0
	card.ZIndex = 21
	card.Parent = backdrop
	addCorner(card, 8)
	addStroke(card, Color3.fromRGB(72, 84, 104), 1, 0)

	local title = Instance.new("TextLabel")
	title.Position = UDim2.fromOffset(20, 18)
	title.Size = UDim2.new(1, -40, 0, 24)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.TextSize = 18
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextColor3 = Color3.fromRGB(246, 249, 252)
	title.Text = "Confirm Country"
	title.ZIndex = 22
	title.Parent = card

	local subtitle = Instance.new("TextLabel")
	subtitle.Position = UDim2.fromOffset(20, 42)
	subtitle.Size = UDim2.new(1, -40, 0, 18)
	subtitle.BackgroundTransparency = 1
	subtitle.Font = Enum.Font.Gotham
	subtitle.TextSize = 12
	subtitle.TextXAlignment = Enum.TextXAlignment.Left
	subtitle.TextColor3 = Color3.fromRGB(158, 170, 188)
	subtitle.Text = "One-time selection saved permanently to your profile."
	subtitle.ZIndex = 22
	subtitle.Parent = card

	local badgeFrame = Instance.new("Frame")
	badgeFrame.Position = UDim2.fromOffset(20, 74)
	badgeFrame.Size = UDim2.fromOffset(58, 38)
	badgeFrame.BackgroundColor3 = Color3.fromRGB(30, 38, 50)
	badgeFrame.BorderSizePixel = 0
	badgeFrame.ZIndex = 22
	badgeFrame.Parent = card
	addCorner(badgeFrame, 5)
	addStroke(badgeFrame, Color3.fromRGB(82, 96, 118), 1, 0)
	modalBadgeFrame = badgeFrame

	local detectedLbl = Instance.new("TextLabel")
	detectedLbl.Position = UDim2.fromOffset(88, 74)
	detectedLbl.Size = UDim2.new(1, -108, 0, 38)
	detectedLbl.BackgroundTransparency = 1
	detectedLbl.Font = Enum.Font.GothamBold
	detectedLbl.TextSize = 16
	detectedLbl.TextXAlignment = Enum.TextXAlignment.Left
	detectedLbl.TextColor3 = Color3.fromRGB(242, 245, 250)
	detectedLbl.Text = "United States"
	detectedLbl.ZIndex = 22
	detectedLbl.Parent = card
	modalDetectedLabel = detectedLbl

	local errLbl = Instance.new("TextLabel")
	errLbl.Position = UDim2.fromOffset(20, 118)
	errLbl.Size = UDim2.new(1, -40, 0, 18)
	errLbl.BackgroundTransparency = 1
	errLbl.Font = Enum.Font.GothamMedium
	errLbl.TextSize = 11
	errLbl.TextXAlignment = Enum.TextXAlignment.Left
	errLbl.TextColor3 = Color3.fromRGB(245, 168, 86)
	errLbl.Text = ""
	errLbl.ZIndex = 22
	errLbl.Parent = card
	modalErrorLabel = errLbl

	local confirmBtn = Instance.new("TextButton")
	confirmBtn.Name = "ConfirmCountryButton"
	confirmBtn.Position = UDim2.fromOffset(20, 146)
	confirmBtn.Size = UDim2.new(1, -40, 0, 40)
	confirmBtn.BackgroundColor3 = Color3.fromRGB(48, 132, 86)
	confirmBtn.BorderSizePixel = 0
	confirmBtn.Font = Enum.Font.GothamBold
	confirmBtn.TextSize = 14
	confirmBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	confirmBtn.Text = "Confirm [US]"
	confirmBtn.ZIndex = 22
	confirmBtn.Parent = card
	addCorner(confirmBtn, 6)
	modalConfirmBtn = confirmBtn

	local overrideBtn = Instance.new("TextButton")
	overrideBtn.Name = "OverrideCountryButton"
	overrideBtn.Position = UDim2.fromOffset(20, 196)
	overrideBtn.Size = UDim2.new(1, -40, 0, 32)
	overrideBtn.BackgroundColor3 = Color3.fromRGB(30, 36, 46)
	overrideBtn.BorderSizePixel = 0
	overrideBtn.Font = Enum.Font.GothamMedium
	overrideBtn.TextSize = 12
	overrideBtn.TextColor3 = Color3.fromRGB(198, 208, 224)
	overrideBtn.Text = "Choose a different country"
	overrideBtn.ZIndex = 22
	overrideBtn.Parent = card
	addCorner(overrideBtn, 5)
	addStroke(overrideBtn, Color3.fromRGB(64, 74, 92), 1, 0)

	-- Expandable searchable country list
	local listHolder = Instance.new("Frame")
	listHolder.Position = UDim2.fromOffset(20, 238)
	listHolder.Size = UDim2.new(1, -40, 0, 186)
	listHolder.BackgroundTransparency = 1
	listHolder.Visible = false
	listHolder.ZIndex = 22
	listHolder.Parent = card
	modalListHolder = listHolder

	local search = Instance.new("TextBox")
	search.PlaceholderText = "Search country name or code (e.g. GH, Brazil)..."
	search.PlaceholderColor3 = Color3.fromRGB(122, 134, 152)
	search.Position = UDim2.fromOffset(0, 0)
	search.Size = UDim2.new(1, 0, 0, 30)
	search.BackgroundColor3 = Color3.fromRGB(12, 16, 22)
	search.BorderSizePixel = 0
	search.Font = Enum.Font.Gotham
	search.TextSize = 12
	search.TextXAlignment = Enum.TextXAlignment.Left
	search.ClearTextOnFocus = false
	search.Text = ""
	search.TextColor3 = Color3.fromRGB(240, 244, 250)
	search.ZIndex = 23
	search.Parent = listHolder
	addCorner(search, 4)
	addStroke(search, Color3.fromRGB(64, 76, 94), 1, 0)
	modalSearchBox = search

	local scroll = Instance.new("ScrollingFrame")
	scroll.Position = UDim2.fromOffset(0, 38)
	scroll.Size = UDim2.new(1, 0, 0, 146)
	scroll.BackgroundColor3 = Color3.fromRGB(14, 18, 24)
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 5
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.ZIndex = 23
	scroll.Parent = listHolder
	addCorner(scroll, 4)

	local listLayout = Instance.new("UIListLayout")
	listLayout.Padding = UDim.new(0, 4)
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Parent = scroll
	modalScroll = scroll

	overrideBtn.Activated:Connect(function()
		local show = not listHolder.Visible
		listHolder.Visible = show
		card.Size = if show then UDim2.fromOffset(360, 444) else UDim2.fromOffset(360, 260)
		overrideBtn.Text = if show then "Hide country list" else "Choose a different country"
		if show then
			populateCountryList(search.Text)
		end
	end)

	search:GetPropertyChangedSignal("Text"):Connect(function()
		populateCountryList(search.Text)
	end)

	confirmBtn.Activated:Connect(function()
		local remotes = remotesRef
		if remotes == nil or countryConfirmedLocal then
			return
		end
		confirmBtn.Active = false
		confirmBtn.Text = "Saving..."
		remotes.ConfirmCountry:FireServer(modalSelectedCode)
	end)
end

local function updateCharacterReadability(targetPlayer: Player)
	if targetPlayer == localPlayer then
		return
	end
	local char = targetPlayer.Character
	if char == nil then
		return
	end

	local myCountry = CountryData.NormalizeCode(localPlayer:GetAttribute("Country"))
	local targetCountry = CountryData.NormalizeCode(targetPlayer:GetAttribute("Country"))
	local isTeammate = myCountry ~= nil and targetCountry ~= nil and myCountry == targetCountry
	local teamColor = if targetCountry == nil
		then NEUTRAL_SLATE
		elseif isTeammate then TEAM_GREEN
		else ENEMY_RED

	-- Occluded Highlight (never a wallhack).
	local existingHighlight = activeHighlights[targetPlayer]
	if existingHighlight == nil or existingHighlight.Parent ~= char then
		if existingHighlight ~= nil then
			existingHighlight:Destroy()
		end
		local hl = Instance.new("Highlight")
		hl.Name = "CountryTeamHighlight"
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.FillTransparency = 0.86
		hl.OutlineTransparency = 0.1
		hl.Adornee = char
		hl.Parent = char
		activeHighlights[targetPlayer] = hl
		existingHighlight = hl
	end
	existingHighlight.FillColor = teamColor
	existingHighlight.OutlineColor = teamColor

	-- Compact overhead BillboardGui badge (AlwaysOnTop = false, MaxDistance = 85).
	local head = char:FindFirstChild("Head")
	if head ~= nil and head:IsA("BasePart") then
		local gui = head:FindFirstChild("CountryBadgeGui")
		if gui ~= nil and gui:IsA("BillboardGui") then
			gui.AlwaysOnTop = false
			gui.MaxDistance = 85
			local badgeFrame = gui:FindFirstChild("BadgeFrame")
			if badgeFrame ~= nil and badgeFrame:IsA("Frame") then
				local stroke = badgeFrame:FindFirstChild("TeamStroke")
				if stroke ~= nil and stroke:IsA("UIStroke") then
					stroke.Color = teamColor
				end
				local dot = badgeFrame:FindFirstChild("TeamDot")
				if dot ~= nil and dot:IsA("Frame") then
					dot.BackgroundColor3 = teamColor
				end
				local label = badgeFrame:FindFirstChild("CodeLabel")
				if label ~= nil and label:IsA("TextLabel") then
					label.Text = CountryData.GetBadgeText(targetCountry)
				end
			end
		end
	end
end

local function refreshAllTeamVisuals()
	for _, other in Players:GetPlayers() do
		if other ~= localPlayer then
			updateCharacterReadability(other)
		end
	end
end

function HudClient.OnCountryPrompt(payload: { detectedCode: string?, isConfirmed: boolean, errorMessage: string? })
	local backdrop = countryModalBackdrop
	if backdrop == nil then
		return
	end

	if payload.isConfirmed then
		countryConfirmedLocal = true
		backdrop.Visible = false
		updateWeaponPickerVisibility()
		refreshAllTeamVisuals()
		return
	end

	local initialCode = CountryData.NormalizeCode(payload.detectedCode) or CountryData.DEFAULT_FALLBACK_CODE
	modalSelectedCode = initialCode
	local entry = CountryData.Get(initialCode)

	if modalBadgeFrame ~= nil then
		renderFlagOrBadge(modalBadgeFrame, initialCode)
	end
	if modalDetectedLabel ~= nil then
		modalDetectedLabel.Text = if entry ~= nil then entry.Name else initialCode
	end
	if modalConfirmBtn ~= nil then
		modalConfirmBtn.Active = true
		modalConfirmBtn.Text = "Confirm " .. CountryData.GetBadgeText(initialCode)
	end
	if modalErrorLabel ~= nil then
		modalErrorLabel.Text = payload.errorMessage or ""
	end

	if modalListHolder ~= nil and payload.detectedCode == nil then
		modalListHolder.Visible = true
		local card = backdrop:FindFirstChild("CountryModalCard")
		if card ~= nil and card:IsA("Frame") then
			card.Size = UDim2.fromOffset(360, 444)
		end
		populateCountryList("")
	end

	backdrop.Visible = true
	updateWeaponPickerVisibility()
end

function HudClient.OnAmmoState(weaponId: string, ammo: number, magSize: number, isReloading: boolean)
	if weaponNameLabel ~= nil then
		weaponNameLabel.Text = weaponId
	end
	if ammoValueLabel ~= nil then
		ammoValueLabel.Text = string.format("%d / %d", ammo, magSize)
	end
	if reloadStatusLabel ~= nil then
		reloadStatusLabel.Text = if isReloading then "RELOADING" else ""
	end
end

function HudClient.OnHitConfirm(payload: HitPayload)
	if hitmarkerRoot == nil then
		return
	end
	hitmarkerToken += 1
	local token = hitmarkerToken

	local color = if payload.isHeadshot
		then Color3.fromRGB(255, 198, 72)
		elseif payload.isKill then Color3.fromRGB(240, 82, 82)
		else Color3.fromRGB(255, 255, 255)

	for _, child in hitmarkerRoot:GetChildren() do
		if child:IsA("Frame") then
			child.BackgroundColor3 = color
		end
	end
	hitmarkerRoot.Visible = true

	if headshotFlashLabel ~= nil then
		headshotFlashLabel.Visible = payload.isHeadshot
	end

	task.spawn(function()
		task.wait(0.14)
		if hitmarkerToken == token then
			if hitmarkerRoot ~= nil then
				hitmarkerRoot.Visible = false
			end
			if headshotFlashLabel ~= nil then
				headshotFlashLabel.Visible = false
			end
		end
	end)
end

function HudClient.OnKillfeed(payload: KillfeedPayload)
	local container = killfeedContainer
	if container == nil then
		return
	end

	while #killfeedEntries >= MAX_KILLFEED_ROWS do
		local oldest = table.remove(killfeedEntries, 1)
		if oldest ~= nil then
			oldest.frame:Destroy()
		end
	end

	local row = Instance.new("Frame")
	row.Size = UDim2.fromOffset(290, 24)
	row.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
	row.BackgroundTransparency = 0.2
	row.BorderSizePixel = 0
	row.LayoutOrder = math.floor(os.clock() * 1000)
	row.Parent = container
	addCorner(row, 4)
	addStroke(row, if payload.isHeadshot then Color3.fromRGB(245, 196, 84) else Color3.fromRGB(60, 72, 90), 1, 0.35)

	local text = Instance.new("TextLabel")
	text.Size = UDim2.new(1, -12, 1, 0)
	text.Position = UDim2.fromOffset(6, 0)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamMedium
	text.TextSize = 11
	text.TextXAlignment = Enum.TextXAlignment.Right
	text.TextColor3 = Color3.fromRGB(238, 242, 248)
	text.TextTruncate = Enum.TextTruncate.AtEnd
	text.Text = string.format(
		"%s %s -> %s %s",
		CountryData.GetBadgeText(payload.killerCountry),
		payload.killerName,
		payload.victimName,
		CountryData.GetBadgeText(payload.victimCountry)
	)
	text.Parent = row

	local entry = {
		frame = row,
		expiresAt = os.clock() + KILLFEED_DURATION,
	}
	table.insert(killfeedEntries, entry)
end

function HudClient.OnRoundState(payload: RoundPayload)
	isIntermission = payload.phase == "Intermission"

	if phaseLabel ~= nil then
		phaseLabel.Text = if isIntermission then "INTERMISSION" else "ROUND"
	end
	if timerLabel ~= nil then
		timerLabel.Text = formatTime(payload.timeRemaining)
	end
	if soloBanner ~= nil then
		soloBanner.Visible = payload.soloFallback and not isIntermission
	end

	if intermissionOverlay ~= nil then
		intermissionOverlay.Visible = isIntermission
		if isIntermission then
			if intermissionCountryLabel ~= nil then
				if payload.topCountry ~= nil and payload.topCountryPoints > 0 then
					intermissionCountryLabel.Text = string.format(
						"Round Top Country: %s (%d pts)",
						CountryData.GetBadgeText(payload.topCountry),
						payload.topCountryPoints
					)
				else
					intermissionCountryLabel.Text = "Round Top Country: No score yet"
				end
			end
			if intermissionBonusLabel ~= nil then
				intermissionBonusLabel.Text = if payload.victoryBonusAwarded
					then "+5 global victory bonus awarded"
					else "Bonus requires 4+ active players and 2+ countries"
			end
			for i = 1, 3 do
				local lbl = intermissionPlayerLabels[i]
				local p = payload.topPlayers[i]
				if lbl ~= nil then
					if p ~= nil then
						lbl.Text = string.format(
							"  %d. %s %s — %d kills",
							i,
							CountryData.GetBadgeText(p.country),
							p.name,
							p.kills
						)
					else
						lbl.Text = string.format("  %d. —", i)
					end
				end
			end
		end
	end

	updateWeaponPickerVisibility()
end

function HudClient.OnLeaderboardUpdate(entries: { LeaderboardEntry }, weekKey: string)
	if leaderboardWeekLabel ~= nil then
		leaderboardWeekLabel.Text = weekKey
	end
	for i = 1, 10 do
		local row = leaderboardRows[i]
		if row ~= nil then
			local e = entries[i]
			if e ~= nil then
				row.Text = string.format(" %02d. %-6s %8d", i, CountryData.GetBadgeText(e.code), e.score)
				row.TextColor3 = Color3.fromRGB(238, 242, 248)
			else
				row.Text = string.format(" %02d. ---          0", i)
				row.TextColor3 = Color3.fromRGB(132, 144, 162)
			end
		end
	end
end

function HudClient.SetSelectedWeapon(weaponId: string)
	if WeaponConfig.IsValid(weaponId) then
		selectedWeaponId = weaponId
		updateWeaponButtonHighlight()
	end
end

function HudClient.IsCountryModalOpen(): boolean
	return countryModalBackdrop ~= nil and countryModalBackdrop.Visible
end

function HudClient.SetMobileLayout(isTouch: boolean)
	if crosshairRoot ~= nil then
		crosshairRoot.Visible = true
	end
	if isTouch then
		local existing = screenGui
		if existing ~= nil then
			local ammoPanel = existing:FindFirstChild("AmmoPanel")
			if ammoPanel ~= nil and ammoPanel:IsA("Frame") then
				ammoPanel.Position = UDim2.new(1, -18, 0, 140)
				ammoPanel.AnchorPoint = Vector2.new(1, 0)
			end
			local pickerToggle = existing:FindFirstChild("WeaponPickerToggle")
			if pickerToggle ~= nil and pickerToggle:IsA("TextButton") then
				pickerToggle.Visible = false
			end
		end
	end
end

function HudClient.Init(remotes: RemoteSetup.Remotes, onSelectWeapon: (string) -> ())
	remotesRef = remotes
	onSelectWeaponCb = onSelectWeapon

	local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui
	local existing = playerGui:FindFirstChild("CountryWarHud")
	if existing ~= nil then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "CountryWarHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui
	screenGui = gui

	buildCrosshair(gui)
	buildTopBar(gui)
	buildLeaderboardDrawer(gui)
	buildKillfeed(gui)
	buildAmmoPanel(gui)
	buildWeaponPicker(gui)
	buildIntermissionOverlay(gui)
	buildCountryModal(gui)

	remotes.CountryPrompt.OnClientEvent:Connect(HudClient.OnCountryPrompt)
	remotes.AmmoState.OnClientEvent:Connect(HudClient.OnAmmoState)
	remotes.HitConfirm.OnClientEvent:Connect(HudClient.OnHitConfirm)
	remotes.KillfeedEvent.OnClientEvent:Connect(HudClient.OnKillfeed)
	remotes.RoundState.OnClientEvent:Connect(HudClient.OnRoundState)
	remotes.LeaderboardUpdate.OnClientEvent:Connect(HudClient.OnLeaderboardUpdate)

	local function hookLocalChar(char: Model)
		isRespawning = false
		updateWeaponPickerVisibility()
		char.ChildAdded:Connect(function(child: Instance)
			if child:IsA("ForceField") then
				updateWeaponPickerVisibility()
			end
		end)
		char.ChildRemoved:Connect(function(child: Instance)
			if child:IsA("ForceField") then
				updateWeaponPickerVisibility()
			end
		end)
		local hum = char:FindFirstChildOfClass("Humanoid") or char:WaitForChild("Humanoid", 3)
		if hum ~= nil and hum:IsA("Humanoid") then
			hum.Died:Connect(function()
				isRespawning = true
				updateWeaponPickerVisibility()
			end)
		end
	end

	localPlayer.CharacterAdded:Connect(hookLocalChar)
	if localPlayer.Character ~= nil then
		hookLocalChar(localPlayer.Character)
	end

	localPlayer:GetAttributeChangedSignal("Country"):Connect(refreshAllTeamVisuals)

	Players.PlayerAdded:Connect(function(other: Player)
		other.CharacterAdded:Connect(function()
			task.wait(0.2)
			updateCharacterReadability(other)
		end)
		other:GetAttributeChangedSignal("Country"):Connect(function()
			updateCharacterReadability(other)
		end)
	end)

	Players.PlayerRemoving:Connect(function(other: Player)
		if activeHighlights[other] ~= nil then
			activeHighlights[other]:Destroy()
			activeHighlights[other] = nil
		end
	end)

	-- Lightweight loop to fade/expire killfeed rows and keep team highlights fresh.
	task.spawn(function()
		while gui.Parent ~= nil do
			task.wait(0.25)
			local now = os.clock()
			local i = 1
			while i <= #killfeedEntries do
				local entry = killfeedEntries[i]
				local remaining = entry.expiresAt - now
				if remaining <= 0 then
					entry.frame:Destroy()
					table.remove(killfeedEntries, i)
				else
					if remaining < 1.2 then
						entry.frame.BackgroundTransparency = math.min(1, 0.2 + (1 - remaining / 1.2) * 0.8)
					end
					i += 1
				end
			end
			refreshAllTeamVisuals()
		end
	end)
end

return HudClient
