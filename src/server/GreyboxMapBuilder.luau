--!strict

local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

export type LeaderboardEntry = {
	code: string,
	score: number,
}

export type MapRefs = {
	Arena: Folder,
	Spawns: { BasePart },
	Dummies: { Model },
	LeaderboardRows: { TextLabel },
	LeaderboardSubtitle: TextLabel,
}

local ARENA_NAME = "CountryWarArena"

local GreyboxMapBuilder = {}

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	canCollide: boolean?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material or Enum.Material.Concrete
	part.Anchored = true
	part.CanCollide = if canCollide ~= nil then canCollide else true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function configureLighting()
	Lighting.Ambient = Color3.fromRGB(115, 120, 130)
	Lighting.OutdoorAmbient = Color3.fromRGB(132, 138, 150)
	Lighting.Brightness = 2.2
	Lighting.ClockTime = 13.5
	Lighting.GlobalShadows = true
end

local function createDummy(parent: Instance, index: number, position: Vector3, lookTarget: Vector3): Model
	local model = Instance.new("Model")
	model.Name = "TargetDummy_" .. tostring(index)
	model:SetAttribute("IsDummy", true)
	model:SetAttribute("Country", "DUMMY")

	local facing = CFrame.lookAt(position + Vector3.new(0, 3, 0), Vector3.new(lookTarget.X, position.Y + 3, lookTarget.Z))

	local root = makePart(
		model,
		"HumanoidRootPart",
		Vector3.new(2, 2, 1),
		facing,
		Color3.fromRGB(160, 160, 160),
		Enum.Material.SmoothPlastic,
		false
	)
	root.Transparency = 1
	root.CanQuery = false

	local torso = makePart(
		model,
		"Torso",
		Vector3.new(2, 2, 1),
		facing,
		Color3.fromRGB(204, 132, 48),
		Enum.Material.SmoothPlastic,
		true
	)

	local head = makePart(
		model,
		"Head",
		Vector3.new(1.25, 1.25, 1.25),
		facing * CFrame.new(0, 1.65, 0),
		Color3.fromRGB(235, 224, 198),
		Enum.Material.SmoothPlastic,
		true
	)

	makePart(
		model,
		"Left Arm",
		Vector3.new(1, 2, 1),
		facing * CFrame.new(-1.5, 0, 0),
		Color3.fromRGB(178, 112, 42),
		Enum.Material.SmoothPlastic,
		true
	)
	makePart(
		model,
		"Right Arm",
		Vector3.new(1, 2, 1),
		facing * CFrame.new(1.5, 0, 0),
		Color3.fromRGB(178, 112, 42),
		Enum.Material.SmoothPlastic,
		true
	)
	makePart(
		model,
		"Left Leg",
		Vector3.new(1, 2, 1),
		facing * CFrame.new(-0.5, -2, 0),
		Color3.fromRGB(92, 96, 104),
		Enum.Material.SmoothPlastic,
		true
	)
	makePart(
		model,
		"Right Leg",
		Vector3.new(1, 2, 1),
		facing * CFrame.new(0.5, -2, 0),
		Color3.fromRGB(92, 96, 104),
		Enum.Material.SmoothPlastic,
		true
	)

	-- Keep target marker subtle and occluded (never AlwaysOnTop).
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "DummyTag"
	billboard.Adornee = head
	billboard.AlwaysOnTop = false
	billboard.MaxDistance = 85
	billboard.Size = UDim2.fromOffset(72, 22)
	billboard.StudsOffset = Vector3.new(0, 1.8, 0)
	billboard.Parent = head

	local tagLabel = Instance.new("TextLabel")
	tagLabel.Size = UDim2.fromScale(1, 1)
	tagLabel.BackgroundColor3 = Color3.fromRGB(36, 32, 24)
	tagLabel.BackgroundTransparency = 0.25
	tagLabel.BorderSizePixel = 0
	tagLabel.Font = Enum.Font.GothamBold
	tagLabel.TextSize = 11
	tagLabel.TextColor3 = Color3.fromRGB(245, 194, 88)
	tagLabel.Text = "DUMMY"
	tagLabel.Parent = billboard

	local tagStroke = Instance.new("UIStroke")
	tagStroke.Color = Color3.fromRGB(217, 155, 42)
	tagStroke.Thickness = 1
	tagStroke.Parent = tagLabel

	local tagCorner = Instance.new("UICorner")
	tagCorner.CornerRadius = UDim.new(0, 4)
	tagCorner.Parent = tagLabel

	local humanoid = Instance.new("Humanoid")
	humanoid.MaxHealth = 100
	humanoid.Health = 100
	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.BreakJointsOnDeath = false
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	humanoid.Parent = model

	model.PrimaryPart = root
	model:SetAttribute("SpawnX", position.X)
	model:SetAttribute("SpawnY", position.Y)
	model:SetAttribute("SpawnZ", position.Z)

	-- Small ground plinth underneath dummy so placement reads cleanly.
	local dummyPad = makePart(
		parent,
		"DummyPad_" .. tostring(index),
		Vector3.new(5, 0.35, 5),
		CFrame.new(position.X, 0.175, position.Z),
		Color3.fromRGB(204, 132, 48),
		Enum.Material.SmoothPlastic,
		false
	)
	dummyPad.CanQuery = false

	torso.Color = Color3.fromRGB(204, 132, 48)
	model.Parent = parent
	return model
end

local function createWorldLeaderboard(parent: Instance): ({ TextLabel }, TextLabel)
	-- Monument wall at south edge (+Z = 88) facing north (-Z) toward arena center.
	local framePart = makePart(
		parent,
		"GlobalLeaderboardWall",
		Vector3.new(28, 16, 1.5),
		CFrame.new(0, 9.5, 88),
		Color3.fromRGB(48, 54, 62),
		Enum.Material.SmoothPlastic,
		true
	)

	makePart(
		parent,
		"LeaderboardBase",
		Vector3.new(30, 1.5, 3.2),
		CFrame.new(0, 0.75, 88),
		Color3.fromRGB(68, 74, 84),
		Enum.Material.Concrete,
		true
	)

	local surface = Instance.new("SurfaceGui")
	surface.Name = "LeaderboardSurfaceGui"
	surface.Face = Enum.NormalId.Front -- Faces -Z toward arena center.
	surface.CanvasSize = Vector2.new(560, 320)
	surface.LightInfluence = 0.25
	surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	surface.Parent = framePart

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(18, 22, 29)
	bg.BorderSizePixel = 0
	bg.Parent = surface

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 16)
	pad.PaddingBottom = UDim.new(0, 14)
	pad.PaddingLeft = UDim.new(0, 22)
	pad.PaddingRight = UDim.new(0, 22)
	pad.Parent = bg

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 28)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.TextSize = 22
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextColor3 = Color3.fromRGB(242, 245, 250)
	title.Text = "WEEKLY CONTINENT STANDINGS"
	title.Parent = bg

	local subtitle = Instance.new("TextLabel")
	subtitle.Size = UDim2.new(1, 0, 0, 18)
	subtitle.Position = UDim2.fromOffset(0, 28)
	subtitle.BackgroundTransparency = 1
	subtitle.Font = Enum.Font.Code
	subtitle.TextSize = 13
	subtitle.TextXAlignment = Enum.TextXAlignment.Left
	subtitle.TextColor3 = Color3.fromRGB(152, 164, 182)
	subtitle.Text = "Syncing..."
	subtitle.Parent = bg

	local rows: { TextLabel } = {}
	for i = 1, 6 do
		local col = if i <= 3 then 0 else 1
		local rowIndex = if i <= 3 then (i - 1) else (i - 4)
		local row = Instance.new("TextLabel")
		row.Name = "Rank_" .. tostring(i)
		row.Size = UDim2.new(0.48, 0, 0, 62)
		row.Position = UDim2.new(col * 0.52, 0, 0, 68 + rowIndex * 74)
		row.BackgroundColor3 = Color3.fromRGB(27, 33, 44)
		row.BorderSizePixel = 0
		row.Font = Enum.Font.Code
		row.TextSize = 15
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.TextColor3 = Color3.fromRGB(224, 232, 242)
		row.Text = string.format("  %d. [??] —                  0", i)
		row.Parent = bg

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 5)
		corner.Parent = row

		table.insert(rows, row)
	end

	return rows, subtitle
end

function GreyboxMapBuilder.Build(): MapRefs
	configureLighting()

	-- Prevent Z-fighting with a default Studio Baseplate while keeping it below as a safety floor.
	local defaultBaseplate = Workspace:FindFirstChild("Baseplate")
	if defaultBaseplate ~= nil and defaultBaseplate:IsA("BasePart") then
		if defaultBaseplate.Position.Y + (defaultBaseplate.Size.Y * 0.5) >= -0.05 then
			defaultBaseplate.CFrame = defaultBaseplate.CFrame - Vector3.new(0, 2, 0)
		end
	end

	-- Remove default template SpawnLocation so it does not clip into the center pedestal.
	local defaultSpawn = Workspace:FindFirstChild("SpawnLocation")
	if defaultSpawn ~= nil and defaultSpawn:IsA("SpawnLocation") then
		defaultSpawn:Destroy()
	end

	local existing = Workspace:FindFirstChild(ARENA_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local arena = Instance.new("Folder")
	arena.Name = ARENA_NAME
	arena.Parent = Workspace

	local geometry = Instance.new("Folder")
	geometry.Name = "Geometry"
	geometry.Parent = arena

	local spawnsFolder = Instance.new("Folder")
	spawnsFolder.Name = "Spawns"
	spawnsFolder.Parent = arena

	local dummiesFolder = Instance.new("Folder")
	dummiesFolder.Name = "Dummies"
	dummiesFolder.Parent = arena

	local floorColor = Color3.fromRGB(168, 172, 178)
	local wallColor = Color3.fromRGB(118, 124, 134)
	local bunkerColor = Color3.fromRGB(92, 98, 108)
	local trimColor = Color3.fromRGB(214, 158, 66)

	-- Ground floor: 220 x 2 x 220 (top surface at Y = 0).
	makePart(geometry, "ArenaFloor", Vector3.new(220, 2, 220), CFrame.new(0, -1, 0), floorColor, Enum.Material.Concrete, true)

	-- Subtle lane inlay lines on the ground for clear spatial orientation.
	local stripeX = makePart(geometry, "CenterStripeX", Vector3.new(180, 0.08, 2), CFrame.new(0, 0.04, 0), Color3.fromRGB(138, 144, 152), Enum.Material.SmoothPlastic, false)
	stripeX.CanQuery = false
	local stripeZ = makePart(geometry, "CenterStripeZ", Vector3.new(2, 0.08, 180), CFrame.new(0, 0.04, 0), Color3.fromRGB(138, 144, 152), Enum.Material.SmoothPlastic, false)
	stripeZ.CanQuery = false

	-- Perimeter walls enclosing 220 x 220.
	makePart(geometry, "WallNorth", Vector3.new(224, 20, 4), CFrame.new(0, 10, -110), wallColor, Enum.Material.Concrete, true)
	makePart(geometry, "WallSouth", Vector3.new(224, 20, 4), CFrame.new(0, 10, 110), wallColor, Enum.Material.Concrete, true)
	makePart(geometry, "WallWest", Vector3.new(4, 20, 220), CFrame.new(-110, 10, 0), wallColor, Enum.Material.Concrete, true)
	makePart(geometry, "WallEast", Vector3.new(4, 20, 220), CFrame.new(110, 10, 0), wallColor, Enum.Material.Concrete, true)

	-- Central landmark pedestal and monument spire.
	makePart(geometry, "CenterPedestal", Vector3.new(34, 2, 34), CFrame.new(0, 1, 0), Color3.fromRGB(140, 146, 154), Enum.Material.Concrete, true)
	makePart(geometry, "CenterPillar", Vector3.new(10, 22, 10), CFrame.new(0, 13, 0), bunkerColor, Enum.Material.Concrete, true)
	makePart(geometry, "CenterCap", Vector3.new(12, 1.5, 12), CFrame.new(0, 24.5, 0), trimColor, Enum.Material.SmoothPlastic, true)

	-- Low cover parapets on pedestal corners (symmetrical).
	local parapetOffsets = {
		Vector3.new(-12, 3.5, -12),
		Vector3.new(12, 3.5, -12),
		Vector3.new(-12, 3.5, 12),
		Vector3.new(12, 3.5, 12),
	}
	for idx, off in parapetOffsets do
		makePart(geometry, "CenterParapet_" .. tostring(idx), Vector3.new(8, 3, 2.5), CFrame.new(off), bunkerColor, Enum.Material.Concrete, true)
	end

	-- Symmetrical mid-lane cover walls (North/South and East/West).
	makePart(geometry, "MidCoverN", Vector3.new(26, 7, 3), CFrame.new(0, 3.5, -38), wallColor, Enum.Material.Concrete, true)
	makePart(geometry, "MidCoverS", Vector3.new(26, 7, 3), CFrame.new(0, 3.5, 38), wallColor, Enum.Material.Concrete, true)
	makePart(geometry, "MidCoverW", Vector3.new(3, 7, 26), CFrame.new(-38, 3.5, 0), wallColor, Enum.Material.Concrete, true)
	makePart(geometry, "MidCoverE", Vector3.new(3, 7, 26), CFrame.new(38, 3.5, 0), wallColor, Enum.Material.Concrete, true)

	-- Symmetrical outer quadrant L-bunkers for clean flank sightlines.
	local quadrants = {
		{ sx = -1, sz = -1 },
		{ sx = 1, sz = -1 },
		{ sx = -1, sz = 1 },
		{ sx = 1, sz = 1 },
	}
	for i, q in quadrants do
		makePart(
			geometry,
			"FlankWallA_" .. tostring(i),
			Vector3.new(20, 8, 3),
			CFrame.new(q.sx * 64, 4, q.sz * 34),
			bunkerColor,
			Enum.Material.Concrete,
			true
		)
		makePart(
			geometry,
			"FlankWallB_" .. tostring(i),
			Vector3.new(3, 8, 20),
			CFrame.new(q.sx * 34, 4, q.sz * 64),
			bunkerColor,
			Enum.Material.Concrete,
			true
		)
		makePart(
			geometry,
			"Crate_" .. tostring(i),
			Vector3.new(8, 5, 8),
			CFrame.new(q.sx * 54, 2.5, q.sz * 54),
			Color3.fromRGB(132, 136, 144),
			Enum.Material.Concrete,
			true
		)
	end

	-- 10 spread-out symmetrical spawn pads (LOS-safe picker chooses furthest from living enemies).
	local spawnCoords: { Vector3 } = {
		Vector3.new(-86, 0.25, -86),
		Vector3.new(0, 0.25, -90),
		Vector3.new(86, 0.25, -86),
		Vector3.new(-90, 0.25, -24),
		Vector3.new(90, 0.25, -24),
		Vector3.new(-90, 0.25, 24),
		Vector3.new(90, 0.25, 24),
		Vector3.new(-86, 0.25, 82),
		Vector3.new(86, 0.25, 82),
		Vector3.new(0, 0.25, 62),
	}

	local spawns: { BasePart } = {}
	for idx, pos in spawnCoords do
		local pad = makePart(
			spawnsFolder,
			"SpawnPad_" .. tostring(idx),
			Vector3.new(6, 0.5, 6),
			CFrame.new(pos),
			Color3.fromRGB(84, 96, 114),
			Enum.Material.SmoothPlastic,
			false
		)
		pad.CanQuery = false
		pad:SetAttribute("SpawnIndex", idx)
		table.insert(spawns, pad)
	end

	-- 3 stationary target dummies for solo / same-country fallback testing.
	local dummyPositions: { Vector3 } = {
		Vector3.new(-36, 0, -48),
		Vector3.new(0, 0, -68),
		Vector3.new(36, 0, -48),
	}
	local dummies: { Model } = {}
	for idx, pos in dummyPositions do
		local dummy = createDummy(dummiesFolder, idx, pos, Vector3.new(0, 0, 0))
		table.insert(dummies, dummy)
	end

	local leaderboardRows, leaderboardSubtitle = createWorldLeaderboard(geometry)

	return {
		Arena = arena,
		Spawns = spawns,
		Dummies = dummies,
		LeaderboardRows = leaderboardRows,
		LeaderboardSubtitle = leaderboardSubtitle,
	}
end

return GreyboxMapBuilder
