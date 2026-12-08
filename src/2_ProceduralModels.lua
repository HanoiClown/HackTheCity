-- Hack the City: every mesh is assembled from native Roblox primitives.
-- Factories build at the origin; the invisible interaction part keeps prompts reachable.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("1_GameConfig"))

local Models = {}
local builders = {}
local P = {
	Navy = Color3.fromRGB(29, 43, 67),
	Ink = Color3.fromRGB(17, 29, 46),
	Steel = Color3.fromRGB(84, 108, 133),
	White = Color3.fromRGB(239, 242, 233),
	Cyan = Color3.fromRGB(42, 229, 255),
	Lime = Color3.fromRGB(177, 255, 71),
	Pink = Color3.fromRGB(255, 81, 158),
	Yellow = Color3.fromRGB(255, 209, 65),
	Red = Color3.fromRGB(255, 70, 90),
	Blue = Color3.fromRGB(63, 137, 255),
	Glass = Color3.fromRGB(76, 160, 190),
	Concrete = Color3.fromRGB(197, 209, 207),
	WindowWarm = Color3.fromRGB(244, 210, 157),
}
local SMOOTH = Enum.Material.SmoothPlastic
local NEON = Enum.Material.Neon
local METAL = Enum.Material.Metal
local GLASS = Enum.Material.Glass

-- A deliberate allowlist: only decoration may disappear. Geometry supporting
-- characters, signs, interactions, lamps, and model silhouettes is never tagged.
local detailLevels = {
	FrameTop = 2, FrameBottom = 2, FrameLeft = 2, FrameRight = 2,
	VentBacking = 2, VentSlat = 3, Bolt = 3, Key = 3, KeypadPlate = 2,
	PoleBand = 3, RainHood = 2, ControlLine = 3, CardGuide = 3,
	LowerTrim = 2, DoorHandle = 3, WindowLight = 2, SideStripe = 2,
	SideWindowTop = 2, SideWindowSill = 2, SideWindowDivider = 2,
	RoofAC = 2, VentStack = 2, VentCap = 2, Antenna = 2, AntennaCrossbar = 2,
	WindowGoods = 2, CoffeeCup = 2, Coffee = 3, BeanMark = 2,
	FiberLight = 2, SignalBar = 2, BankSideMullion = 2, FloorBelt = 2,
	DoorDivider = 2, CornerNeon = 2, PanelNeon = 2,
	BeltSlat = 3, GuideLight = 2, LegStripe = 2, TankBand = 3,
	EnergyStrip = 2, DiskSlot = 3, ServerBlade = 2, CoolingFan = 2,
	FanBlade = 3, FanHub = 3, PipeCollar = 3, MagnetFin = 2,
	ComputeBlade = 2, ProcessingBlade = 2, HeatFin = 2,
	PillarDetail = 2, PortalScanline = 2, Branch = 3, Fruit = 3,
	LampEdge = 2, CircuitLine = 3, MemoryContact = 3, RadiatorFin = 3,
	PackFanBlade = 3, USBContact = 3, USBGrip = 3, USBScrew = 3,
	ImplantPin = 3, CyberKey = 3, GadgetScrew = 3, TerminalKey = 3,
}
local architecturalGlass = {
	DoorGlass = true, StoreWindow = true, SideWindow = true,
	BankWindow = true, BankSideGlass = true, LobbyDoor = true,
}

local function configureDetail(item, name)
	local level = detailLevels[name]
	if level then
		item:SetAttribute("HTCDetailLevel", level)
		item.CanCollide = false
		item.CanQuery = false
		item.CanTouch = false
		item.CastShadow = false
	end
	if architecturalGlass[name] then
		-- These panes sit on solid facades: opaque tinted glazing avoids drawing
		-- the wall through a translucent pane and preserves windows in low detail.
		item.Transparency = 0
		item.Reflectance = 0.07
		item.CanCollide = false
		item.CanQuery = false
		item.CastShadow = false
	elseif item.Material == NEON then
		item.CastShadow = false
	elseif item.Material == METAL then
		item.Reflectance = 0.025
	end
end

local function part(model, name, size, cf, color, material, shape)
	local item = Instance.new("Part")
	item.Name = name
	item.Size = size
	item.CFrame = cf
	item.Color = color or P.White
	item.Material = material or SMOOTH
	item.Anchored = true
	item.CanTouch = false
	item.TopSurface = Enum.SurfaceType.Smooth
	item.BottomSurface = Enum.SurfaceType.Smooth
	if shape then item.Shape = shape end
	configureDetail(item, name)
	item.Parent = model
	return item
end

local function block(model, name, x, y, z, sx, sy, sz, color, material)
	return part(model, name, Vector3.new(sx, sy, sz), CFrame.new(x, y, z), color, material)
end

local function ball(model, name, center, size, color, material)
	return part(model, name, Vector3.new(size, size, size), CFrame.new(center), color, material, Enum.PartType.Ball)
end

local function cylinder(model, name, center, diameter, length, color, cf, material)
	return part(model, name, Vector3.new(length, diameter, diameter), CFrame.new(center) * (cf or CFrame.Angles(0, 0, math.pi / 2)), color, material, Enum.PartType.Cylinder)
end

local function rod(model, name, startPoint, endPoint, width, color, material)
	local middle = (startPoint + endPoint) / 2
	local distance = (endPoint - startPoint).Magnitude
	return part(model, name, Vector3.new(width, width, distance), CFrame.lookAt(middle, endPoint), color, material)
end

local function label(model, name, text, x, y, z, width, height, color, background, face)
	local board = block(model, name, x, y, z, width, height, 0.14, background or P.Ink)
	board.CanCollide = false
	board.CanQuery = false
	board.CastShadow = false
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Screen"
	gui.Face = face or Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 44
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false
	gui.MaxDistance = math.clamp(width * 12, 35, 180)
	gui.Parent = board
	local textLabel = Instance.new("TextLabel")
	textLabel.Name = "Display"
	textLabel.Size = UDim2.fromScale(0.94, 0.84)
	textLabel.Position = UDim2.fromScale(0.03, 0.08)
	textLabel.BackgroundTransparency = 1
	textLabel.Text = text
	textLabel.TextColor3 = color or P.Cyan
	textLabel.Font = Enum.Font.GothamBold
	textLabel.TextScaled = true
	textLabel.TextWrapped = true
	textLabel.Parent = gui
	return board
end

local function frame(model, x, y, z, width, height, color)
	block(model, "FrameTop", x, y + height / 2, z, width + 0.3, 0.22, 0.3, color)
	block(model, "FrameBottom", x, y - height / 2, z, width + 0.3, 0.22, 0.3, color)
	block(model, "FrameLeft", x - width / 2, y, z, 0.22, height, 0.3, color)
	block(model, "FrameRight", x + width / 2, y, z, 0.22, height, 0.3, color)
end

local function vent(model, x, y, z, width, rows)
	block(model, "VentBacking", x, y, z, width + 0.3, rows * 0.25 + 0.2, 0.16, P.Ink)
	for row = 1, rows do
		block(model, "VentSlat", x, y + (row - (rows + 1) / 2) * 0.25, z - 0.12, width, 0.09, 0.1, P.Steel, METAL)
	end
end

local function bolts(model, x, y, z, width, height)
	for _, dx in ipairs({-1, 1}) do
		for _, dy in ipairs({-1, 1}) do
			ball(model, "Bolt", Vector3.new(x + dx * width / 2, y + dy * height / 2, z), 0.16, P.White, METAL)
		end
	end
end

local function lamp(model, position, color, range, brightness)
	local bulb = ball(model, "StatusLight", position, 0.3, color, NEON)
	bulb.CanCollide = false
	if range then
		local light = Instance.new("PointLight")
		light.Color = color
		light.Range = range
		light.Brightness = brightness or 0.5
		light.Shadows = false
		light.Parent = bulb
	end
	return bulb
end

local function interaction(model, position)
	local root = block(model, "Interaction", position.X, position.Y, position.Z, 1, 1, 1, P.Cyan)
	root.Transparency = 1
	root.CanCollide = false
	root.CanQuery = false
	root.CastShadow = false
	root.PivotOffset = CFrame.new(-position)
	model.PrimaryPart = root
	return root
end

local function statusAnchor(model, position, pedestal)
	local anchor = Instance.new("Attachment")
	anchor.Name = "StatusAnchor"
	anchor.Position = model.PrimaryPart.CFrame:PointToObjectSpace(position)
	anchor.Parent = model.PrimaryPart
	if pedestal then
		block(model, "NetworkPost", position.X, 1.65, position.Z, 0.3, 3.3, 0.3, P.Navy)
		block(model, "NetworkPostFoot", position.X, 0.15, position.Z, 1.6, 0.3, 1.4, P.Concrete)
		block(model, "NodeIdentification", position.X, 2.7, position.Z, 2.5, 0.85, 0.35, P.Navy)
		label(model, "NodeIdentity", "CITY LINK", position.X, 2.7, position.Z - 0.26, 2.1, 0.55, P.White)
		for _, x in ipairs({-0.75, 0, 0.75}) do
			block(model, "NodeBar", position.X + x, 3.28, position.Z - 0.1, 0.35, 0.12, 0.2, P.Cyan, NEON)
		end
	end
	return anchor
end

local function palette(options)
	local faction = Config.Factions[options.Faction or ""]
	local color = options.Color or (faction and faction.Color) or P.Cyan
	local accent = options.Accent or (faction and faction.Accent) or P.Lime
	return color, accent
end

local function keypad(model, x, y, z, color)
	block(model, "KeypadPlate", x, y, z, 1.4, 1.6, 0.2, P.Steel)
	for row = 1, 3 do
		for col = 1, 3 do
			block(model, "Key", x + (col - 2) * 0.38, y + (row - 2) * 0.4, z - 0.15, 0.25, 0.25, 0.12, color)
		end
	end
end

builders.ATM = function(model, options)
	local color, accent = palette(options)
	interaction(model, Vector3.new(0, 3, -2.5))
	block(model, "Footing", 0, 0.2, 0, 5.4, 0.4, 4.4, P.Concrete)
	block(model, "Cabinet", 0, 3.5, 0, 4.6, 6.6, 3.6, color)
	block(model, "InsetFace", 0, 3.6, -1.85, 4, 5.7, 0.2, P.Navy)
	block(model, "TopBumper", 0, 6.8, -0.2, 5.2, 0.45, 4.2, P.White)
	label(model, "BankHeader", "BIT BANK", 0, 6.1, -2, 3.7, 0.65, accent)
	label(model, "CodeScreen", "> CONNECT\n0101 1100\nBITCASH ATM", 0, 4.8, -2.03, 3.2, 1.6, P.Cyan)
	frame(model, 0, 4.8, -2.15, 3.3, 1.7, P.White)
	keypad(model, -0.9, 2.8, -2.1, P.White)
	block(model, "CardSlot", 1, 3.35, -2.15, 1, 0.19, 0.25, P.Ink)
	block(model, "CardGuide", 1, 3.55, -2.19, 1, 0.08, 0.12, accent, NEON)
	block(model, "CashSlot", 0.9, 2.5, -2.15, 1.2, 0.45, 0.3, P.Ink)
	block(model, "CashTray", 0.9, 2.2, -2.4, 1.4, 0.12, 0.7, P.Steel)
	vent(model, 0, 1, -1.94, 3.1, 4)
	lamp(model, Vector3.new(1.7, 5.95, -2.15), accent)
	bolts(model, 0, 3.6, -2.12, 3.7, 5.1)
end

builders.Camera = function(model, options)
	local color, accent = palette(options)
	interaction(model, Vector3.new(0, 3, -1))
	cylinder(model, "Base", Vector3.new(0, 0.25, 0), 2.5, 0.5, P.Concrete)
	block(model, "Pole", 0, 4.5, 0, 0.5, 9, 0.5, P.Steel, METAL)
	for y = 1, 7, 3 do
		block(model, "PoleBand", 0, y, 0, 0.65, 0.15, 0.65, color)
	end
	block(model, "Arm", 0, 8.4, -1.1, 0.45, 0.45, 2.5, P.Steel)
	ball(model, "Swivel", Vector3.new(0, 8.4, -2.2), 0.9, P.Ink)
	block(model, "CameraShell", 0, 8.8, -3, 1.9, 1.5, 2.5, P.White)
	block(model, "CameraRoof", 0, 9.6, -3.1, 2.2, 0.18, 2.9, color)
	block(model, "CameraFace", 0, 8.8, -4.3, 1.6, 1.2, 0.15, P.Navy)
	cylinder(model, "LensRim", Vector3.new(0, 8.8, -4.45), 0.9, 0.25, color, CFrame.Angles(0, math.pi / 2, 0))
	cylinder(model, "Lens", Vector3.new(0, 8.8, -4.61), 0.6, 0.12, P.Cyan, CFrame.Angles(0, math.pi / 2, 0), NEON)
	lamp(model, Vector3.new(0.62, 9.05, -4.5), P.Red)
	block(model, "ServicePanel", 0, 3.2, -0.5, 1.8, 2.5, 0.7, color)
	label(model, "ServiceScreen", "CAM 04\nONLINE", 0, 3.5, -0.9, 1.5, 0.95, accent)
	vent(model, 0, 2.5, -0.9, 1.3, 3)
	bolts(model, 0, 3.2, -1, 1.55, 2.2)
	rod(model, "Antenna", Vector3.new(0.8, 9.2, -2.2), Vector3.new(1.1, 10.9, -2.2), 0.1, P.Steel)
end

builders.TrafficLight = function(model, options)
	local color = palette(options)
	interaction(model, Vector3.new(0, 3, -0.7))
	block(model, "Footing", 0, 0.3, 0, 2.4, 0.6, 2.4, P.Concrete)
	block(model, "Pole", 0, 5.8, 0, 0.5, 11, 0.5, P.Steel)
	block(model, "SignalArm", 2.7, 11, 0, 5.8, 0.45, 0.45, P.Steel)
	block(model, "SignalHousing", 5.2, 9.4, -0.4, 1.9, 4.8, 1.4, P.Yellow)
	block(model, "SignalFace", 5.2, 9.4, -1.15, 1.5, 4.35, 0.18, P.Ink)
	for index, lampColor in ipairs({P.Red, P.Yellow, P.Lime}) do
		local y = 11.0 - index * 0.9
		local names = {"RedLamp", "AmberLamp", "GreenLamp"}
		local signal = cylinder(model, names[index], Vector3.new(5.2, y, -1.35), 1.05, 0.18, lampColor, CFrame.Angles(0, math.pi / 2, 0), NEON)
		signal:SetAttribute("SignalIndex", index)
		signal:SetAttribute("LightRole", names[index])
		block(model, "RainHood", 5.2, y + 0.55, -1.6, 1.35, 0.13, 0.9, P.Ink)
	end
	block(model, "PedestrianBox", 0, 4.8, -0.6, 1.5, 2, 0.6, P.Navy)
	label(model, "WalkScreen", "WALK\n//", 0, 4.8, -0.96, 1.3, 1.8, P.Lime)
	block(model, "ControlBox", 0, 2.5, -0.5, 1.7, 2.1, 0.6, color)
	label(model, "ControlScreen", "CITY\nLINK", 0, 2.7, -0.86, 1.35, 1, P.White)
	for y = 1.9, 2.1, 0.2 do
		block(model, "ControlLine", 0, y, -0.85, 1, 0.08, 0.1, P.Ink)
	end
	bolts(model, 0, 2.5, -0.9, 1.5, 1.8)
	lamp(model, Vector3.new(0.55, 3.2, -0.9), P.Cyan)
end

builders.PowerBox = function(model, options)
	local color, accent = palette(options)
	interaction(model, Vector3.new(0, 2.5, -1.7))
	block(model, "Foundation", 0, 0.2, 0, 4.3, 0.4, 3, P.Concrete)
	block(model, "Cabinet", 0, 2.6, 0, 3.8, 4.8, 2.4, color)
	block(model, "Door", 0, 2.6, -1.26, 3.35, 4.2, 0.14, P.Navy)
	frame(model, 0, 2.6, -1.4, 3.4, 4.2, P.White)
	label(model, "WarningSign", "HIGH\nVOLTAGE", -0.2, 3.65, -1.43, 2.35, 1.1, P.Yellow)
	block(model, "Handle", 1.1, 2.6, -1.5, 0.17, 0.7, 0.2, P.White)
	vent(model, 0, 1.5, -1.42, 2.6, 5)
	for index = 1, 3 do
		local x = (index - 2) * 0.9
		cylinder(model, "FuseBase", Vector3.new(x, 5.1, 0), 0.7, 0.25, P.Ink)
		cylinder(model, "Insulator", Vector3.new(x, 5.5, 0), 0.45, 0.7, accent)
		ball(model, "FuseCap", Vector3.new(x, 5.9, 0), 0.4, P.Steel, METAL)
	end
	rod(model, "Cable", Vector3.new(-1.9, 3.8, 0), Vector3.new(-2.5, 0.3, 0), 0.2, P.Ink)
	lamp(model, Vector3.new(0.8, 4.1, -1.5), P.Lime)
	local spark = block(model, "SparkOrigin", 0, 5.8, 0, 0.3, 0.3, 0.3, accent, NEON)
	spark.CanCollide = false
	bolts(model, 0, 2.6, -1.5, 3.1, 3.9)
end

builders.Billboard = function(model, options)
	local color, accent = palette(options)
	interaction(model, Vector3.new(0, 3, -0.5))
	for _, x in ipairs({-4, 4}) do
		block(model, "Foundation", x, 0.25, 0, 3, 0.5, 3, P.Concrete)
		block(model, "Support", x, 6.8, 0, 0.65, 13.1, 0.65, P.Steel)
		block(model, "SupportBrace", x, 10, 0.2, 1, 0.4, 1.4, color)
	end
	block(model, "SignBody", 0, 11.5, 0, 18, 8, 1.3, color)
	label(model, "BillboardScreen", options.Text or "THE CITY\nIS YOUR NETWORK.", 0, 11.5, -0.75, 16.8, 6.8, P.White, P.Navy)
	frame(model, 0, 11.5, -0.9, 17.2, 7.2, accent)
	for _, x in ipairs({-6, 0, 6}) do
		block(model, "LightArm", x, 16, -1, 0.18, 0.18, 2.5, P.Steel)
		block(model, "SignLamp", x, 15.9, -2.2, 1.8, 0.25, 0.7, P.White, NEON)
	end
	block(model, "Controller", 0, 2.8, 0, 2.5, 3.8, 1.3, P.Navy)
	label(model, "ControlScreen", "AD SERVER\n0101", 0, 3.4, -0.72, 2, 1.7, P.Cyan)
	keypad(model, 0, 1.9, -0.75, P.Steel)
	for y = 1.5, 9.5, 1.6 do
		block(model, "LadderRung", 4.1, y, 0.6, 1.4, 0.16, 0.2, P.White)
	end
	rod(model, "CrossBrace", Vector3.new(-4, 1, 0.3), Vector3.new(4, 7, 0.3), 0.25, P.Steel)
end

local function storefront(model, options, title, color, width, depth, height)
	local accent = options.Accent or P.Yellow
	interaction(model, Vector3.new(0, 3, -depth / 2 - 1.8))
	statusAnchor(model, Vector3.new(-width / 2 - 1.8, 4.5, -depth / 2 - 2), true)
	block(model, "Foundation", 0, 0.35, 0, width + 2, 0.7, depth + 2, P.Concrete)
	block(model, "Building", 0, height / 2 + 0.7, 0, width, height, depth, color)
	block(model, "LowerTrim", 0, 1.1, -depth / 2 - 0.08, width, 0.65, 0.2, P.White)
	block(model, "RoofLip", 0, height + 0.85, 0, width + 1.4, 0.7, depth + 1.4, P.Navy)
	block(model, "RoofInset", 0, height + 1.2, 0, width - 1.2, 0.1, depth - 1.2, P.Steel)
	label(model, "ShopSign", title, 0, height - 0.9, -depth / 2 - 0.3, width - 1.5, 2.1, P.White, P.Navy)
	frame(model, 0, height - 0.9, -depth / 2 - 0.45, width - 1.3, 2.3, accent)
	block(model, "DoorGlass", 0, 4.1, -depth / 2 - 0.15, 3.5, 6, 0.22, P.Glass:Lerp(P.Navy, 0.12), GLASS)
	frame(model, 0, 4.1, -depth / 2 - 0.4, 3.7, 6.1, P.White)
	block(model, "DoorHandle", 1.1, 4, -depth / 2 - 0.6, 0.16, 1.3, 0.25, accent)
	for _, side in ipairs({-1, 1}) do
		local x = side * width * 0.32
		block(model, "StoreWindow", x, 4.3, -depth / 2 - 0.15, width * 0.24, 5.8, 0.18, P.Glass:Lerp(P.White, side == -1 and 0.12 or 0.04), GLASS)
		frame(model, x, 4.3, -depth / 2 - 0.4, width * 0.24, 5.8, P.White)
		block(model, "WindowLight", x, 6.7, -depth / 2 - 0.3, width * 0.22, 0.2, 0.22, accent, NEON)
		block(model, "SideStripe", side * (width / 2 + 0.08), 1.1, 0, 0.16, 0.5, depth, accent)
		for _, z in ipairs({-depth * 0.23, depth * 0.23}) do
			block(model, "SideWindow", side * (width / 2 + 0.16), 4.8, z, 0.18, 4, 3.8, P.Glass:Lerp(P.Navy, side == -1 and 0.13 or 0.04), GLASS)
			block(model, "SideWindowTop", side * (width / 2 + 0.26), 6.9, z, 0.25, 0.2, 4.2, P.White)
			block(model, "SideWindowSill", side * (width / 2 + 0.26), 2.7, z, 0.4, 0.3, 4.4, P.White)
			block(model, "SideWindowDivider", side * (width / 2 + 0.26), 4.8, z, 0.25, 4.1, 0.16, P.White)
		end
	end
	block(model, "RoofAC", width / 3, height + 2, depth / 4, 3.4, 1.6, 2.6, P.White)
	vent(model, width / 3, height + 2, depth / 4 - 1.35, 2.8, 4)
	cylinder(model, "VentStack", Vector3.new(-width / 3, height + 2, depth / 4), 1, 1.7, P.Steel)
	cylinder(model, "VentCap", Vector3.new(-width / 3, height + 2.9, depth / 4), 1.7, 0.18, P.White)
	rod(model, "Antenna", Vector3.new(-width / 3, height + 1.3, 0), Vector3.new(-width / 3, height + 6, 0), 0.12, P.Steel)
	block(model, "AntennaCrossbar", -width / 3, height + 4.7, 0, 2.7, 0.12, 0.12, P.White)
	label(model, "DoorStatus", "OPEN", 0, 7.5, -depth / 2 - 0.5, 2.3, 0.65, P.Lime)
end

builders.Shop = function(model, options)
	local color = options.Color or Color3.fromRGB(247, 107, 83)
	storefront(model, options, options.Text or "BYTE MART 24/7", color, 20, 16, 11)
	for index = 1, 8 do
		block(model, "AwningStripe", -8.75 + (index - 1) * 2.5, 8.4, -9.2, 2.5, 0.4, 3, index % 2 == 0 and P.White or P.Red)
	end
	block(model, "ParcelBox", -8, 1.5, -10, 2.5, 2.5, 2.1, P.Yellow)
	label(model, "ParcelLabel", "BYTE\nPOST", -8, 1.6, -11.1, 2, 1.6, P.Navy, P.Yellow)
	for _, x in ipairs({5.5, 7.8}) do
		block(model, "WindowGoods", x, 2.3, -8.3, 1.1, 1.5, 0.4, P.Lime)
	end
end

builders.Cafe = function(model, options)
	storefront(model, options, options.Text or "CAFFEINE & CODE", options.Color or Color3.fromRGB(195, 117, 255), 22, 17, 12)
	for _, x in ipairs({-8, 8}) do
		cylinder(model, "TableTop", Vector3.new(x, 2.4, -12), 3.3, 0.22, P.Yellow)
		cylinder(model, "TableLeg", Vector3.new(x, 1.2, -12), 0.3, 2.4, P.Navy)
		cylinder(model, "TableFoot", Vector3.new(x, 0.2, -12), 1.7, 0.2, P.Navy)
		cylinder(model, "CoffeeCup", Vector3.new(x, 2.9, -12), 0.6, 0.7, P.White)
		cylinder(model, "Coffee", Vector3.new(x, 3.26, -12), 0.5, 0.05, Color3.fromRGB(86, 43, 39))
		block(model, "BenchSeat", x, 1.5, -14.8, 3.2, 0.35, 1.1, P.White)
		for _, dx in ipairs({-1.1, 1.1}) do
			block(model, "BenchFoot", x + dx, 0.8, -14.8, 0.23, 1.4, 0.8, P.Navy)
		end
	end
	label(model, "MenuBoard", "COFFEE\nCODE\nREPEAT", -13, 2.5, -9.1, 2.9, 4.7, P.White, P.Navy)
	block(model, "MenuFoot", -13, 0.2, -9, 3.4, 0.3, 2.5, P.Navy)
	ball(model, "RoofCoffeeBean", Vector3.new(0, 15.4, 0), 4, P.Yellow)
	block(model, "BeanMark", 0, 15.4, -2, 0.35, 2.6, 0.15, P.Navy)
end

builders.Telecom = function(model, options)
	storefront(model, options, options.Text or "PULSE / CONNECT", options.Color or P.Blue, 22, 18, 15)
	for _, x in ipairs({-6, 6}) do
		block(model, "FiberFin", x, 18, 3, 0.5, 5, 4, P.White)
		block(model, "FiberLight", x, 19, 0.9, 0.35, 3.5, 0.12, P.Cyan, NEON)
	end
	for index = 1, 4 do
		block(model, "SignalBar", -2.5 + index, 17 + index / 2, -3, 0.6, index, 0.7, P.Lime, NEON)
	end
	label(model, "SpeedWindow", "100 GBPS\nZERO LIMITS", 6.6, 4.4, -9.5, 4.7, 4, P.White, P.Blue)
	block(model, "FiberHub", -12, 2, 1, 2, 4, 2, P.Navy)
	vent(model, -12, 2.2, -0.05, 1.5, 6)
end

builders.Bank = function(model, options)
	local color, accent = palette(options)
	local tier = math.clamp(tonumber(options.Tier) or 1, 1, 3)
	local height = 25 + tier * 8
	interaction(model, Vector3.new(0, 3, -17))
	statusAnchor(model, Vector3.new(-18.5, 4.5, -17), true)
	block(model, "Foundation", 0, 0.45, 0, 34, 0.9, 30, P.Concrete)
	block(model, "BankCore", 0, height / 2 + 0.9, 1, 28, height, 24, P.Navy)
	for _, x in ipairs({-14, 14}) do
		block(model, "CornerTower", x, height / 2 + 0.9, 1, 2, height, 25, color)
		block(model, "CornerNeon", x, height / 2 + 0.9, -11.65, 0.35, height - 2, 0.3, accent, NEON)
	end
	for _, side in ipairs({-1, 1}) do
		for _, z in ipairs({-5.3, 5.3}) do
			block(model, "BankSideGlass", side * 15.12, height / 2 + 1, z, 0.18, height - 6, 7.8, P.Glass, GLASS)
		end
		for floor = 1, math.floor(height / 6) do
			block(model, "BankSideMullion", side * 15.28, 4 + floor * 5, 0, 0.25, 0.2, 23.5, P.White)
		end
	end
	for row = 1, math.floor(height / 6) do
		local y = 4 + row * 5
		for column = 1, 5 do
			local x = (column - 3) * 4.9
			local windowColor = (row + column) % 4 == 0 and P.WindowWarm or P.Glass:Lerp(P.White, row % 3 * 0.045)
			block(model, "BankWindow", x, y, -11.2, 3.5, 3.4, 0.25, windowColor, GLASS)
		end
		block(model, "FloorBelt", 0, y + 2.2, -11.3, 28, 0.23, 0.5, P.Steel)
	end
	block(model, "Canopy", 0, 8, -14, 32, 0.7, 7, color)
	label(model, "BankSign", options.Text or "BIT CAPITAL", 0, 10.3, -17.6, 22, 2.6, P.White, P.Navy)
	for _, x in ipairs({-11, -6, 6, 11}) do
		cylinder(model, "EntranceColumn", Vector3.new(x, 4, -14), 1.1, 7, P.White)
		cylinder(model, "ColumnBase", Vector3.new(x, 0.8, -14), 1.7, 0.5, accent)
	end
	block(model, "LobbyDoor", 0, 3.8, -11.3, 7, 6, 0.2, P.Glass, GLASS)
	block(model, "DoorDivider", 0, 3.8, -11.5, 0.2, 6, 0.2, P.White)
	for _, x in ipairs({-1, 1}) do
		block(model, "DoorHandle", x, 3.5, -11.7, 0.13, 1.6, 0.3, accent)
	end
	block(model, "RoofRim", 0, height + 1, 1, 31, 0.8, 27, P.White)
	block(model, "RoofMachine", 0, height + 3, 2, 9, 4, 7, color)
	vent(model, 0, height + 3, -1.6, 7, 7)
	rod(model, "Spire", Vector3.new(0, height + 5, 2), Vector3.new(0, height + 14, 2), 0.4, P.White)
	ball(model, "Beacon", Vector3.new(0, height + 14, 2), 1.4, accent, NEON)
end

builders.Tower = function(model, options)
	local color, accent = palette(options)
	interaction(model, Vector3.new(0, 3, -5))
	statusAnchor(model, Vector3.new(-5, 4.5, -5), true)
	block(model, "TowerSlab", 0, 0.4, 0, 13, 0.8, 13, P.Concrete)
	for _, x in ipairs({-4, 4}) do
		for _, z in ipairs({-4, 4}) do
			rod(model, "TowerLeg", Vector3.new(x, 0.8, z), Vector3.new(x * 0.35, 29, z * 0.35), 0.65, P.White)
		end
	end
	for level = 1, 5 do
		local y = level * 5
		local width = 8 - level
		block(model, "Platform", 0, y, 0, width, 0.25, width, color)
		rod(model, "TowerBrace", Vector3.new(-width / 2, y - 4, -width / 2), Vector3.new(width / 2, y, -width / 2), 0.25, P.Steel)
		rod(model, "TowerBrace", Vector3.new(width / 2, y - 4, width / 2), Vector3.new(-width / 2, y, width / 2), 0.25, P.Steel)
	end
	for index = 1, 3 do
		local angle = index * math.pi * 2 / 3
		local cf = CFrame.new(math.cos(angle) * 2.5, 28, math.sin(angle) * 2.5) * CFrame.Angles(0, -angle + math.pi / 2, 0)
		part(model, "AntennaPanel", Vector3.new(1.5, 7, 0.8), cf, P.White)
		part(model, "PanelNeon", Vector3.new(0.5, 5.7, 0.12), cf * CFrame.new(0, 0, -0.47), accent, NEON)
	end
	rod(model, "Mast", Vector3.new(0, 29, 0), Vector3.new(0, 36, 0), 0.3, P.Steel)
	ball(model, "Beacon", Vector3.new(0, 36, 0), 1, P.Red, NEON)
	block(model, "ControlCabinet", 0, 2.6, -4, 4, 4.5, 2, color)
	label(model, "TowerScreen", "5G UPLINK\nCONNECTED", 0, 3.2, -5.1, 3.4, 1.8, P.White)
	vent(model, 0, 1.6, -5.1, 3, 4)
	for _, x in ipairs({-4.4, 4.4}) do
		block(model, "PowerCase", x, 1.5, 0, 2, 2.4, 3, P.Navy)
		lamp(model, Vector3.new(x, 2, -1.6), accent)
	end
end

builders.Conveyor = function(model, options)
	local color, accent = palette(options)
	interaction(model, Vector3.new(0, 2, -3))
	block(model, "Belt", 0, 1.35, 0, 12, 0.6, 4.5, P.Ink)
	for _, z in ipairs({-2.6, 2.6}) do
		block(model, "ConveyorRail", 0, 1.8, z, 12.8, 1.2, 0.5, color)
		block(model, "GuideLight", 0, 2.45, z, 12, 0.12, 0.18, accent, NEON)
		for _, x in ipairs({-4.8, 0, 4.8}) do
			block(model, "ConveyorLeg", x, 0.6, z, 0.65, 1.2, 0.65, P.Steel)
		end
	end
	for index = 1, 11 do
		block(model, "BeltSlat", -6 + index, 1.68, 0, 0.16, 0.07, 4.4, P.Steel)
	end
	for _, x in ipairs({-6, 6}) do
		cylinder(model, "Roller", Vector3.new(x, 1.3, 0), 1.2, 4.5, P.White, CFrame.Angles(0, math.pi / 2, 0), METAL)
	end
	label(model, "ConveyorSign", "DATA FLOW >>>", 0, 1.1, -2.9, 6, 0.8, accent)
end

builders.Dropper = function(model, options)
	local color, accent = palette(options)
	interaction(model, Vector3.new(0, 3, -3))
	block(model, "MachineFoot", 0, 0.3, 0, 6.5, 0.6, 6, P.Steel)
	for _, x in ipairs({-2.5, 2.5}) do
		block(model, "DropperLeg", x, 3.3, 0, 0.65, 6, 4.5, color)
		block(model, "LegStripe", x, 3.4, -2.3, 0.4, 4.7, 0.12, accent, NEON)
	end
	block(model, "DataChamber", 0, 6.8, 0, 6.1, 3.2, 5, P.Navy)
	block(model, "TopCap", 0, 8.5, 0, 6.5, 0.3, 5.3, color)
	label(model, "MachineDisplay", "PACKET\nGENERATOR", 0, 6.9, -2.6, 4.8, 1.8, accent)
	frame(model, 0, 6.9, -2.7, 5, 2, P.White)
	block(model, "Nozzle", 0, 4.7, 0, 2.4, 1.3, 2.4, P.Steel)
	local output = block(model, "DataOutput", 0, 3.9, 0, 1.6, 0.15, 1.6, accent, NEON)
	output.CanCollide = false
	for _, x in ipairs({-1.7, 0, 1.7}) do
		cylinder(model, "TopTank", Vector3.new(x, 9.4, 0), 0.9, 1.7, P.White)
		cylinder(model, "TankBand", Vector3.new(x, 9.6, 0), 1.05, 0.25, color)
		lamp(model, Vector3.new(x, 10.4, 0), accent)
	end
	vent(model, 0, 7.2, 2.6, 4, 4)
	bolts(model, 0, 6.9, -2.8, 5.5, 2.4)
end

builders.Upgrader = function(model, options)
	local color, accent = palette(options)
	interaction(model, Vector3.new(0, 3, -3.5))
	for _, x in ipairs({-4, 4}) do
		block(model, "Footing", x, 0.3, 0, 2.2, 0.6, 5, P.Steel)
		block(model, "LaserColumn", x, 4, 0, 1.3, 7.4, 3.2, color)
		block(model, "EnergyStrip", x, 4, -1.7, 0.5, 5.8, 0.15, accent, NEON)
		for y = 2, 6, 2 do
			cylinder(model, "Emitter", Vector3.new(x, y, 0), 0.7, 0.5, P.White, CFrame.new())
			ball(model, "Lens", Vector3.new(x * 0.88, y, 0), 0.4, P.Cyan, NEON)
		end
	end
	block(model, "Crossbar", 0, 7.9, 0, 9.5, 1.4, 3.5, P.Navy)
	label(model, "UpgradeLabel", "DATA BOOST x2", 0, 7.9, -1.83, 7, 1, accent)
	local gate = block(model, "UpgradeGate", 0, 4, 0, 6.7, 6, 0.15, accent, NEON)
	gate.Transparency = 0.86
	gate.CanCollide = false
	for y = 2, 6, 2 do
		local beam = block(model, "LaserLine", 0, y, 0, 7, 0.08, 0.08, accent, NEON)
		beam.CanCollide = false
	end
	bolts(model, 0, 7.9, -1.9, 8.6, 0.8)
end

local function serverRack(model, options, height, width)
	local color, accent = palette(options)
	interaction(model, Vector3.new(0, 3, -2.6))
	block(model, "ServerFoot", 0, 0.25, 0, width + 0.5, 0.5, 4.5, P.Steel)
	block(model, "RackBody", 0, height / 2 + 0.5, 0, width, height, 4, P.Navy)
	for _, x in ipairs({-width / 2, width / 2}) do
		block(model, "RackRail", x, height / 2 + 0.5, -2.1, 0.25, height, 0.25, color)
	end
	for index = 1, math.floor(height / 1.1) do
		local y = 0.65 + index * 1.02
		block(model, "ServerBlade", 0, y, -2.1, width - 0.6, 0.83, 0.28, P.Steel)
		block(model, "DiskSlot", -width * 0.13, y, -2.28, width * 0.35, 0.35, 0.1, P.Ink)
		lamp(model, Vector3.new(width * 0.28, y + 0.12, -2.35), index % 3 == 0 and P.Cyan or accent)
		lamp(model, Vector3.new(width * 0.38, y + 0.12, -2.35), P.Yellow)
	end
	block(model, "RackTop", 0, height + 0.65, 0, width + 0.5, 0.3, 4.4, color)
	for _, z in ipairs({-0.9, 0.9}) do
		cylinder(model, "CoolingFan", Vector3.new(0, height + 0.85, z), 1.25, 0.14, P.Ink)
		block(model, "FanBlade", 0, height + 0.95, z, 1.1, 0.08, 0.12, P.White)
	end
	label(model, "ServerLabel", options.Text or "SECURE NODE", 0, height + 1.4, -2.2, width, 0.9, accent)
end

builders.Server = function(model, options)
	serverRack(model, options, 8, 4.8)
end

builders.Cooling = function(model, options)
	local color, accent = palette(options)
	interaction(model, Vector3.new(0, 3, -3))
	block(model, "CoolingBase", 0, 0.3, 0, 7, 0.6, 5.5, P.Steel)
	block(model, "CoolingCase", 0, 3.8, 0, 6.4, 7, 4.8, P.White)
	for _, x in ipairs({-1.6, 1.6}) do
		for _, y in ipairs({2.2, 5.1}) do
			cylinder(model, "FanFrame", Vector3.new(x, y, -2.5), 2.5, 0.2, P.Navy, CFrame.Angles(0, math.pi / 2, 0))
			for angle = 0, 2 do
				part(model, "FanBlade", Vector3.new(0.3, 2, 0.14), CFrame.new(x, y, -2.65) * CFrame.Angles(0, 0, angle * math.pi / 3), color)
			end
			ball(model, "FanHub", Vector3.new(x, y, -2.8), 0.4, accent, NEON)
		end
	end
	block(model, "TopTrim", 0, 7.5, 0, 6.8, 0.35, 5.3, color)
	label(model, "TempDisplay", "COOLANT\n-18 C", 0, 8.3, -2.4, 4, 1.2, P.Cyan)
	for _, x in ipairs({-3.6, 3.6}) do
		cylinder(model, "CoolingPipe", Vector3.new(x, 3.5, 0), 0.5, 6, P.Cyan)
		cylinder(model, "PipeCollar", Vector3.new(x, 1.1, 0), 0.85, 0.25, P.Steel)
		block(model, "OverclockVent", x * 0.92, 6.4, -2.55, 0.45, 1.1, 0.2, accent)
		block(model, "OverclockVent", x * 0.92, 1.4, -2.55, 0.45, 1.1, 0.2, accent)
	end
end

builders.AICluster = function(model, options)
	local color, accent = palette(options)
	interaction(model, Vector3.new(0, 3, -4.5))
	block(model, "ClusterPlatform", 0, 0.3, 0, 10, 0.6, 8, P.Steel)
	for _, x in ipairs({-3.3, 3.3}) do
		block(model, "ComputeColumn", x, 4, 0, 2.4, 7.5, 5.8, P.Navy)
		for y = 1.5, 6.5, 1 do
			block(model, "ComputeBlade", x, y, -3, 2, 0.6, 0.18, color)
			lamp(model, Vector3.new(x + 0.65, y, -3.2), accent)
		end
	end
	cylinder(model, "BrainPedestal", Vector3.new(0, 2, 0), 3, 3, P.White)
	ball(model, "AIBrain", Vector3.new(0, 5.3, 0), 3.2, color, SMOOTH)
	for index = 1, 6 do
		local angle = index * math.pi / 3
		ball(model, "NeuralNode", Vector3.new(math.cos(angle) * 2.2, 5.3, math.sin(angle) * 2.2), 0.55, accent, NEON)
	end
	label(model, "ClusterDisplay", "NEURAL ARRAY\nLEARNING: 100%", 0, 1.8, -4.1, 6, 1.5, P.Cyan)
	block(model, "Crosslink", 0, 7.7, 0, 9.5, 0.3, 1.3, color)
end

builders.QuantumCore = function(model, options)
	local color = palette(options)
	interaction(model, Vector3.new(0, 3, -5))
	cylinder(model, "CoreBase", Vector3.new(0, 0.5, 0), 9, 1, P.Navy)
	cylinder(model, "CoreLight", Vector3.new(0, 1.1, 0), 8, 0.18, color, nil, NEON)
	ball(model, "QuantumSphere", Vector3.new(0, 6, 0), 4.5, color, SMOOTH)
	for index = 1, 12 do
		local angle = index * math.pi / 6
		local nextAngle = (index + 1) * math.pi / 6
		rod(model, "ContainmentRing", Vector3.new(math.cos(angle) * 4, 6 + math.sin(angle) * 4, 0), Vector3.new(math.cos(nextAngle) * 4, 6 + math.sin(nextAngle) * 4, 0), 0.35, color, NEON)
	end
	for _, x in ipairs({-3.8, 3.8}) do
		block(model, "ContainmentSupport", x, 3.5, 0, 0.65, 6, 1.2, P.White)
		for y = 2, 5, 1 do
			block(model, "MagnetFin", x, y, 0, 1.1, 0.2, 2.4, P.Steel)
		end
	end
	label(model, "QuantumDisplay", "QUBITS ONLINE\n0 ms", 0, 1.8, -4.5, 6, 1.4, P.White)
end

builders.Satellite = function(model, options)
	local color, accent = palette(options)
	interaction(model, Vector3.new(0, 3, -4))
	block(model, "SatelliteFoot", 0, 0.4, 0, 8, 0.8, 7, P.Navy)
	block(model, "SatelliteMast", 0, 3.1, 0, 1.1, 5.5, 1.1, P.Steel)
	ball(model, "DishJoint", Vector3.new(0, 5.5, 0), 2, color)
	local dishCenter = Vector3.new(0, 7.4, 0)
	local rotor = Instance.new("Model")
	rotor.Name = "DishRotor"
	rotor.Parent = model
	local pivot = ball(rotor, "DishPivot", dishCenter, 1.2, P.Steel)
	rotor.PrimaryPart = pivot
	for index = 1, 12 do
		local angle = index * math.pi / 6
		local cf = CFrame.new(dishCenter) * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, -2.3) * CFrame.Angles(math.rad(-24), 0, 0)
		part(rotor, "DishPanel", Vector3.new(1.5, 0.25, 4.8), cf, index % 2 == 0 and P.White or color)
		rod(rotor, "DishRib", dishCenter, Vector3.new(math.sin(angle) * 4.2, 8.5, math.cos(angle) * 4.2), 0.16, P.Navy)
	end
	rod(rotor, "FeedArm", Vector3.new(0, 7.4, 0), Vector3.new(0, 11.5, 0), 0.3, P.Steel)
	ball(rotor, "Receiver", Vector3.new(0, 11.6, 0), 1.2, accent, NEON)
	local beamPart = cylinder(model, "OrbitalBeam", Vector3.new(0, 24.6, 0), 0.85, 26, accent, nil, NEON)
	beamPart.Transparency = 0.55
	beamPart.CanCollide = false
	beamPart.CanQuery = false
	beamPart.CanTouch = false
	beamPart.CastShadow = false
	label(model, "SatelliteDisplay", "ORBITAL LINK\nSIGNAL 100%", 0, 2, -3.6, 5.5, 1.5, accent)
end

builders.OrbitalLaser = function(model, options)
	local color, accent = palette(options)
	interaction(model, Vector3.new(0, 3, -5))
	cylinder(model, "TurretBase", Vector3.new(0, 0.6, 0), 9, 1.2, P.Navy)
	cylinder(model, "TurretRing", Vector3.new(0, 1.4, 0), 7.5, 0.4, color)
	for _, x in ipairs({-2.5, 2.5}) do
		block(model, "BarrelArm", x, 4.4, 0, 1.2, 5.5, 3.6, P.White)
		cylinder(model, "ArmPivot", Vector3.new(x, 5.6, 0), 2.4, 0.3, accent, CFrame.new(), NEON)
	end
	for index = 1, 5 do
		cylinder(model, "LaserBarrel", Vector3.new(0, 4.8 + index, -index * 0.35), 3.1 - index * 0.22, 1, index % 2 == 0 and P.Navy or color)
	end
	ball(model, "LaserCore", Vector3.new(0, 10.2, -1.8), 1.7, accent, NEON)
	for index = 1, 8 do
		local angle = index * math.pi / 4
		block(model, "HeatFin", math.cos(angle) * 3.4, 2.5, math.sin(angle) * 3.4, 0.6, 2, 0.6, color)
	end
	label(model, "LaserDisplay", "ORBITAL ARRAY\nCHARGED", 0, 1.8, -4.5, 6, 1.3, P.White)
end

builders.Supercomputer = function(model, options)
	local color, accent = palette(options)
	interaction(model, Vector3.new(0, 3, -4))
	block(model, "SupercomputerFoot", 0, 0.4, 0, 12, 0.8, 7, P.Navy)
	for column = 1, 4 do
		local x = (column - 2.5) * 2.7
		block(model, "ComputeTower", x, 5.6, 0, 2.4, 10.5, 5.5, color)
		for row = 1, 7 do
			local y = row * 1.2
			block(model, "ProcessingBlade", x, y, -2.85, 2.05, 0.9, 0.2, P.Navy)
			block(model, "ActivityBar", x, y, -3, 1.45, 0.13, 0.12, row % 2 == 0 and accent or P.Cyan, NEON)
		end
	end
	block(model, "ClusterCrown", 0, 11, 0, 12, 0.7, 6.2, P.White)
	label(model, "SupercomputerDisplay", "CITY-SCALE INTELLIGENCE", 0, 10.5, -3.2, 10, 1.2, accent)
	for _, x in ipairs({-4, 0, 4}) do
		cylinder(model, "CoolingTower", Vector3.new(x, 12.5, 1), 1.5, 2.5, P.Steel)
		cylinder(model, "CoolingHalo", Vector3.new(x, 13.7, 1), 1.9, 0.2, accent, nil, NEON)
		block(model, "OverclockVent", x, 12.5, -0.05, 1.0, 1.4, 0.22, accent)
	end
	local rotor = Instance.new("Model")
	rotor.Name = "DishRotor"
	rotor.Parent = model
	local rotorPivot = cylinder(rotor, "UplinkPivot", Vector3.new(0, 14.3, 1), 1.1, 0.4, P.Navy)
	rotor.PrimaryPart = rotorPivot
	for index = 1, 6 do
		local angle = index * math.pi / 3
		local cf = CFrame.new(0, 14.9, 1) * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, -1.5) * CFrame.Angles(math.rad(-22), 0, 0)
		part(rotor, "UplinkFin", Vector3.new(0.85, 0.18, 2.6), cf, index % 2 == 0 and P.White or color)
	end
	local beamPart = cylinder(model, "OrbitalBeam", Vector3.new(0, 27.5, 1), 0.7, 24, accent, nil, NEON)
	beamPart.Transparency = 0.65
	beamPart.CanCollide = false
	beamPart.CanQuery = false
	beamPart.CanTouch = false
	beamPart.CastShadow = false
end

builders.VendorKiosk = function(model, options)
	local color, accent = palette(options)
	local root = interaction(model, Vector3.new(0, 3, -5))
	root.Name = "VendorInteraction"
	block(model, "KioskPlinth", 0, 0.35, 0, 12, 0.7, 8, P.Navy)
	block(model, "KioskCounter", 0, 2.1, -1.6, 9.6, 2.8, 3.2, P.Ink)
	block(model, "KioskTop", 0, 3.6, -1.8, 10.2, 0.28, 3.6, P.Steel)
	block(model, "KioskBackWall", 0, 4.6, 2.3, 10.4, 7.8, 1.4, P.Navy)
	for _, x in ipairs({-5.1, 5.1}) do
		block(model, "KioskPillar", x, 4.7, -2.5, 0.75, 8.2, 0.75, P.Steel)
		block(model, "KioskNeonEdge", x, 4.7, -2.95, 0.18, 7.6, 0.18, accent, NEON)
		block(model, "KioskSidePanel", x, 4.4, 0, 0.3, 6.8, 4.4, P.Ink)
	end
	block(model, "KioskCanopy", 0, 8.9, -0.4, 11.8, 0.7, 7.8, P.Navy)
	block(model, "KioskCanopyTrim", 0, 8.5, -4.3, 11.8, 0.22, 0.24, color, NEON)
	block(model, "KioskCanopyGlow", 0, 8.45, -1.2, 9.8, 0.12, 4.6, accent, NEON)
	label(model, "VendorHeader", options.Text or "BLACK MARKET\nTIMED DEALS", 0, 9.8, -4.2, 9.6, 1.8, accent)
	label(model, "VendorScreenLeft", "STIMS & CHIPS\nNO ROBUX", -2.8, 5.4, 1.5, 3.8, 2.2, P.Cyan)
	label(model, "VendorScreenRight", "SALVAGE DEALS\nROTATES 10M", 2.8, 5.4, 1.5, 3.8, 2.2, P.Lime)
	for i = 1, 3 do
		local x = (i - 2) * 2.8
		block(model, "DisplayCrate", x, 4.35, -1.6, 1.6, 1.2, 1.4, i == 2 and color or P.White)
		block(model, "DisplayCrateStripe", x, 4.35, -2.32, 1.2, 0.22, 0.1, accent, NEON)
	end
	for _, x in ipairs({-3.6, 3.6}) do
		block(model, "SupplyBox", x, 1.35, -3.5, 2.1, 1.3, 1.5, P.Steel)
		block(model, "SupplyTrim", x, 1.35, -4.3, 1.5, 0.18, 0.1, color, NEON)
	end
	rod(model, "VendorAntenna", Vector3.new(4.8, 9.2, 1.8), Vector3.new(4.8, 13.4, 1.8), 0.16, P.White)
	ball(model, "VendorBeacon", Vector3.new(4.8, 13.6, 1.8), 0.65, accent, NEON)
	keypad(model, 0, 3.85, -3.3, accent)
end

builders.UploadTerminal = function(model, options)
	local color, accent = palette(options)
	local root = interaction(model, Vector3.new(0, 2.5, -2))
	root.Name = "UploadTerminal"
	cylinder(model, "UploadPad", Vector3.new(0, 0.2, 0), 9, 0.4, P.Navy)
	for index = 1, 12 do
		local angle = index * math.pi / 6
		part(model, "PadSegment", Vector3.new(1.5, 0.12, 0.35), CFrame.new(math.cos(angle) * 4, 0.45, math.sin(angle) * 4) * CFrame.Angles(0, -angle + math.pi / 2, 0), color, NEON)
	end
	block(model, "TerminalStem", 0, 1.8, 1.7, 1.6, 3.2, 1.2, P.White)
	block(model, "TerminalHead", 0, 3.7, 1.7, 4.5, 2.5, 1.3, color)
	label(model, "UploadScreen", "UPLOAD\nRAM > BITCASH", 0, 3.7, 1, 4, 2, P.White)
	frame(model, 0, 3.7, 0.85, 4.1, 2.1, accent)
	for _, x in ipairs({-2.5, 2.5}) do
		block(model, "UploadBeacon", x, 1.1, 2.2, 0.4, 2, 0.4, color, NEON)
		lamp(model, Vector3.new(x, 2.2, 2.2), accent)
	end
	block(model, "TerminalKeyboard", 0, 2.6, 0.7, 3.8, 0.2, 1.4, P.Navy)
	for x = -1.4, 1.4, 0.7 do
		block(model, "TerminalKey", x, 2.75, 0.65, 0.4, 0.06, 0.65, accent)
	end
end

builders.Capsule = function(model, options)
	local color, accent = palette(options)
	interaction(model, Vector3.new(0, 3, -5.3))
	cylinder(model, "CapsulePlinth", Vector3.new(0, 0.5, 0), 10, 1, P.Navy)
	cylinder(model, "CapsuleLight", Vector3.new(0, 1.1, 0), 8.5, 0.25, color, nil, NEON)
	cylinder(model, "LowerCasing", Vector3.new(0, 2, 0), 6.8, 1.7, color)
	local glass = ball(model, "CapsuleGlass", Vector3.new(0, 5.6, 0), 6.5, P.Glass, GLASS)
	glass.Transparency = 0.68
	glass.CanCollide = false
	ball(model, "PrizeCore", Vector3.new(0, 5.6, 0), 2.8, accent, SMOOTH)
	for _, x in ipairs({-0.55, 0.55}) do
		block(model, "PrizeEye", x, 5.8, -1.3, 0.35, 0.45, 0.2, P.Navy)
	end
	cylinder(model, "CapsuleCrown", Vector3.new(0, 9, 0), 6.8, 0.7, P.White)
	ball(model, "CapsuleBeacon", Vector3.new(0, 10.2, 0), 1.6, accent, NEON)
	for index = 1, 6 do
		local angle = index * math.pi / 3
		local x, z = math.cos(angle) * 3.3, math.sin(angle) * 3.3
		block(model, "GlassRib", x, 5.5, z, 0.25, 6.6, 0.25, P.White)
		ball(model, "RibFoot", Vector3.new(x, 2.2, z), 0.5, accent)
	end
	label(model, "CapsuleTitle", options.Text or "DRONE CAPSULE", 0, 2.1, -3.6, 5.8, 1.4, P.White)
	block(model, "CapsuleConsole", 0, 1.7, -4.1, 2.3, 0.5, 1.6, P.Navy)
	cylinder(model, "RollButton", Vector3.new(0, 2.05, -4.2), 1.1, 0.2, accent, nil, NEON)
	bolts(model, 0, 2.1, -3.7, 5.3, 0.9)
end

builders.Portal = function(model, options)
	local color, accent = palette(options)
	interaction(model, Vector3.new(0, 3, -2))
	block(model, "PortalPlinth", 0, 0.35, 0, 16, 0.7, 7, P.Navy)
	for _, x in ipairs({-6, 6}) do
		block(model, "PortalPillar", x, 7, 0, 2.2, 13.3, 3, color)
		block(model, "PortalLight", x, 7.4, -1.6, 0.6, 11, 0.2, accent, NEON)
		block(model, "PillarFoot", x, 1, 0, 3.2, 1, 4, P.White)
		for y = 3, 11, 2 do
			block(model, "PillarDetail", x, y, 1.65, 1.7, 0.4, 0.3, P.Navy)
		end
	end
	block(model, "PortalLintel", 0, 13.6, 0, 14.4, 2, 3.5, color)
	label(model, "PortalTitle", options.Text or "NETWORK GATE", 0, 13.6, -1.85, 12, 1.4, P.White)
	local energy = block(model, "PortalEnergy", 0, 7, 0.3, 9.3, 11.5, 0.14, color, NEON)
	energy.Transparency = 0.91
	energy.CanCollide = false
	for index = 1, 5 do
		local stripe = block(model, "PortalScanline", 0, 1.8 + index * 1.8, 0.1, 9, 0.06, 0.1, accent, NEON)
		stripe.CanCollide = false
	end
	for _, x in ipairs({-3, 0, 3}) do
		block(model, "GateArrow", x, 0.8, -1, 1.2, 0.1, 2, accent, NEON)
	end
end

builders.Tree = function(model, options)
	local color = options.Color or Color3.fromRGB(60, 211, 143)
	interaction(model, Vector3.new(0, 1, 0))
	cylinder(model, "Planter", Vector3.new(0, 0.35, 0), 5.5, 0.7, P.White)
	cylinder(model, "Soil", Vector3.new(0, 0.75, 0), 4.8, 0.12, P.Navy)
	cylinder(model, "Trunk", Vector3.new(0, 3.4, 0), 0.8, 5.7, Color3.fromRGB(131, 86, 85))
	for index = 1, 5 do
		local angle = index * math.pi * 2 / 5
		local tip = Vector3.new(math.cos(angle) * 1.8, 5.8 + index % 2, math.sin(angle) * 1.8)
		rod(model, "Branch", Vector3.new(0, 4, 0), tip, 0.35, Color3.fromRGB(131, 86, 85))
		ball(model, "Foliage", tip + Vector3.new(0, 1.2, 0), 4.2, color:Lerp(P.White, index % 3 * 0.065))
	end
	ball(model, "Crown", Vector3.new(0, 8.5, 0), 4.7, color)
	for index = 1, 3 do
		ball(model, "Fruit", Vector3.new(math.cos(index * 2) * 2.5, 6, math.sin(index * 2) * 2.5), 0.5, P.Yellow)
	end
end

builders.Streetlight = function(model, options)
	local color = options.Color or P.Cyan
	interaction(model, Vector3.new(0, 1, 0))
	cylinder(model, "LampFoot", Vector3.new(0, 0.2, 0), 1.7, 0.4, P.Concrete)
	block(model, "LampPole", 0, 6, 0, 0.38, 11.6, 0.38, P.Navy)
	for y = 1, 3, 1 do
		block(model, "PoleBand", 0, y, 0, 0.5, 0.18, 0.5, color)
	end
	block(model, "LampArm", 1.8, 11.6, 0, 4, 0.3, 0.35, P.Navy)
	rod(model, "LampBrace", Vector3.new(0, 9.5, 0), Vector3.new(2.7, 11.6, 0), 0.18, P.Steel)
	block(model, "LampHousing", 3.5, 11.4, 0, 2.5, 0.45, 1.3, color)
	local glow = block(model, "LampGlow", 3.5, 11.12, 0, 2.1, 0.15, 1, P.Yellow, NEON)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 236, 177)
	light.Range = 22
	light.Brightness = 0.45
	light.Shadows = false
	light.Parent = glow
	for _, x in ipairs({2.6, 4.4}) do
		block(model, "LampEdge", x, 11.4, 0, 0.18, 0.65, 1.3, P.White)
	end
	label(model, "DistrictPlate", "HTC\nGRID", 0, 4.7, -0.25, 0.9, 1.3, P.White, color)
	block(model, "PlateBracket", 0, 4.7, 0, 0.2, 1.5, 0.6, P.Navy)
end

builders.Backpack = function(model, options)
	local color, accent = palette(options)
	local tier = math.clamp(tonumber(options.Tier) or 1, 1, 10)
	interaction(model, Vector3.zero)
	block(model, "PackBody", 0, 0, 0, 1.8 + tier * 0.05, 2.1 + tier * 0.06, 0.8, P.Navy)
	block(model, "PackCap", 0, 1.1, 0, 1.95, 0.25, 0.9, color)
	block(model, "PackBase", 0, -1.1, 0, 1.95, 0.25, 0.9, color)
	for _, x in ipairs({-0.9, 0.9}) do
		block(model, "PackRail", x, 0, -0.48, 0.16, 2, 0.14, color)
		block(model, "ShoulderStrap", x * 0.72, 0, 0.5, 0.2, 2.5, 0.18, P.Steel)
	end
	for index = 1, 5 do
		local y = -0.8 + index * 0.29
		block(model, "MemoryBank", 0, y, -0.49, 1.5, 0.2, 0.12, P.Steel)
		block(model, "FillLight", -0.6, y, -0.58, 0.12, 0.12, 0.06, accent, NEON)
		block(model, "CapacityLight", 0.6, y, -0.58, 0.12, 0.12, 0.06, P.Cyan, NEON)
	end
	label(model, "PackDisplay", "RAM\n" .. tostring(tier), 0, -0.6, -0.61, 0.9, 0.65, accent)
	if tier >= 3 then
		for _, x in ipairs({-0.8, 0.8}) do
			rod(model, "PackAntenna", Vector3.new(x, 1.1, 0), Vector3.new(x, 1.8, 0), 0.06, P.Steel)
			ball(model, "PackAntennaTip", Vector3.new(x, 1.8, 0), 0.15, accent, NEON)
		end
	end
	if tier <= 2 then
		for index = 1, 5 do
			block(model, "MemoryContact", (index - 3) * 0.3, 1.04, -0.48, 0.18, 0.48, 0.06, P.Yellow, METAL)
		end
		block(model, "CardNotch", 0.8, 1.1, -0.1, 0.3, 0.4, 0.9, P.Navy)
	elseif tier >= 5 then
		for _, x in ipairs({-1.12, 1.12}) do
			block(model, "VaultShoulder", x, 0, 0, 0.28, 2.5, 1.2, color)
			for index = 1, 4 do
				block(model, "RadiatorFin", x, -0.8 + index * 0.36, -0.1, 0.7, 0.13, 1.3, P.Steel)
			end
		end
		block(model, "PackHandle", 0, 1.5, 0, 1.1, 0.18, 0.3, P.White)
	end
	if tier >= 7 then
		for _, x in ipairs({-0.5, 0.5}) do
			cylinder(model, "PackFan", Vector3.new(x, -1.2, -0.5), 0.65, 0.15, P.Ink, CFrame.Angles(0, math.pi / 2, 0))
			block(model, "PackFanBlade", x, -1.2, -0.6, 0.55, 0.1, 0.05, accent)
			block(model, "RackCrown", x, 1.65, 0, 0.45, 0.35, 0.8, color)
		end
	end
end

builders.Gadget = function(model, options)
	local color, accent = palette(options)
	local tier = math.clamp(tonumber(options.Tier) or 1, 1, 8)
	interaction(model, Vector3.zero)
	local kind = tostring(options.Kind or "Phone")
	if kind == "USB" then
		block(model, "USBBody", 0, 0, 0, 0.65, 1.3, 0.35, color)
		block(model, "USBShield", 0, 0.95, 0, 0.55, 0.65, 0.28, P.White, METAL)
		block(model, "ConnectorInset", 0, 1.27, -0.02, 0.4, 0.06, 0.15, P.Ink)
		for index = 1, 4 do
			block(model, "USBContact", (index - 2.5) * 0.09, 1.3, -0.03, 0.045, 0.05, 0.13, P.Yellow)
		end
		label(model, "USBLabel", "ROOT\nACCESS", 0, 0.05, -0.22, 0.5, 0.8, P.Navy, color)
		for index = 1, 4 do
			block(model, "USBGrip", 0, -0.3 - index * 0.08, -0.2, 0.5, 0.035, 0.06, P.Navy)
		end
		block(model, "USBStatus", 0, 0.5, -0.23, 0.2, 0.08, 0.06, accent, NEON)
		for _, x in ipairs({-0.2, 0.2}) do
			ball(model, "USBScrew", Vector3.new(x, -0.58, -0.23), 0.07, P.White)
		end
		return
	elseif kind == "Quantum" then
		block(model, "ImplantCuff", 0, -0.3, 0, 1.1, 0.55, 0.65, P.Navy)
		for _, x in ipairs({-0.5, 0.5}) do
			block(model, "ImplantMount", x, 0, 0, 0.2, 0.8, 0.8, color)
		end
		ball(model, "ImplantCore", Vector3.new(0, 0.5, 0), 0.65, accent, NEON)
		for index = 1, 8 do
			local angle = index * math.pi / 4
			local nextAngle = (index + 1) * math.pi / 4
			rod(model, "ImplantHalo", Vector3.new(math.cos(angle) * 0.7, 0.55, math.sin(angle) * 0.7), Vector3.new(math.cos(nextAngle) * 0.7, 0.55, math.sin(nextAngle) * 0.7), 0.07, color, NEON)
		end
		for index = 1, 4 do
			block(model, "ImplantPin", (index - 2.5) * 0.22, -0.35, -0.4, 0.08, 0.25, 0.12, P.Yellow)
		end
		return
	end
	local width = kind == "Deck" and 1.75 or 0.75 + tier * 0.1
	block(model, "GadgetBody", 0, 0, 0, width, 1.5, 0.18, color)
	block(model, "GadgetScreen", 0, 0.1, -0.12, width - 0.15, 1.05, 0.04, P.Ink)
	label(model, "GadgetCode", "0101\n> RUN\n1100", 0, 0.1, -0.15, width - 0.2, 0.95, accent)
	frame(model, 0, 0, -0.14, width, 1.5, P.White)
	for index = 1, 4 do
		block(model, "CircuitLine", (index - 2.5) * width / 5, -0.5, -0.15, 0.07, 0.2, 0.03, accent, NEON)
	end
	for _, x in ipairs({-width / 2, width / 2}) do
		block(model, "Grip", x, -0.3, 0.03, 0.12, 0.65, 0.25, P.Navy)
		ball(model, "GadgetScrew", Vector3.new(x * 0.82, 0.62, -0.17), 0.08, P.Steel)
	end
	ball(model, "CameraDot", Vector3.new(0, 0.65, -0.15), 0.08, P.Cyan, NEON)
	block(model, "CablePort", 0, -0.79, 0, 0.27, 0.08, 0.13, P.Ink)
	if tier >= 3 then
		rod(model, "GadgetAntenna", Vector3.new(width / 2 - 0.1, 0.7, 0), Vector3.new(width / 2 - 0.1, 1.3, 0), 0.06, P.Steel)
		ball(model, "GadgetSignal", Vector3.new(width / 2 - 0.1, 1.3, 0), 0.14, accent, NEON)
	end
	if kind == "Scanner" then
		cylinder(model, "ScannerDish", Vector3.new(0, 1.05, 0), 0.65, 0.12, P.White)
		ball(model, "ScannerCore", Vector3.new(0, 1.25, 0), 0.25, accent, NEON)
	elseif kind == "Deck" then
		block(model, "CyberKeyboard", 0, -0.8, -0.6, 1.8, 0.15, 1.15, P.Navy)
		for row = 1, 3 do
			for column = 1, 6 do
				block(model, "CyberKey", (column - 3.5) * 0.24, -0.69, -0.25 - row * 0.23, 0.16, 0.06, 0.13, accent)
			end
		end
	elseif kind == "Hologram" then
		local screen = block(model, "HolographicDisplay", 0, 0.6, -0.5, 1.8, 1.2, 0.06, color, NEON)
		screen.Transparency = 0.65
		frame(model, 0, 0.6, -0.52, 1.8, 1.2, accent)
		for index = 1, 4 do
			block(model, "HologramCode", -0.2, 0.1 + index * 0.19, -0.58, 0.7 + index * 0.12, 0.045, 0.04, P.White, NEON)
		end
	end
end

builders.Drone = function(model, options)
	local color, accent = palette(options)
	local kind = tostring(options.Kind or "Scout")
	interaction(model, Vector3.zero)
	if string.find(string.lower(kind), "orb") or string.find(string.lower(kind), "sphere") or string.find(string.lower(kind), "ai") then
		ball(model, "DroneCore", Vector3.zero, 1.7, color)
		for index = 1, 8 do
			local angle = index * math.pi / 4
			local nextAngle = (index + 1) * math.pi / 4
			rod(model, "DroneHalo", Vector3.new(math.cos(angle) * 1.3, 0.2, math.sin(angle) * 1.3), Vector3.new(math.cos(nextAngle) * 1.3, 0.2, math.sin(nextAngle) * 1.3), 0.12, accent, NEON)
		end
	elseif string.find(string.lower(kind), "shield") then
		part(model, "ShieldBody", Vector3.new(1.8, 2, 0.7), CFrame.Angles(0, 0, math.rad(45)), color)
		part(model, "ShieldInset", Vector3.new(1.25, 1.45, 0.15), CFrame.new(0, 0, -0.45) * CFrame.Angles(0, 0, math.rad(45)), P.White)
		block(model, "ShieldCross", 0, 0, -0.58, 0.25, 1.1, 0.15, accent, NEON)
		block(model, "ShieldCross", 0, 0.1, -0.58, 0.9, 0.25, 0.15, accent, NEON)
	elseif string.find(string.lower(kind), "skull") then
		ball(model, "SkullCrown", Vector3.new(0, 0.25, 0), 1.9, color)
		block(model, "SkullJaw", 0, -0.7, -0.15, 1.35, 0.55, 1.1, P.White)
		for index = 1, 4 do
			block(model, "Tooth", (index - 2.5) * 0.26, -0.65, -0.75, 0.08, 0.42, 0.1, P.Navy)
		end
	elseif string.find(string.lower(kind), "virus") then
		ball(model, "VirusCore", Vector3.zero, 1.65, color)
		for index = 1, 8 do
			local angle = index * math.pi / 4
			local tip = Vector3.new(math.cos(angle) * 1.35, math.sin(angle) * 1.35, 0)
			rod(model, "VirusSpike", tip * 0.5, tip, 0.15, accent)
			ball(model, "VirusTip", tip, 0.3, accent, NEON)
		end
	else
		block(model, "DroneBody", 0, 0, 0, 1.8, 1.15, 1.4, color)
		block(model, "DroneTop", 0, 0.65, 0, 1.5, 0.25, 1.1, P.White)
		for _, x in ipairs({-1.2, 1.2}) do
			block(model, "Wing", x, 0, 0, 0.9, 0.2, 1.5, P.Navy)
			block(model, "WingGlow", x, 0.15, 0, 0.6, 0.08, 1, accent, NEON)
		end
	end
	block(model, "DroneVisor", 0, 0.1, -0.8, 1.3, 0.55, 0.2, P.Navy)
	for _, x in ipairs({-0.35, 0.35}) do
		block(model, "DroneEye", x, 0.12, -0.93, 0.23, 0.23, 0.1, accent, NEON)
	end
	for _, x in ipairs({-0.9, 0.9}) do
		for _, z in ipairs({-0.7, 0.7}) do
			cylinder(model, "Thruster", Vector3.new(x, -0.65, z), 0.55, 0.45, P.Steel)
			cylinder(model, "ThrusterGlow", Vector3.new(x, -0.92, z), 0.4, 0.1, accent, nil, NEON)
		end
	end
	rod(model, "DroneAntenna", Vector3.new(0.5, 0.5, 0.3), Vector3.new(0.5, 1.3, 0.3), 0.07, P.White)
	ball(model, "DroneSignal", Vector3.new(0.5, 1.3, 0.3), 0.23, accent, NEON)
	local rarityInfo = Config.Rarities[options.Rarity] or {Order = 1}
	local order = rarityInfo.Order or 1
	if order >= 3 then
		local ring = Instance.new("Model")
		ring.Name = "TierRing"
		ring.Parent = model
		local ringPivot = ball(ring, "RingPivot", Vector3.zero, 0.2, accent, NEON)
		ringPivot.Transparency = 1
		ring.PrimaryPart = ringPivot
		for index = 1, 8 do
			local a1 = index * math.pi / 4
			local a2 = (index + 1) * math.pi / 4
			rod(ring, "TierRingSegment", Vector3.new(math.cos(a1) * 1.55, 0, math.sin(a1) * 1.55), Vector3.new(math.cos(a2) * 1.55, 0, math.sin(a2) * 1.55), 0.09, accent, NEON)
		end
	end
	if order >= 4 then
		for _, x in ipairs({-1.25, 1.25}) do
			cylinder(model, "TwinThrusterPod", Vector3.new(x, -0.25, 0.65), 0.48, 0.7, P.Navy, CFrame.Angles(0, 0, math.pi / 2))
			ball(model, "ThrusterGlow", Vector3.new(x, -0.25, 1.02), 0.36, accent, NEON)
		end
	end
	if order >= 5 then
		local shield = ball(model, "HoloShield", Vector3.zero, 3.15, accent, Enum.Material.ForceField)
		shield.Transparency = 0.72
	end
	if order >= 6 then
		local apexRing = Instance.new("Model")
		apexRing.Name = "ApexRing"
		apexRing.Parent = model
		local apexPivot = ball(apexRing, "ApexPivot", Vector3.zero, 0.2, color, NEON)
		apexPivot.Transparency = 1
		apexRing.PrimaryPart = apexPivot
		for index = 1, 8 do
			local a1 = index * math.pi / 4
			local a2 = (index + 1) * math.pi / 4
			rod(apexRing, "ApexRingSegment", Vector3.new(math.cos(a1) * 1.9, math.sin(a1) * 0.45, math.sin(a1) * 1.9), Vector3.new(math.cos(a2) * 1.9, math.sin(a2) * 0.45, math.sin(a2) * 1.9), 0.1, color, NEON)
		end
		for index = 1, 4 do
			local angle = index * math.pi / 2
			block(model, "ApexCrown", math.cos(angle) * 0.65, 1.25, math.sin(angle) * 0.65, 0.22, 0.45, 0.22, P.Yellow, NEON)
		end
	end
end

builders.DecorBench = function(model, options)
	local color, accent = palette(options)
	interaction(model, Vector3.new(0, 1, 0))
	for _, x in ipairs({-3.7, 3.7}) do
		block(model, "LoungeFoot", x, 0.4, 0, 0.45, 0.8, 2.8, P.Navy)
		block(model, "LoungeArm", x, 2, 0, 0.45, 1.2, 2.9, color)
	end
	block(model, "LoungeBase", 0, 1.1, 0, 7.8, 0.5, 2.8, P.Navy)
	for _, x in ipairs({-2.5, 0, 2.5}) do
		block(model, "LoungeCushion", x, 1.55, 0, 2.35, 0.4, 2.5, color)
		block(model, "LoungeBack", x, 2.3, 1.2, 2.35, 1.6, 0.4, color:Lerp(P.White, 0.15))
	end
	block(model, "LoungeTable", 6, 1.65, 0, 2.8, 0.25, 2.8, P.White)
	block(model, "LoungeTableLeg", 6, 0.8, 0, 0.5, 1.5, 0.5, P.Navy)
	cylinder(model, "CoffeeCup", Vector3.new(6, 2.1, 0), 0.6, 0.65, accent)
	cylinder(model, "Coffee", Vector3.new(6, 2.44, 0), 0.5, 0.05, Color3.fromRGB(82, 52, 41))
	block(model, "LoungeTablet", 5.3, 1.84, -0.7, 0.85, 0.12, 0.6, P.Navy)
end

builders.DecorRack = function(model, options)
	local color, accent = palette(options)
	interaction(model, Vector3.new(0, 2, 0))
	for _, x in ipairs({-3.5, 3.5}) do
		block(model, "DisplayPillar", x, 3.6, 0, 0.3, 7.2, 2.2, P.Navy)
	end
	for row = 1, 3 do
		local y = row * 2 - 0.5
		block(model, "DisplayShelf", 0, y, 0, 7.3, 0.25, 2.3, color)
		for column = 1, 4 do
			local x = (column - 2.5) * 1.6
			block(model, "ArchiveCartridge", x, y + 0.65, 0, 1.1, 1, 1.5, (row + column) % 2 == 0 and accent or P.White)
			block(model, "ArchiveStripe", x, y + 0.65, -0.8, 0.7, 0.13, 0.1, P.Navy)
		end
	end
	label(model, "ArchiveLabel", "PERSONAL ARCHIVE", 0, 7.1, -0.1, 7, 0.8, accent)
end

builders.DecorTrophy = function(model, options)
	local color, accent = palette(options)
	interaction(model, Vector3.new(0, 2, 0))
	cylinder(model, "TrophyPlinth", Vector3.new(0, 0.4, 0), 4.5, 0.8, P.Navy)
	cylinder(model, "TrophyBand", Vector3.new(0, 0.85, 0), 4.1, 0.18, accent)
	block(model, "TrophyStem", 0, 1.7, 0, 0.65, 1.6, 0.65, P.White)
	local cf = CFrame.new(0, 3.1, 0) * CFrame.Angles(0, math.pi / 4, math.pi / 4)
	part(model, "TrophyCore", Vector3.new(1.7, 1.7, 1.7), cf, options.Tier == 2 and P.Yellow or color)
	for _, sign in ipairs({-1, 1}) do
		rod(model, "TrophyLaurel", Vector3.new(sign * 0.9, 1.2, 0), Vector3.new(sign * 2.2, 3.2, 0), 0.15, accent)
		for level = 1, 4 do
			part(model, "TrophyLeaf", Vector3.new(0.6, 0.15, 0.3), CFrame.new(sign * (1 + level * 0.25), 1.4 + level * 0.4, 0) * CFrame.Angles(0, 0, sign * 0.5), accent)
		end
	end
	local plaque = options.Tier == 3 and "VAULT BREAKER\nHIGH-SECURITY" or options.Tier == 2 and "VETERAN\nREBIRTH CLUB" or "ROOKIE\nCONNECTED"
	label(model, "TrophyPlaque", plaque, 0, 0.45, -2.28, 2.8, 0.6, P.White)
end

function Models.SetDisplay(model, text, color)
	if not model then return end
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("TextLabel") and descendant.Name == "Display" then
			descendant.Text = tostring(text)
			if color then descendant.TextColor3 = color end
		end
	end
end

function Models.Create(kind, cf, options)
	options = options or {}
	local builder = builders[kind]
	assert(builder, "Unknown procedural model kind: " .. tostring(kind))
	local model = Instance.new("Model")
	model.Name = options.Name or kind
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model:SetAttribute("ModelKind", kind)
	builder(model, options)
	if Config.Objects[kind] and not model:FindFirstChild("StatusAnchor", true) then
		statusAnchor(model, model.PrimaryPart.Position + Vector3.new(0, 2.2, 0), false)
	end
	if options.Scale and type(options.Scale) == "number" then
		model:ScaleTo(math.clamp(options.Scale, 0.1, 8))
	end
	model:PivotTo(cf or CFrame.new())
	return model
end

local function wearable(model)
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart") then
			descendant.Anchored = false
			descendant.Massless = true
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = false
			descendant.CastShadow = false
		end
	end
	return model
end

function Models.CreateBackpack(tier, faction)
	local definition = Config.Backpacks[tier] or Config.Backpacks[1]
	return wearable(Models.Create("Backpack", CFrame.new(), {
		Name = "RAMBackpack", Tier = tier, Faction = faction,
		Color = definition.Color, Text = definition.Name,
	}))
end

function Models.CreateGadget(tier, faction)
	local definition = Config.Gadgets[tier] or Config.Gadgets[1]
	return wearable(Models.Create("Gadget", CFrame.new(), {
		Name = "HackingGadget", Tier = tier, Faction = faction,
		Color = definition.Color, Kind = definition.Kind,
	}))
end

function Models.CreateDrone(droneId)
	local definition = Config.GetDrone(droneId) or Config.Drones[1]
	return wearable(Models.Create("Drone", CFrame.new(), {
		Name = definition.Name, Color = definition.Color,
		Accent = Config.Rarities[definition.Rarity].Color, Kind = definition.Kind,
		Rarity = definition.Rarity,
	}))
end

return Models
