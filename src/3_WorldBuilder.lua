-- Deterministic island construction: no external assets and no random map dependencies.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")
local Config = require(ReplicatedStorage:WaitForChild("1_GameConfig"))
local Models = require(ReplicatedStorage:WaitForChild("2_ProceduralModels"))

local previous = Workspace:FindFirstChild("HackTheCity")
if previous then previous:Destroy() end
local world = Instance.new("Folder")
world.Name = "HackTheCity"
world:SetAttribute("Ready", false)
world.Parent = Workspace

local function folder(name, parent)
	local item = Instance.new("Folder")
	item.Name = name
	item.Parent = parent
	return item
end

local previousRegistry = ReplicatedStorage:FindFirstChild("HTCMapRegistry")
if previousRegistry then previousRegistry:Destroy() end
local mapRegistry = Instance.new("Folder")
mapRegistry.Name = "HTCMapRegistry"
mapRegistry.Parent = ReplicatedStorage

local function registerMapEntry(id, kind, labelText, worldId, position, extra)
	local node = Instance.new("Configuration")
	node.Name = id
	node:SetAttribute("Kind", kind)
	node:SetAttribute("Label", labelText)
	node:SetAttribute("WorldId", worldId)
	node:SetAttribute("Position", position)
	if type(extra) == "table" then
		for k, v in pairs(extra) do
			node:SetAttribute(k, v)
		end
	end
	node.Parent = mapRegistry
	return node
end

local islands = folder("Islands", world)
local plots = folder("Plots", world)
local hackables = folder("Hackables", world)
local portals = folder("Portals", world)
local capsules = folder("Capsules", world)
local vendors = folder("Vendors", world)
local activities = folder("Activities", world)
local neutral = Color3.fromRGB(238, 241, 232)
local roadColor = Color3.fromRGB(61, 75, 90)
local dark = Color3.fromRGB(27, 41, 62)
local curbColor = Color3.fromRGB(202, 212, 207)
local cyan = Color3.fromRGB(62, 230, 255)
local gold = Color3.fromRGB(255, 209, 74)
local lime = Color3.fromRGB(185, 255, 88)
local groundColors = {
	Color3.fromRGB(111, 185, 146),
	Color3.fromRGB(116, 155, 181),
	Color3.fromRGB(141, 132, 179),
}
local treeColors = {
	Color3.fromRGB(64, 177, 126),
	Color3.fromRGB(78, 180, 192),
	Color3.fromRGB(179, 125, 214),
}
local runningObjectId = 0
local animatedLights = {}
local trafficLights = {}
local islandFolders = {}
local mapCounts = {Hackables = 0, Buildings = 0, Props = 0, Trees = 0, Streetlights = 0}
-- Structural levels are shared by every district, rather than per-part depth offsets.
local SURFACE = {Ground = 0, Road = 0.12, Walk = 0.42, Curb = 0.56, Plaza = 0.6, Inlay = 0.68, PlotWalk = 0.7}
local ROAD = {HalfWidth = 12.5, WalkWidth = 9, HalfJunction = 21.5, PlazaHalf = 36}
local groundAudit = {}
local districtTitles = {"DOWNTOWN", "CYBER PLAZA", "QUANTUM CITADEL"}
local contestAccents = {}
-- Only surface ornament belongs here. Walkable slabs, foliage silhouettes,
-- landmarks, signs and their support geometry remain visible at every quality.
local detailLevels = {
	PlazaPixel = 2, CoreEdge = 2, PixelFlower = 3,
	SkylineLight = 2, SkylineFloor = 2, SolarCell = 2, SolarSeam = 3,
	TransitFloorLight = 2, MemoryCrystalTip = 3,
	CitadelCoreLight = 2, SkybridgeNeon = 2,
}

local function part(parent, name, size, cf, color, material)
	local instance = Instance.new("Part")
	instance.Name = name
	instance.Size = size
	instance.CFrame = cf
	instance.Color = color
	instance.Material = material or Enum.Material.SmoothPlastic
	instance.Anchored = true
	instance.CanTouch = false
	instance.TopSurface = Enum.SurfaceType.Smooth
	instance.BottomSurface = Enum.SurfaceType.Smooth
	local detailLevel = detailLevels[name]
	if detailLevel then
		instance:SetAttribute("HTCDetailLevel", detailLevel)
		instance.CanCollide = false
		instance.CanQuery = false
		instance.CastShadow = false
	end
	if instance.Material == Enum.Material.Neon then
		instance.CastShadow = false
	elseif name == "SkylineWindow" then
		instance.Reflectance = 0.07
		instance.CanCollide = false
		instance.CanQuery = false
		instance.CastShadow = false
	elseif instance.Material == Enum.Material.Metal then
		instance.Reflectance = 0.025
	end
	instance.Parent = parent
	return instance
end

local function activityModel(name, activityId)
	local model = Instance.new("Model")
	model.Name = name
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model:SetAttribute("ActivityId", activityId)
	model:SetAttribute("WorldId", 1)
	model.Parent = activities
	return model
end

local function disk(parent, name, position, radius, height, color, material)
	local item = part(parent, name, Vector3.new(height, radius * 2, radius * 2), CFrame.new(position) * CFrame.Angles(0, 0, math.pi / 2), color, material)
	item.Shape = Enum.PartType.Cylinder
	return item
end

local function line(parent, name, a, b, width, height, color, material)
	local distance = (b - a).Magnitude
	return part(parent, name, Vector3.new(width, height, distance), CFrame.lookAt((a + b) / 2, b), color, material)
end

local function textBoard(parent, name, cf, size, text, color, background)
	local board = part(parent, name, Vector3.new(size.X, size.Y, 0.3), cf, background or dark)
	board.CanCollide = false
	board.CanQuery = false
	board.CastShadow = false
	local gui = Instance.new("SurfaceGui")
	gui.Name = "DistrictSign"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 32
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false
	gui.MaxDistance = math.clamp(size.X * 10, 70, 230)
	gui.Parent = board
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.fromScale(0.92, 0.84)
	title.Position = UDim2.fromScale(0.04, 0.08)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.TextColor3 = color or neutral
	title.Text = text
	title.TextScaled = true
	title.TextWrapped = true
	title.Parent = gui
	return board
end

local function localPosition(definition, x, y, z)
	return definition.Center + Vector3.new(x, y, z)
end

local function placeModel(kind, definition, x, z, yaw, options, parent)
	options = options or {}
	options.Color = options.Color or definition.Color
	options.Accent = options.Accent or definition.Accent
	local cf = CFrame.new(localPosition(definition, x, options.Elevation or 0, z)) * CFrame.Angles(0, math.rad(yaw or 0), 0)
	local model = Models.Create(kind, cf, options)
	model.Parent = parent or islandFolders[definition.Id]
	return model
end

local function registerHackable(kind, definition, x, z, yaw, options)
	local model = placeModel(kind, definition, x, z, yaw, options, hackables)
	runningObjectId = runningObjectId + 1
	model.Name = string.format("W%d_%s_%03d", definition.Id, kind, runningObjectId)
	model:SetAttribute("ObjectId", string.format("world%d_point%03d", definition.Id, runningObjectId))
	model:SetAttribute("ObjectType", kind)
	model:SetAttribute("WorldId", definition.Id)
	model:SetAttribute("State", "NEUTRAL")
	model:SetAttribute("RequiredRebirths", definition.RequiredRebirths)
	model:SetAttribute("DisplayName", Config.Objects[kind].Name)
	local pos = model.PrimaryPart and model.PrimaryPart.Position or model:GetPivot().Position
	registerMapEntry(model:GetAttribute("ObjectId"), "Hack", Config.Objects[kind].Name, definition.Id, pos, {
		ObjectType = kind,
		State = "NEUTRAL",
		CooldownUntil = 0,
	})
	mapCounts.Hackables = mapCounts.Hackables + 1
	if kind == "Shop" or kind == "Cafe" or kind == "Telecom" or kind == "Bank" or kind == "Tower" then
		mapCounts.Buildings = mapCounts.Buildings + 1
	else
		mapCounts.Props = mapCounts.Props + 1
	end
	if kind == "TrafficLight" then table.insert(trafficLights, model) end
	for _, child in ipairs(model:GetDescendants()) do
		if child:IsA("BasePart") and child.Name == "StatusLight" then
			table.insert(animatedLights, {Part = child, Color = child.Color, Phase = runningObjectId % 5})
		end
	end
	return model
end

local function configureLighting()
	-- Warm afternoon key, cool readable shadows, and restrained environment
	-- reflections separate plaster, glazing, metal and wood without added lights.
	Lighting.ClockTime = 15.1
	Lighting.Brightness = 2.35
	Lighting.ExposureCompensation = -0.12
	Lighting.Ambient = Color3.fromRGB(76, 91, 117)
	Lighting.OutdoorAmbient = Color3.fromRGB(111, 132, 153)
	Lighting.ColorShift_Top = Color3.fromRGB(32, 22, 11)
	Lighting.ColorShift_Bottom = Color3.fromRGB(7, 13, 23)
	Lighting.EnvironmentDiffuseScale = 0.45
	Lighting.EnvironmentSpecularScale = 0.5
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.3
	for _, name in ipairs({"HTCAtmosphere", "HTCBloom", "HTCColor", "HTCSun"}) do
		local previousEffect = Lighting:FindFirstChild(name)
		if previousEffect then previousEffect:Destroy() end
	end
	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Name = "HTCAtmosphere"
	atmosphere.Density = 0.19
	atmosphere.Offset = 0.14
	atmosphere.Color = Color3.fromRGB(210, 230, 244)
	atmosphere.Decay = Color3.fromRGB(155, 181, 218)
	atmosphere.Glare = 0.04
	atmosphere.Haze = 0.8
	atmosphere.Parent = Lighting
	local bloom = Instance.new("BloomEffect")
	bloom.Name = "HTCBloom"
	bloom.Intensity = 0.065
	bloom.Size = 13
	bloom.Threshold = 2
	bloom.Parent = Lighting
	local correction = Instance.new("ColorCorrectionEffect")
	correction.Name = "HTCColor"
	correction.Saturation = 0.055
	correction.Contrast = 0.065
	correction.Brightness = 0
	correction.TintColor = Color3.fromRGB(255, 251, 246)
	correction.Parent = Lighting
	local rays = Instance.new("SunRaysEffect")
	rays.Name = "HTCSun"
	rays.Intensity = 0.015
	rays.Spread = 0.75
	rays.Parent = Lighting
end

local function createIsland(definition)
	local island = folder(definition.Name, islands)
	islandFolders[definition.Id] = island
	island:SetAttribute("WorldId", definition.Id)
	local center = definition.Center
	local radius = definition.Size / 2
	disk(island, "IslandBedrock", center + Vector3.new(0, -23, 0), radius - 10, 18, Color3.fromRGB(62, 74, 108), Enum.Material.Slate)
	disk(island, "IslandEarth", center + Vector3.new(0, -8, 0), radius, 12, Color3.fromRGB(105, 118, 150), Enum.Material.Ground)
	disk(island, "IslandSurface", center + Vector3.new(0, -1, 0), radius, 2, groundColors[definition.Id], Enum.Material.Grass)
	disk(island, "EdgeNeon", center + Vector3.new(0, -7, 0), radius + 0.3, 0.18, definition.Color:Lerp(dark, 0.3), Enum.Material.Neon)
	for index = 1, 20 do
		local angle = index * math.pi / 10
		local position = center + Vector3.new(math.cos(angle) * (radius - 8), -20, math.sin(angle) * (radius - 8))
		local rock = part(island, "CoastFacet", Vector3.new(23, 22 + index % 4 * 4, 16), CFrame.new(position) * CFrame.Angles(0, -angle, math.rad((index % 3 - 1) * 9)), Color3.fromRGB(79 + index % 3 * 7, 91, 126))
		rock.CastShadow = false
	end
	for index = 1, 12 do
		local angle = index * math.pi / 6
		local position = center + Vector3.new(math.cos(angle) * (radius - 18), 0.5, math.sin(angle) * (radius - 18))
		part(island, "CoastalBollard", Vector3.new(1, 2, 1), CFrame.new(position), definition.Accent)
		part(island, "CoastalLight", Vector3.new(0.7, 0.4, 0.7), CFrame.new(position + Vector3.new(0, 1.2, 0)), definition.Color, Enum.Material.Neon)
	end
	return island
end

local function groundSlab(definition, name, x, z, width, depth, bottom, top, color, material)
	local slab = part(islandFolders[definition.Id], name, Vector3.new(width, top - bottom, depth), CFrame.new(localPosition(definition, x, (top + bottom) / 2, z)), color, material)
	slab:SetAttribute("SurfaceTop", top)
	slab:SetAttribute("SurfaceRole", name)
	groundAudit[definition.Id] = groundAudit[definition.Id] or {}
	table.insert(groundAudit[definition.Id], {Name = name, X = x, Z = z, Width = width, Depth = depth, Top = top})
	return slab
end

local function roadPaint(slab)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "RoadPaint"
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(slab.Size.X * 16, slab.Size.Z * 16)
	gui.LightInfluence = 0.8
	gui.AlwaysOnTop = false
	gui.MaxDistance = 360
	gui.Parent = slab
	return gui
end

local function paintRect(gui, x, z, width, depth, color)
	local frame = Instance.new("Frame")
	frame.Name = "Paint"
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = color
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromOffset(gui.CanvasSize.X / 2 + x * 16, gui.CanvasSize.Y / 2 + z * 16)
	frame.Size = UDim2.fromOffset(width * 16, depth * 16)
	frame.Parent = gui
	return frame
end

local function roadSegment(definition, fixed, startPoint, endPoint, horizontal)
	local length = endPoint - startPoint
	if length < 0.1 then return end
	local middle = (startPoint + endPoint) / 2
	local x, z = horizontal and middle or fixed, horizontal and fixed or middle
	local width, depth = horizontal and length or 25, horizontal and 25 or length
	local pavement = groundSlab(definition, "RoadSegment", x, z, width, depth, -0.2, SURFACE.Road, roadColor, Enum.Material.Asphalt)
	local paint = roadPaint(pavement)
	if length > 10 then
		for _, side in ipairs({-1, 1}) do
			if horizontal then paintRect(paint, 0, side * 10.7, length - 5, 0.22, neutral)
			else paintRect(paint, side * 10.7, 0, 0.22, length - 5, neutral) end
		end
	end
	for offset = -length / 2 + 9, length / 2 - 9, 18 do
		if horizontal then paintRect(paint, offset, 0, 7, 0.3, gold)
		else paintRect(paint, 0, offset, 0.3, 7, gold) end
	end
	for _, side in ipairs({-1, 1}) do
		local walkX, walkZ = horizontal and x or x + side * 17, horizontal and z + side * 17 or z
		groundSlab(definition, "SidewalkSegment", walkX, walkZ, horizontal and length or 9, horizontal and 9 or length, 0, SURFACE.Walk, curbColor, Enum.Material.Concrete)
		local curbX, curbZ = horizontal and x or x + side * 12.75, horizontal and z + side * 12.75 or z
		groundSlab(definition, "CurbSegment", curbX, curbZ, horizontal and length or 0.5, horizontal and 0.5 or length, SURFACE.Walk, SURFACE.Curb, neutral, Enum.Material.Concrete)
	end
end

local function intersection(definition, x, z)
	-- The center, arms and four corner tiles partition one 43x43 square exactly.
	local central = groundSlab(definition, "JunctionCenter", x, z, 25, 43, -0.2, SURFACE.Road, roadColor, Enum.Material.Asphalt)
	local centerPaint = roadPaint(central)
	for _, side in ipairs({-1, 1}) do
		for stripe = -3, 3 do paintRect(centerPaint, stripe * 3.1, side * 17, 1.8, 4.2, neutral) end
		paintRect(centerPaint, 5.5 * side, 11.8 * side, 9, 0.4, neutral)
		local arm = groundSlab(definition, "JunctionArm", x + side * 17, z, 9, 25, -0.2, SURFACE.Road, roadColor, Enum.Material.Asphalt)
		local armPaint = roadPaint(arm)
		for stripe = -3, 3 do paintRect(armPaint, 0, stripe * 3.1, 4.2, 1.8, neutral) end
		for _, corner in ipairs({-1, 1}) do
			local tile = groundSlab(definition, "SidewalkCorner", x + side * 17, z + corner * 17, 9, 9, 0, SURFACE.Walk, curbColor, Enum.Material.Concrete)
			local tilePaint = roadPaint(tile)
			paintRect(tilePaint, -side * 2.7, 0, 1.6, 4, gold:Lerp(curbColor, 0.3))
			paintRect(tilePaint, 0, -corner * 2.7, 4, 1.6, gold:Lerp(curbColor, 0.3))
		end
	end
end

local function roadAxis(definition, fixed, horizontal)
	local limit = definition.Id == 1 and fixed ~= 0 and 176.5 or 230
	local cursor = not horizontal and fixed == 0 and -192 or -limit
	for _, crossing in ipairs({-155, 0, 155}) do
		local half = fixed == 0 and crossing == 0 and ROAD.PlazaHalf or ROAD.HalfJunction
		roadSegment(definition, fixed, cursor, crossing - half, horizontal)
		cursor = crossing + half
	end
	roadSegment(definition, fixed, cursor, limit, horizontal)
end

local function createRoadNetwork(definition)
	for _, fixed in ipairs({-155, 0, 155}) do
		roadAxis(definition, fixed, false)
		roadAxis(definition, fixed, true)
	end
	for _, x in ipairs({-155, 0, 155}) do
		for _, z in ipairs({-155, 0, 155}) do
			if x ~= 0 or z ~= 0 then intersection(definition, x, z) end
		end
	end
	groundSlab(definition, "CentralPedestrianHub", 0, 0, 72, 72, 0, SURFACE.Walk, curbColor, Enum.Material.Concrete)
	local promenade = groundSlab(definition, "NetworkPromenade", 0, -212, 252, 40, 0, SURFACE.Walk, curbColor, Enum.Material.Concrete)
	local paint = roadPaint(promenade)
	paintRect(paint, 0, -16, 242, 0.45, definition.Color)
	paintRect(paint, 0, 16, 242, 0.45, definition.Color)
	for _, x in ipairs({-120, -105, -90, -75, -60, -45, -30, -15, 15, 30, 45, 60, 75, 90, 105, 120}) do
		paintRect(paint, x, 0, 0.1, 30, neutral:Lerp(curbColor, 0.65))
	end
end

local function verifyGroundSurfaces()
	local count = 0
	for worldId, surfaces in pairs(groundAudit) do
		for index, a in ipairs(surfaces) do
			count += 1
			for other = index + 1, #surfaces do
				local b = surfaces[other]
				if math.abs(a.Top - b.Top) < 0.001 then
					local overlapX = math.min(a.X + a.Width / 2, b.X + b.Width / 2) - math.max(a.X - a.Width / 2, b.X - b.Width / 2)
					local overlapZ = math.min(a.Z + a.Depth / 2, b.Z + b.Depth / 2) - math.max(a.Z - a.Depth / 2, b.Z - b.Depth / 2)
					assert(overlapX < 0.01 or overlapZ < 0.01, string.format("Overlapping ground in world %d: %s / %s", worldId, a.Name, b.Name))
				end
			end
		end
	end
	world:SetAttribute("GroundSurfaceAuditPassed", true)
	world:SetAttribute("AuditedGroundSurfaces", count)
end

local function createPlaza(definition)
	local parent = islandFolders[definition.Id]
	local center = definition.Center
	disk(parent, "CentralPlaza", center + Vector3.new(0, (SURFACE.Walk + SURFACE.Plaza) / 2, 0), 34, SURFACE.Plaza - SURFACE.Walk, neutral, Enum.Material.Concrete)
	disk(parent, "PlazaInset", center + Vector3.new(0, (SURFACE.Plaza + SURFACE.Inlay) / 2, 0), 28, SURFACE.Inlay - SURFACE.Plaza, dark, Enum.Material.SmoothPlastic)
	for index = 1, 24 do
		local angle = index * math.pi / 12
		local position = center + Vector3.new(math.cos(angle) * 30.5, SURFACE.Plaza + 0.08, math.sin(angle) * 30.5)
		part(parent, "PlazaPixel", Vector3.new(1.3, 0.16, 1.3), CFrame.new(position) * CFrame.Angles(0, -angle, 0), definition.Color, Enum.Material.SmoothPlastic)
	end
	disk(parent, "MonumentBase", center + Vector3.new(0, 0.8, 0), 8, 1.1, definition.Color)
	local height = definition.Id == 3 and 17 or 12
	part(parent, "MonumentStem", Vector3.new(3, height, 3), CFrame.new(center + Vector3.new(0, height / 2 + 1, 0)), neutral)
	local coreFrame = CFrame.new(center + Vector3.new(0, height + 2, 0)) * CFrame.Angles(math.rad(25), math.rad(45), math.rad(18))
	part(parent, "CityCore", Vector3.new(7, 7, 7), coreFrame, definition.Color, Enum.Material.SmoothPlastic)
	for _, a in ipairs({-1, 1}) do
		for _, b in ipairs({-1, 1}) do
			part(parent, "CoreEdge", Vector3.new(0.12, 0.12, 7.1), coreFrame * CFrame.new(a * 3.55, b * 3.55, 0), definition.Accent, Enum.Material.Neon)
			part(parent, "CoreEdge", Vector3.new(0.12, 7.1, 0.12), coreFrame * CFrame.new(a * 3.55, 0, b * 3.55), definition.Accent, Enum.Material.Neon)
			part(parent, "CoreEdge", Vector3.new(7.1, 0.12, 0.12), coreFrame * CFrame.new(0, a * 3.55, b * 3.55), definition.Accent, Enum.Material.Neon)
		end
	end
	for _, x in ipairs({-1, 1}) do
		local offset = Vector3.new(x * 5.5, height, 0)
		part(parent, "OrbitNode", Vector3.new(2, 2, 2), CFrame.new(center + offset) * CFrame.Angles(0, math.pi / 4, math.pi / 4), definition.Accent)
	end
	textBoard(parent, "Welcome", CFrame.new(center + Vector3.new(0, 5.8, -8.3)), Vector2.new(13, 4.4), "DISTRICT 0" .. definition.Id .. "\n" .. districtTitles[definition.Id], neutral, dark)
	textBoard(parent, "DistrictMultiplier", CFrame.new(center + Vector3.new(0, 2.2, -8.3)), Vector2.new(12, 1.6), "DATA x" .. tostring(definition.Multiplier), definition.Accent, dark)
	local tickerBoard = textBoard(parent, "DistrictMarketBoard", CFrame.new(center + Vector3.new(0, 9.6, -8.3)), Vector2.new(18, 2.1), "EXCHANGE LOADING...", lime, dark)
	tickerBoard.DistrictSign.Title.Name = "MarketTicker"
	if definition.Id == 1 then
		local lb = Instance.new("Model")
		lb.Name = "LeaderboardHologram"
		lb.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		lb:SetAttribute("WorldId", 1)
		lb.Parent = parent
		local lbBasePos = center + Vector3.new(0, SURFACE.Plaza, 23)
		local plinth = part(lb, "LeaderboardBase", Vector3.new(25, 0.8, 3.2), CFrame.new(lbBasePos + Vector3.new(0, 0.4, 0)), dark, Enum.Material.Metal)
		lb.PrimaryPart = plinth
		part(lb, "LeaderboardGlow", Vector3.new(25.2, 0.16, 3.4), CFrame.new(lbBasePos + Vector3.new(0, 0.86, 0)), cyan, Enum.Material.Neon)
		local boards = {
			{Key = "Coins", Title = "TOP BITCASH", Offset = -8.2, Color = gold},
			{Key = "Rebirths", Title = "TOP REBIRTHS", Offset = 0, Color = cyan},
			{Key = "Steals", Title = "TOP PVP STEALS", Offset = 8.2, Color = lime},
		}
		for _, info in ipairs(boards) do
			local panel = part(lb, "Board_" .. info.Key, Vector3.new(7.4, 8.2, 0.35), CFrame.new(lbBasePos + Vector3.new(info.Offset, 5.4, 0)), Color3.fromRGB(16, 24, 46))
			panel.CanCollide = false
			panel.CanQuery = false
			panel.CastShadow = false
			part(lb, "BoardFrame_" .. info.Key, Vector3.new(7.7, 0.18, 0.42), CFrame.new(lbBasePos + Vector3.new(info.Offset, 9.55, 0)), info.Color, Enum.Material.Neon)
			local gui = Instance.new("SurfaceGui")
			gui.Name = "LeaderboardGui"
			gui.Face = Enum.NormalId.Front
			gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			gui.PixelsPerStud = 40
			gui.LightInfluence = 0
			gui.MaxDistance = 140
			gui.Parent = panel
			local hdr = Instance.new("TextLabel")
			hdr.Name = "Header"
			hdr.Size = UDim2.new(0.94, 0, 0.16, 0)
			hdr.Position = UDim2.new(0.03, 0, 0.03, 0)
			hdr.BackgroundTransparency = 1
			hdr.Font = Enum.Font.GothamBlack
			hdr.TextColor3 = info.Color
			hdr.TextScaled = true
			hdr.Text = info.Title
			hdr.Parent = gui
			for row = 1, 5 do
				local rl = Instance.new("TextLabel")
				rl.Name = "Row" .. row
				rl.Size = UDim2.new(0.92, 0, 0.115, 0)
				rl.Position = UDim2.new(0.04, 0, 0.19 + (row - 1) * 0.125, 0)
				rl.BackgroundTransparency = 1
				rl.Font = Enum.Font.GothamBold
				rl.TextXAlignment = Enum.TextXAlignment.Left
				rl.TextColor3 = neutral
				rl.TextScaled = true
				rl.Text = tostring(row) .. ". ---"
				rl.Parent = gui
			end
			local gl = Instance.new("TextLabel")
			gl.Name = "Global"
			gl.Size = UDim2.new(0.92, 0, 0.12, 0)
			gl.Position = UDim2.new(0.04, 0, 0.85, 0)
			gl.BackgroundTransparency = 1
			gl.Font = Enum.Font.GothamMedium
			gl.TextColor3 = info.Color
			gl.TextScaled = true
			gl.Text = "GLOBAL: SYNCING..."
			gl.Parent = gui
		end
		registerMapEntry("Leaderboard_W1", "Leaderboard", "City Leaderboard", 1, lbBasePos + Vector3.new(0, 3, 0))
	end
	for _, x in ipairs({-19, 19}) do
		part(parent, "PlazaBench", Vector3.new(8, 0.5, 2), CFrame.new(center + Vector3.new(x, 1.5, 11)), Color3.fromRGB(230, 169, 100))
		part(parent, "BenchBack", Vector3.new(8, 2, 0.35), CFrame.new(center + Vector3.new(x, 2.5, 12)), Color3.fromRGB(230, 169, 100))
		for _, leg in ipairs({-2.8, 2.8}) do
			part(parent, "BenchLeg", Vector3.new(0.4, 1.4, 1.6), CFrame.new(center + Vector3.new(x + leg, 0.7, 11)), dark)
		end
	end
	local spawn = part(world, "WorldSpawn" .. definition.Id, Vector3.new(4, 1, 4), CFrame.new(center + Vector3.new(0, 4, -24)), neutral)
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.CanQuery = false
	spawn.CastShadow = false
	if definition.Id == 1 then
		workspace:SetAttribute("HTCWorldReturnPosition1", spawn.Position)
		local playerSpawn = Instance.new("SpawnLocation")
		playerSpawn.Name = "DowntownSpawn"
		playerSpawn.Size = Vector3.new(6, 0.2, 6)
		playerSpawn.CFrame = CFrame.new(center + Vector3.new(0, 0.55, -24))
		playerSpawn.Anchored = true
		playerSpawn.Neutral = true
		playerSpawn.Enabled = true
		playerSpawn.Duration = 0
		playerSpawn.Transparency = 1
		playerSpawn.CanCollide = false
		playerSpawn.AllowTeamChangeOnTouch = false
		playerSpawn.Parent = world
	end
end

local function createBuildings(definition)
	local tier = definition.Id
	local schemes = {
		{Shop = Color3.fromRGB(244, 139, 111), Cafe = Color3.fromRGB(181, 142, 221), Telecom = Color3.fromRGB(85, 164, 223)},
		{Shop = Color3.fromRGB(86, 168, 211), Cafe = Color3.fromRGB(234, 180, 106), Telecom = Color3.fromRGB(113, 124, 209)},
		{Shop = Color3.fromRGB(170, 128, 222), Cafe = Color3.fromRGB(103, 195, 187), Telecom = Color3.fromRGB(217, 126, 177)},
	}
	local scheme = schemes[tier]
	registerHackable("Shop", definition, -75, -81, 180, {Color = scheme.Shop, Text = tier == 3 and "QUANTUM SUPPLY" or "BYTE MART 24/7"})
	registerHackable("Cafe", definition, 75, -81, 180, {Color = scheme.Cafe, Text = tier == 2 and "BULL MARKET BREW" or "CAFFEINE & CODE"})
	registerHackable("Telecom", definition, -75, 83, 0, {Color = scheme.Telecom})
	registerHackable("Bank", definition, 77, 88, 0, {Tier = tier, Text = tier == 3 and "CITADEL RESERVE" or "BIT CAPITAL"})
	registerHackable("Shop", definition, -204, -43, -90, {Color = scheme.Shop, Text = "PACKET / 24 HOURS"})
	registerHackable("Cafe", definition, 204, 46, 90, {Color = scheme.Cafe, Text = "STACK OVERFLOW CAFE"})
	registerHackable("Telecom", definition, 77, 209, 0, {Color = scheme.Telecom, Text = "FIBER / EXCHANGE"})
	registerHackable("Bank", definition, -76, 210, 0, {Tier = tier, Text = tier == 2 and "CRYPTO EXCHANGE" or "CREDIT UNION"})
	registerHackable("Tower", definition, -110, -112, 0, {Tier = tier})
	registerHackable("Tower", definition, 110, 114, 180, {Tier = tier})
	if tier >= 2 then
		registerHackable("Bank", definition, -239, -121, -90, {Tier = tier, Text = "NEXUS FINANCIAL"})
		registerHackable("Bank", definition, 239, 121, 90, {Tier = tier, Text = "PRIME DATA TRUST"})
		registerHackable("Tower", definition, 245, -190, 0, {Tier = tier})
		registerHackable("Telecom", definition, -245, 190, -90, {Color = scheme.Telecom, Text = "ZERO LATENCY LAB"})
	end
end

local function createStreetHackables(definition)
	local atmPositions = {{-51, -51, 180}, {51, -51, 180}, {-50, 52, 0}, {48, 52, 0}, {-181, 14, -90}, {181, -14, 90}}
	for _, position in ipairs(atmPositions) do
		registerHackable("ATM", definition, position[1], position[2], position[3], {Color = definition.Color})
	end
	local cameras = {{-137, -128, 0}, {137, -128, 0}, {-137, 128, 180}, {137, 128, 180}, {-19, -95, 90}, {19, 95, -90}}
	for _, position in ipairs(cameras) do
		registerHackable("Camera", definition, position[1], position[2], position[3])
	end
	local signals = {{-135, -135, 0}, {135, 135, 180}, {-135, 20, 90}, {135, -20, -90}, {-20, -135, 180}, {20, 135, 0}}
	for _, position in ipairs(signals) do
		registerHackable("TrafficLight", definition, position[1], position[2], position[3])
	end
	local power = {{-115, -50, 90}, {115, -50, -90}, {-115, 55, 90}, {115, 55, -90}, {-186, -85, -90}, {186, 85, 90}}
	for _, position in ipairs(power) do
		registerHackable("PowerBox", definition, position[1], position[2], position[3], {Color = Color3.fromRGB(112, 131, 157)})
	end
	registerHackable("Billboard", definition, -77, -119, 180, {Text = "MAKE EVERY\nBYTE COUNT.", Color = definition.Color})
	registerHackable("Billboard", definition, 76, -121, 180, {Text = "CHOOSE YOUR SIDE.\nOWN THE NETWORK.", Color = definition.Color})
	registerHackable("Billboard", definition, -204, 48, -90, {Text = "UPGRADE.\nUPLOAD. REPEAT.", Color = definition.Color})
	registerHackable("Billboard", definition, 204, -49, 90, {Text = "DRONES\nWITH ATTITUDE.", Color = definition.Color})
end

local function createGreeneryAndLights(definition)
	local parent = islandFolders[definition.Id]
	for _, x in ipairs({-130, 130}) do
		for _, z in ipairs({-88, -35, 37, 88}) do
			placeModel("Tree", definition, x, z, 0, {Color = treeColors[definition.Id], Scale = 0.95}, parent)
			mapCounts.Trees = mapCounts.Trees + 1
		end
	end
	for _, z in ipairs({-185, 185}) do
		for _, x in ipairs({-120, -30, 30, 120}) do
			placeModel("Tree", definition, x, z, 0, {Color = treeColors[definition.Id]}, parent)
			mapCounts.Trees = mapCounts.Trees + 1
		end
	end
	for _, z in ipairs({-100, -58, 62, 103}) do
		placeModel("Streetlight", definition, -20, z, 0, nil, parent)
		placeModel("Streetlight", definition, 20, z, 180, nil, parent)
		mapCounts.Streetlights = mapCounts.Streetlights + 2
	end
	for _, x in ipairs({-112, -58, 58, 112}) do
		placeModel("Streetlight", definition, x, -20, -90, nil, parent)
		placeModel("Streetlight", definition, x, 20, 90, nil, parent)
		mapCounts.Streetlights = mapCounts.Streetlights + 2
	end
	for _, x in ipairs({-175, 175}) do
		for _, z in ipairs({-104, 103}) do
			placeModel("Streetlight", definition, x, z, x > 0 and 180 or 0, nil, parent)
			mapCounts.Streetlights = mapCounts.Streetlights + 1
		end
	end
	for _, x in ipairs({-47, 47}) do
		for _, z in ipairs({-36, 36}) do
			disk(parent, "FlowerPlanter", localPosition(definition, x, 0.6, z), 3.8, 1.2, neutral)
			disk(parent, "FlowerSoil", localPosition(definition, x, 1.25, z), 3.3, 0.1, dark)
			for flower = 1, 5 do
				local angle = flower * math.pi * 2 / 5
				local center = localPosition(definition, x + math.cos(angle) * 2, 1.65, z + math.sin(angle) * 2)
				local bloom = part(parent, "PixelFlower", Vector3.new(0.8, 0.8, 0.8), CFrame.new(center) * CFrame.Angles(0, math.pi / 4, 0), definition.Accent)
				bloom.CanCollide = false
			end
		end
	end
end

local function createPlots(definition)
	local center = definition.Center
	for index = 1, 6 do
		local angle = math.rad(30 + (index - 1) * 60)
		local position = center + Vector3.new(math.cos(angle) * 290, 0, math.sin(angle) * 290)
		local origin = CFrame.lookAt(position, Vector3.new(center.X, position.Y, center.Z))
		local plot = Instance.new("Model")
		plot.Name = "Plot" .. index
		plot.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		plot:SetAttribute("Id", index)
		plot:SetAttribute("Origin", origin)
		plot:SetAttribute("OwnerUserId", 0)
		plot:SetAttribute("WorldId", 1)
		plot.Parent = plots
		local point = part(plot, "BasePoint", Vector3.new(1, 1, 1), origin, neutral)
		point.Transparency = 1
		point.CanCollide = false
		point.CanQuery = false
		plot.PrimaryPart = point
		local spawn = part(plot, "Spawn", Vector3.new(4, 1, 4), origin * CFrame.new(0, 3, -53), neutral)
		spawn.Transparency = 1
		spawn.CanCollide = false
		spawn.CanQuery = false
		local decoration = folder("PlotSurroundings", islandFolders[1])
		for _, side in ipairs({-1, 1}) do
			part(decoration, "PlotBoundary", Vector3.new(0.3, 0.12, 91), origin * CFrame.new(side * 46, 0.08, 0), definition.Color, Enum.Material.Neon)
			part(decoration, "PlotGatePost", Vector3.new(1.1, 4, 1.1), origin * CFrame.new(side * 46, 2, -46), neutral)
			part(decoration, "PlotGateLight", Vector3.new(0.8, 0.4, 0.8), origin * CFrame.new(side * 46, 4.3, -46), definition.Accent, Enum.Material.Neon)
		end
		part(decoration, "RearBoundary", Vector3.new(92, 0.12, 0.3), origin * CFrame.new(0, 0.08, 46), definition.Color, Enum.Material.Neon)
		local pathY = SURFACE.PlotWalk - 0.2
		local pathStart = (origin * CFrame.new(0, pathY, -46)).Position
		local pathEnd = center + (position - center).Unit * 205 + Vector3.new(0, pathY, 0)
		line(decoration, "PlotWalkway", pathStart, pathEnd, 13, 0.4, curbColor, Enum.Material.Concrete)
		textBoard(decoration, "PlotNumber", origin * CFrame.new(37, 3.5, -47), Vector2.new(7, 4), "PLOT " .. index .. "\nSAFE ZONE", neutral, dark)
	end
end

local function createPortal(definition, destinationId, x, z, yaw)
	local destination = Config.GetWorld(destinationId)
	local portal = placeModel("Portal", definition, x, z, yaw, {
		Text = districtTitles[destinationId],
		Color = destination.Color,
		Accent = destination.Accent,
		Elevation = SURFACE.Walk,
	}, portals)
	portal.Name = "World" .. definition.Id .. "To" .. destinationId
	portal:SetAttribute("Destination", destinationId)
	portal:SetAttribute("RequiredRebirths", destination.RequiredRebirths)
	portal:SetAttribute("WorldId", definition.Id)
	if destinationId == 1 then
		workspace:SetAttribute("HTCWorldReturnPosition" .. definition.Id, portal.PrimaryPart.Position)
	end
	registerMapEntry(portal.Name, "Travel", "Portal to " .. destination.Name, definition.Id, portal.PrimaryPart.Position, {
		Destination = destinationId,
	})
	local cf = portal:GetPivot()
	textBoard(portal, "PortalRequirement", cf * CFrame.new(0, 16, 0), Vector2.new(17, 2.4), destination.RequiredRebirths == 0 and "DOWNTOWN / HOME" or tostring(destination.RequiredRebirths) .. " REBIRTHS  |  DATA x" .. tostring(destination.Multiplier), destination.Accent, dark)
	return portal
end

local function createNetworkServices(definition)
	for _, capsule in ipairs(Config.Capsules) do
		if capsule.WorldId == definition.Id then
			local model = placeModel("Capsule", definition, 45, -206, 0, {
				Text = capsule.Name,
				Color = definition.Color,
				Accent = definition.Accent,
				Elevation = SURFACE.Plaza,
			}, capsules)
			model.Name = "Capsule" .. capsule.Id
			model:SetAttribute("CapsuleId", capsule.Id)
			model:SetAttribute("WorldId", definition.Id)
			model:SetAttribute("RequiredRebirths", capsule.RequiredRebirths)
			textBoard(model, "CapsulePrice", model:GetPivot() * CFrame.new(0, 12.5, 0), Vector2.new(13, 2.1), Config.FormatNumber(capsule.Cost) .. " BITCASH", definition.Accent, dark)
			registerMapEntry(model.Name, "Capsule", capsule.Name, definition.Id, model.PrimaryPart.Position, {
				CapsuleId = capsule.Id,
			})
		end
	end
	if definition.Id == 1 then
		createPortal(definition, 2, -80, -213, 0)
		createPortal(definition, 3, 87, -213, 0)
	else
		createPortal(definition, 1, -80, -213, 0)
		createPortal(definition, definition.Id == 2 and 3 or 2, 87, -213, 0)
	end
	local parent = islandFolders[definition.Id]
	disk(parent, "CapsulePlaza", localPosition(definition, 45, (SURFACE.Walk + SURFACE.Plaza) / 2, -206), 13, SURFACE.Plaza - SURFACE.Walk, dark, Enum.Material.Concrete)
	textBoard(parent, "HowToPlay", CFrame.new(localPosition(definition, -45, 4.2, -40)), Vector2.new(13, 7), "1  HACK CITY POINTS\n2  FILL YOUR RAM\n3  UPLOAD AT BASE\n4  BUILD YOUR EMPIRE", neutral, dark)
	for _, x in ipairs({-50, -40}) do
		part(parent, "GuideSignLeg", Vector3.new(0.5, 4, 0.5), CFrame.new(localPosition(definition, x, 2, -39.8)), dark)
	end
	if definition.Id == 2 or definition.Id == 3 then
		local terminal = placeModel("UploadTerminal", definition, -45, -207, 0, {Text = "RAPID UPLOAD", Elevation = SURFACE.Walk}, parent)
		terminal.Name = "PublicUpload" .. (definition.Id == 2 and "" or "W3")
		terminal:SetAttribute("RapidUpload", true)
		terminal:SetAttribute("WorldId", definition.Id)
		terminal:SetAttribute("UploadMultiplier", 3)
		terminal:SetAttribute("RequiredRebirths", definition.RequiredRebirths)
		textBoard(terminal, "RapidUploadSign", terminal:GetPivot() * CFrame.new(0, 7, 2), Vector2.new(12, 2), "EXPRESS UPLOAD x3", cyan, dark)
		registerMapEntry("PublicUpload_W" .. definition.Id, "Upload", definition.Name .. " Rapid Upload", definition.Id, terminal.PrimaryPart.Position, {
			PublicUpload = true,
		})
	end
	local vendor = placeModel("VendorKiosk", definition, 128, -206, 0, {
		Text = "BLACK MARKET\n" .. districtTitles[definition.Id],
		Color = definition.Color,
		Accent = definition.Accent,
		Elevation = SURFACE.Walk,
	}, vendors)
	vendor.Name = "VendorW" .. definition.Id
	vendor:SetAttribute("VendorWorld", definition.Id)
	vendor:SetAttribute("WorldId", definition.Id)
	registerMapEntry("Vendor_W" .. definition.Id, "Vendor", "Black-Market Vendor", definition.Id, vendor.PrimaryPart.Position)
end

local function skylineTower(definition, x, z, height, color)
	local parent = islandFolders[definition.Id]
	local base = CFrame.new(localPosition(definition, x, 0, z))
	part(parent, "SkylineBase", Vector3.new(28, 1, 26), base * CFrame.new(0, 0.5, 0), neutral)
	part(parent, "SkylineTower", Vector3.new(24, height, 22), base * CFrame.new(0, height / 2 + 1, 0), color)
	for _, side in ipairs({-1, 1}) do
		part(parent, "SkylineFin", Vector3.new(1, height + 5, 24), base * CFrame.new(side * 11.7, height / 2 + 3, 0), dark)
		part(parent, "SkylineLight", Vector3.new(0.25, height - 2, 0.25), base * CFrame.new(side * 11.8, height / 2 + 1, -12.2), definition.Accent, Enum.Material.Neon)
	end
	for level = 1, math.floor(height / 6) do
		local y = level * 6
		for column = 1, 4 do
			local xOffset = (column - 2.5) * 5.2
			local coolGlass = Color3.fromRGB(83, 161, 188):Lerp(neutral, level % 3 * 0.035)
			local glassColor = (level + column) % 5 == 0 and Color3.fromRGB(242, 208, 159) or coolGlass
			part(parent, "SkylineWindow", Vector3.new(3.6, 3.9, 0.2), base * CFrame.new(xOffset, y, -11.2), glassColor, Enum.Material.Glass)
		end
		part(parent, "SkylineFloor", Vector3.new(24.3, 0.3, 22.3), base * CFrame.new(0, y + 2.5, 0), neutral)
	end
	part(parent, "SkylineCrown", Vector3.new(20, 5, 18), base * CFrame.new(0, height + 3, 0), dark)
	part(parent, "SkylineMast", Vector3.new(0.5, 13, 0.5), base * CFrame.new(0, height + 11, 0), neutral)
	part(parent, "SkylineBeacon", Vector3.new(1.4, 1.4, 1.4), base * CFrame.new(0, height + 18, 0), definition.Accent, Enum.Material.Neon)
end

local function transitShelter(definition, side)
	local parent = islandFolders[definition.Id]
	local base = CFrame.new(localPosition(definition, side * 184, 0, side * -80)) * CFrame.Angles(0, side * math.pi / 2, 0)
	part(parent, "TransitPlinth", Vector3.new(12, SURFACE.Walk, 6), base * CFrame.new(0, SURFACE.Walk / 2, 0), curbColor, Enum.Material.Concrete)
	part(parent, "TransitCanopy", Vector3.new(12.8, 0.35, 6.5), base * CFrame.new(0, 7, 0), dark)
	part(parent, "TransitFascia", Vector3.new(12.8, 0.65, 0.3), base * CFrame.new(0, 6.65, -3.2), definition.Color)
	for _, x in ipairs({-5.3, 5.3}) do
		part(parent, "TransitPost", Vector3.new(0.3, 6.6, 0.3), base * CFrame.new(x, 3.6, 2.4), dark, Enum.Material.Metal)
	end
	local glass = part(parent, "TransitGlass", Vector3.new(10.4, 5.5, 0.15), base * CFrame.new(0, 3.4, 2.4), Color3.fromRGB(126, 194, 210), Enum.Material.Glass)
	glass.Transparency = 0.65
	part(parent, "TransitBench", Vector3.new(8, 0.28, 1.5), base * CFrame.new(0, 1.9, 1), Color3.fromRGB(218, 172, 115), Enum.Material.Wood)
	for _, x in ipairs({-3, 3}) do
		part(parent, "TransitBenchLeg", Vector3.new(0.28, 1.3, 1), base * CFrame.new(x, 1.1, 1), dark)
	end
	textBoard(parent, "TransitRoute", base * CFrame.new(0, 6.65, -3.42), Vector2.new(9, 0.55), "GRID LOOP / DISTRICT 0" .. definition.Id, neutral, dark)
	textBoard(parent, "TransitMap", base * CFrame.new(4.2, 3.6, 2.15), Vector2.new(1.7, 3.7), "CITY\nLINK\n01\n02\n03", definition.Color, dark)
	for index = 1, 3 do
		part(parent, "SolarCell", Vector3.new(3.5, 0.12, 4.8), base * CFrame.new((index - 2) * 3.9, 7.25, 0), Color3.fromRGB(59, 85, 132), Enum.Material.Glass)
		part(parent, "SolarSeam", Vector3.new(0.06, 0.14, 4.8), base * CFrame.new((index - 2) * 3.9, 7.27, 0), neutral)
	end
	part(parent, "TransitFloorLight", Vector3.new(10, 0.12, 0.16), base * CFrame.new(0, SURFACE.Walk + 0.06, -2.7), definition.Color, Enum.Material.Neon)
end

local function districtGarden(definition, x)
	local parent = islandFolders[definition.Id]
	local center = localPosition(definition, x, 0, 100)
	groundSlab(definition, "GardenBase", x, 100, 18, 32, 0, 0.22, neutral, Enum.Material.Concrete)
	if definition.Id == 1 then
		part(parent, "GardenLawn", Vector3.new(15, 0.2, 29), CFrame.new(center + Vector3.new(0, 0.32, 0)), Color3.fromRGB(75, 166, 116), Enum.Material.Grass)
		placeModel("Tree", definition, x, 93, 0, {Color = treeColors[1], Elevation = 0.42}, parent)
		placeModel("Tree", definition, x, 110, 0, {Color = treeColors[1], Scale = 0.8, Elevation = 0.42}, parent)
		mapCounts.Trees += 2
	elseif definition.Id == 2 then
		part(parent, "ReflectingPoolRim", Vector3.new(14, 0.7, 26), CFrame.new(center + Vector3.new(0, 0.57, 0)), dark)
		local water = part(parent, "ReflectingPool", Vector3.new(12, 0.15, 24), CFrame.new(center + Vector3.new(0, 0.995, 0)), Color3.fromRGB(77, 174, 205), Enum.Material.Glass)
		water.Reflectance = 0.18
		water.Transparency = 0.12
		for index = 1, 3 do
			disk(parent, "PoolSteppingStone", center + Vector3.new(0, 1.23, (index - 2) * 7), 1.5, 0.3, neutral, Enum.Material.Concrete)
		end
	else
		part(parent, "DataGardenInset", Vector3.new(15, 0.2, 29), CFrame.new(center + Vector3.new(0, 0.32, 0)), dark)
		for index = 1, 5 do
			local z = (index - 3) * 5
			local height = 2 + index % 3
			local cf = CFrame.new(center + Vector3.new((index % 2 == 0 and 2 or -2), 0.42 + height / 2, z)) * CFrame.Angles(0, math.pi / 4, 0)
			part(parent, "MemoryCrystal", Vector3.new(1.6, height, 1.6), cf, definition.Color, Enum.Material.Glass)
			part(parent, "MemoryCrystalTip", Vector3.new(0.6, 0.2, 0.6), cf * CFrame.new(0, height / 2 + 0.1, 0), definition.Accent, Enum.Material.Neon)
		end
	end
	for _, z in ipairs({-16.4, 16.4}) do
		part(parent, "GardenSeat", Vector3.new(12, 0.35, 1.7), CFrame.new(center + Vector3.new(0, 1.7, z)), Color3.fromRGB(214, 178, 133), Enum.Material.Wood)
		for _, leg in ipairs({-4, 4}) do
			part(parent, "GardenSeatLeg", Vector3.new(0.4, 1.4, 1.2), CFrame.new(center + Vector3.new(leg, 0.8, z)), dark)
		end
	end
end

local function createDistrictSignature(definition)
	local parent = islandFolders[definition.Id]
	transitShelter(definition, -1)
	transitShelter(definition, 1)
	districtGarden(definition, -40)
	districtGarden(definition, 40)
	if definition.Id == 1 then
		textBoard(parent, "DowntownGateway", CFrame.new(localPosition(definition, 0, 17, -190)), Vector2.new(29, 5), "DOWNTOWN\nYOUR FIRST CONNECTION", neutral, definition.Color)
		for _, x in ipairs({-15, 15}) do
			part(parent, "GatewaySupport", Vector3.new(1, 17, 1), CFrame.new(localPosition(definition, x, 8.5, -190)), dark)
		end
	elseif definition.Id == 2 then
		for index, position in ipairs({{-273, -25}, {273, 25}, {-185, 270}, {185, -270}, {-75, 300}, {75, 300}}) do
			skylineTower(definition, position[1], position[2], 50 + index * 8, index % 2 == 0 and definition.Color or Color3.fromRGB(87, 111, 178))
		end
		local bridgeY = 25
		part(parent, "FinancialSkybridge", Vector3.new(155, 4, 9), CFrame.new(localPosition(definition, 0, bridgeY, 210)), dark)
		for _, x in ipairs({-64, 64}) do
			part(parent, "SkybridgePylon", Vector3.new(1.8, 23, 2.4), CFrame.new(localPosition(definition, x, 11.5, 210)), neutral, Enum.Material.Concrete)
		end
		for _, z in ipairs({205.2, 214.8}) do
			part(parent, "SkybridgeNeon", Vector3.new(155, 0.12, 0.12), CFrame.new(localPosition(definition, 0, bridgeY + 2, z)), definition.Accent, Enum.Material.Neon)
		end
		local stockBoard = textBoard(parent, "StockTicker", CFrame.new(localPosition(definition, 0, bridgeY, 205.2)), Vector2.new(90, 2.7), "BIT +12.8%     RAM +24.1%     CITY DATA EXCHANGE", lime, dark)
		stockBoard.DistrictSign.Title.Name = "MarketTicker"
	else
		for index, position in ipairs({{-273, -25}, {273, 25}, {-185, 270}, {185, -270}}) do
			skylineTower(definition, position[1], position[2], 60 + index * 10, index % 2 == 0 and definition.Color or Color3.fromRGB(87, 93, 155))
		end
		for index = 1, 8 do
			local angle = index * math.pi / 4
			local position = localPosition(definition, math.cos(angle) * 305, 12, math.sin(angle) * 305)
			part(parent, "CitadelObelisk", Vector3.new(5, 24, 5), CFrame.new(position) * CFrame.Angles(0, angle, 0), dark)
			part(parent, "CitadelCore", Vector3.new(4, 4, 4), CFrame.new(position + Vector3.new(0, 15, 0)) * CFrame.Angles(0, angle, math.pi / 4), definition.Color, Enum.Material.SmoothPlastic)
			part(parent, "CitadelCoreLight", Vector3.new(0.18, 3.1, 0.18), CFrame.new(position + Vector3.new(0, 15, -2.1)), definition.Accent, Enum.Material.Neon)
		end
		for index = 1, 6 do
			local angle = index * math.pi / 3
			local a = localPosition(definition, math.cos(angle) * 26, 30, math.sin(angle) * 26)
			local b = localPosition(definition, math.cos(angle + math.pi / 3) * 26, 30, math.sin(angle + math.pi / 3) * 26)
			line(parent, "QuantumCrown", a, b, 0.4, 0.4, definition.Color, Enum.Material.Neon)
		end
		textBoard(parent, "CitadelMotto", CFrame.new(localPosition(definition, 0, 24, 190)), Vector2.new(42, 6), "QUANTUM CITADEL\nTHINK BEYOND THE NETWORK", neutral, dark)
		for _, x in ipairs({-22, 22}) do
			part(parent, "CitadelSignSupport", Vector3.new(1.4, 24, 1.4), CFrame.new(localPosition(definition, x, 12, 190)), definition.Color)
		end
	end
end

local function activityAnchor(parent, name, position, role)
	local anchor = part(parent, name, Vector3.new(1, 1, 1), CFrame.new(position), cyan)
	anchor.Transparency = 1
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CastShadow = false
	anchor:SetAttribute("ActivityRole", role or name)
	anchor:SetAttribute("WorldId", 1)
	return anchor
end

local function station(parent, name, position, title, subtitle, color)
	local anchor = activityAnchor(parent, name, position, name)
	-- The named marker is a character-safe arrival point in front of the case.
	-- Activities may teleport directly to Entry; never place its collision box
	-- around that same point.
	local base = CFrame.new(position - Vector3.new(0, 3, 0) + Vector3.new(0, 0, 3.2))
	part(parent, name .. "Pedestal", Vector3.new(6, 0.4, 4), base * CFrame.new(0, 0.2, 0), dark, Enum.Material.Metal)
	part(parent, name .. "Case", Vector3.new(4.5, 3.8, 2.1), base * CFrame.new(0, 2.2, 0), color)
	part(parent, name .. "ScreenInset", Vector3.new(4, 2.5, 0.2), base * CFrame.new(0, 2.9, -1.15), dark)
	textBoard(parent, name .. "Title", base * CFrame.new(0, 3.4, -1.3), Vector2.new(3.6, 0.8), title, neutral, dark)
	textBoard(parent, name .. "Subtitle", base * CFrame.new(0, 2.4, -1.3), Vector2.new(3.6, 0.8), subtitle, color, dark)
	for _, x in ipairs({-1.6, 1.6}) do
		part(parent, name .. "Trim", Vector3.new(0.15, 3, 0.15), base * CFrame.new(x, 2.2, -1.25), neutral)
	end
	for index = 1, 3 do
		local key = part(parent, name .. "Key", Vector3.new(0.55, 0.18, 0.6), base * CFrame.new((index - 2) * 0.9, 1.4, -1.4), neutral)
		key.CanCollide, key.CanQuery, key.CastShadow = false, false, false
		key:SetAttribute("HTCDetailLevel", 3)
	end
	return anchor
end

local function createArena()
	local model = activityModel("Arena", "Arena")
	local center = Vector3.new(700, 0, 180)
	part(model, "ArenaFoundation", Vector3.new(126, 5, 96), CFrame.new(center - Vector3.new(0, 3.5, 0)), Color3.fromRGB(76, 98, 127), Enum.Material.Slate)
	local deck = part(model, "ArenaDeck", Vector3.new(120, 1, 90), CFrame.new(center - Vector3.new(0, 0.5, 0)), dark, Enum.Material.Concrete)
	local paint = roadPaint(deck)
	paintRect(paint, 0, 0, 0.35, 86, neutral)
	for _, x in ipairs({-35, 35}) do
		paintRect(paint, x, 0, 16, 0.5, x < 0 and cyan or gold)
		paintRect(paint, x, 0, 0.5, 16, x < 0 and cyan or gold)
	end
	model.PrimaryPart = activityAnchor(model, "Bounds", center + Vector3.new(0, 12, 0), "ArenaBounds")
	model.PrimaryPart.Size = Vector3.new(120, 24, 90)
	local spawnA = activityAnchor(model, "SpawnA", Vector3.new(665, 3, 180), "ArenaSpawn")
	local spawnB = activityAnchor(model, "SpawnB", Vector3.new(735, 3, 180), "ArenaSpawn")
	spawnA.CFrame = CFrame.lookAt(spawnA.Position, Vector3.new(700, 3, 180))
	spawnB.CFrame = CFrame.lookAt(spawnB.Position, Vector3.new(700, 3, 180))
	for _, x in ipairs({-60, 60}) do
		part(model, "ArenaSideWall", Vector3.new(1, 7, 90), CFrame.new(center + Vector3.new(x, 3.5, 0)), Color3.fromRGB(74, 94, 121), Enum.Material.Concrete)
		for _, z in ipairs({-30, 0, 30}) do
			part(model, "ArenaButtress", Vector3.new(3, 10, 3), CFrame.new(center + Vector3.new(x, 5, z)), neutral)
		end
	end
	for _, z in ipairs({-45, 45}) do
		part(model, "ArenaEndWall", Vector3.new(120, 7, 1), CFrame.new(center + Vector3.new(0, 3.5, z)), Color3.fromRGB(74, 94, 121), Enum.Material.Concrete)
		part(model, "ArenaTopRail", Vector3.new(120, 0.25, 0.4), CFrame.new(center + Vector3.new(0, 7.3, z)), cyan)
	end
	for _, side in ipairs({-1, 1}) do
		for _, z in ipairs({-18, 18}) do
			local color = side == -1 and cyan or gold
			part(model, "ArenaCover", Vector3.new(11, 5, 5), CFrame.new(center + Vector3.new(side * 20, 2.5, z)), color)
			part(model, "ArenaCoverCap", Vector3.new(11.4, 0.3, 5.4), CFrame.new(center + Vector3.new(side * 20, 5.15, z)), neutral)
			for index = 1, 3 do
				part(model, "ArenaCoverRib", Vector3.new(0.3, 4.4, 5.2), CFrame.new(center + Vector3.new(side * 20 + (index - 2) * 3.2, 2.6, z)), dark)
			end
		end
	end
	for _, x in ipairs({-43, 43}) do
		part(model, "ArenaFlagPost", Vector3.new(0.4, 13, 0.4), CFrame.new(center + Vector3.new(x, 6.5, 35)), neutral)
		part(model, "ArenaFlag", Vector3.new(6, 3.5, 0.3), CFrame.new(center + Vector3.new(x + 2.7, 11, 35)), x < 0 and cyan or gold)
	end
	textBoard(model, "ArenaBanner", CFrame.new(center + Vector3.new(0, 9.8, 44.2)), Vector2.new(35, 4), "SIGNAL ARENA\nEQUAL GEAR / CLEAN SCORE", neutral, dark)
	textBoard(model, "ArenaRules", CFrame.new(center + Vector3.new(0, 3.4, -44.3)) * CFrame.Angles(0, math.pi, 0), Vector2.new(24, 3), "DODGE / REPOSITION / COUNTER", cyan, dark)
	registerMapEntry("Activity_Arena", "Arena", "Fair Signal Arena", 1, center + Vector3.new(0, 3, 0))
end

local function createHeist()
	local model = activityModel("Heist", "Heist")
	local center = Vector3.new(1200, 0, -150)
	part(model, "VaultFoundation", Vector3.new(134, 5, 106), CFrame.new(center - Vector3.new(0, 3.5, 0)), Color3.fromRGB(73, 89, 113), Enum.Material.Slate)
	local deck = part(model, "VaultDeck", Vector3.new(128, 1, 100), CFrame.new(center - Vector3.new(0, 0.5, 0)), Color3.fromRGB(85, 106, 125), Enum.Material.Concrete)
	local paint = roadPaint(deck)
	paintRect(paint, -30, 0, 0.5, 68, gold)
	paintRect(paint, -2, 20, 58, 0.5, gold)
	for _, x in ipairs({-64, 64}) do
		part(model, "VaultSideWall", Vector3.new(2, 11, 100), CFrame.new(center + Vector3.new(x, 5.5, 0)), dark)
	end
	for _, z in ipairs({-50, 50}) do
		part(model, "VaultEndWall", Vector3.new(128, 11, 2), CFrame.new(center + Vector3.new(0, 5.5, z)), dark)
	end
	for _, x in ipairs({-48, 0, 48}) do
		for _, z in ipairs({-43, 43}) do
			part(model, "VaultColumn", Vector3.new(2.5, 14, 2.5), CFrame.new(center + Vector3.new(x, 7, z)), neutral)
		end
		part(model, "VaultRoofBeam", Vector3.new(2, 1.5, 88), CFrame.new(center + Vector3.new(x, 14.1, 0)), neutral)
	end
	model.PrimaryPart = station(model, "Entry", Vector3.new(1170, 3, -180), "CREW CHECK-IN", "2-4 OPERATORS", cyan)
	station(model, "Vault", Vector3.new(1225, 3, -130), "CORE VAULT", "CREW LINK REQUIRED", gold)
	station(model, "Extract", Vector3.new(1170, 3, -125), "EXTRACTION", "SECURE THE PAYLOAD", lime)
	station(model, "LaserConsole", Vector3.new(1152, 3, -162), "LASER BYPASS", "TECH SPECIALIST", cyan)
	station(model, "TurretConsole", Vector3.new(1248, 3, -162), "TURRET OVERRIDE", "TECH SPECIALIST", gold)
	local hazards = folder("Hazards", model)
	local laserDefs = {
		{Name = "LaserGrid1", Offset = Vector3.new(-6, 0, -24), Size = Vector3.new(2.4, 7, 15), Axis = "Z", Phase = 0},
		{Name = "LaserGrid2", Offset = Vector3.new(12, 0, 2), Size = Vector3.new(15, 7, 2.4), Axis = "X", Phase = 1.4},
		{Name = "LaserGrid3", Offset = Vector3.new(-4, 0, 22), Size = Vector3.new(2.4, 7, 15), Axis = "Z", Phase = 2.7},
	}
	for _, ld in ipairs(laserDefs) do
		local grid = Instance.new("Model")
		grid.Name = ld.Name
		grid:SetAttribute("HazardKind", "Laser")
		grid:SetAttribute("Phase", ld.Phase)
		grid:SetAttribute("Active", false)
		grid.Parent = hazards
		local basePos = center + ld.Offset
		local vol = part(grid, "Volume", ld.Size, CFrame.new(basePos + Vector3.new(0, 3.5, 0)), Color3.fromRGB(255, 62, 92))
		vol.Transparency = 1
		vol.CanCollide = false
		vol.CanQuery = false
		vol.CastShadow = false
		grid.PrimaryPart = vol
		local halfSpan = (ld.Axis == "Z" and ld.Size.Z or ld.Size.X) / 2
		for _, sign in ipairs({-1, 1}) do
			local postPos = ld.Axis == "Z" and (basePos + Vector3.new(0, 3.5, sign * halfSpan)) or (basePos + Vector3.new(sign * halfSpan, 3.5, 0))
			part(grid, "LaserPost", Vector3.new(0.8, 7, 0.8), CFrame.new(postPos), dark, Enum.Material.Metal)
		end
		for beamIdx = 1, 3 do
			local y = 1.5 + (beamIdx - 1) * 2
			local bSize = ld.Axis == "Z" and Vector3.new(0.24, 0.24, ld.Size.Z - 0.8) or Vector3.new(ld.Size.X - 0.8, 0.24, 0.24)
			local beamPart = part(grid, "LaserBeam", bSize, CFrame.new(basePos + Vector3.new(0, y, 0)), Color3.fromRGB(255, 58, 92), Enum.Material.Neon)
			beamPart.CanCollide = false
			beamPart.CanQuery = false
			beamPart.CastShadow = false
			beamPart.Transparency = 0.88
		end
	end
	local turretDefs = {
		{Name = "Sentinel1", Offset = Vector3.new(-12, 0, -2), PatrolA = -55, PatrolB = 55},
		{Name = "Sentinel2", Offset = Vector3.new(4, 0, 12), PatrolA = 125, PatrolB = 235},
	}
	for _, td in ipairs(turretDefs) do
		local turret = Instance.new("Model")
		turret.Name = td.Name
		turret:SetAttribute("HazardKind", "Turret")
		turret:SetAttribute("PatrolA", td.PatrolA)
		turret:SetAttribute("PatrolB", td.PatrolB)
		turret:SetAttribute("Range", 40)
		turret:SetAttribute("FOV", 60)
		turret:SetAttribute("DisabledUntil", 0)
		turret.Parent = hazards
		local tPos = center + td.Offset
		disk(turret, "TurretBase", tPos + Vector3.new(0, 0.8, 0), 2.1, 1.6, dark, Enum.Material.Metal)
		part(turret, "TurretColumn", Vector3.new(1.1, 2.4, 1.1), CFrame.new(tPos + Vector3.new(0, 2.6, 0)), neutral, Enum.Material.Metal)
		local head = part(turret, "Head", Vector3.new(2.2, 1.4, 3.0), CFrame.new(tPos + Vector3.new(0, 4.3, 0)) * CFrame.Angles(0, math.rad(td.PatrolA), 0), Color3.fromRGB(48, 63, 94), Enum.Material.Metal)
		head:SetAttribute("BasePosition", tPos + Vector3.new(0, 4.3, 0))
		local lensGui = Instance.new("SurfaceGui")
		lensGui.Name = "SentinelLens"
		lensGui.Face = Enum.NormalId.Front
		lensGui.LightInfluence = 0
		lensGui.Parent = head
		local lensFrame = Instance.new("Frame")
		lensFrame.Size = UDim2.fromScale(0.75, 0.55)
		lensFrame.Position = UDim2.fromScale(0.125, 0.225)
		lensFrame.BackgroundColor3 = Color3.fromRGB(255, 68, 92)
		lensFrame.BorderSizePixel = 0
		lensFrame.Parent = lensGui
		turret.PrimaryPart = head
	end
	registerMapEntry("Activity_Heist", "Heist", "Cooperative Heist Archive", 1, Vector3.new(1170, 3, -180))
	for row = 1, 2 do
		for column = 1, 3 do
			local cf = CFrame.new(center + Vector3.new(8 + column * 12, 0, -38 + row * 9))
			local rack = Models.Create("Server", cf, {Color = Color3.fromRGB(88, 139, 176), Accent = cyan, Text = "VAULT NODE"})
			rack.Parent = model
		end
	end
	part(model, "VaultDoor", Vector3.new(21, 15, 2), CFrame.new(center + Vector3.new(25, 7.5, 36)), Color3.fromRGB(105, 128, 149), Enum.Material.Metal)
	for index = 1, 5 do
		part(model, "VaultDoorBand", Vector3.new(18, 0.4, 0.3), CFrame.new(center + Vector3.new(25, index * 2.3, 34.8)), dark)
	end
	disk(model, "VaultLock", center + Vector3.new(25, 7, 34.6), 3.1, 0.35, gold, Enum.Material.Metal).CFrame = CFrame.new(center + Vector3.new(25, 7, 34.6)) * CFrame.Angles(0, math.pi / 2, 0)
	for _, x in ipairs({-50, -9}) do
		part(model, "CargoCase", Vector3.new(9, 5, 7), CFrame.new(center + Vector3.new(x, 2.5, 34)), Color3.fromRGB(89, 153, 162))
		for _, offset in ipairs({-3, 3}) do
			part(model, "CargoBand", Vector3.new(0.4, 5.2, 7.2), CFrame.new(center + Vector3.new(x + offset, 2.6, 34)), neutral)
		end
	end
	textBoard(model, "HeistHeader", CFrame.new(center + Vector3.new(0, 13, -49)) * CFrame.Angles(0, math.pi, 0), Vector2.new(46, 4), "NEXUS ARCHIVE\nCHECK IN / BREACH / EXTRACT", neutral, dark)
end

local function createActivityHub()
	local hub = activityModel("Hub", "Hub")
	local base = CFrame.new(-45, SURFACE.Walk, -207)
	part(hub, "HubPlatform", Vector3.new(26, 0.3, 15), base * CFrame.new(0, 0.15, 0), neutral, Enum.Material.Concrete)
	part(hub, "HubRoof", Vector3.new(27, 0.6, 16), base * CFrame.new(0, 8.5, 0), dark)
	for _, x in ipairs({-12, 12}) do
		part(hub, "HubPost", Vector3.new(0.5, 8, 0.5), base * CFrame.new(x, 4.3, 6), dark)
	end
	hub.PrimaryPart = station(hub, "ActivityDesk", Vector3.new(-45, 3.72, -207), "OPERATIONS", "ARENA / HEIST / ESCORT", cyan)
	textBoard(hub, "HubBanner", base * CFrame.new(0, 7.5, -8.15), Vector2.new(25, 1.2), "CITY OPERATIONS / FIND YOUR CREW", neutral, dark)
	for index, title in ipairs({"FAIR ARENA", "CREW HEIST", "DATA ESCORT"}) do
		textBoard(hub, "ActivityCard", base * CFrame.new((index - 2) * 8, 5.7, 6), Vector2.new(7, 1.2), title, index == 2 and gold or cyan, dark)
	end
	local training = activityModel("TrainingTerminal", "Training")
	part(training, "TrainingPlinth", Vector3.new(8, SURFACE.Walk, 8), CFrame.new(26, SURFACE.Walk / 2, -48.3), neutral, Enum.Material.Concrete)
	training.PrimaryPart = station(training, "TrainingInteraction", Vector3.new(26, 3.42, -51.5), "PRACTICE QTE", "NO RISK / NO REWARDS", cyan)
	local practice = Instance.new("ProximityPrompt")
	practice.Name = "PracticePrompt"
	practice.ActionText = "Practice"
	practice.ObjectText = "Training Terminal"
	practice.RequiresLineOfSight = false
	practice.MaxActivationDistance = 10
	practice.HoldDuration = 0.25
	practice.Exclusivity = Enum.ProximityPromptExclusivity.OneGlobally
	practice.Parent = training.PrimaryPart
	local escort = activityModel("EscortStations", "Escort")
	escort.PrimaryPart = activityAnchor(escort, "EscortStart", Vector3.new(-112, 2, -155), "EscortStart")
	activityAnchor(escort, "EscortEnd", Vector3.new(112, 2, -155), "EscortEnd")
	for _, x in ipairs({-112, 112}) do
		part(escort, "CourierPost", Vector3.new(0.4, 5, 0.4), CFrame.new(x, 2.5, -175), dark)
		textBoard(escort, "CourierBoard", CFrame.new(x, 5.1, -175), Vector2.new(10, 2), x < 0 and "ESCORT / DEPARTURE" or "ESCORT / ARRIVAL", cyan, dark)
	end
	registerMapEntry("Activity_Hub", "Activity", "Operations Hub", 1, Vector3.new(-45, 3.72, -207))
	registerMapEntry("Activity_Training", "Activity", "Practice QTE Terminal", 1, Vector3.new(26, 3.42, -51.5))
	registerMapEntry("Activity_EscortStart", "Activity", "Courier Escort Start", 1, Vector3.new(-112, 2, -155))
	registerMapEntry("Activity_EscortEnd", "Activity", "Courier Escort Arrival", 1, Vector3.new(112, 2, -155))
	registerMapEntry("Dynamic_Courier", "Courier", "Data Courier", 1, Vector3.new(-112, 2, -155), {Active = false})
	registerMapEntry("Dynamic_Event", "Event", "City Event", 1, Vector3.new(0, 4, 0), {Active = false})
end

local function createContestAccents(definition)
	local parent = islandFolders[definition.Id]
	local entries = {}
	for _, x in ipairs({-29, 29}) do
		local pole = part(parent, "DistrictBannerPost", Vector3.new(0.3, 8, 0.3), CFrame.new(localPosition(definition, x, 4, 25)), neutral)
		pole:SetAttribute("WorldId", definition.Id)
		local flag = part(parent, "DistrictFactionBanner", Vector3.new(5.2, 3, 0.2), CFrame.new(localPosition(definition, x + 2.4, 6.2, 25)), definition.Color)
		local board = textBoard(parent, "DistrictOwner", CFrame.new(localPosition(definition, x + 2.4, 6.2, 24.82)), Vector2.new(4.9, 2.7), "OPEN\nDISTRICT", neutral, dark)
		local buffBoard = textBoard(parent, "DistrictScore", CFrame.new(localPosition(definition, x + 2.4, 4.35, 24.82)), Vector2.new(4.9, 0.9), "CONTESTED", definition.Accent, dark)
		table.insert(entries, {Flag = flag, Title = board.DistrictSign.Title, Score = buffBoard.DistrictSign.Title})
	end
	contestAccents[definition.Id] = entries
	local function update()
		local owner = world:GetAttribute("ContestOwner_" .. definition.Id) or world:GetAttribute("ContestOwner" .. definition.Id)
		local faction = Config.Factions[owner or ""]
		for _, entry in ipairs(entries) do
			entry.Flag.Color = faction and faction.Color or definition.Color
			entry.Title.Text = faction and string.upper(faction.Name) .. "\nDISTRICT" or "OPEN\nDISTRICT"
			entry.Title.TextColor3 = faction and faction.Accent or neutral
			entry.Score.Text = faction and "+15% DATA/UPLOAD" or "CONTESTED"
			entry.Score.TextColor3 = faction and faction.Accent or neutral
		end
	end
	world:GetAttributeChangedSignal("ContestOwner" .. definition.Id):Connect(update)
	world:GetAttributeChangedSignal("ContestOwner_" .. definition.Id):Connect(update)
	update()
end

configureLighting()
local ocean = part(world, "DigitalOcean", Vector3.new(5600, 1, 1700), CFrame.new(2000, -29, 0), Color3.fromRGB(57, 137, 177), Enum.Material.SmoothPlastic)
ocean.Transparency = 0
ocean.Reflectance = 0.09
ocean.CanCollide = false
ocean.CanQuery = false
ocean.CastShadow = false

for _, definition in ipairs(Config.Worlds) do
	createIsland(definition)
	createRoadNetwork(definition)
	createPlaza(definition)
	createBuildings(definition)
	createStreetHackables(definition)
	createGreeneryAndLights(definition)
	createNetworkServices(definition)
	createDistrictSignature(definition)
	createContestAccents(definition)
	if definition.Id == 1 then createPlots(definition) end
	task.wait()
end

createArena()
createHeist()
createActivityHub()

verifyGroundSurfaces()
-- Validate the client LOD contract at construction, before exposing a ready
-- world. There are no hidden collision surfaces or vanished interaction mounts.
local detailCounts = {[2] = 0, [3] = 0}
local shadowlessCount = 0
for _, descendant in ipairs(world:GetDescendants()) do
	if descendant:IsA("BasePart") then
		local level = descendant:GetAttribute("HTCDetailLevel")
		if level then
			assert(detailCounts[level] ~= nil, "Unknown world detail level")
			assert(not descendant.CanCollide and not descendant.CanTouch and not descendant.CanQuery, "Detail part participates in physics: " .. descendant.Name)
			assert(not descendant.CastShadow and descendant.Transparency < 1, "Detail part must be visible cosmetic geometry")
			assert(not descendant:GetAttribute("SurfaceTop"), "Structural ground cannot be culled")
			assert(not descendant:FindFirstChildWhichIsA("SurfaceGui") and not descendant:FindFirstChild("StatusAnchor"), "Labels and interaction anchors cannot be culled")
			detailCounts[level] += 1
		end
		if not descendant.CastShadow then shadowlessCount += 1 end
	end
end
world:SetAttribute("DetailLevel2Count", detailCounts[2])
world:SetAttribute("DetailLevel3Count", detailCounts[3])
world:SetAttribute("ShadowlessPartCount", shadowlessCount)
world:SetAttribute("DetailSafetyAuditPassed", true)
for name, count in pairs(mapCounts) do world:SetAttribute(name .. "Count", count) end
world:SetAttribute("WorldCount", #Config.Worlds)
world:SetAttribute("PlotCount", #plots:GetChildren())
world:SetAttribute("Ready", true)
print(string.format("[HackTheCity] Three islands ready: %d hackable points, %d buildings, 6 plots.", mapCounts.Hackables, mapCounts.Buildings))

-- A single slow loop animates infrastructure; model construction starts no per-object tasks.
task.spawn(function()
	local tickIndex = 0
	while world.Parent do
		task.wait(2.4)
		tickIndex = tickIndex + 1
		for _, entry in ipairs(animatedLights) do
			if entry.Part.Parent then
				entry.Part.Color = (tickIndex + entry.Phase) % 4 == 0 and entry.Color:Lerp(dark, 0.55) or entry.Color
			end
		end
		local nowTime = Workspace:GetServerTimeNow()
		for _, model in ipairs(trafficLights) do
			if not model.Parent then continue end
			local waveUntil = model:GetAttribute("WaveUntil") or 0
			if waveUntil > nowTime then
				local waveFaction = Config.Factions[model:GetAttribute("WaveFaction") or ""]
				local waveColor = waveFaction and waveFaction.Accent or lime
				local pulse = tickIndex % 2 == 0 and waveColor or waveColor:Lerp(neutral, 0.35)
				for _, descendant in ipairs(model:GetChildren()) do
					local index = descendant:GetAttribute("SignalIndex")
					if descendant:IsA("BasePart") and index then
						descendant.Color = index == 3 and pulse or dark
						descendant.Material = index == 3 and Enum.Material.Neon or Enum.Material.SmoothPlastic
					end
				end
			elseif model:GetAttribute("State") == "NEUTRAL" then
				local activeIndex = tickIndex % 3 + 1
				for _, descendant in ipairs(model:GetChildren()) do
					local index = descendant:GetAttribute("SignalIndex")
					if descendant:IsA("BasePart") and index then
						local colors = {Color3.fromRGB(255, 70, 90), gold, lime}
						descendant.Color = index == activeIndex and colors[index] or colors[index]:Lerp(dark, 0.8)
						descendant.Material = index == activeIndex and Enum.Material.Neon or Enum.Material.SmoothPlastic
					end
				end
			end
		end
	end
end)
