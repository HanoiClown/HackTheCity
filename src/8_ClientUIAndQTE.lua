-- Hack the City: client interface. Progression and target outcomes remain server-owned.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local GuiService = game:GetService("GuiService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local MarketplaceService = game:GetService("MarketplaceService")
local player = Players.LocalPlayer
local Config = require(ReplicatedStorage:WaitForChild("1_GameConfig"))
local Models = require(ReplicatedStorage:WaitForChild("2_ProceduralModels"))
local remotes = ReplicatedStorage:WaitForChild("HTCRemotes")
local actionRemote = remotes:WaitForChild("Action")
local stateRemote = remotes:WaitForChild("State")
local qteRemote = remotes:WaitForChild("QTE")
local qteInputRemote = remotes:WaitForChild("QTEInput")
local notifyRemote = remotes:WaitForChild("Notify")
local palette = {
	Ink = Color3.fromRGB(11, 20, 40), Panel = Color3.fromRGB(20, 35, 59),
	Raised = Color3.fromRGB(30, 49, 77), Line = Color3.fromRGB(72, 102, 134),
	White = Color3.fromRGB(245, 251, 255), Muted = Color3.fromRGB(176, 203, 222),
	Cyan = Color3.fromRGB(76, 225, 250), Lime = Color3.fromRGB(190, 250, 91),
	Red = Color3.fromRGB(255, 91, 114), Gold = Color3.fromRGB(255, 208, 83),
}
local state = nil
local menu = nil
local menuBindings = {}
local menuSignature = ""
local busy = {}
local activeQTE = nil
local attackReady = 0
local connections = {}
local previews = {}
local destroyed = false
local modalRevision = 0
local droneFilter = "All"
local droneSort = "Power"
local guideSection = "Route"
local Client = {OperationsTab = "Contracts", ProfileTab = "Specialist", DronePage = 1, DroneTab = "Collection", MapWorld = nil, MapFilter = "All", WorldObjects = {}, MenuCleanup = {}, LastInput = Enum.UserInputType.Keyboard, ShopTab = "Cosmetic", Prices = {}, OfferState = {Count = 0, LastShown = -math.huge, Suppressed = false, LastDeath = os.clock()}, MinimapOn = true, MinimapElapsed = 0, FuseConfirm = nil, KillfeedRows = {}}
Client.VfxRemote = remotes:WaitForChild("VFX")
local playerControls
local qteControlsLocked = false
local lastClosedSession
local qteSessionStarted = 0
local refreshObjective
local uiTweens = setmetatable({}, {__mode = "k"})
local applyState, renderMenu, request, closeMenu, updateSettings, refreshRecommendation
local confirmedSettings = {LowDetail = false, ReducedMotion = false, TextScale = 1, HUDSide = "Right", ColorPalette = "Default", AmbientVolume = 0.6}
local settingsRevision = -1
local settingsReady = false
local settingsPending = false
local settingsPendingKey
local settingsPendingValue
local settingsPendingRevision = -1
local settingsMessage
local settingsRequestSerial = 0
local windowFocused = true
local coreMenuOpen = GuiService.MenuIsOpen
local recommendationWanted = false
local recommendationHasSpace = true
local characterAlive = false

-- BEGIN CLIENT_SETTINGS_POLICY: pure functions exercised by the standalone test.
local function acceptSettingsRevision(current, currentRevision, packet)
	if type(packet) ~= "table" or type(packet.Settings) ~= "table" then return current, currentRevision, false end
	local revision, values = packet.SettingsRevision, packet.Settings
	if type(revision) ~= "number" or revision ~= revision or revision < 0 or revision == math.huge or revision % 1 ~= 0 then return current, currentRevision, false end
	if revision <= currentRevision or type(values.LowDetail) ~= "boolean" or type(values.ReducedMotion) ~= "boolean" then return current, currentRevision, false end
	local scale = type(values.TextScale) == "number" and values.TextScale or 1
	local volume = type(values.AmbientVolume) == "number" and values.AmbientVolume or 0.6
	if values.TextScale ~= nil and type(values.TextScale) ~= "number" or values.AmbientVolume ~= nil and type(values.AmbientVolume) ~= "number" then return current, currentRevision, false end
	if values.HUDSide ~= nil and type(values.HUDSide) ~= "string" or values.ColorPalette ~= nil and type(values.ColorPalette) ~= "string" then return current, currentRevision, false end
	if scale ~= scale or scale < 0.85 or scale > 1.3 or volume ~= volume or volume < 0 or volume > 1 then return current, currentRevision, false end
	local palettes = {Default = true, Deuteranopia = true, Protanopia = true, Tritanopia = true}
	local colors = values.ColorPalette or "Default"
	local side = values.HUDSide or "Right"
	if not palettes[colors] or (side ~= "Right" and side ~= "Left") then return current, currentRevision, false end
	return {LowDetail = values.LowDetail, ReducedMotion = values.ReducedMotion, TextScale = scale, HUDSide = side, ColorPalette = colors, AmbientVolume = volume}, revision, true
end
local function newFrameAdvisor()
	return {Warmup = 20, WindowTime = 0, Frames = 0, LowWindows = 0, Offered = false, Suppressed = false}
end
local function resetFrameAdvisor(advisor, warmup)
	advisor.WindowTime, advisor.Frames, advisor.LowWindows = 0, 0, 0
	advisor.Warmup = math.max(advisor.Warmup, warmup or 0)
end
local function stepFrameAdvisor(advisor, dt, eligible)
	if not eligible then resetFrameAdvisor(advisor, 3) return false end
	-- Multi-second stalls are loading pauses; steady long frames still measure low FPS.
	if type(dt) ~= "number" or dt ~= dt or dt <= 0 or dt > 2 then
		resetFrameAdvisor(advisor, 5)
		return false
	end
	if advisor.Warmup > 0 then advisor.Warmup = math.max(0, advisor.Warmup - dt) return false end
	if advisor.Suppressed or advisor.Offered then return false end
	advisor.WindowTime += dt
	advisor.Frames += 1
	if advisor.WindowTime < 5 then return false end
	local fps = advisor.Frames / advisor.WindowTime
	advisor.LowWindows = fps + 0.000001 < 28 and advisor.LowWindows + 1 or 0
	advisor.WindowTime, advisor.Frames = 0, 0
	if advisor.LowWindows < 3 then return false end
	advisor.Offered = true
	return true
end
-- END CLIENT_SETTINGS_POLICY
local frameAdvisor = newFrameAdvisor()
local function suppressRecommendation()
	frameAdvisor.Suppressed = true
	recommendationWanted = false
end
local function applySettingsPacket(packet)
	local accepted
	confirmedSettings, settingsRevision, accepted = acceptSettingsRevision(confirmedSettings, settingsRevision, packet)
	if not accepted then return false end
	player:SetAttribute("HTCVisualQuality", confirmedSettings.LowDetail and "Lite" or "Full")
	player:SetAttribute("HTCReducedMotion", confirmedSettings.ReducedMotion)
	player:SetAttribute("HTCTextScale", confirmedSettings.TextScale)
	player:SetAttribute("HTCHUDSide", confirmedSettings.HUDSide)
	player:SetAttribute("HTCColorPalette", confirmedSettings.ColorPalette)
	player:SetAttribute("HTCAmbientVolume", confirmedSettings.AmbientVolume)
	if confirmedSettings.LowDetail then suppressRecommendation() end
	if not settingsReady then resetFrameAdvisor(frameAdvisor, 20) end
	settingsReady = true
	player:SetAttribute("HTCSettingsReady", true)
	if settingsPending and settingsRevision > settingsPendingRevision and confirmedSettings[settingsPendingKey] == settingsPendingValue then
		settingsPending, settingsPendingKey, settingsMessage = false, nil, nil
		settingsRequestSerial += 1 -- A State acknowledgement makes any late reply obsolete.
	end
	return true
end
if player:GetAttribute("HTCVisualQuality") == nil then player:SetAttribute("HTCVisualQuality", "Full") end
if player:GetAttribute("HTCReducedMotion") == nil then player:SetAttribute("HTCReducedMotion", false) end
player:SetAttribute("HTCSettingsReady", false)
player:SetAttribute("HTCMenuOpen", false)
player:SetAttribute("HTCQTEActive", false)
player:SetAttribute("HTCPhotoMode", false)

Client.OriginalPalette = table.clone(palette)
Client.Palettes = {
	Default = {}, Deuteranopia = {Cyan = Color3.fromRGB(92, 197, 255), Lime = Color3.fromRGB(255, 221, 112), Red = Color3.fromRGB(255, 153, 191), Gold = Color3.fromRGB(245, 188, 98)},
	Protanopia = {Cyan = Color3.fromRGB(106, 203, 255), Lime = Color3.fromRGB(242, 218, 102), Red = Color3.fromRGB(255, 163, 214), Gold = Color3.fromRGB(222, 191, 255)},
	Tritanopia = {Cyan = Color3.fromRGB(107, 242, 214), Lime = Color3.fromRGB(246, 185, 203), Red = Color3.fromRGB(255, 144, 138), Gold = Color3.fromRGB(221, 219, 253)},
}

local function make(className, properties, parent)
	local instance = Instance.new(className)
	for key, value in pairs(properties or {}) do
		instance[key] = value
		if tostring(typeof(value)) == "Color3" then
			for role, tint in pairs(palette) do if value == tint then instance:SetAttribute("HTCColor_" .. key, role) break end end
		end
	end
	instance.Parent = parent
	return instance
end
local function corner(parent, radius)
	return make("UICorner", {CornerRadius = UDim.new(0, radius or 12)}, parent)
end
local function stroke(parent, color, thickness)
	return make("UIStroke", {Color = color or palette.Line, Thickness = thickness or 1.5}, parent)
end
local function motion(instance, duration, properties)
	local previousTween = uiTweens[instance]
	if previousTween then previousTween.Tween:Cancel() previousTween.Cleanup() end
	if player:GetAttribute("HTCReducedMotion") then
		local reduced = {}
		for property, value in pairs(properties) do
			if property == "Scale" then instance[property] = 1
			elseif property == "Position" or property == "Size" then instance[property] = value
			else reduced[property] = value end
		end
		properties = reduced
		duration = math.min(duration, 0.12)
		if next(properties) == nil then return nil end
	end
	local tween = TweenService:Create(instance, TweenInfo.new(duration, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), properties)
	local completedConnection, destroyingConnection
	local entry = {Tween = tween}
	local cleaned = false
	local function cleanup()
		if cleaned then return end
		cleaned = true
		if uiTweens[instance] == entry then uiTweens[instance] = nil end
		if completedConnection then completedConnection:Disconnect() end
		if destroyingConnection then destroyingConnection:Disconnect() end
		tween:Destroy()
	end
	entry.Cleanup = cleanup
	uiTweens[instance] = entry
	completedConnection = tween.Completed:Connect(cleanup)
	destroyingConnection = instance.Destroying:Connect(function() tween:Cancel() cleanup() end)
	tween:Play()
	return tween
end
local function surfaceGradient(parent, tint)
	return make("UIGradient", {Color = ColorSequence.new({ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)), ColorSequenceKeypoint.new(1, tint or Color3.fromRGB(192, 211, 234))}), Rotation = 90}, parent)
end
local function chipGlyph(parent, tint, position, size)
	local icon = make("Frame", {BackgroundTransparency = 1, Position = position, Size = UDim2.fromOffset(size, size), ZIndex = parent.ZIndex + 1}, parent)
	local core = make("Frame", {BackgroundColor3 = tint, BackgroundTransparency = 0.85, Position = UDim2.fromScale(0.23, 0.23), Size = UDim2.fromScale(0.54, 0.54), ZIndex = icon.ZIndex}, icon)
	corner(core, 4)
	stroke(core, tint, 2)
	for index = 1, 3 do
		local offset = 0.2 + index * 0.15
		for _, side in ipairs({0.08, 0.79}) do
			make("Frame", {BackgroundColor3 = tint, BorderSizePixel = 0, Position = UDim2.fromScale(side, offset), Size = UDim2.fromScale(0.13, 0.045), ZIndex = icon.ZIndex}, icon)
			make("Frame", {BackgroundColor3 = tint, BorderSizePixel = 0, Position = UDim2.fromScale(offset, side), Size = UDim2.fromScale(0.045, 0.13), ZIndex = icon.ZIndex}, icon)
		end
	end
	return icon
end
local function label(parent, text, size, color, properties)
	local props = {
		BackgroundTransparency = 1, Text = text, TextSize = size or 18,
		Font = Enum.Font.GothamBold, TextColor3 = color or palette.White,
		TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center,
		Size = UDim2.new(1, 0, 0, 28), ZIndex = parent.ZIndex + 1,
	}
	for key, value in pairs(properties or {}) do props[key] = value end
	local control = make("TextLabel", props, parent)
	control:SetAttribute("HTCBaseText", props.TextSize)
	control.TextSize = math.floor(props.TextSize * (confirmedSettings.TextScale or 1) + 0.5)
	return control
end
local function button(parent, text, color, callback, properties)
	local props = {
		BackgroundColor3 = color or palette.Cyan, Text = text,
		TextColor3 = palette.Ink, TextSize = 16, Font = Enum.Font.GothamBold,
		AutoButtonColor = false, Size = UDim2.fromOffset(150, 46),
		ZIndex = parent.ZIndex + 2, Selectable = true,
	}
	for key, value in pairs(properties or {}) do props[key] = value end
	local control = make("TextButton", props, parent)
	control:SetAttribute("HTCBaseText", props.TextSize)
	control.TextSize = math.floor(props.TextSize * (confirmedSettings.TextScale or 1) + 0.5)
	corner(control, 12)
	surfaceGradient(control)
	local controlScale = make("UIScale", {Scale = 1}, control)
	local border = stroke(control, Color3.new(1, 1, 1), 1)
	border.Transparency = 0.7
	control:SetAttribute("ActiveTextColor", control.TextColor3)
	control:SetAttribute("Enabled", true)
	control.Activated:Connect(function()
		if control:GetAttribute("Enabled") ~= false then
			motion(controlScale, 0.08, {Scale = 0.97})
			task.delay(0.08, function() if control.Parent then motion(controlScale, 0.16, {Scale = 1}) end end)
			callback(control)
		end
	end)
	control.MouseEnter:Connect(function()
		if control:GetAttribute("Enabled") ~= false then
			motion(border, 0.12, {Transparency = 0.08})
			motion(controlScale, 0.14, {Scale = 1.018})
		end
	end)
	control.MouseLeave:Connect(function()
		motion(border, 0.12, {Transparency = 0.7})
		motion(controlScale, 0.14, {Scale = 1})
	end)
	control.SelectionGained:Connect(function() motion(border, 0.12, {Color = palette.White, Transparency = 0, Thickness = 2.5}) end)
	control.SelectionLost:Connect(function() motion(border, 0.12, {Transparency = 0.7, Thickness = 1}) end)
	control.MouseButton1Down:Connect(function() if control:GetAttribute("Enabled") then motion(controlScale, 0.08, {Scale = 0.97}) end end)
	control.MouseButton1Up:Connect(function() motion(controlScale, 0.12, {Scale = 1}) end)
	return control
end
local function enabled(control, value, text)
	control:SetAttribute("Enabled", value)
	control.BackgroundTransparency = value and 0 or 0.44
	control.TextTransparency = 0
	control.TextColor3 = value and control:GetAttribute("ActiveTextColor") or palette.Muted
	if text then control.Text = text end
end
local function number(value) return Config.FormatNumber(tonumber(value) or 0) end
local function data(value) return Config.FormatData(tonumber(value) or 0) end
local function factionColor()
	if confirmedSettings.ColorPalette ~= "Default" then return state and state.Faction == "Offensive" and palette.Red or palette.Cyan end
	local faction = state and Config.Factions[state.Faction]
	return faction and faction.Color or palette.Cyan
end

local previous = player.PlayerGui:FindFirstChild("HackTheCityUI")
if previous then previous:Destroy() end
local gui = make("ScreenGui", {
	Name = "HackTheCityUI", ResetOnSpawn = false, IgnoreGuiInset = false,
	DisplayOrder = 20, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, player:WaitForChild("PlayerGui"))
local root = make("Frame", {Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1)}, gui)
pcall(function() StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false) end)

local hud = make("Frame", {
	Name = "Status", BackgroundColor3 = palette.Ink, Position = UDim2.fromOffset(14, 10),
	Size = UDim2.fromOffset(370, 120), ZIndex = 2,
}, root)
corner(hud, 16)
stroke(hud, palette.Line, 2)
surfaceGradient(hud, Color3.fromRGB(150, 181, 214))
local factionStripe = make("Frame", {
	Size = UDim2.new(1, -24, 0, 4), Position = UDim2.fromOffset(12, 9),
	BackgroundColor3 = palette.Cyan, BorderSizePixel = 0, ZIndex = 3,
}, hud)
corner(factionStripe, 2)
local cashLabel = label(hud, "$ 0", 28, palette.Lime, {Position = UDim2.fromOffset(14, 18), Size = UDim2.new(0.62, 0, 0, 34)})
local rebirthLabel = label(hud, "0 REBIRTHS", 13, palette.Gold, {Position = UDim2.new(0.62, 0, 0, 22), Size = UDim2.new(0.35, 0, 0, 26), TextXAlignment = Enum.TextXAlignment.Right})
local worldLabel = label(hud, "CONNECTING TO THE CITY", 12, palette.Muted, {Position = UDim2.fromOffset(14, 53), Size = UDim2.new(1, -28, 0, 20)})
local ramTrack = make("Frame", {Position = UDim2.fromOffset(14, 82), Size = UDim2.new(1, -28, 0, 23), BackgroundColor3 = palette.Raised, BorderSizePixel = 0, ZIndex = 3}, hud)
corner(ramTrack, 8)
local ramFill = make("Frame", {Size = UDim2.fromScale(0, 1), BackgroundColor3 = palette.Cyan, BorderSizePixel = 0, ZIndex = 4}, ramTrack)
corner(ramFill, 8)
surfaceGradient(ramFill)
for index = 1, 7 do
	make("Frame", {BackgroundColor3 = palette.Ink, BackgroundTransparency = 0.7, BorderSizePixel = 0, Position = UDim2.new(index / 8, 0, 0, 0), Size = UDim2.new(0, 2, 1, 0), ZIndex = 4}, ramTrack)
end
local ramLabel = label(ramTrack, "RAM  0 / 64 MB", 12, palette.White, {Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 5})
local infoLabel = label(root, "Choose a faction to connect.", 13, palette.Muted, {Position = UDim2.fromOffset(22, 137), Size = UDim2.fromOffset(420, 24), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 2})
infoLabel.BackgroundColor3, infoLabel.BackgroundTransparency = palette.Ink, 0.12
corner(infoLabel, 7)
make("UIPadding", {PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8)}, infoLabel)
local hintPanel = make("Frame", {BackgroundColor3 = palette.Ink, BackgroundTransparency = 0.12, Size = UDim2.fromOffset(380, 40), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 10), ZIndex = 2}, root)
corner(hintPanel, 12)
local hintLabel = label(hintPanel, "Walk to a city object and interact to hack.", 13, palette.White, {Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center})
local objective = button(root, "", palette.Panel, function() if state then renderMenu(state.Faction and "Guide" or "Faction") end end, {Name = "NextObjective", Position = UDim2.fromOffset(14, 167), Size = UDim2.fromOffset(370, 79), TextColor3 = palette.White, ZIndex = 3})
local objectiveTitle = label(objective, "Find your next move", 15, palette.White, {Position = UDim2.fromOffset(12, 7), Size = UDim2.new(1, -24, 0, 24), TextTruncate = Enum.TextTruncate.AtEnd})
local objectiveDetail = label(objective, "Open your city guide", 12, palette.Muted, {Position = UDim2.fromOffset(12, 31), Size = UDim2.new(1, -24, 0, 30), TextWrapped = true})
local objectiveTrack = make("Frame", {BackgroundColor3 = palette.Ink, BorderSizePixel = 0, Position = UDim2.new(0, 12, 1, -10), Size = UDim2.new(1, -24, 0, 4), ZIndex = 5}, objective)
corner(objectiveTrack, 2)
local objectiveFill = make("Frame", {BackgroundColor3 = palette.Cyan, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), ZIndex = 6}, objectiveTrack)
corner(objectiveFill, 2)

local toastStack = make("Frame", {Name = "Notifications", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 60), Size = UDim2.fromOffset(340, 300), ZIndex = 50}, root)
make("UIListLayout", {Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Right}, toastStack)
local toastSerial = 0
local function notify(message, kind)
	if type(message) ~= "string" or message == "" then return end
	toastSerial += 1
	local tint = kind == "error" and palette.Red or kind == "success" and palette.Lime or palette.Cyan
	local item = make("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 94), LayoutOrder = toastSerial, ZIndex = 50}, toastStack)
	local content = make("CanvasGroup", {BackgroundColor3 = palette.Ink, Size = UDim2.fromScale(1, 1), Position = UDim2.fromOffset(20, 0), GroupTransparency = 0.7, ZIndex = 51}, item)
	corner(content, 14)
	stroke(content, tint, 1.5)
	chipGlyph(content, tint, UDim2.fromOffset(10, 12), 26)
	label(content, kind == "error" and "ACTION NEEDED" or kind == "success" and "DONE" or "CITY UPDATE", 11, tint, {Position = UDim2.fromOffset(43, 9), Size = UDim2.new(1, -80, 0, 22), ZIndex = 52})
	label(content, message, 14, palette.White, {Position = UDim2.fromOffset(14, 34), Size = UDim2.new(1, -28, 0, 47), TextWrapped = true, ZIndex = 52})
	local life = make("Frame", {BackgroundColor3 = tint, BackgroundTransparency = 0.15, BorderSizePixel = 0, Position = UDim2.new(0, 12, 1, -5), Size = UDim2.new(1, -24, 0, 2), ZIndex = 52}, content)
	motion(content, 0.25, {Position = UDim2.fromOffset(0, 0), GroupTransparency = 0})
	TweenService:Create(life, TweenInfo.new(4.2, Enum.EasingStyle.Linear), {Size = UDim2.fromOffset(0, 2)}):Play()
	local cards = {}
	for _, child in ipairs(toastStack:GetChildren()) do if child:IsA("Frame") then table.insert(cards, child) end end
	table.sort(cards, function(a, b) return a.LayoutOrder < b.LayoutOrder end)
	if #cards > 3 then cards[1]:Destroy() end
	task.delay(4.2, function()
		if item.Parent then
			motion(content, 0.18, {GroupTransparency = 1, Position = UDim2.fromOffset(14, 0)})
			task.delay(0.22, function() item:Destroy() end)
		end
	end)
end

local recommendation = make("CanvasGroup", {Name = "LowDetailSuggestion", Visible = false, BackgroundColor3 = palette.Ink, Size = UDim2.fromOffset(344, 158), Position = UDim2.new(0, 14, 1, -246), ZIndex = 12}, root)
corner(recommendation, 14)
stroke(recommendation, palette.Cyan, 1.5)
label(recommendation, "Try Low Detail Mode?", 17, palette.White, {Position = UDim2.fromOffset(14, 9), Size = UDim2.new(1, -28, 0, 28), TextScaled = true})
local recBody = label(recommendation, "Frame rate has stayed low.\nFewer visual details may help.", 13, palette.Muted, {Position = UDim2.fromOffset(14, 41), Size = UDim2.new(1, -28, 0, 54), TextWrapped = true, TextScaled = true})
make("UITextSizeConstraint", {MinTextSize = 8, MaxTextSize = 15}, recBody)
button(recommendation, "ENABLE LOW DETAIL", palette.Cyan, function()
	recommendationWanted = false
	updateSettings("LowDetail", true, false)
end, {Name = "RecommendationEnable", Position = UDim2.fromOffset(14, 103), Size = UDim2.new(0.7, -18, 0, 44), TextSize = 12})
button(recommendation, "LATER", palette.Raised, function()
	recommendationWanted = false
end, {Name = "RecommendationLater", Position = UDim2.new(0.7, 0, 0, 103), Size = UDim2.new(0.3, -14, 0, 44), TextSize = 12, TextColor3 = palette.White})
refreshRecommendation = function(eligible)
	local visible = recommendationWanted and not frameAdvisor.Suppressed and eligible and frameAdvisor.Warmup <= 0 and not settingsPending
	if recommendation.Visible == visible then return end
	recommendation.Visible = visible
	if visible then
		recommendation.GroupTransparency = 1
		motion(recommendation, 0.18, {GroupTransparency = 0})
	end
	-- Portrait suggestions use the objective's space, never the movement controls.
	local camera = workspace.CurrentCamera
	if camera and camera.ViewportSize.X < 700 then objective.Visible = not visible and not activeQTE and not (Client.Offer and Client.Offer.Visible) end
end

local dock = make("Frame", {Name = "MenuDock", BackgroundColor3 = palette.Ink, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -14), Size = UDim2.fromOffset(624, 60), ZIndex = 5}, root)
corner(dock, 16)
stroke(dock, palette.Line, 2)
local dockButtons = {}
for index, entry in ipairs({{"Map", "Map"}, {"Operations", "Operations"}, {"Gear", "Internet"}, {"Drones", "Drones"}, {"Profile", "Profile"}, {"Guide", "Guide"}}) do
	local control = button(dock, entry[1], palette.Raised, function()
		if state and state.Faction then renderMenu(entry[2]) end
	end, {TextColor3 = palette.White, Size = UDim2.fromOffset(96, 44), Position = UDim2.fromOffset(9 + (index - 1) * 102, 8)})
	table.insert(dockButtons, control)
end
local quick = make("Frame", {Name = "QuickActions", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -18, 1, -88), Size = UDim2.fromOffset(148, 170), ZIndex = 6}, root)
local homeButton = button(quick, "HOME", palette.Cyan, function(control) request("Home", {}, control) end, {Size = UDim2.new(1, 0, 0, 46), Position = UDim2.fromOffset(0, 0)})
local uploadButton = button(quick, "UPLOAD RAM", palette.Lime, function(control) request("Upload", {}, control) end, {Size = UDim2.new(1, 0, 0, 46), Position = UDim2.fromOffset(0, 55)})
local attackButton
local function selectOpponent()
	local character = player.Character
	local origin = character and character:FindFirstChild("HumanoidRootPart")
	local camera = workspace.CurrentCamera
	if not origin or not camera or not state then return nil end
	local arena = state.Expansion and state.Expansion.Arena
	if arena and arena.Active and arena.OpponentUserId then return Players:GetPlayerByUserId(arena.OpponentUserId) end
	local mouse = UserInputService:GetMouseLocation()
	local best, bestScore = nil, math.huge
	for _, candidate in ipairs(Players:GetPlayers()) do
		local faction = candidate:GetAttribute("Faction")
		local targetCharacter = candidate.Character
		local target = targetCharacter and targetCharacter:FindFirstChild("HumanoidRootPart")
		local humanoid = targetCharacter and targetCharacter:FindFirstChildOfClass("Humanoid")
		if candidate ~= player and faction and faction ~= state.Faction and target and humanoid and humanoid.Health > 0 then
			local distance = (target.Position - origin.Position).Magnitude
			local position, visible = camera:WorldToViewportPoint(target.Position)
			if distance <= Config.PvP.Range and visible then
				local rayParameters = RaycastParams.new()
				rayParameters.FilterType = Enum.RaycastFilterType.Exclude
				rayParameters.FilterDescendantsInstances = {character, workspace:FindFirstChild("HTCClientEffects")}
				local hit = workspace:Raycast(origin.Position, target.Position - origin.Position, rayParameters)
				if not hit or hit.Instance:IsDescendantOf(targetCharacter) then
					local cursorDistance = (Vector2.new(position.X, position.Y) - mouse).Magnitude
					local score = UserInputService.TouchEnabled and distance or distance + cursorDistance * 0.035
					if score < bestScore then best, bestScore = candidate, score end
				end
			end
		end
	end
	return best
end
local function attack()
	if not state or not state.Faction or activeQTE or menu or player:GetAttribute("HTCPhotoMode") or os.clock() < attackReady then return end
	if player:GetAttribute("InSafeZone") then notify("Bases are safe zones. Rival combat happens in the city.", "info") return end
	local opponent = selectOpponent()
	if not opponent then notify("Get within 24 studs of a visible rival outside a base.", "info") return end
	local response = request("Attack", {TargetUserId = opponent.UserId})
	if response and response.Ok then attackReady = os.clock() + ((state.Expansion and state.Expansion.Mode == "Arena") and Config.Expansion.ArenaCooldown or Config.PvP.Cooldown) end
end
attackButton = button(quick, "ATTACK", palette.Red, attack, {Size = UDim2.new(1, 0, 0, 54), Position = UDim2.fromOffset(0, 110)})
local uploadStartingRam = 0
refreshObjective = function()
	if not state then return end
	local ram, capacity = state.Ram or 0, math.max(1, state.Capacity or 64)
	local coins = state.Coins or 0
	local uploading = player:GetAttribute("Uploading") == true
	local titleText, detailText, progress, tint = "Explore the city", "Hack a device, then upload at home. Tap for guide + settings.", 0, palette.Cyan
	if not state.Faction then
		titleText, detailText = "Choose your faction", "Your first garage and $150 are waiting."
	elseif uploading then
		uploadStartingRam = math.max(uploadStartingRam, ram)
		titleText, detailText = "Uploading to your bank", data(ram) .. " left. Stay beside your upload station."
		progress, tint = 1 - ram / math.max(1, uploadStartingRam), palette.Lime
	elseif ram > 0 then
		uploadStartingRam = 0
		titleText = ram >= capacity and "RAM full: follow the beam home" or "Carry your data home to bank it"
		detailText = "Upload beside your station. Home needs empty RAM."
		progress, tint = ram / capacity, ram >= capacity and palette.Gold or palette.Cyan
	elseif coins >= (state.RebirthCost or Config.GetRebirthCost(state.Rebirths or 0)) then
		titleText, detailText, progress, tint = "Next rebirth is ready", "Open Rebirth to review the reset and unlocks.", 1, palette.Gold
	else
		uploadStartingRam = 0
		local nextBuild
		for _, entry in ipairs(Config.TycoonButtons) do
			if entry.Floor <= (state.FloorCount or 1) and not (state.Purchases or {})[entry.Id] and (not entry.Prerequisite or (state.Purchases or {})[entry.Prerequisite]) then
				nextBuild = entry
				break
			end
		end
		if nextBuild then
			titleText = (coins >= nextBuild.Cost and "Build: " or "Save for: ") .. nextBuild.Name
			detailText = coins >= nextBuild.Cost and "Use its glowing purchase pad in your base. Tap for guide." or "$ " .. number(math.max(0, nextBuild.Cost - coins)) .. " to go. Hack city devices while your base earns."
			progress = math.clamp(coins / math.max(1, nextBuild.Cost), 0, 1)
		else
			local cost = state.RebirthCost or Config.GetRebirthCost(state.Rebirths or 0)
			titleText, detailText = "Grow toward your next rebirth", "$ " .. number(math.max(0, cost - coins)) .. " to go. Tap for guide + settings."
			progress, tint = math.clamp(coins / cost, 0, 1), palette.Gold
		end
	end
	if Client.Objective then titleText, detailText, progress, tint = Client.Objective(titleText, detailText, progress, tint) end
	objectiveTitle.Text, objectiveDetail.Text = titleText, detailText
	objectiveTitle.TextColor3, objectiveFill.BackgroundColor3 = tint, tint
	motion(objectiveFill, 0.2, {Size = UDim2.fromScale(math.clamp(progress, 0, 1), 1)})
	enabled(homeButton, state.Faction ~= nil and ram <= 0 and not busy.Home, ram > 0 and "CARRY RAM HOME" or "HOME")
	enabled(uploadButton, state.Faction ~= nil and ram > 0 and not uploading and not busy.Upload, uploading and "UPLOADING..." or "UPLOAD RAM")
	hintLabel.Text = uploading and "Stay beside your station while your data becomes BitCash." or ram >= capacity and "RAM full! Follow the beam home and upload your data." or "Hold E near a city device. Q / W / E / R / A / S / D / F to connect."
end

local veil = make("Frame", {Name = "MenuVeil", Size = UDim2.fromScale(1, 1), BackgroundColor3 = palette.Ink, BackgroundTransparency = 0.2, Visible = false, ZIndex = 20}, root)
local panel = make("CanvasGroup", {Name = "Menu", BackgroundColor3 = palette.Panel, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(780, 610), ZIndex = 21}, veil)
corner(panel, 18)
local panelStroke = stroke(panel, palette.Cyan, 1.5)
panelStroke.Transparency = 0.3
local panelScale = make("UIScale", {Scale = 1}, panel)
local headerAccent = make("Frame", {Name = "HeaderAccent", BackgroundColor3 = palette.Cyan, BorderSizePixel = 0, Position = UDim2.fromOffset(18, 0), Size = UDim2.new(1, -36, 0, 4), ZIndex = 22}, panel)
surfaceGradient(headerAccent)
chipGlyph(panel, palette.Cyan, UDim2.fromOffset(18, 20), 36)
local title = label(panel, "Your setup", 27, palette.White, {Position = UDim2.fromOffset(66, 15), Size = UDim2.new(1, -136, 0, 42), TextWrapped = true})
local subtitle = label(panel, "Build your next advantage.", 13, palette.Muted, {Position = UDim2.fromOffset(20, 62), Size = UDim2.new(1, -40, 0, 38), TextWrapped = true})
local closeButton = button(panel, "X", palette.Raised, function() closeMenu() end, {TextColor3 = palette.White, Position = UDim2.new(1, -61, 0, 16), Size = UDim2.fromOffset(44, 44)})
local tabs = make("ScrollingFrame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(20, 108), Size = UDim2.new(1, -40, 0, 50), CanvasSize = UDim2.fromOffset(0, 0), AutomaticCanvasSize = Enum.AutomaticSize.X, ScrollBarThickness = 2, ScrollingDirection = Enum.ScrollingDirection.X, BorderSizePixel = 0, ZIndex = 22}, panel)
make("UIListLayout", {FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder}, tabs)
local body = make("ScrollingFrame", {Name = "MenuContent", BackgroundTransparency = 1, Position = UDim2.fromOffset(20, 157), Size = UDim2.new(1, -40, 1, -175), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 4, ScrollBarImageColor3 = palette.Cyan, BorderSizePixel = 0, ZIndex = 22}, panel)
make("UIListLayout", {Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder}, body)
make("UIPadding", {PaddingRight = UDim.new(0, 7), PaddingBottom = UDim.new(0, 10)}, body)
local footer = make("Frame", {BackgroundColor3 = palette.Ink, BorderSizePixel = 0, Position = UDim2.new(0, 0, 1, -39), Size = UDim2.new(1, 0, 0, 39), ZIndex = 24}, panel)
local footerCash = label(footer, "$ 0 BANKED", 12, palette.Lime, {Position = UDim2.fromOffset(20, 6), Size = UDim2.new(0.5, -20, 0, 27)})
local footerRam = label(footer, "64 MB CAPACITY", 12, palette.Cyan, {Position = UDim2.new(0.5, 0, 0, 6), Size = UDim2.new(0.5, -20, 0, 27), TextXAlignment = Enum.TextXAlignment.Right})
local function layoutMenu()
	local short = panel.Size.Y.Offset < 430
	subtitle.Visible = not short
	tabs.Position = UDim2.fromOffset(20, short and 69 or 108)
	local top = tabs.Visible and (short and 126 or 168) or (short and 76 or 111)
	body.Position = UDim2.fromOffset(20, top)
	body.Size = UDim2.new(1, -40, 1, -top - 47)
end
local rowSerial = 0
local function clearContent(container)
	for _, child in ipairs(container:GetChildren()) do
		if child:IsA("GuiObject") then child:Destroy() end
	end
end
local function row(height, color)
	rowSerial += 1
	local item = make("Frame", {BackgroundColor3 = color or palette.Raised, Size = UDim2.new(1, 0, 0, height or 126), LayoutOrder = rowSerial, ZIndex = 23}, body)
	corner(item, 12)
	surfaceGradient(item, Color3.fromRGB(191, 209, 230))
	return item
end
local function paragraph(text, tint, height)
	local item = row(height or 80, palette.Panel)
	label(item, text, 15, tint or palette.Muted, {Size = UDim2.new(1, -10, 1, 0), TextWrapped = true, Font = Enum.Font.GothamMedium, TextYAlignment = Enum.TextYAlignment.Top})
	return item
end
local function pill(parent, text, tint, position, width)
	local holder = make("Frame", {BackgroundColor3 = tint, BackgroundTransparency = 0.86, Position = position, Size = UDim2.fromOffset(width or 106, 25), ZIndex = parent.ZIndex + 1}, parent)
	corner(holder, 7)
	label(holder, text, 11, tint, {Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center})
	return holder
end
local function preview(parent, factory, tint, position, size)
	local viewport = make("ViewportFrame", {
		Name = "ProductPreview", Position = position, Size = size, BackgroundColor3 = palette.Ink,
		BackgroundTransparency = 0.1, BorderSizePixel = 0, Ambient = Color3.fromRGB(175, 190, 220),
		LightColor = Color3.fromRGB(255, 246, 221), LightDirection = Vector3.new(-1, -1, -1), ZIndex = parent.ZIndex + 1,
	}, parent)
	corner(viewport, 11)
	stroke(viewport, tint:Lerp(palette.Ink, 0.6), 1)
	local camera = make("Camera", {FieldOfView = 35}, viewport)
	viewport.CurrentCamera = camera
	local world = make("WorldModel", {Name = "PreviewScene"}, viewport)
	table.insert(previews, {View = viewport, Camera = camera, World = world, Factory = factory, Model = nil, Offset = nil, Center = nil, Phase = #previews * 0.63})
	return viewport
end
local function cleanPreviews()
	for _, entry in ipairs(previews) do
		if entry.Model then entry.Model:Destroy() end
	end
	table.clear(previews)
end
local function loadPreview(entry)
	local ok, model = pcall(entry.Factory)
	if not ok or not model or not model:IsA("Model") then
		entry.Failed = true
		warn("[HTC] Menu preview could not load: " .. tostring(model))
		return
	end
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = false
		elseif descendant:IsA("ProximityPrompt") then descendant:Destroy() end
	end
	model.Parent = entry.World
	local cf, size = model:GetBoundingBox()
	local span = math.max(size.X, size.Y, size.Z, 1)
	entry.Model, entry.Center = model, cf.Position
	entry.Offset = Vector3.new(span * 0.9, span * 0.45, -span * 1.9)
	entry.Camera.CFrame = CFrame.lookAt(cf.Position + entry.Offset, cf.Position)
end
local function updatePreviews(time)
	if not menu or not veil.Visible then return end
	local lite = player:GetAttribute("HTCVisualQuality") == "Lite"
	local still = player:GetAttribute("HTCReducedMotion") == true
	local viewportTop = body.AbsolutePosition.Y
	local viewportBottom = viewportTop + body.AbsoluteSize.Y
	local loads, visible = 0, 0
	for _, entry in ipairs(previews) do
		local view = entry.View
		if view.Parent then
			local top = view.AbsolutePosition.Y
			local onScreen = top + view.AbsoluteSize.Y > viewportTop and top < viewportBottom
			if onScreen and visible < (lite and 6 or 10) then
				visible += 1
				if not entry.Model and not entry.Failed and loads < (lite and 1 or 2) then loadPreview(entry) loads += 1 end
				if entry.Model then
					local orbit = CFrame.Angles(0, still and 0 or math.sin(time * 0.55 + entry.Phase) * 0.22, 0)
					entry.Camera.CFrame = CFrame.lookAt(entry.Center + orbit:VectorToWorldSpace(entry.Offset), entry.Center)
				end
			elseif entry.Model then
				entry.Model:Destroy()
				entry.Model = nil
			end
		end
	end
end
local function isEquipped(uid)
	for _, equipped in ipairs(state and state.EquippedDrones or {}) do if equipped == uid then return true end end
	return false
end
local function bind(callback)
	table.insert(menuBindings, callback)
	callback()
end
local function gearMenu(category)
	local configKey = category == "Gadget" and "Gadgets" or category == "Backpack" and "Backpacks" or "Internet"
	local setup = row(162, palette.Ink)
	pill(setup, "YOUR NEXT UPGRADE", palette.Cyan, UDim2.fromOffset(14, 12), 164)
	local setupTitle = label(setup, "", 17, palette.White, {Position = UDim2.fromOffset(14, 43), Size = UDim2.new(1, -28, 0, 44), TextWrapped = true})
	local setupHint = label(setup, "", 13, palette.Muted, {Position = UDim2.fromOffset(14, 91), Size = UDim2.new(1, -28, 0, 57), TextWrapped = true})
	local function gearStat(tier)
		if category == "Internet" then return data(tier.UploadRate) .. "/s upload" end
		if category == "Gadget" then return "x" .. tostring(tier.Multiplier) .. " data" end
		return data(tier.Capacity) .. " RAM"
	end
	bind(function()
		local current = Config[configKey][state[category] or 1]
		local nextTier = Config[configKey][current.Id + 1]
		setupTitle.Text = current.Name .. (nextTier and "  >  " .. nextTier.Name or "  |  MAX TIER")
		setupHint.Text = nextTier and (gearStat(current) .. "  >  " .. gearStat(nextTier) .. "\n" .. ((state.Coins or 0) >= nextTier.Cost and "Ready to upgrade for $ " .. number(nextTier.Cost) or "Save $ " .. number(nextTier.Cost - (state.Coins or 0)) .. " more. Buy each tier in order.")) or (gearStat(current) .. "\nTop tier equipped. Drones and new worlds can boost your runs further.")
	end)
	if category == "Backpack" then
		paragraph("Death, resetting, or leaving loses unbanked RAM. Upload first.", palette.Gold, 60)
	end
	for _, tier in ipairs(Config[configKey]) do
		local tint = tier.Color or palette.Cyan
		local item = row(280)
		local outline = stroke(item, tint, 1)
		outline.Transparency = 0.8
		label(item, tier.Name, 19, palette.White, {Position = UDim2.fromOffset(14, 10), Size = UDim2.new(1, -28, 0, 36), TextWrapped = true})
		preview(item, function()
			if category == "Gadget" then return Models.CreateGadget(tier.Id, state.Faction) end
			if category == "Backpack" then return Models.CreateBackpack(tier.Id, state.Faction) end
			return Models.Create("Tower", CFrame.new(), {Color = palette.Cyan, Accent = palette.Lime, Tier = tier.Id})
		end, tint, UDim2.fromOffset(14, 54), UDim2.fromOffset(100, 104))
		local mainStat, detail
		if category == "Internet" then
			mainStat = data(tier.UploadRate) .. "/s"
			detail = "Upload speed\n" .. tostring(tier.StepReduction) .. " fewer QTE steps"
		elseif category == "Gadget" then
			mainStat = "x" .. tostring(tier.Multiplier) .. " DATA"
			detail = "Collection multiplier\n" .. tier.Kind .. " hardware"
		else
			mainStat = data(tier.Capacity)
			detail = "Unbanked capacity\nUpload to secure BitCash"
		end
		label(item, mainStat, 21, tint, {Position = UDim2.fromOffset(128, 54), Size = UDim2.new(1, -142, 0, 35), TextWrapped = true})
		label(item, detail, 13, palette.Muted, {Position = UDim2.fromOffset(128, 94), Size = UDim2.new(1, -142, 0, 46), TextWrapped = true})
		for level = 1, #Config[configKey] do
			local bar = make("Frame", {BackgroundColor3 = level <= tier.Id and tint or palette.Line, BackgroundTransparency = level <= tier.Id and 0 or 0.6, BorderSizePixel = 0, Position = UDim2.new(0, 128 + (level - 1) * 15, 0, 150), Size = UDim2.fromOffset(10, 5), ZIndex = 24}, item)
			corner(bar, 2)
		end
		local costLabel = label(item, "$ " .. number(tier.Cost), 19, palette.Lime, {Position = UDim2.fromOffset(14, 174), Size = UDim2.new(0.43, -12, 0, 34)})
		local funding = label(item, "", 12, palette.Muted, {Position = UDim2.fromOffset(14, 222), Size = UDim2.new(1, -28, 0, 48), TextWrapped = true})
		local purchase = button(item, "BUY", palette.Cyan, function(control)
			request("BuyUpgrade", {Category = category, Tier = tier.Id}, control)
		end, {Position = UDim2.new(0.43, 0, 0, 170), Size = UDim2.new(0.57, -14, 0, 44), TextSize = 13})
		bind(function()
			local owned = tonumber(state[category]) or 1
			local nextTier = tier.Id == owned + 1
			local affordable = (state.Coins or 0) >= tier.Cost
			local text = tier.Id <= owned and (tier.Id == owned and "EQUIPPED" or "OWNED") or not nextTier and "BUY PREVIOUS" or affordable and "BUY UPGRADE" or "SAVE $ " .. number(tier.Cost - (state.Coins or 0))
			enabled(purchase, nextTier and affordable and not busy.BuyUpgrade, text)
			costLabel.TextColor3 = affordable and palette.Lime or palette.Muted
			local seconds = (state.Income or 0) > 0 and math.ceil(math.max(0, tier.Cost - (state.Coins or 0)) / state.Income) or nil
			funding.Text = tier.Id <= owned and "Owned equipment stays through rebirth." or affordable and "Your bank covers this upgrade now." or seconds and "About " .. seconds .. "s of current base income to afford. Gear improves city runs." or "Build passive income or bank a city run to fund this upgrade."
			outline.Transparency = tier.Id == owned and 0.15 or nextTier and 0.4 or 0.85
			outline.Color = tier.Id == owned and palette.Lime or tint
		end)
	end
end
local function inventoryMenu()
	local top = row(154, palette.Panel)
	local count = label(top, "", 15, palette.White, {Size = UDim2.new(0.5, 0, 0, 46), TextWrapped = true})
	local bonuses = label(top, "", 13, palette.Lime, {Position = UDim2.fromOffset(0, 56), Size = UDim2.new(1, 0, 0, 40), TextWrapped = true})
	local materials = label(top, "", 13, palette.Gold, {Position = UDim2.fromOffset(0, 106), Size = UDim2.new(1, 0, 0, 36), TextWrapped = true})
	local equip = button(top, "EQUIP BEST", palette.Lime, function(control) request("EquipBest", {}, control) end, {AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0.5, -8, 0, 46), TextSize = 13})
	bind(function()
		count.Text = tostring(#(state.EquippedDrones or {})) .. "/3 ACTIVE\n" .. tostring(#(state.OwnedDrones or {})) .. " owned"
		local boost = state.DroneBonuses or Config.GetDroneBonuses(state)
		bonuses.Text = "CREW  x" .. string.format("%.2f", boost.Income) .. " cash   x" .. string.format("%.2f", boost.Data) .. " data   x" .. string.format("%.2f", boost.Speed) .. " speed"
		materials.Text = number(Client.Expansion().Materials or 0) .. " UPGRADE MATERIALS  /  Salvage unprotected duplicates to earn more."
		enabled(equip, #(state.OwnedDrones or {}) > 0 and not busy.EquipBest and not busy.Expansion)
	end)
	local filters = row(54, palette.Panel)
	button(filters, "SHOW: " .. string.upper(droneFilter), palette.Raised, function()
		local choices = {"All", "Equipped", "Favorites"}
		droneFilter = choices[(table.find(choices, droneFilter) or 1) % #choices + 1]
		Client.DronePage = 1
		renderMenu("Drones")
	end, {Size = UDim2.new(0.5, -5, 0, 44), TextSize = 12, TextColor3 = palette.White})
	button(filters, "SORT: " .. string.upper(droneSort), palette.Raised, function()
		droneSort = droneSort == "Power" and "Rarity" or "Power"
		renderMenu("Drones")
	end, {Position = UDim2.fromScale(0.5, 0), Size = UDim2.new(0.5, -5, 0, 44), TextSize = 12, TextColor3 = palette.White})
	local owned, ex = {}, Client.Expansion()
	for _, drone in ipairs(state.OwnedDrones or {}) do
		if droneFilter == "All" or droneFilter == "Equipped" and isEquipped(drone.Uid) or droneFilter == "Favorites" and (ex.DroneFavorites or {})[drone.Uid] then table.insert(owned, drone) end
	end
	table.sort(owned, function(a, b)
		local da, db = Config.GetDrone(a.Id), Config.GetDrone(b.Id)
		local function rank(d, uid)
			if not d then return 0 end
			return droneSort == "Rarity" and Config.Rarities[d.Rarity].Order or (d.IncomeBonus + d.DataBonus + d.SpeedBonus) * (1 + ((ex.DroneLevels or {})[uid] or 0) * Config.Expansion.DroneLevelBonus)
		end
		local oa, ob = rank(da, a.Uid), rank(db, b.Uid)
		if oa ~= ob then return oa > ob end
		return tostring(a.Uid) < tostring(b.Uid)
	end)
	local first, last, page, pages = Client.PageBounds(#owned, Client.DronePage, 8)
	Client.DronePage = page
	if #owned == 0 then
		local empty = Client.Card("No matching drones", #(state.OwnedDrones or {}) == 0 and "Visit a capsule pad to meet your first crewmate, then equip it here." or "Change the filter, equip a crew or mark a favorite to fill this view.", 194)
		Client.CardButton(empty, "OPEN CAPSULE LAB", function() renderMenu("Capsules") end)
	end
	if pages > 1 then
		local pager = row(74, palette.Panel)
		local prev = Client.CardButton(pager, "PREVIOUS", function() Client.DronePage -= 1 renderMenu("Drones") end, palette.Raised, 1, 3)
		label(pager, page .. " / " .. pages, 13, palette.White, {Position = UDim2.new(1/3, 0, 0, 26), Size = UDim2.new(1/3, 0, 0, 30), TextXAlignment = Enum.TextXAlignment.Center})
		local nextPage = Client.CardButton(pager, "NEXT", function() Client.DronePage += 1 renderMenu("Drones") end, palette.Cyan, 3, 3)
		enabled(prev, page > 1)
		enabled(nextPage, page < pages)
	end
	for index = first, last do
		local ownedDrone = owned[index]
		local drone = Config.GetDrone(ownedDrone.Id)
		if not drone then continue end
		local rarity, uid = Config.Rarities[drone.Rarity], ownedDrone.Uid
		local level = (ex.DroneLevels or {})[uid] or 0
		local multiplier = 1 + level * Config.Expansion.DroneLevelBonus
		local item = row(416)
		item:SetAttribute("DroneUid", uid)
		local outline = stroke(item, rarity.Color, 1.5)
		label(item, drone.Name, 20, palette.White, {Position = UDim2.fromOffset(14, 9), Size = UDim2.new(1, -28, 0, 34), TextWrapped = true})
		preview(item, function() return Models.CreateDrone(ownedDrone.Id) end, rarity.Color, UDim2.fromOffset(14, 52), UDim2.fromOffset(100, 112))
		pill(item, string.upper(drone.Rarity), rarity.Color, UDim2.fromOffset(128, 52), 108)
		label(item, "+" .. math.floor(drone.IncomeBonus * multiplier * 100) .. "% CASH\n+" .. math.floor(drone.DataBonus * multiplier * 100) .. "% DATA\n+" .. math.floor(drone.SpeedBonus * multiplier * 100) .. "% SPEED", 13, palette.White, {Position = UDim2.fromOffset(128, 86), Size = UDim2.new(1, -142, 0, 78), TextYAlignment = Enum.TextYAlignment.Top})
		local status = label(item, "", 12, palette.Lime, {Position = UDim2.fromOffset(14, 174), Size = UDim2.new(1, -28, 0, 28)})
		local toggle = button(item, "EQUIP", palette.Cyan, function(control) request(isEquipped(uid) and "UnequipDrone" or "EquipDrone", {Uid = uid}, control) end, {Name = "DroneEquip", Position = UDim2.fromOffset(14, 210), Size = UDim2.new(0.5, -20, 0, 44), TextSize = 12})
		local favorite = button(item, "", palette.Gold, function(control) Client.Action("Favorite", {Uid = uid}, control) end, {Name = "DroneFavorite", Position = UDim2.new(0.5, 6, 0, 210), Size = UDim2.new(0.5, -20, 0, 44), TextSize = 12})
		local upgrade = button(item, "", palette.Lime, function(control) Client.Action("UpgradeDrone", {Uid = uid}, control) end, {Name = "DroneUpgrade", Position = UDim2.fromOffset(14, 264), Size = UDim2.new(1, -28, 0, 44), TextSize = 13})
		local salvage = button(item, "", palette.Raised, function(control)
			if Client.SalvageConfirm == uid then
				Client.SalvageConfirm = nil
				Client.Action("Salvage", {Uid = uid}, control)
			else
				Client.SalvageConfirm = uid
				control.Text = "CONFIRM: RECYCLE THIS COPY"
				task.delay(8, function() if not destroyed and Client.SalvageConfirm == uid and control.Parent then Client.SalvageConfirm = nil for _, callback in ipairs(menuBindings) do callback() end end end)
			end
		end, {Name = "DroneSalvage", Position = UDim2.fromOffset(14, 318), Size = UDim2.new(1, -28, 0, 44), TextSize = 12, TextColor3 = palette.White})
		label(item, "Favorites and active drones cannot be recycled.", 11, palette.Muted, {Position = UDim2.fromOffset(14, 372), Size = UDim2.new(1, -28, 0, 30), TextWrapped = true})
		bind(function()
			local current = Client.Expansion()
			local active, protected = isEquipped(uid), (current.DroneFavorites or {})[uid] == true
			local currentLevel = (current.DroneLevels or {})[uid] or 0
			local cost = Config.Expansion.DroneUpgradeBase * (currentLevel + 1)
			status.Text = "LEVEL " .. currentLevel .. "/" .. Config.Expansion.DroneMaxLevel .. "  /  " .. (active and "ACTIVE" or "IN COLLECTION")
			outline.Thickness = active and 2.5 or 1
			enabled(toggle, (active or #(state.EquippedDrones or {}) < Config.MaxEquippedDrones) and not busy.EquipDrone and not busy.UnequipDrone and not busy.Expansion, active and "UNEQUIP" or "EQUIP")
			enabled(favorite, not busy.Expansion, protected and "FAVORITE: ON" or "FAVORITE: OFF")
			enabled(upgrade, currentLevel < Config.Expansion.DroneMaxLevel and (current.Materials or 0) >= cost and not busy.Expansion, currentLevel >= Config.Expansion.DroneMaxLevel and "MAX LEVEL" or "UPGRADE  " .. cost .. " MATERIALS")
			local allowed = Client.SalvageAllowed(state.OwnedDrones or {}, state.EquippedDrones or {}, current.DroneFavorites or {}, uid)
			enabled(salvage, allowed and not busy.Expansion, Client.SalvageConfirm == uid and "CONFIRM: RECYCLE THIS COPY" or allowed and "RECYCLE COPY  +" .. tostring(Config.Expansion.SalvageYield[drone.Rarity]) .. " MATERIALS" or "PROTECTED / LAST COPY")
		end)
	end
end
local function capsuleMenu()
	paragraph("Walk to the capsule pad in its world, then open a roll here. Every roll gives one drone; rarity odds are shown below. Collection limit: 200 drones.", palette.Muted, 94)
	for _, capsule in ipairs(Config.Capsules) do
		local item = row(380)
		label(item, capsule.Name, 21, palette.Gold, {Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -28, 0, 30)})
		local world = Config.GetWorld(capsule.WorldId)
		preview(item, function() return Models.Create("Capsule", CFrame.new(), {Color = world.Color, Accent = world.Accent, Tier = capsule.Id, Text = capsule.Name}) end, world.Color, UDim2.fromOffset(14, 48), UDim2.fromOffset(100, 104))
		label(item, world.Name, 15, palette.White, {Position = UDim2.fromOffset(128, 48), Size = UDim2.new(1, -142, 0, 50), TextWrapped = true})
		label(item, capsule.RequiredRebirths .. "+ REBIRTHS\n$ " .. number(capsule.Cost) .. " per roll", 13, palette.Gold, {Position = UDim2.fromOffset(128, 102), Size = UDim2.new(1, -142, 0, 45), TextWrapped = true})
		local total = 0
		for _, weight in pairs(capsule.Weights) do total += weight end
		for index, rarityName in ipairs({"Common", "Uncommon", "Rare", "Epic", "Mythic"}) do
			local weight = capsule.Weights[rarityName] or 0
			local fraction = weight / math.max(total, 1)
			local tint = Config.Rarities[rarityName].Color
			label(item, rarityName, 12, tint, {Position = UDim2.fromOffset(14, 157 + (index - 1) * 23), Size = UDim2.fromOffset(85, 21)})
			local track = make("Frame", {BackgroundColor3 = palette.Ink, BorderSizePixel = 0, Position = UDim2.new(0, 102, 0, 164 + (index - 1) * 23), Size = UDim2.new(1, -172, 0, 6), ZIndex = 24}, item)
			corner(track, 3)
			local fill = make("Frame", {BackgroundColor3 = tint, BorderSizePixel = 0, Size = UDim2.fromScale(fraction, 1), ZIndex = 25}, track)
			corner(fill, 3)
			label(item, string.format("%.1f%%", 100 * fraction), 12, palette.White, {Position = UDim2.new(1, -65, 0, 157 + (index - 1) * 23), Size = UDim2.fromOffset(51, 21), TextXAlignment = Enum.TextXAlignment.Right})
		end
		local pity = label(item, "", 12, palette.Gold, {Position = UDim2.fromOffset(14, 277), Size = UDim2.new(1, -28, 0, 40), TextWrapped = true})
		local roll = button(item, "OPEN", palette.Gold, function(control)
			local response = request("RollCapsule", {Id = capsule.Id}, control)
			if response and response.Ok and response.Result then
				local result = response.Result
				notify("New crew member: " .. tostring(result.Name) .. " (" .. tostring(result.Rarity) .. ")", "success")
			end
		end, {Position = UDim2.fromOffset(14, 326), Size = UDim2.new(1, -28, 0, 44)})
		bind(function()
			local count = (Client.Expansion().CapsulePity or {})[tostring(capsule.Id)] or 0
			pity.Text = "Guaranteed " .. Config.Expansion.PityRarity .. "+ within " .. math.max(1, Config.Expansion.PityThreshold - count) .. " rolls. Base odds are shown above."
			local unlocked = (state.Rebirths or 0) >= capsule.RequiredRebirths
			local afford = (state.Coins or 0) >= capsule.Cost
			local correctWorld = state.World == capsule.WorldId
			local full = #(state.OwnedDrones or {}) >= 200
			local text = not unlocked and "NEED " .. capsule.RequiredRebirths .. " REBIRTHS" or full and "COLLECTION FULL" or not correctWorld and "VISIT WORLD " .. capsule.WorldId or not afford and "SAVE $ " .. number(capsule.Cost - (state.Coins or 0)) or "OPEN AT PAD  $ " .. number(capsule.Cost)
			enabled(roll, unlocked and correctWorld and not full and afford and not busy.RollCapsule, text)
		end)
	end
end
local function worldsMenu()
	paragraph("Walk to the matching portal before choosing a destination. Home returns you to your base only when RAM is empty. Travel is blocked during combat or hacking.", palette.Muted, 96)
	for _, world in ipairs(Config.Worlds) do
		local item = row(238)
		local outline = stroke(item, world.Color, 1.5)
		outline.Transparency = 0.55
		label(item, world.Name, 20, palette.White, {Position = UDim2.fromOffset(14, 9), Size = UDim2.new(1, -28, 0, 50), TextWrapped = true})
		preview(item, function() return Models.Create("Portal", CFrame.new(), {Color = world.Color, Accent = world.Accent, Text = world.Name}) end, world.Color, UDim2.fromOffset(14, 65), UDim2.fromOffset(108, 108))
		label(item, "x" .. world.Multiplier, 32, world.Accent, {Position = UDim2.fromOffset(138, 65), Size = UDim2.new(1, -152, 0, 42)})
		label(item, "DATA REWARDS\n" .. world.RequiredRebirths .. " rebirths required", 13, palette.Muted, {Position = UDim2.fromOffset(138, 109), Size = UDim2.new(1, -152, 0, 58), TextWrapped = true})
		local travel = button(item, "TRAVEL", world.Color, function(control)
			local response = request("Teleport", {WorldId = world.Id}, control)
			if response and response.Ok then closeMenu() end
		end, {Position = UDim2.fromOffset(14, 185), Size = UDim2.new(1, -28, 0, 44)})
		bind(function()
			local unlocked = (state.Rebirths or 0) >= world.RequiredRebirths
			enabled(travel, unlocked and state.World ~= world.Id and not busy.Teleport, not unlocked and "NEED " .. world.RequiredRebirths .. " REBIRTHS" or state.World == world.Id and "CURRENT WORLD" or "USE PORTAL  >  WORLD " .. world.Id)
			outline.Transparency = state.World == world.Id and 0.05 or 0.55
		end)
	end
end
local function rebirthMenu()
	paragraph("Rebirth resets BitCash to $150, empties RAM, and clears all base purchases. Keep your Internet, gadgets, backpacks, drones and faction. Your rebirth count boosts income and unlocks more floors and worlds.", palette.White, 126)
	local upcoming = {}
	local nextCount = (state.Rebirths or 0) + 1
	for _, floor in ipairs(Config.Floors) do if floor.RequiredRebirths == nextCount then table.insert(upcoming, floor.Name) end end
	for _, world in ipairs(Config.Worlds) do if world.RequiredRebirths == nextCount then table.insert(upcoming, world.Name) end end
	local before = 1 + (state.Rebirths or 0) * Config.Rebirth.IncomeBonus
	local after = 1 + nextCount * Config.Rebirth.IncomeBonus
	paragraph("REBIRTH " .. nextCount .. "  |  Base income x" .. string.format("%.2f", before) .. " > x" .. string.format("%.2f", after) .. "\n" .. (#upcoming > 0 and "New access: " .. table.concat(upcoming, " + ") or "Permanent income growth. Your equipment stays with you."), palette.Gold, 90)
	local summary = row(152)
	local price = label(summary, "", 20, palette.Gold, {Position = UDim2.fromOffset(14, 10), Size = UDim2.new(1, -28, 0, 28)})
	local savingsTrack = make("Frame", {BackgroundColor3 = palette.Ink, BorderSizePixel = 0, Position = UDim2.fromOffset(14, 51), Size = UDim2.new(1, -28, 0, 12), ZIndex = 24}, summary)
	corner(savingsTrack, 6)
	local savingsFill = make("Frame", {BackgroundColor3 = palette.Gold, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), ZIndex = 25}, savingsTrack)
	corner(savingsFill, 6)
	local savingsText = label(summary, "", 12, palette.Muted, {Position = UDim2.fromOffset(14, 68), Size = UDim2.new(1, -28, 0, 25)})
	local rebirth = button(summary, "REBIRTH", palette.Gold, function(control)
		request("Rebirth", {}, control)
	end, {Position = UDim2.fromOffset(14, 101), Size = UDim2.new(1, -28, 0, 42)})
	bind(function()
		local cost = state.RebirthCost or Config.GetRebirthCost(state.Rebirths or 0)
		price.Text = "Next rebirth: $ " .. number(cost)
		motion(savingsFill, 0.25, {Size = UDim2.fromScale(math.clamp((state.Coins or 0) / cost, 0, 1), 1)})
		savingsText.Text = (state.Coins or 0) >= cost and "READY TO REBUILD  |  Next rebirth: " .. tostring((state.Rebirths or 0) + 1) or "$ " .. number(cost - (state.Coins or 0)) .. " left to earn"
		enabled(rebirth, (state.Coins or 0) >= cost and not busy.Rebirth, (state.Coins or 0) >= cost and "CONFIRM REBIRTH" or "EARN MORE BITCASH")
	end)
	for _, floor in ipairs(Config.Floors) do
		local item = row(104)
		local unlocked = (state.Rebirths or 0) >= floor.RequiredRebirths
		local badge = make("Frame", {BackgroundColor3 = unlocked and palette.Lime or palette.Ink, Position = UDim2.fromOffset(14, 17), Size = UDim2.fromOffset(54, 64), ZIndex = 24}, item)
		corner(badge, 11)
		label(badge, tostring(floor.Id), 32, unlocked and palette.Ink or palette.Muted, {Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center})
		label(item, floor.Name, 17, palette.White, {Position = UDim2.fromOffset(82, 8), Size = UDim2.new(1, -96, 0, 43), TextWrapped = true})
		label(item, (unlocked and "UNLOCKED" or floor.RequiredRebirths .. " REBIRTHS") .. "  |  x" .. floor.Multiplier .. " production", 12, unlocked and palette.Lime or palette.Muted, {Position = UDim2.fromOffset(82, 58), Size = UDim2.new(1, -96, 0, 33), TextWrapped = true})
	end
end
local function factionMenu()
	if state and state.Faction then
		local current = Config.Factions[state.Faction]
		local identity = row(108, palette.Ink)
		pill(identity, "YOUR FACTION", current.Color, UDim2.fromOffset(14, 11), 130)
		label(identity, current.Name, 21, current.Color, {Position = UDim2.fromOffset(14, 40), Size = UDim2.new(1, -28, 0, 30)})
		label(identity, "Equipped city weapon: " .. current.Weapon, 13, palette.White, {Position = UDim2.fromOffset(14, 74), Size = UDim2.new(1, -28, 0, 24)})
		paragraph("Switching factions permanently erases ALL progress: BitCash, RAM, base purchases, floors, rebirths, Internet, gadgets, backpacks and every drone. This cannot be undone.", palette.Red, 124)
		local opposite = state.Faction == "Offensive" and "Defensive" or "Offensive"
		local faction = Config.Factions[opposite]
		local stake = row(76, palette.Ink)
		label(stake, "Progress that will be erased", 16, palette.Red, {Position = UDim2.fromOffset(14, 7), Size = UDim2.new(1, -28, 0, 28)})
		label(stake, "$ " .. number(state.Coins) .. "  |  " .. (state.Rebirths or 0) .. " rebirths  |  " .. #(state.OwnedDrones or {}) .. " drones", 13, palette.White, {Position = UDim2.fromOffset(14, 38), Size = UDim2.new(1, -28, 0, 28), TextWrapped = true})
		local item = row(202)
		label(item, "Switch to " .. faction.Name, 20, faction.Color, {Position = UDim2.fromOffset(14, 10), Size = UDim2.new(1, -28, 0, 46), TextWrapped = true})
		label(item, "Type RESET below to confirm the complete wipe.", 14, palette.White, {Position = UDim2.fromOffset(14, 59), Size = UDim2.new(1, -28, 0, 34), TextWrapped = true})
		local input = make("TextBox", {BackgroundColor3 = palette.Ink, TextColor3 = palette.White, PlaceholderColor3 = palette.Muted, Text = "", PlaceholderText = "RESET", ClearTextOnFocus = false, Font = Enum.Font.GothamBold, TextSize = 20, Size = UDim2.new(1, -28, 0, 42), Position = UDim2.fromOffset(14, 101), ZIndex = 24}, item)
		corner(input, 8)
		local inputStroke = stroke(input, palette.Line)
		input.Focused:Connect(function() motion(inputStroke, 0.15, {Color = palette.Red, Thickness = 2}) end)
		input.FocusLost:Connect(function() motion(inputStroke, 0.15, {Color = palette.Line, Thickness = 1.5}) end)
		local confirm = button(item, "ERASE PROGRESS & SWITCH", palette.Red, function(control)
			if input.Text ~= "RESET" then return end
			local response = request("SwitchFaction", {Faction = opposite, Confirm = "RESET"}, control)
			if response and response.Ok then closeMenu() end
		end, {Position = UDim2.fromOffset(14, 151), Size = UDim2.new(1, -28, 0, 40), TextSize = 14})
		enabled(confirm, false)
		input:GetPropertyChangedSignal("Text"):Connect(function() enabled(confirm, input.Text == "RESET" and not busy.SwitchFaction) end)
	else
		paragraph("Own a corner of the city. Build a server empire, fill your RAM, and outplay the other faction. Your base is safe; the city is contested.", palette.White, 88)
		for _, factionId in ipairs({"Offensive", "Defensive"}) do
			local faction = Config.Factions[factionId]
			local item = row(278)
			stroke(item, faction.Color, 2)
			label(item, faction.Name, 23, faction.Color, {Position = UDim2.fromOffset(16, 10), Size = UDim2.new(1, -32, 0, 38)})
			preview(item, function() return Models.Create("Server", CFrame.new(), {Color = faction.Color, Accent = faction.Accent, Faction = factionId, Text = faction.Name}) end, faction.Color, UDim2.fromOffset(16, 56), UDim2.fromOffset(108, 126))
			label(item, faction.Description, 15, palette.White, {Position = UDim2.fromOffset(138, 56), Size = UDim2.new(1, -154, 0, 126), Font = Enum.Font.GothamMedium, TextWrapped = true})
			label(item, "City weapon: " .. faction.Weapon, 13, faction.Accent, {Position = UDim2.fromOffset(16, 190), Size = UDim2.new(1, -32, 0, 30)})
			button(item, "JOIN " .. string.upper(factionId), faction.Color, function(control)
				local response = request("ChooseFaction", {Faction = factionId}, control)
				if response and response.Ok then closeMenu() end
			end, {Position = UDim2.fromOffset(16, 227), Size = UDim2.new(1, -32, 0, 42)})
		end
	end
end

local function guideMenu()
	if guideSection == "Practice" then Client.TrainingMenu() return end
	if guideSection == "Route" then
		local summary = row(142, palette.Ink)
		pill(summary, "YOUR NEXT MOVE", palette.Lime, UDim2.fromOffset(14, 12), 142)
		local goal = label(summary, objectiveTitle.Text, 17, palette.White, {Position = UDim2.fromOffset(14, 43), Size = UDim2.new(1, -28, 0, 42), TextWrapped = true})
		local detail = label(summary, objectiveDetail.Text, 12, palette.Muted, {Position = UDim2.fromOffset(14, 90), Size = UDim2.new(1, -28, 0, 40), TextWrapped = true})
		bind(function() goal.Text, detail.Text = objectiveTitle.Text, objectiveDetail.Text end)
		local steps = {
			{"01", "BUILD YOUR INCOME", "Buy the conveyor, then the first dropper using the pads inside your base. Machines keep earning while you explore.", palette.Lime},
			{"02", "CONNECT TO THE CITY", "Hold E at a city device. Press the highlighted Q / W / E / R / A / S / D / F key, or tap its target. Every completed connection fills RAM.", palette.Cyan},
			{"03", "UPLOAD TO KEEP IT", "Carry RAM back to your upload station and tap UPLOAD RAM. Death, resetting, or leaving loses unbanked RAM. Home works with empty RAM only.", palette.Gold},
			{"04", "UPGRADE YOUR RUN", "Internet shortens QTEs and speeds up uploads. Gadgets collect more data. Backpacks hold more. Equip up to three drones for shared bonuses.", palette.Cyan},
			{"05", "REBUILD AND EXPAND", "Review the Rebirth menu before resetting your base. New floors and worlds unlock as your rebirth count grows. Use the matching portal to travel.", palette.Gold},
		}
		for _, entry in ipairs(steps) do
			local item = row(150)
			pill(item, entry[1], entry[4], UDim2.fromOffset(14, 12), 36)
			label(item, entry[2], 14, entry[4], {Position = UDim2.fromOffset(60, 12), Size = UDim2.new(1, -74, 0, 25)})
			label(item, entry[3], 14, palette.White, {Position = UDim2.fromOffset(14, 46), Size = UDim2.new(1, -28, 0, 92), TextWrapped = true, Font = Enum.Font.GothamMedium, TextYAlignment = Enum.TextYAlignment.Top})
		end
		paragraph("CITY COMBAT  |  Rival factions can steal " .. math.floor(Config.PvP.StealFraction * 100) .. "% of unbanked RAM and stun for " .. Config.PvP.StunDuration .. "s. Attacks recharge in " .. Config.PvP.Cooldown .. "s. Bases block combat; they do not protect RAM from death or leaving.", palette.Muted, 112)
		return
	end
	local settingHeader = row(90, palette.Panel)
	label(settingHeader, "Graphics + comfort", 21, palette.White, {Size = UDim2.new(1, 0, 0, 30)})
	local saveStatus = label(settingHeader, "", 13, palette.Muted, {Name = "SettingsSaveStatus", Position = UDim2.fromOffset(0, 32), Size = UDim2.new(1, 0, 0, 50), TextWrapped = true})
	bind(function()
		local retrying = state.SaveStatus == "Save retry pending" or state.SaveStatus == "Session expired"
		saveStatus.Text = settingsMessage or (not settingsReady and "Loading your saved preferences..." or settingsPending and "Updating your preferences..." or state.SaveStatus == "Studio session only" and "Studio: changes last for this test session." or retrying and "Active for this session. Account saving is unavailable or retrying." or state.SaveStatus == "Saving" and "Saving preferences to your account..." or "Preferences are saved with your account in this game.")
		saveStatus.TextColor3 = (settingsMessage or retrying) and palette.Gold or palette.Muted
	end)
	local settings = {
		{Title = "LOW DETAIL MODE", Description = "Reduce distant and tiny scenery, shadows, local lights and decorative effects. 3D menu previews use a smaller rendering budget.", Key = "LowDetail"},
		{Title = "REDUCED MOTION", Description = "Reduce menu movement, preview orbit and decorative motion. QTE timing stays unchanged.", Key = "ReducedMotion"},
	}
	for _, setting in ipairs(settings) do
		local isQuality = setting.Key == "LowDetail"
		local item = row(isQuality and 274 or 228)
		local outline = stroke(item, palette.Cyan, 1.5)
		outline.Transparency = 0.5
		label(item, setting.Title, 18, palette.White, {Position = UDim2.fromOffset(14, 10), Size = UDim2.new(1, -28, 0, 30)})
		local badge = pill(item, "", palette.Cyan, UDim2.fromOffset(14, 47), 174)
		badge.Name = setting.Key .. "Status"
		local badgeText = badge:FindFirstChildOfClass("TextLabel")
		badgeText.Name = "StatusText"
		label(item, setting.Description, 13, palette.Muted, {Position = UDim2.fromOffset(14, 84), Size = UDim2.new(1, -28, 0, isQuality and 88 or 76), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top})
		if isQuality then
			label(item, "Gameplay and rewards stay the same.", 12, palette.White, {Position = UDim2.fromOffset(14, 180), Size = UDim2.new(1, -28, 0, 30), TextWrapped = true})
		end
		local toggle = button(item, "", palette.Cyan, function()
			updateSettings(setting.Key, not confirmedSettings[setting.Key], true)
		end, {Name = setting.Key .. "Toggle", Position = UDim2.fromOffset(14, isQuality and 222 or 176), Size = UDim2.new(1, -28, 0, 44), TextSize = 14})
		bind(function()
			local active = confirmedSettings[setting.Key]
			local tint = active and palette.Lime or palette.Cyan
			outline.Color, badge.BackgroundColor3, badgeText.TextColor3, toggle.BackgroundColor3 = tint, tint, tint, tint
			badgeText.Text = not settingsReady and "LOADING PREFERENCES" or isQuality and (active and "LOW DETAIL ACTIVE" or "FULL DETAIL ACTIVE") or (active and "CALMER MOVEMENT" or "FULL MOTION ACTIVE")
			enabled(toggle, settingsReady and not settingsPending, settingsPending and settingsPendingKey == setting.Key and "UPDATING..." or setting.Title .. (active and ": ON" or ": OFF"))
		end)
	end
	Client.SettingsRows()
end

-- Independent feature controllers share the existing shell and server authority.
function Client.Expansion()
	return state and state.Expansion or {}
end
function Client.ClearMenu()
	for _, cleanup in ipairs(Client.MenuCleanup) do cleanup() end
	table.clear(Client.MenuCleanup)
	Client.MapView = nil
	Client.SalvageConfirm = nil
end
function Client.Action(op, payload, control)
	payload = payload or {}
	payload.Op = op
	return request("Expansion", payload, control)
end
function Client.Tabs(entries, selected, callback)
	tabs.Visible = true
	layoutMenu()
	for index, entry in ipairs(entries) do
		button(tabs, entry[2], selected == entry[1] and palette.Cyan or palette.Raised, function() callback(entry[1]) end, {Size = UDim2.fromOffset(142, 44), TextSize = 13, LayoutOrder = index, TextColor3 = selected == entry[1] and palette.Ink or palette.White})
	end
end
function Client.Card(heading, description, height, tint)
	local card = row(height or 192)
	label(card, heading, 19, tint or palette.White, {Position = UDim2.fromOffset(14, 10), Size = UDim2.new(1, -28, 0, 32), TextWrapped = true})
	local detail = label(card, description or "", 13, palette.Muted, {Position = UDim2.fromOffset(14, 49), Size = UDim2.new(1, -28, 0, (height or 192) - 110), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Font = Enum.Font.GothamMedium})
	return card, detail
end
function Client.CardButton(card, text, callback, tint, column, total, name)
	column, total = column or 1, total or 1
	return button(card, text, tint or palette.Cyan, callback, {Name = name or text:gsub("[^%w]", ""), Position = UDim2.new((column - 1) / total, 14, 1, -55), Size = UDim2.new(1 / total, -28, 0, 44), TextSize = 13})
end
function Client.Progress(card, y, tint)
	local track = make("Frame", {Position = UDim2.fromOffset(14, y), Size = UDim2.new(1, -28, 0, 6), BackgroundColor3 = palette.Ink, BorderSizePixel = 0, ZIndex = 24}, card)
	corner(track, 3)
	local fill = make("Frame", {Size = UDim2.fromScale(0, 1), BackgroundColor3 = tint or palette.Cyan, BorderSizePixel = 0, ZIndex = 25}, track)
	corner(fill, 3)
	return fill
end
function Client.Route(position, text)
	if tostring(typeof(position)) ~= "Vector3" then notify("This destination is not loaded yet. Move closer or use its world portal.", "info") return end
	player:SetAttribute("HTCNavLabel", tostring(text or "Selected destination"))
	player:SetAttribute("HTCNavTarget", position)
	closeMenu()
	refreshObjective()
	notify("Route selected: " .. tostring(text or "destination"), "success")
end
function Client.Activity(name)
	local city = workspace:FindFirstChild("HackTheCity")
	local activities = city and city:FindFirstChild("Activities")
	return activities and activities:FindFirstChild(name, true)
end
function Client.Position(object)
	if not object or not object.Parent then return nil end
	if object:IsA("BasePart") then return object.Position end
	if object:IsA("Model") then return object:GetPivot().Position end
	return nil
end
function Client.Until(timestamp)
	return math.max(0, math.ceil((tonumber(timestamp) or 0) - workspace:GetServerTimeNow()))
end
function Client.Signature()
	local ex, values = Client.Expansion(), {tostring(settingsRevision)}
	if menu == "Drones" then
		for _, item in ipairs(state.OwnedDrones or {}) do
			table.insert(values, item.Uid .. tostring((ex.DroneFavorites or {})[item.Uid]) .. tostring((ex.DroneLevels or {})[item.Uid]))
		end
		for _, loadout in ipairs(ex.DroneLoadouts or {}) do table.insert(values, table.concat(loadout, ",")) end
	elseif menu == "Operations" then
		local h, c = ex.Heist or {}, ex.Contracts or {}
		table.insert(values, tostring(h.Phase) .. tostring(h.Difficulty) .. tostring(c.Story) .. tostring(c.Choice))
		for _, member in ipairs(h.Members or {}) do table.insert(values, tostring(member.UserId) .. tostring(member.Role) .. tostring(member.Ready)) end
		local d = ex.Daily or {}
		for _, q in ipairs(d.Quests or {}) do table.insert(values, tostring(q.Id) .. tostring(q.Claimed)) end
		table.insert(values, tostring((ex.Login or {}).ClaimedToday) .. tostring(ex.SelectedTitle))
	elseif menu == "Profile" then
		local decor = ex.Decor or state.Decor or {}
		local selected = decor.Selected or {}
		table.insert(values, tostring(ex.Specialization) .. tostring(selected.Theme) .. tostring(selected.Sign) .. tostring(selected.Furniture) .. tostring(selected.Trophy) .. tostring(ex.SelectedTitle))
		if Client.ProfileTab == "History" then table.insert(values, tostring((ex.History or {})[1] and ex.History[1].Time) .. tostring(#(ex.History or {}))) end
	elseif menu == "Vendor" then
		local v = ex.Vendor or {}
		table.insert(values, tostring(v.WorldId) .. ":" .. tostring(v.Slot))
		for k in pairs(v.Bought or {}) do table.insert(values, tostring(k)) end
	elseif menu == "Shop" then
		for _, entry in ipairs(state.Shop or {}) do table.insert(values, tostring(entry.Key) .. tostring(entry.ProductId) .. tostring(entry.Available)) end
	end
	return ":" .. table.concat(values, ";")
end
function Client.ApplyAccessibility()
	if Client.AppliedSettings == settingsRevision then return end
	Client.AppliedSettings = settingsRevision
	local colors = Client.Palettes[confirmedSettings.ColorPalette] or {}
	for role, value in pairs(Client.OriginalPalette) do palette[role] = colors[role] or value end
	for _, item in ipairs(gui:GetDescendants()) do
		local base = item:GetAttribute("HTCBaseText")
		if base and (item:IsA("TextLabel") or item:IsA("TextButton")) then
			local scaled = math.floor(base * confirmedSettings.TextScale + 0.5)
			item.TextSize = scaled
			local cap = item:FindFirstChildOfClass("UITextSizeConstraint")
			if cap then cap.MaxTextSize = scaled end
		end
		for _, property in ipairs({"BackgroundColor3", "TextColor3", "Color"}) do
			local role = item:GetAttribute("HTCColor_" .. property)
			if role and palette[role] then item[property] = palette[role] end
		end
	end
	if Client.Resize then Client.Resize() end
end
function Client.ScaleRows()
	local factor = math.max(1, confirmedSettings.TextScale or 1)
	for _, item in ipairs(body:GetChildren()) do
		if item:IsA("Frame") and not item:GetAttribute("HTCRowScaled") then
			item:SetAttribute("HTCRowScaled", true)
			item.Size = UDim2.new(item.Size.X.Scale, item.Size.X.Offset, item.Size.Y.Scale, item.Size.Y.Offset * factor)
			for _, child in ipairs(item:GetDescendants()) do
				if child:IsA("GuiObject") and not child:GetAttribute("HTCMapMarker") then
					child.Position = UDim2.new(child.Position.X.Scale, child.Position.X.Offset, child.Position.Y.Scale, child.Position.Y.Offset * factor)
					child.Size = UDim2.new(child.Size.X.Scale, child.Size.X.Offset, child.Size.Y.Scale, child.Size.Y.Offset * factor)
				end
			end
		end
	end
end
function Client.SettingsRows()
	for _, setting in ipairs({
		{Key = "TextScale", Title = "TEXT SIZE", Detail = "Larger text and taller menu rows. Controls remain reachable on small screens.", Values = {0.85, 1, 1.15, 1.3}, Names = {"85%", "100%", "115%", "130%"}},
		{Key = "HUDSide", Title = "ACTION BUTTON SIDE", Detail = "Move Home, Upload, Attack and Dodge to your preferred hand. Standard movement controls stay available.", Values = {"Right", "Left"}},
		{Key = "ColorPalette", Title = "COLOR ACCESSIBILITY", Detail = "Choose a distinct interface and effect palette. Status words remain visible alongside every color.", Values = {"Default", "Deuteranopia", "Protanopia", "Tritanopia"}},
		{Key = "AmbientVolume", Title = "CITY AMBIENCE", Detail = "Volume for the city's local environment sounds. Other Roblox audio keeps its own volume.", Values = {0, 0.25, 0.5, 0.75, 1}, Names = {"OFF", "25%", "50%", "75%", "100%"}},
	}) do
		local card = Client.Card(setting.Title, setting.Detail, 200)
		local control = Client.CardButton(card, "", function()
			local index = table.find(setting.Values, confirmedSettings[setting.Key]) or 0
			updateSettings(setting.Key, setting.Values[index % #setting.Values + 1], true)
		end, palette.Cyan, nil, nil, setting.Key .. "Control")
		bind(function()
			local index = table.find(setting.Values, confirmedSettings[setting.Key])
			local value = setting.Names and index and setting.Names[index] or tostring(confirmedSettings[setting.Key])
			enabled(control, settingsReady and not settingsPending, settingsPending and settingsPendingKey == setting.Key and "UPDATING..." or value .. "  /  CHANGE")
		end)
	end
	local photo = Client.Card("Photo mode", "Use your safe base as a studio. Move the camera, frame your city and hide the HUD. Your character stays in the live world.", 202)
	local start = Client.CardButton(photo, "ENTER PHOTO MODE", function() Client.SetPhoto(true) end, palette.Gold, nil, nil, "EnterPhotoMode")
	bind(function() enabled(start, player:GetAttribute("InSafeZone") == true and (Client.Expansion().Mode or "City") == "City", player:GetAttribute("InSafeZone") and "ENTER PHOTO MODE" or "RETURN TO A SAFE BASE") end)
end
function Client.DroneTabs()
	Client.Tabs({{"Collection", "COLLECTION"}, {"Fuse", "FUSE 3-FOR-1"}, {"Loadouts", "LOADOUTS"}, {"Capsules", "CAPSULES"}}, menu == "Capsules" and "Capsules" or Client.DroneTab, function(id)
		if id == "Capsules" then renderMenu("Capsules") else Client.DroneTab = id renderMenu("Drones") end
	end)
end
function Client.FusionMenu()
	paragraph("Combine 3 unequipped, unfavorited drones of the same rarity into 1 higher-rarity drone up to Cyber-Apex. Upgraded drones refund 50% of invested salvage materials.", palette.Muted, 112)
	local ex = Client.Expansion()
	local equippedSet = {}
	for _, uid in ipairs(state.EquippedDrones or {}) do equippedSet[uid] = true end
	local favs = ex.DroneFavorites or {}
	local levels = ex.DroneLevels or {}
	for _, rarity in ipairs({"Common", "Uncommon", "Rare", "Epic", "Mythic"}) do
		local nextRarity = Config.FusionNextRarity(rarity)
		local rInfo = Config.Rarities[rarity]
		local nextInfo = Config.Rarities[nextRarity]
		local eligibleLevels = {}
		for _, entry in ipairs(state.OwnedDrones or {}) do
			local d = Config.GetDrone(entry.Id)
			if d and d.Rarity == rarity and not equippedSet[entry.Uid] and not favs[entry.Uid] then
				table.insert(eligibleLevels, levels[entry.Uid] or 0)
			end
		end
		table.sort(eligibleLevels)
		local previewRefund = #eligibleLevels >= 3 and Config.FusionRefund({eligibleLevels[1], eligibleLevels[2], eligibleLevels[3]}) or 0
		local desc = "Eligible " .. rarity .. " drones: " .. tostring(#eligibleLevels) .. " / 3 needed\nResult: 1 " .. (nextInfo.Display or nextRarity) .. " drone" .. (previewRefund > 0 and ("  |  Refund: +" .. tostring(previewRefund) .. " Mat") or "") .. "\nEquipped and favorited drones are always protected."
		local card = Client.Card(rarity .. " -> " .. (nextInfo.Display or nextRarity), desc, 212, nextInfo.Color or rInfo.Color)
		local fuseBtn = Client.CardButton(card, "", function(control)
			if Client.FuseConfirm == rarity then
				Client.FuseConfirm = nil
				Client.Action("Fuse", {Rarity = rarity}, control)
			else
				Client.FuseConfirm = rarity
				control.Text = "CONFIRM FUSE 3 " .. string.upper(rarity)
				task.delay(8, function()
					if not destroyed and Client.FuseConfirm == rarity and control.Parent then
						Client.FuseConfirm = nil
						for _, cb in ipairs(menuBindings) do cb() end
					end
				end)
			end
		end, nextInfo.Color or palette.Cyan, nil, nil, "Fuse" .. rarity)
		bind(function()
			local picked = Config.SelectFusionCandidates(state, rarity)
			local ok = picked ~= nil and not busy.Expansion
			enabled(fuseBtn, ok, Client.FuseConfirm == rarity and ("CONFIRM FUSE 3 " .. string.upper(rarity)) or ok and ("FUSE 3 " .. string.upper(rarity) .. " -> " .. string.upper(nextInfo.Display or nextRarity)) or ("NEED 3 UNPROTECTED " .. string.upper(rarity)))
		end)
	end
end
function Client.Loadouts()
	paragraph("Save up to three crews for different routes. A loadout uses drones you still own; each crew has at most three active companions.", palette.Muted, 96)
	for slot = 1, 3 do
		local card, text = Client.Card("Crew " .. slot, "", 210)
		local equip = Client.CardButton(card, "EQUIP CREW", function(control) Client.Action("EquipLoadout", {Slot = slot}, control) end, palette.Cyan, 1, 2, "EquipLoadout" .. slot)
		local save = Client.CardButton(card, "SAVE ACTIVE", function(control) Client.Action("SaveLoadout", {Slot = slot}, control) end, palette.Lime, 2, 2, "SaveLoadout" .. slot)
		bind(function()
			local names, ids = {}, (Client.Expansion().DroneLoadouts or {})[slot] or {}
			for _, uid in ipairs(ids) do
				for _, owned in ipairs(state.OwnedDrones or {}) do if owned.Uid == uid then local d = Config.GetDrone(owned.Id) table.insert(names, d and d.Name or owned.Id) break end end
			end
			text.Text = #names > 0 and table.concat(names, "  /  ") or "Empty crew. Equip your preferred drones, then save them here."
			enabled(equip, #ids > 0 and not busy.Expansion)
			enabled(save, #(state.EquippedDrones or {}) > 0 and not busy.Expansion)
		end)
	end
end
function Client.ProfileTabs()
	Client.Tabs({{"Specialist", "SPECIALIST"}, {"Insurance", "INSURANCE"}, {"History", "HISTORY"}, {"Decor", "BASE STYLE"}, {"Rebirth", "REBIRTH"}, {"Worlds", "WORLDS"}, {"Faction", "FACTION"}, {"Shop", "SUPPORT + SHOP"}}, menu == "Profile" and Client.ProfileTab or menu, function(id)
		if id == "Rebirth" or id == "Worlds" or id == "Faction" or id == "Shop" then renderMenu(id) else Client.ProfileTab = id renderMenu("Profile") end
	end)
end
function Client.Objective(titleText, detailText, progress, tint)
	local ex = Client.Expansion()
	local arena, heist = ex.Arena or {}, ex.Heist or {}
	if arena.Active then
		return "ARENA  " .. tostring(arena.Score or 0) .. " : " .. tostring(arena.OpponentScore or 0), "Attack your opponent; dodge the warning. " .. Client.Until(arena.EndsAt) .. "s left.", (arena.Score or 0) / math.max(1, Config.Expansion.ArenaScoreToWin), palette.Red
	elseif ex.Mode == "Heist" and heist.Phase == "Running" then
		return tostring(heist.Label or "Complete the heist"), "Crew progress " .. number(heist.Progress or 0) .. "/" .. number(heist.Required or 1) .. "  |  " .. Client.Until(heist.EndsAt) .. "s", (heist.Progress or 0) / math.max(1, heist.Required or 1), palette.Gold
	elseif (ex.Escort or {}).Joined then
		return "Escort the data courier", "Stay close and protect the route. Open Operations for details.", (ex.Escort or {}).Progress or 0, palette.Gold
	elseif tostring(typeof(player:GetAttribute("HTCNavTarget"))) == "Vector3" then
		local rootPart = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local distance = rootPart and (rootPart.Position - player:GetAttribute("HTCNavTarget")).Magnitude or 0
		return tostring(player:GetAttribute("HTCNavLabel") or "Selected destination"), "Follow the route. " .. math.floor(distance) .. " studs away. Map clears or changes it.", 0, palette.Cyan
	end
	return titleText, detailText, progress, tint
end
function Client.BaseBuilds()
	paragraph("Compare base purchases with their effective income. Conveyor figures are estimates; infrastructure may improve your layout without a direct cash return.", palette.Muted, 104)
	local floorRow = row(55, palette.Panel)
	Client.BuildFloor = Client.BuildFloor or 1
	for floor = 1, 4 do
		button(floorRow, "FLOOR " .. floor, Client.BuildFloor == floor and palette.Cyan or palette.Raised, function() Client.BuildFloor = floor renderMenu("Base") end, {Position = UDim2.new((floor - 1) / 4, 0, 0, 0), Size = UDim2.new(0.25, -5, 0, 44), TextSize = 11, TextColor3 = palette.White})
	end
	for _, build in ipairs(Config.TycoonButtons) do
		if build.Floor ~= Client.BuildFloor then continue end
		local card, text = Client.Card(build.Name, "", 244)
		local buy = Client.CardButton(card, "", function(control) request("BuyTycoon", {Id = build.Id}, control) end, palette.Lime, nil, nil, "Build" .. build.Id)
		bind(function()
			local calculation = (state.PurchasePreviews or {})[build.Id] or {}
			local owned = (state.Purchases or {})[build.Id]
			local unlocked = build.Floor <= (state.FloorCount or 1) and (not build.Prerequisite or (state.Purchases or {})[build.Prerequisite])
			text.Text = "$ " .. number(build.Cost) .. "  |  Current base $ " .. number(state.Income or 0) .. "/s\n" .. tostring(calculation.Mode or "Calculating") .. "  +$ " .. number(calculation.Increment or 0) .. "/s\n" .. (calculation.PaybackSeconds and "Estimated payback: " .. math.ceil(calculation.PaybackSeconds) .. "s" or "No direct passive-income payback")
			enabled(buy, not owned and unlocked and (state.Coins or 0) >= build.Cost and not busy.BuyTycoon, owned and "BUILT" or not unlocked and "UNLOCK FLOOR / PREVIOUS BUILD" or (state.Coins or 0) < build.Cost and "SAVE $ " .. number(build.Cost - (state.Coins or 0)) or "BUILD  $ " .. number(build.Cost))
		end)
	end
end
function Client.Contracts()
	local current = (Client.Expansion().Contracts or {}).Story or 1
	local definition = (Config.StoryContracts or {})[current]
	if definition then
		local card, text = Client.Card(definition.Name, definition.Description, 244, palette.Gold)
		local progress = Client.Progress(card, 170, palette.Gold)
		local claim = Client.CardButton(card, "CLAIM STORY REWARD", function(control) Client.Action("ClaimStory", {}, control) end, palette.Gold, nil, nil, "ClaimStory")
		bind(function()
			local amount = (Client.Expansion().Contracts or {}).Progress or 0
			text.Text = definition.Description .. "\n" .. number(amount) .. " / " .. number(definition.Target) .. "  |  Reward $ " .. number(definition.Reward)
			progress.Size = UDim2.fromScale(math.clamp(amount / math.max(1, definition.Target), 0, 1), 1)
			enabled(claim, amount >= definition.Target and not busy.Expansion, amount >= definition.Target and "CLAIM $ " .. number(definition.Reward) or "STORY IN PROGRESS")
		end)
	else paragraph("Story complete. Keep building your city through contracts, team heists and arena rounds.", palette.Gold, 98) end
	paragraph("Choose your next contract. Complete real city actions, then return to claim the reward. Switching replaces the current choice's progress.", palette.Muted, 110)
	for _, id in ipairs({"Hack", "Upload"}) do
		local target = Config.Expansion.ChoiceTarget[id]
		local card, text = Client.Card(id == "Hack" and "Connect the neighborhood" or "Bank your next haul", "", 216)
		local choose = Client.CardButton(card, "", function(control)
			if (Client.Expansion().Contracts or {}).Choice == id then Client.Action("ClaimChoice", {}, control) else Client.Action("ChooseContract", {Id = id}, control) end
		end, palette.Cyan, nil, nil, "Contract" .. id)
		bind(function()
			local contract = Client.Expansion().Contracts or {}
			local active = contract.Choice == id
			local progress = active and contract.ChoiceProgress or 0
			text.Text = (id == "Hack" and "Complete " .. target .. " city connections." or "Upload " .. data(target) .. " of real RAM.") .. "\n" .. (active and "ACTIVE  " .. number(progress) .. " / " .. number(target) or "AVAILABLE") .. "  |  $ " .. number(Config.Expansion.ChoiceReward)
			enabled(choose, not busy.Expansion and (not active or progress >= target), active and (progress >= target and "CLAIM CONTRACT" or "CONTRACT IN PROGRESS") or "CHOOSE CONTRACT")
		end)
	end
end
function Client.Heist()
	local h = Client.Expansion().Heist or {}
	local member
	for _, entry in ipairs(h.Members or {}) do if entry.UserId == player.UserId then member = entry break end end
	local diffId = h.Difficulty or "Standard"
	local diffDef = Config.Heist.Difficulties[diffId] or Config.Heist.Difficulties.Standard
	local card, text = Client.Card("Cooperative Heist 2.0", "", 274, palette.Gold)
	local enter = Client.CardButton(card, "", function(control)
		local current = Client.Expansion().Heist or {}
		if not member then Client.Action("JoinHeist", {}, control)
		elseif current.Phase == "Running" then Client.Action("HeistInteract", {}, control)
		elseif current.Phase == "Lobby" then Client.Action("StartHeist", {}, control)
		else Client.Action("JoinHeist", {}, control) end
	end, palette.Gold, nil, nil, "HeistPrimary")
	bind(function()
		local current = Client.Expansion().Heist or {}
		local phase = current.Phase or "Idle"
		local curDiff = Config.Heist.Difficulties[current.Difficulty or "Standard"] or Config.Heist.Difficulties.Standard
		local laserOff = Client.Until((current.DisabledUntil or {}).Laser)
		local turretOff = Client.Until((current.DisabledUntil or {}).Turret)
		local hazLine = "Alarms: " .. tostring(current.Alarm or 0) .. "  |  Lasers: " .. (laserOff > 0 and ("OFF " .. laserOff .. "s") or "ACTIVE") .. "  |  Turrets: " .. (turretOff > 0 and ("OFF " .. turretOff .. "s") or "ACTIVE")
		text.Text = phase == "Running" and (tostring(current.Label or current.Stage or "Complete the objective") .. " (" .. curDiff.Name .. ")\n" .. number(current.Progress or 0) .. " / " .. number(current.Required or 1) .. "  |  " .. Client.Until(current.EndsAt) .. "s left\n" .. hazLine) or phase == "Lobby" and (tostring(#(current.Members or {})) .. "/4 teammates  |  " .. curDiff.Name .. "\n" .. (member and "Choose difficulty and role, then Ready. Start with 2+ ready." or "Join the crew, choose your role and mark ready. Upload all RAM first.")) or ("Team up with 2-4 players to breach Laser Grids and Sentinel Turrets.\n" .. diffDef.Name .. " reward: $ " .. number(diffDef.Reward) .. " + " .. tostring(diffDef.Materials) .. " Mat.")
		local ready = #(current.Members or {}) >= 2
		for _, entry in ipairs(current.Members or {}) do if not entry.Ready then ready = false end end
		local allowed = member and (phase == "Running" or ready) or not member and phase ~= "Running" and #(current.Members or {}) < 4
		enabled(enter, not busy.Expansion and allowed, not member and (phase == "Running" and "HEIST IN PROGRESS" or "JOIN HEIST LOBBY") or phase == "Running" and "CONTRIBUTE AT TARGET" or ready and "START HEIST" or "WAITING FOR CREW READY")
	end)
	if member and (h.Phase == "Lobby" or h.Phase == "Running") then
		local controls = row(118, palette.Panel)
		Client.CardButton(controls, "LEAVE HEIST", function(control) Client.Action("LeaveHeist", {}, control) end, palette.Red, 2, 2)
		if h.Phase == "Lobby" then
			Client.CardButton(controls, member.Ready and "UNREADY" or "I AM READY", function(control) Client.Action("ReadyHeist", {}, control) end, palette.Lime, 1, 2, "ReadyHeist")
			local diffRow = row(118, palette.Panel)
			local stdBtn = Client.CardButton(diffRow, "STANDARD ($1.2K)", function(control) Client.Action("HeistDifficulty", {Id = "Standard"}, control) end, diffId == "Standard" and palette.Cyan or palette.Raised, 1, 2, "HeistStd")
			local hiBtn = Client.CardButton(diffRow, "HIGH-SECURITY ($3K / 2+ REB)", function(control) Client.Action("HeistDifficulty", {Id = "HighSecurity"}, control) end, diffId == "HighSecurity" and palette.Gold or palette.Raised, 2, 2, "HeistHiSec")
			enabled(stdBtn, diffId ~= "Standard" and not busy.Expansion)
			enabled(hiBtn, diffId ~= "HighSecurity" and (state.Rebirths or 0) >= 2 and not busy.Expansion)
		else
			Client.CardButton(controls, "TRACK TARGET", function() local current = Client.Expansion().Heist or {} Client.Route(current.Target, current.Label or "Heist objective") end, palette.Cyan, 1, 2)
			if member.Role == "TechSpecialist" then
				local techRow = row(118, palette.Panel)
				local laserBtn = Client.CardButton(techRow, "BYPASS LASERS", function(control) Client.Action("HeistConsole", {Id = "Laser"}, control) end, palette.Cyan, 1, 2, "BypassLasers")
				local turretBtn = Client.CardButton(techRow, "OVERRIDE TURRETS", function(control) Client.Action("HeistConsole", {Id = "Turret"}, control) end, palette.Gold, 2, 2, "OverrideTurrets")
				bind(function()
					local cd = Client.Until((Client.Expansion().Heist or {}).ConsoleReadyAt)
					enabled(laserBtn, cd <= 0 and not busy.Expansion, cd > 0 and ("COOLDOWN " .. cd .. "s") or "BYPASS LASERS")
					enabled(turretBtn, cd <= 0 and not busy.Expansion, cd > 0 and ("COOLDOWN " .. cd .. "s") or "OVERRIDE TURRETS")
				end)
			end
		end
		for _, entry in ipairs(h.Members or {}) do paragraph(tostring(entry.Name) .. "  /  " .. tostring(entry.RoleName or entry.Role or "Choose a role") .. "  /  " .. (entry.Ready and "READY" or "NOT READY"), entry.Ready and palette.Lime or palette.Muted, 64) end
		if h.Phase == "Lobby" then
			for _, role in ipairs(Config.Expansion.HeistRoles or {"Breacher", "TechSpecialist", "Carrier", "Lookout"}) do
				local id = type(role) == "table" and role.Id or role
				local display = (Config.Heist and Config.Heist.RoleNames and Config.Heist.RoleNames[id]) or tostring(id)
				local perk = (Config.Heist and Config.Heist.RolePerks and Config.Heist.RolePerks[id]) or "Choose this role for the heist."
				local roleCard = Client.Card(display, perk, 178)
				local taken = false
				for _, other in ipairs(h.Members or {}) do if other.UserId ~= player.UserId and other.Role == id then taken = true end end
				local choice = Client.CardButton(roleCard, member.Role == id and "YOUR ROLE" or taken and "ROLE TAKEN" or "CHOOSE " .. string.upper(display), function(control) Client.Action("HeistRole", {Id = id}, control) end)
				enabled(choice, member.Role ~= id and not taken)
			end
		end
	end
end
function Client.Arena()
	local card, text = Client.Card("Fair arena", "", 252, palette.Red)
	local join = Client.CardButton(card, "QUEUE FOR ARENA", function(control)
		local arena = Client.Expansion().Arena or {}
		Client.Action((arena.Queued or arena.Active) and "LeaveArena" or "QueueArena", {}, control)
	end, palette.Red, nil, nil, "ArenaQueue")
	bind(function()
		local arena = Client.Expansion().Arena or {}
		text.Text = arena.Active and (tostring(arena.Score or 0) .. " : " .. tostring(arena.OpponentScore or 0) .. "  |  " .. Client.Until(arena.EndsAt) .. "s\nOpponent: " .. tostring(arena.Opponent or "Rival") .. ". Attack to score; dodge the warning.") or arena.Queued and ("Waiting for a rival on this server. " .. tostring(arena.QueueCount or 1) .. " queued. You can leave the queue anytime.") or ("Equal arena movement and combat rules. Your city RAM is not stolen in a round. Upload before entering.\nWin reward: $ " .. number(Config.Expansion.ArenaReward))
		enabled(join, not busy.Expansion, arena.Active and "LEAVE ROUND" or arena.Queued and "LEAVE QUEUE" or "JOIN ARENA QUEUE")
	end)
	paragraph("COMBAT CONTROLS\nAttack: click / action button / RT. Dodge: Shift / dodge button / B. Watch the incoming attack warning and dodge during its window.", palette.Muted, 132)
end
function Client.CityEvents()
	local _, eventText = Client.Card("City event", "", 188, palette.Gold)
	bind(function()
		local event = Client.Expansion().Event or {}
		eventText.Text = tostring(event.Description or event.Kind or "Explore the city") .. "\n" .. number(event.Progress or 0) .. " / " .. number(event.Target or 0) .. "  |  " .. Client.Until(event.EndsAt) .. "s remaining"
	end)
	local escortCard, escortText = Client.Card("Data courier escort", "", 250)
	local escort = Client.CardButton(escortCard, "JOIN ESCORT", function(control) Client.Action((Client.Expansion().Escort or {}).Joined and "LeaveEscort" or "JoinEscort", {}, control) end, palette.Cyan, 1, 2, "EscortJoin")
	Client.CardButton(escortCard, "TRACK COURIER", function()
		local e = Client.Expansion().Escort or {}
		Client.Route(e.Position or Client.Position(Client.Activity("EscortStart")), "Data courier")
	end, palette.Lime, 2, 2)
	bind(function()
		local e = Client.Expansion().Escort or {}
		escortText.Text = e.Joined and ("Stay near the moving courier and protect its route.\nProgress: " .. math.floor((e.Progress or 0) * 100) .. "%") or "Meet the courier at the marked start, join its escort and remain nearby to advance. Rival interference can put the delivery at risk."
		enabled(escort, not busy.Expansion, e.Joined and "LEAVE ESCORT" or "JOIN ESCORT")
	end)
	local _, factionText = Client.Card("Independent District Control (+15% Buff)", "", 232)
	bind(function()
		local districts = Client.Expansion().Districts or {}
		local lines = {}
		for w = 1, #Config.Worlds do
			local d = districts[w] or {Name = Config.Worlds[w].Name, Offensive = 0, Defensive = 0, Owner = "Neutral"}
			table.insert(lines, d.Name .. ": " .. string.upper(tostring(d.Owner)) .. "  (OFF " .. string.format("%.1f", d.Offensive or 0) .. " / DEF " .. string.format("%.1f", d.Defensive or 0) .. ")")
		end
		table.insert(lines, "Controlling faction receives +15% Data and Upload payouts in that district.")
		factionText.Text = table.concat(lines, "\n")
	end)
end
function Client.RewardsTab()
	local ex = Client.Expansion()
	local login = ex.Login or {Streak = 0, Best = 0, NextStreak = 1, ClaimedToday = false}
	local streakCard, streakText = Client.Card("7-Day Login Streak", "", 224, palette.Gold)
	local claimStreak = Client.CardButton(streakCard, "", function(control) Client.Action("ClaimStreak", {}, control) end, palette.Gold, nil, nil, "ClaimStreakBtn")
	bind(function()
		local l = Client.Expansion().Login or login
		local rewardDef = Config.LoginRewards[l.NextStreak or 1] or Config.LoginRewards[1]
		streakText.Text = "Current streak: Day " .. tostring(l.Streak or 0) .. " / 7  (Best: " .. tostring(l.Best or 0) .. ")\nNext reward (Day " .. tostring(l.NextStreak or 1) .. "): " .. rewardDef.Label .. "\nDay 7 grants a free Drone Capsule!"
		enabled(claimStreak, not l.ClaimedToday and not busy.Expansion, l.ClaimedToday and "CLAIMED TODAY" or "CLAIM DAY " .. tostring(l.NextStreak or 1) .. " REWARD")
	end)
	paragraph("DAILY MISSIONS (resets daily at 00:00 UTC)", palette.Cyan, 52)
	for _, quest in ipairs((ex.Daily or {}).Quests or {}) do
		local qCard, qText = Client.Card(quest.Name, "", 206, palette.Lime)
		local qBar = Client.Progress(qCard, 128, palette.Lime)
		local qBtn = Client.CardButton(qCard, "", function(control) Client.Action("ClaimDaily", {Index = quest.Index}, control) end, palette.Lime, nil, nil, "ClaimDaily" .. quest.Index)
		bind(function()
			local cur = ((Client.Expansion().Daily or {}).Quests or {})[quest.Index] or quest
			local prog = math.min(cur.Target, math.floor(cur.Progress or 0))
			qText.Text = cur.Description .. "\n" .. number(prog) .. " / " .. number(cur.Target) .. "  |  +$ " .. number(cur.Reward) .. " + " .. tostring(cur.Materials) .. " Mat"
			qBar.Size = UDim2.fromScale(math.clamp(prog / math.max(1, cur.Target), 0, 1), 1)
			enabled(qBtn, not cur.Claimed and prog >= cur.Target and not busy.Expansion, cur.Claimed and "CLAIMED" or prog >= cur.Target and "CLAIM REWARD" or "IN PROGRESS")
		end)
	end
	paragraph("ACHIEVEMENTS & UNLOCKABLE TITLES", palette.Gold, 52)
	local clearCard = Client.Card("Active Overhead & Chat Title", "Equip any unlocked title below to display it in chat and overhead.", 174, palette.Cyan)
	local clearBtn = Client.CardButton(clearCard, "CLEAR EQUIPPED TITLE", function(control) Client.Action("SelectTitle", {Id = ""}, control) end, palette.Raised, nil, nil, "ClearTitleBtn")
	bind(function()
		local sel = Client.Expansion().SelectedTitle or ""
		enabled(clearBtn, sel ~= "" and not busy.Expansion, sel ~= "" and ("CLEAR: " .. Config.GetTitleName(sel)) or "NO TITLE EQUIPPED")
	end)
	for _, ach in ipairs(Config.Achievements) do
		local aCard, aText = Client.Card(ach.Name, ach.Description .. "\nReward: +$" .. number(ach.Reward) .. (ach.Title ~= "" and ("  |  Title: [" .. ach.Title .. "]") or ""), 196, palette.White)
		local aBtn = Client.CardButton(aCard, "", function(control) Client.Action("SelectTitle", {Id = ach.Id}, control) end, palette.Cyan, nil, nil, "Title_" .. ach.Id)
		bind(function()
			local curEx = Client.Expansion()
			local unlocked = (curEx.Achievements or {})[ach.Id] ~= nil
			local equippedTitle = curEx.SelectedTitle == ach.Id
			aText.TextColor3 = unlocked and palette.Lime or palette.Muted
			enabled(aBtn, unlocked and not equippedTitle and ach.Title ~= "" and not busy.Expansion, equippedTitle and "EQUIPPED TITLE" or unlocked and "EQUIP [" .. ach.Title .. "]" or "LOCKED")
		end)
	end
end
Client.Pages = {}
function Client.Pages.Vendor()
	title.Text, subtitle.Text = "Black-Market Vendor", "Rotating 10-minute deals priced in BitCash or Salvage Materials. Strictly non-P2W."
	local v = Client.Expansion().Vendor or {}
	local timerCard, timerText = Client.Card("Current Stock Rotation", "", 138, palette.Gold)
	timerCard:SetAttribute("VendorHeader", true)
	bind(function()
		local cur = Client.Expansion().Vendor or {}
		local world = Config.GetWorld(cur.WorldId or state.World or 1)
		timerText.Text = (world and world.Name or "District") .. " Kiosk  |  Next rotation in " .. tostring(Client.Until(cur.EndsAt)) .. "s\nStealth Chips: " .. tostring(Client.Expansion().StealthChips or 0) .. " / " .. tostring(Config.StealthChip.Max)
	end)
	for _, deal in ipairs(v.Deals or {}) do
		local priceText = deal.CoinsCost > 0 and ("$ " .. number(deal.CoinsCost) .. " BitCash") or (tostring(deal.MaterialsCost) .. " Salvage Materials")
		local dCard = Client.Card(deal.Name .. " (-" .. tostring(deal.DiscountPercent or 0) .. "%)", deal.Description .. "\nCost: " .. priceText, 198, palette.Cyan)
		local buyBtn = Client.CardButton(dCard, "", function(control) Client.Action("VendorBuy", {DealId = deal.Id}, control) end, palette.Lime, nil, nil, "VendorBuy_" .. deal.Id)
		bind(function()
			local curEx = Client.Expansion()
			local bought = ((curEx.Vendor or {}).Bought or {})[deal.Id] == true
			local canAfford = (deal.CoinsCost > 0 and (state.Coins or 0) >= deal.CoinsCost) or (deal.MaterialsCost > 0 and (curEx.Materials or 0) >= deal.MaterialsCost)
			enabled(buyBtn, not bought and canAfford and not busy.Expansion, bought and "PURCHASED THIS ROTATION" or ("BUY  " .. priceText))
		end)
	end
end
function Client.Pages.Operations()
	title.Text, subtitle.Text = "City operations", "Choose an objective, claim daily rewards, join a crew or enter a fair arena round."
	Client.Tabs({{"Contracts", "CONTRACTS"}, {"Rewards", "DAILY + TITLES"}, {"Heist", "HEIST 2.0"}, {"Arena", "ARENA"}, {"City", "DISTRICTS"}}, Client.OperationsTab, function(id) Client.OperationsTab = id renderMenu("Operations") end)
	if Client.OperationsTab == "Contracts" then Client.Contracts()
	elseif Client.OperationsTab == "Rewards" then Client.RewardsTab()
	elseif Client.OperationsTab == "Heist" then Client.Heist()
	elseif Client.OperationsTab == "Arena" then Client.Arena()
	else Client.CityEvents() end
end
function Client.Pages.Profile()
	title.Text, subtitle.Text = "Your operation", "Shape your role, protect a run and see where your money goes."
	Client.ProfileTabs()
	local ex = Client.Expansion()
	if Client.ProfileTab == "Specialist" then
		local ocCard, ocText = Client.Card("Base Overclock (x2 Production) & Skill Loadout", "", 224, palette.Gold)
		local ocBtn = Client.CardButton(ocCard, "", function(control)
			local oc = Client.Expansion().Overclock or {}
			Client.Action("Overclock", {Pay = os.time() < (oc.ReadyAt or 0)}, control)
		end, palette.Gold, 1, 2, "OverclockBtn")
		local rotBtn = Client.CardButton(ocCard, "ROTATE SKILLS 1-2-3", function(control) Client.Action("ReorderSkills", {}, control) end, palette.Cyan, 2, 2, "RotateSkillsBtn")
		bind(function()
			local exCur = Client.Expansion()
			local oc = exCur.Overclock or {}
			local nowUnix = os.time()
			local activeLeft = math.max(0, (oc.Until or 0) - nowUnix)
			local cdLeft = math.max(0, (oc.ReadyAt or 0) - nowUnix)
			local names = {}
			for i = 1, 3 do
				local sk = (exCur.Skills or {})[i]
				if sk then table.insert(names, tostring(i) .. ":" .. sk.Name) end
			end
			ocText.Text = "Skills: " .. table.concat(names, "  |  ") .. "\nOverclock: " .. (activeLeft > 0 and ("ACTIVE " .. activeLeft .. "s (x2 income)") or cdLeft > 0 and ("Cooldown " .. cdLeft .. "s (skip for $" .. number(oc.Cost or 1000) .. ")") or "READY (FREE at your base)")
			enabled(ocBtn, activeLeft <= 0 and not busy.Expansion, activeLeft > 0 and ("ACTIVE " .. activeLeft .. "s") or cdLeft > 0 and ("SKIP CD  $" .. number(oc.Cost or 1000)) or "ACTIVATE OVERCLOCK")
			enabled(rotBtn, not busy.Expansion)
		end)
		paragraph("After your first rebirth, specialize your city operation. Your selected bonus is shown in effective income, data and upload stats. Fair arena rules override city advantages.", palette.Muted, 116)
		for _, id in ipairs({"Production", "Hacking", "Support"}) do
			local spec = Config.Specializations[id]
			local card, text = Client.Card(spec.Name, spec.Description, 252)
			text.Text ..= "\nCash x" .. tostring(spec.Income) .. "  /  Data x" .. tostring(spec.Data) .. "  /  Upload x" .. tostring(spec.Upload)
			local choose = Client.CardButton(card, "", function(control) Client.Action("Specialize", {Id = id}, control) end, palette.Cyan, nil, nil, "Specialize" .. id)
			bind(function()
				local active = Client.Expansion().Specialization == id
				enabled(choose, not active and (state.Rebirths or 0) >= 1 and not busy.Expansion, active and "CURRENT SPECIALIZATION" or (state.Rebirths or 0) < 1 and "UNLOCKS AT REBIRTH 1" or "CHOOSE " .. string.upper(spec.Name))
			end)
		end
	elseif Client.ProfileTab == "Insurance" then
		local card, text = Client.Card("Protect a risky outing", "", 252, palette.Gold)
		local buy = Client.CardButton(card, "", function(control) Client.Action("BuyInsurance", {}, control) end, palette.Gold, nil, nil, "BuyInsurance")
		bind(function()
			local charges = Client.Expansion().InsuranceCharges or 0
			text.Text = "Charges: " .. tostring(charges) .. "\nOne charge protects " .. math.floor(Config.Expansion.InsuranceFraction * 100) .. "% of RAM at risk from a city theft. It does not protect against death or leaving, and does not change arena scoring."
			enabled(buy, charges < 1 and (state.Coins or 0) >= Config.Expansion.InsuranceCost and not busy.Expansion, charges >= 1 and "NEXT CITY HIT PROTECTED" or "BUY CHARGE  $ " .. number(Config.Expansion.InsuranceCost))
		end)
	elseif Client.ProfileTab == "History" then
		paragraph("Recent real transactions and outings. Passive income is grouped to keep this ledger readable. Positive and negative amounts show their direction explicitly.", palette.Muted, 96)
		if #(ex.History or {}) == 0 then paragraph("Your ledger is empty. Complete a hack, upload RAM or make a purchase to record your first action.", palette.White, 96) end
		for index, entry in ipairs(ex.History or {}) do
			if index > 40 then break end
			local amount = tonumber(entry.Amount) or 0
			Client.Card(tostring(entry.Kind), tostring(entry.Detail or "") .. "\n" .. (amount >= 0 and "+" or "-") .. number(math.abs(amount)) .. "  |  " .. os.date("!%H:%M UTC", tonumber(entry.Time) or os.time()), 130, amount < 0 and palette.Red or palette.Lime)
		end
	else
		paragraph("Choose a complete base style. Decorations change appearance without changing income, collision or combat rules.", palette.Muted, 96)
		for _, decor in ipairs(Config.Decor or {}) do
			local card = Client.Card(decor.Name or decor.Id, decor.Description or "A coordinated base decoration set.", 204, decor.Color or palette.Cyan)
			local choose = Client.CardButton(card, "", function(control) Client.Action("Decor", {Id = decor.Id}, control) end, decor.Color or palette.Cyan, nil, nil, "Decor" .. decor.Id)
			bind(function()
				local decoration = Client.Expansion().Decor or state.Decor or {}
				local current = (decoration.Selected or {})[decor.Slot] == decor.Id
				local owned = (decoration.Owned or {})[decor.Id] == true
				local unlocked = (state.Rebirths or 0) >= (decor.RequiredRebirths or 0)
				enabled(choose, unlocked and not current and not busy.Expansion and (owned or (state.Coins or 0) >= (decor.Cost or 0)), current and "EQUIPPED " .. string.upper(decor.Slot) or not unlocked and "NEED " .. tostring(decor.RequiredRebirths) .. " REBIRTHS" or owned and "EQUIP " .. string.upper(decor.Slot) or "BUY + EQUIP  $ " .. number(decor.Cost or 0))
			end)
		end
	end
end

-- BEGIN CLIENT_EXPANSION_POLICY: deterministic layout/input helpers.
function Client.MapPoint(x, z, centerX, centerZ, extent)
	extent = math.max(1, extent)
	return math.clamp(0.5 + (x - centerX) / extent, 0.04, 0.96), math.clamp(0.5 + (z - centerZ) / extent, 0.04, 0.96)
end
function Client.PageBounds(count, page, pageSize)
	local pages = math.max(1, math.ceil(count / pageSize))
	page = math.clamp(math.floor(page), 1, pages)
	return (page - 1) * pageSize + 1, math.min(count, page * pageSize), page, pages
end
function Client.SalvageAllowed(owned, equipped, favorites, uid)
	if favorites[uid] or table.find(equipped, uid) then return false end
	local id, count = nil, 0
	for _, item in ipairs(owned) do if item.Uid == uid then id = item.Id break end end
	if not id then return false end
	for _, item in ipairs(owned) do if item.Id == id then count += 1 end end
	return count > 1
end
Client.GamepadKeys = {ButtonA = "Q", ButtonB = "W", ButtonX = "E", ButtonY = "R", ButtonL1 = "A", ButtonR1 = "S", DPadLeft = "D", DPadRight = "F"}
Client.GamepadHints = {Q = "A", W = "B", E = "X", R = "Y", A = "LB", S = "RB", D = "LEFT", F = "RIGHT"}
-- END CLIENT_EXPANSION_POLICY
function Client.CacheMap(object)
	if object:IsA("Model") and (object:GetAttribute("ObjectId") or object:GetAttribute("Destination") or object:GetAttribute("ActivityId") or object:GetAttribute("CapsuleId") or object:GetAttribute("RapidUpload")) then
		Client.WorldObjects[object] = true
	elseif object:IsA("BasePart") and (object.Name == "UploadTerminal" or object:GetAttribute("PublicUpload")) then
		Client.WorldObjects[object] = true
	end
end
function Client.MapEntries(worldId)
	local entries = {}
	local character = player.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart")
	local registry = ReplicatedStorage:FindFirstChild("HTCMapRegistry")
	local now = workspace:GetServerTimeNow()
	if registry then
		for _, node in ipairs(registry:GetChildren()) do
			if node:GetAttribute("WorldId") == worldId then
				local rawKind = node:GetAttribute("Kind") or "Hack"
				if (rawKind == "Courier" or rawKind == "Event") and node:GetAttribute("Active") ~= true then
					continue
				end
				local position = node:GetAttribute("Position")
				if tostring(typeof(position)) == "Vector3" then
					local filterKind, glyph, tint = "Hack", "H", palette.Cyan
					local status = node:GetAttribute("State") or "ONLINE"
					if rawKind == "Travel" then filterKind, glyph, tint = "Travel", "P", palette.Gold
					elseif rawKind == "Capsule" then filterKind, glyph, tint = "Travel", "C", palette.Gold
					elseif rawKind == "Upload" then filterKind, glyph, tint = "Upload", "U", palette.Lime
					elseif rawKind == "Vendor" then filterKind, glyph, tint = "Vendor", "V", palette.Gold
					elseif rawKind == "Leaderboard" then filterKind, glyph, tint = "Activity", "L", palette.Cyan
					elseif rawKind == "Courier" then filterKind, glyph, tint = "Activity", "D", palette.Lime
					elseif rawKind == "Event" then filterKind, glyph, tint = "Activity", "E", palette.Gold
					elseif rawKind == "Arena" or rawKind == "Heist" or rawKind == "Activity" then filterKind, glyph, tint = "Activity", "A", palette.Gold
					elseif status == "HACKED" then tint = palette.Red end
					if Client.MapFilter == "All" or Client.MapFilter == filterKind then
						table.insert(entries, {
							Object = node, Position = position, Label = tostring(node:GetAttribute("Label") or node.Name),
							Kind = filterKind, Glyph = glyph, Color = tint, Status = status,
							Cooldown = node:GetAttribute("CooldownUntil"),
							Distance = rootPart and (position - rootPart.Position).Magnitude or 0,
						})
					end
				end
			end
		end
	end
	for object in pairs(Client.WorldObjects) do
		if not object.Parent then Client.WorldObjects[object] = nil continue end
		if object.Name == "UploadTerminal" then
			local position = Client.Position(object)
			local current, parent, owner = object:GetAttribute("WorldId"), object.Parent, object:GetAttribute("OwnerUserId")
			while parent and parent ~= workspace do current = current or parent:GetAttribute("WorldId") owner = owner or parent:GetAttribute("OwnerUserId") parent = parent.Parent end
			current = current or 1
			if position and current == worldId and owner == player.UserId and (Client.MapFilter == "All" or Client.MapFilter == "Upload") then
				table.insert(entries, {Object = object, Position = position, Label = "Your Base Upload", Kind = "Upload", Glyph = "U", Color = palette.Lime, Status = "SAFE ZONE", Distance = rootPart and (position - rootPart.Position).Magnitude or 0})
			end
		end
	end
	if rootPart and worldId == (state.World or 1) and (Client.MapFilter == "All" or Client.MapFilter == "Danger") then
		for _, rival in ipairs(Players:GetPlayers()) do
			local target = rival.Character and rival.Character:FindFirstChild("HumanoidRootPart")
			if rival ~= player and target and rival:GetAttribute("Faction") and rival:GetAttribute("Faction") ~= state.Faction then
				local revealed = (rival:GetAttribute("HTCRevealedUntil") or 0) > now
				local cloaked = (rival:GetAttribute("HTCCloakedUntil") or 0) > now
				local dist = (target.Position - rootPart.Position).Magnitude
				local show = revealed
				if not show and not cloaked and dist <= 100 then
					local parameters = RaycastParams.new()
					parameters.FilterType = Enum.RaycastFilterType.Exclude
					parameters.FilterDescendantsInstances = {character, workspace:FindFirstChild("HTCClientEffects")}
					local hit = workspace:Raycast(rootPart.Position, target.Position - rootPart.Position, parameters)
					show = not hit or hit.Instance:IsDescendantOf(rival.Character)
				end
				if show then
					local bounty = rival:GetAttribute("HTCBounty") or 0
					table.insert(entries, {
						Object = target, Position = target.Position,
						Label = rival.DisplayName .. (bounty > 0 and (" [$" .. number(bounty) .. "]") or ""),
						Kind = "Danger", Glyph = bounty > 0 and "$" or "!", Color = bounty > 0 and palette.Gold or palette.Red,
						Status = revealed and "TRACED RIVAL" or "VISIBLE RIVAL", Distance = dist,
					})
				end
			end
		end
	end
	table.sort(entries, function(a, b) if a.Distance ~= b.Distance then return a.Distance < b.Distance end return a.Label < b.Label end)
	return entries
end
function Client.UpdateMap()
	local view = Client.MapView
	if not view or not view.Frame.Parent then return end
	local worldId = Client.MapWorld or state.World or 1
	local world = Config.GetWorld(worldId)
	local character = player.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart")
	local center = Client.MapFollow and rootPart and rootPart.Position or world.Center
	local extent = math.max(160, world.Size or 620) / (Client.MapZoom or 1)
	local entries, seen = Client.MapEntries(worldId), {}
	for index, entry in ipairs(entries) do
		if index > 60 then break end
		seen[entry.Object] = true
		local marker = view.Markers[entry.Object]
		if not marker then
			marker = button(view.Frame, entry.Glyph, entry.Color, function() Client.SelectedMapTarget = entry Client.UpdateMap() end, {Name = "MapTarget", Size = UDim2.fromOffset(30, 30), AnchorPoint = Vector2.new(0.5, 0.5), TextSize = 13, ZIndex = 27})
			marker:SetAttribute("HTCMapMarker", true)
			view.Markers[entry.Object] = marker
		end
		local x, y = Client.MapPoint(entry.Position.X, entry.Position.Z, center.X, center.Z, extent)
		marker.Position = UDim2.fromScale(x, y)
		marker.BackgroundColor3 = entry.Color
		marker.Text = entry.Glyph
		if Client.SelectedMapTarget and Client.SelectedMapTarget.Object == entry.Object then Client.SelectedMapTarget = entry end
	end
	for object, marker in pairs(view.Markers) do if not seen[object] then marker:Destroy() view.Markers[object] = nil end end
	if rootPart and worldId == state.World then
		local x, y = Client.MapPoint(rootPart.Position.X, rootPart.Position.Z, center.X, center.Z, extent)
		view.You.Position, view.You.Visible = UDim2.fromScale(x, y), true
	else view.You.Visible = false end
	local selected = Client.SelectedMapTarget
	if selected and selected.Object.Parent then
		local remaining = Client.Until(selected.Cooldown)
		view.Detail.Text = selected.Label .. "  |  " .. selected.Status .. "\n" .. math.floor(selected.Distance or 0) .. " studs" .. (remaining > 0 and "  |  available in " .. remaining .. "s" or "")
		enabled(view.Route, true, "TRACK " .. string.upper(selected.Kind))
	else
		view.Detail.Text = #entries > 0 and "Select a marker to inspect and track it. Global registry covers all three worlds regardless of streaming distance." or "No matching markers in this filter."
		enabled(view.Route, false, "SELECT A DESTINATION")
	end
end
function Client.Pages.Map()
	title.Text, subtitle.Text = "Global City Map", "Track any terminal, vendor, portal, or event across all 3 worlds."
	Client.MapWorld = Client.MapWorld or state.World or 1
	local worldRow = row(54, palette.Panel)
	for index, world in ipairs(Config.Worlds) do
		button(worldRow, world.Name, Client.MapWorld == world.Id and palette.Cyan or palette.Raised, function() Client.MapWorld = world.Id Client.SelectedMapTarget = nil renderMenu("Map") end, {Position = UDim2.new((index - 1) / #Config.Worlds, 0, 0, 0), Size = UDim2.new(1 / #Config.Worlds, -6, 0, 44), TextSize = 11, TextWrapped = true, TextColor3 = palette.White})
	end
	local controls = row(54, palette.Panel)
	local filters = {"All", "Hack", "Upload", "Travel", "Activity", "Vendor", "Danger"}
	button(controls, "SHOW: " .. string.upper(Client.MapFilter), palette.Raised, function()
		Client.MapFilter = filters[(table.find(filters, Client.MapFilter) or 1) % #filters + 1]
		renderMenu("Map")
	end, {Size = UDim2.new(0.5, -5, 0, 44), TextSize = 12, TextColor3 = palette.White})
	button(controls, Client.MapFollow and "CENTER: YOU" or "CENTER: CITY", palette.Raised, function() Client.MapFollow = not Client.MapFollow renderMenu("Map") end, {Position = UDim2.fromScale(0.5, 0), Size = UDim2.new(0.5, -5, 0, 44), TextSize = 12, TextColor3 = palette.White})
	local mapCard = row(320, palette.Ink)
	mapCard.ClipsDescendants = true
	for index = 1, 7 do
		make("Frame", {Position = UDim2.fromScale(index / 8, 0), Size = UDim2.new(0, 1, 1, 0), BackgroundColor3 = palette.Line, BackgroundTransparency = 0.7, BorderSizePixel = 0, ZIndex = 24}, mapCard)
		make("Frame", {Position = UDim2.fromScale(0, index / 8), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = palette.Line, BackgroundTransparency = 0.7, BorderSizePixel = 0, ZIndex = 24}, mapCard)
	end
	local you = label(mapCard, "YOU", 10, palette.Ink, {BackgroundColor3 = palette.White, Size = UDim2.fromOffset(38, 24), AnchorPoint = Vector2.new(0.5, 0.5), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 29})
	you:SetAttribute("HTCMapMarker", true)
	corner(you, 6)
	local selected, detail = Client.Card("Selected destination", "", 200)
	local route = Client.CardButton(selected, "SELECT A DESTINATION", function()
		local entry = Client.SelectedMapTarget
		if entry then Client.Route(Client.Position(entry.Object) or entry.Position, entry.Label) end
	end, palette.Cyan, nil, nil, "TrackMapTarget")
	Client.MapView = {Frame = mapCard, You = you, Markers = {}, Detail = detail, Route = route}
	Client.UpdateMap()
	paragraph("H hackable  U upload  P portal  C capsule  V vendor\nA activity  D courier  ! / $ rival or bounty\nGlobal coordinates work across all 3 worlds.", palette.Muted, 120)
	local zoom = row(68, palette.Panel)
	Client.CardButton(zoom, "ZOOM " .. tostring(Client.MapZoom or 1) .. "x", function() Client.MapZoom = (Client.MapZoom or 1) >= 2 and 0.5 or (Client.MapZoom or 1) * 2 renderMenu("Map") end, palette.Cyan, 1, 2)
	Client.CardButton(zoom, "CLEAR ROUTE", function() player:SetAttribute("HTCNavTarget", nil) player:SetAttribute("HTCNavLabel", nil) Client.SelectedMapTarget = nil Client.UpdateMap() refreshObjective() end, palette.Raised, 2, 2)
end

-- BEGIN CLIENT_OFFER_POLICY: recommendations never prompt a purchase.
function Client.OfferEligible(offer, now, context)
	return not offer.Suppressed and offer.Count < 2 and now - offer.LastShown >= 480
		and now - (context.LoadedAt or now) >= 180 and now - offer.LastDeath >= 60
		and context.Safe and context.Alive and context.Focused and context.Space
		and not context.Menu and not context.QTE and not context.Photo and not context.Combat
		and not context.Activity and not context.PurchasePending and not context.OtherSuggestion
		and context.SuccessAt ~= nil and now - context.SuccessAt <= 180
end
function Client.ValidShopPrice(entry, info)
	return type(entry) == "table" and entry.Available == true and type(entry.ProductId) == "number"
		and entry.ProductId > 0 and entry.ProductId % 1 == 0 and type(info) == "table"
		and type(info.PriceInRobux) == "number" and info.PriceInRobux == info.PriceInRobux
		and info.PriceInRobux >= 0 and info.PriceInRobux < math.huge and info.IsForSale ~= false
end
-- END CLIENT_OFFER_POLICY
function Client.ShopDefinition(key)
	for _, entry in ipairs((Config.Monetization or {}).Products or {}) do if (entry.Key or entry.SKU) == key then return entry end end
	return {}
end
function Client.LoadShopPrices(force)
	if Client.PriceWorker or not state then return end
	local pending = {}
	for _, entry in ipairs(state.Shop or {}) do
		local cache = Client.Prices[entry.ProductId]
		if entry.Available == true and type(entry.ProductId) == "number" and entry.ProductId > 0 and (force or not cache or os.clock() - cache.At > 600) then
			Client.Prices[entry.ProductId] = {At = os.clock(), Loading = true}
			table.insert(pending, entry)
		end
	end
	if #pending == 0 then return end
	Client.PriceWorker = true
	task.spawn(function()
		for _, entry in ipairs(pending) do
			if destroyed then break end
			local ok, info = pcall(function() return MarketplaceService:GetProductInfoAsync(entry.ProductId, Enum.InfoType.Product) end)
			if destroyed then break end
			local valid = ok and Client.ValidShopPrice(entry, info)
			Client.Prices[entry.ProductId] = {At = os.clock(), Price = valid and info.PriceInRobux or nil, Loading = false}
			if menu == "Shop" then for _, callback in ipairs(menuBindings) do callback() end end
			task.wait(0.05)
		end
		Client.PriceWorker = false
	end)
end
function Client.ShopItem(key)
	for _, entry in ipairs(state and state.Shop or {}) do if entry.Key == key then return entry end end
	return nil
end
function Client.BuyProduct(key, control)
	local entry = Client.ShopItem(key)
	local price = entry and Client.Prices[entry.ProductId]
	if not entry or not price or price.Price == nil or not entry.Available then notify("The current Roblox price is unavailable. Refresh the shop and try again.", "info") return end
	if state.PurchasePending then notify("Finish or cancel the current Roblox purchase first.", "info") return end
	request("PurchaseProduct", {Key = key}, control)
end
function Client.Pages.Shop()
	title.Text, subtitle.Text = "Support + city extras", "Optional cosmetics, temporary boosts and tips. All city activities remain available."
	Client.Tabs({{"Cosmetic", "COSMETICS"}, {"Boost", "BOOSTS"}, {"Tip", "SUPPORT"}, {"Profile", "YOUR PROFILE"}}, Client.ShopTab, function(id)
		if id == "Profile" then renderMenu("Profile") else Client.ShopTab = id renderMenu("Shop") end
	end)
	Client.LoadShopPrices()
	local intro = Client.Card("Your choice", "Prices below come from Roblox for your account. The Roblox purchase window confirms the final price. Items are fixed benefits; there are no paid random rewards.", 204)
	Client.CardButton(intro, "REFRESH ROBLOX PRICES", function() Client.LoadShopPrices(true) end, palette.Raised, nil, nil, "RefreshShopPrices")
	local found = false
	for _, entry in ipairs(state.Shop or {}) do
		if entry.Kind ~= Client.ShopTab then continue end
		found = true
		local definition = Client.ShopDefinition(entry.Key)
		local card, detail = Client.Card(entry.Name, entry.Description or "", 258, entry.Kind == "Tip" and palette.Gold or palette.Cyan)
		card:SetAttribute("ShopKey", entry.Key)
		local action = Client.CardButton(card, "", function(control)
			local account = state.Monetization or {}
			local id, slot = definition.CosmeticId or entry.Key, definition.Category
			if entry.Kind == "Cosmetic" and (account.Owned or {})[id] then
				Client.Action("SelectCosmetic", {Category = slot, Id = (account.Selected or {})[slot] == id and "" or id}, control)
			else Client.BuyProduct(entry.Key, control) end
		end, entry.Kind == "Tip" and palette.Gold or palette.Cyan, nil, nil, "ShopBuy" .. entry.Key)
		bind(function()
			local account = state.Monetization or {}
			local id, slot = definition.CosmeticId or entry.Key, definition.Category
			local owned = entry.Kind == "Cosmetic" and ((account.Owned or {})[id] == true or entry.Owned == true)
			local selected = owned and (account.Selected or {})[slot] == id
			local cache = Client.Prices[entry.ProductId]
			local price = cache and cache.Price
			local available = entry.Available == true and price ~= nil
			local description = entry.Description or (entry.Kind == "Tip" and "An optional thank-you to support the city. No gameplay advantage." or entry.Kind == "Boost" and "+25% to this city stat for 15 minutes. Time continues while offline. Arena rules stay equal." or "A permanent cosmetic you can equip or remove whenever you like.")
			if entry.Kind == "Boost" then
				local untilTime = (account.Boosts or {})[slot == "Income" and "IncomeUntil" or "UploadUntil"] or 0
				local remaining = math.max(0, untilTime - os.time())
				if remaining > 0 then description ..= "\nACTIVE  " .. math.ceil(remaining / 60) .. " min remaining. Another purchase adds duration." end
			end
			detail.Text = description .. "\n" .. (owned and (selected and "EQUIPPED" or "OWNED") or available and tostring(price) .. " ROBUX" or cache and cache.Loading and "Checking your Roblox price..." or "Currently unavailable. No purchase will open.")
			enabled(action, not state.PurchasePending and not busy.PurchaseProduct and not busy.Expansion and (owned or available), state.PurchasePending and "PURCHASE IN PROGRESS" or selected and "REMOVE COSMETIC" or owned and "EQUIP COSMETIC" or available and (entry.Kind == "Tip" and "SUPPORT  " or "BUY  ") .. tostring(price) .. " ROBUX" or "NOT AVAILABLE")
		end)
	end
	if not found then paragraph("The shop is not available in this version yet. You can keep playing every city activity.", palette.Muted, 96) end
	local quiet = row(76, palette.Panel)
	Client.CardButton(quiet, Client.OfferState.Suppressed and "OFFERS HIDDEN THIS SESSION" or "HIDE OFFERS THIS SESSION", function(control) Client.OfferState.Suppressed = true Client.HideOffer() enabled(control, false, "OFFERS HIDDEN THIS SESSION") end, palette.Raised, nil, nil, "SuppressShopOffers")
end
function Client.ObserveSuccess(snapshot)
	if not state then Client.LoadedAt = os.clock() return end
	local before, after = state.Expansion or {}, snapshot.Expansion or {}
	local success
	if (snapshot.Rebirths or 0) > (state.Rebirths or 0) then success = "Rebirth"
	elseif ((after.Stats or {}).Heists or 0) > ((before.Stats or {}).Heists or 0) then success = "Heist"
	else
		local first, old = (after.History or {})[1], (before.History or {})[1]
		if first and first.Kind == "Upload" and (not old or old.Kind ~= first.Kind or old.Time ~= first.Time or old.Amount ~= first.Amount) then success = "Upload" end
	end
	if success then Client.OfferState.SuccessAt, Client.OfferState.Context = os.clock(), success end
end
function Client.HideOffer()
	if Client.Offer then Client.Offer.Visible = false end
	if not activeQTE then objective.Visible = true end
end
function Client.UpdateOffer()
	if not state or not Client.Offer then return end
	local context = {LoadedAt = Client.LoadedAt, Safe = player:GetAttribute("InSafeZone") == true, Alive = characterAlive,
		Focused = windowFocused and not coreMenuOpen, Space = Client.OfferSpace, Menu = menu ~= nil or veil.Visible,
		QTE = activeQTE ~= nil, Photo = player:GetAttribute("HTCPhotoMode") == true,
		Combat = (player:GetAttribute("CombatUntil") or 0) > workspace:GetServerTimeNow() or (player:GetAttribute("StunnedUntil") or 0) > workspace:GetServerTimeNow(),
		Activity = (Client.Expansion().Mode or "City") ~= "City" or player:GetAttribute("Uploading") == true or player:GetAttribute("Hacking") == true,
		PurchasePending = state.PurchasePending == true,
		OtherSuggestion = recommendation.Visible, SuccessAt = Client.OfferState.SuccessAt}
	if Client.Offer.Visible then
		if not context.Safe or not context.Alive or not context.Focused or not context.Space or context.Menu or context.QTE or context.Photo or context.Combat or context.Activity or context.PurchasePending then Client.HideOffer() end
		return
	end
	if not Client.OfferEligible(Client.OfferState, os.clock(), context) then return end
	Client.LoadShopPrices()
	local chosen
	for _, entry in ipairs(state.Shop or {}) do
		local cache = Client.Prices[entry.ProductId]
		local owned = ((state.Monetization or {}).Owned or {})[entry.Key]
		if entry.Available and cache and cache.Price ~= nil and not entry.Owned and not owned and (entry.Kind == "Cosmetic" or Client.OfferState.Context == "Upload" and entry.Key == "UploadBoost") then chosen = entry break end
	end
	if not chosen then return end
	Client.OfferState.Count += 1
	Client.OfferState.LastShown = os.clock()
	Client.OfferState.SuccessAt = nil
	Client.OfferProduct = chosen.Key
	Client.OfferText.Text = chosen.Name .. "\n" .. tostring(Client.Prices[chosen.ProductId].Price) .. " Robux  /  Optional city extra"
	Client.Offer.Visible = true
	if root.AbsoluteSize.X < 700 then objective.Visible = false end
	Client.Offer.GroupTransparency = 1
	motion(Client.Offer, 0.18, {GroupTransparency = 0})
end
Client.Offer = make("CanvasGroup", {Name = "CityShopOffer", Visible = false, BackgroundColor3 = palette.Ink, Position = UDim2.new(0, 14, 1, -320), Size = UDim2.fromOffset(344, 232), ZIndex = 12}, root)
corner(Client.Offer, 14)
stroke(Client.Offer, palette.Gold, 1.5)
label(Client.Offer, "Optional city extras", 18, palette.Gold, {Position = UDim2.fromOffset(14, 10), Size = UDim2.new(1, -28, 0, 30)})
Client.OfferText = label(Client.Offer, "", 14, palette.White, {Position = UDim2.fromOffset(14, 48), Size = UDim2.new(1, -28, 0, 62), TextWrapped = true})
button(Client.Offer, "VIEW IN SHOP", palette.Gold, function()
	local item = Client.ShopItem(Client.OfferProduct)
	Client.HideOffer()
	if item then Client.ShopTab = item.Kind end
	renderMenu("Shop")
end, {Name = "ViewShopOffer", Position = UDim2.fromOffset(14, 120), Size = UDim2.new(0.6, -19, 0, 44), TextSize = 13})
button(Client.Offer, "LATER", palette.Raised, Client.HideOffer, {Name = "DismissShopOffer", Position = UDim2.new(0.6, 5, 0, 120), Size = UDim2.new(0.4, -19, 0, 44), TextSize = 13, TextColor3 = palette.White})
button(Client.Offer, "NO MORE OFFERS THIS SESSION", palette.Raised, function() Client.OfferState.Suppressed = true Client.HideOffer() end, {Name = "SuppressShopOffer", Position = UDim2.fromOffset(14, 174), Size = UDim2.new(1, -28, 0, 44), TextSize = 11, TextColor3 = palette.White})

local function signature()
	if not state then return "loading" end
	local ids = {}
	for _, owned in ipairs(state.OwnedDrones or {}) do table.insert(ids, owned.Uid) end
	return tostring(state.Faction) .. ":" .. tostring(state.Rebirths) .. ":" .. table.concat(ids, ",") .. ":" .. table.concat(state.EquippedDrones or {}, ",") .. (Client.Signature and Client.Signature() or "")
end
closeMenu = function(force)
	if not force and (not state or not state.Faction) then return end
	player:SetAttribute("HTCMenuOpen", false)
	if not menu and not veil.Visible then return end
	modalRevision += 1
	local revision = modalRevision
	menu = nil
	menuBindings = {}
	if Client.ClearMenu then Client.ClearMenu() end
	GuiService.SelectedObject = nil
	if force then
		veil.Visible = false
		cleanPreviews()
		for _, control in ipairs(dockButtons) do control.BackgroundColor3 = palette.Raised end
		return
	end
	motion(panelScale, 0.16, {Scale = 0.975})
	motion(panel, 0.16, {GroupTransparency = 1})
	motion(veil, 0.18, {BackgroundTransparency = 1})
	task.delay(0.19, function()
		if modalRevision == revision and not destroyed then veil.Visible = false cleanPreviews() end
	end)
	for _, control in ipairs(dockButtons) do control.BackgroundColor3 = palette.Raised end
end
renderMenu = function(name)
	if not state then return end
	if player:GetAttribute("HTCPhotoMode") then return end
	if activeQTE then notify("Finish the current connection first.", "info") return end
	refreshRecommendation(false)
	if Client.HideOffer then Client.HideOffer() end
	local opening = not veil.Visible or menu == nil
	local preservedScroll = menu == name and body.CanvasPosition or Vector2.zero
	modalRevision += 1
	menu = name
	menuSignature = signature()
	menuBindings = {}
	if Client.ClearMenu then Client.ClearMenu() end
	rowSerial = 0
	cleanPreviews()
	clearContent(body)
	clearContent(tabs)
	body.CanvasPosition = preservedScroll
	veil.Visible = true
	if opening then panelScale.Scale = 0.955 panel.GroupTransparency = 0.65 veil.BackgroundTransparency = 1 end
	motion(panelScale, 0.28, {Scale = 1})
	motion(panel, 0.22, {GroupTransparency = 0})
	motion(veil, 0.25, {BackgroundTransparency = 0.25})
	player:SetAttribute("HTCMenuOpen", true)
	closeButton.Visible = state.Faction ~= nil
	local isGear = name == "Internet" or name == "Gadget" or name == "Backpack" or name == "Base"
	local hasTabs = isGear or name == "Guide" or name == "Operations" or name == "Profile" or name == "Drones" or name == "Capsules" or name == "Worlds" or name == "Rebirth" or name == "Faction"
	tabs.Visible = hasTabs
	layoutMenu()
	local selectedIndex = name == "Map" and 1 or name == "Operations" and 2 or isGear and 3 or (name == "Drones" or name == "Capsules") and 4 or (name == "Profile" or name == "Rebirth" or name == "Faction" or name == "Worlds" or name == "Shop") and 5 or name == "Guide" and 6 or 0
	for index, control in ipairs(dockButtons) do control.BackgroundColor3 = index == selectedIndex and palette.Cyan:Lerp(palette.Panel, 0.6) or palette.Raised end
	local menuTint = (name == "Rebirth" or name == "Capsules") and palette.Gold or name == "Faction" and factionColor() or palette.Cyan
	headerAccent.BackgroundColor3 = menuTint
	panelStroke.Color = menuTint
	if Client.Pages and Client.Pages[name] then
		Client.Pages[name]()
	elseif isGear then
		title.Text, subtitle.Text = "Your setup", "Build a faster connection, stronger tools, and room for more data."
		for index, tabName in ipairs({"Internet", "Gadget", "Backpack", "Base"}) do
			button(tabs, tabName == "Gadget" and "Gadgets" or tabName == "Backpack" and "Backpacks" or tabName, tabName == name and palette.Cyan or palette.Raised, function() renderMenu(tabName) end, {Size = UDim2.fromOffset(130, 44), TextSize = 14, LayoutOrder = index, TextColor3 = tabName == name and palette.Ink or palette.White})
		end
		if name == "Base" then Client.BaseBuilds() else gearMenu(name) end
	elseif name == "Drones" then
		title.Text, subtitle.Text = "Your drone crew", "Three active companions. Fuse duplicates up to Cyber-Apex."
		Client.DroneTabs()
		if Client.DroneTab == "Loadouts" then Client.Loadouts() elseif Client.DroneTab == "Fuse" then Client.FusionMenu() else inventoryMenu() end
	elseif name == "Capsules" then
		title.Text, subtitle.Text = "Capsule lab", "Meet your next airborne accomplice."
		Client.DroneTabs()
		capsuleMenu()
	elseif name == "Worlds" then
		title.Text, subtitle.Text = "City network", "Take the portal to bigger targets and richer data."
		Client.ProfileTabs()
		worldsMenu()
	elseif name == "Rebirth" then
		title.Text, subtitle.Text = "Go higher", "Rebirth opens new floors, stronger income, and new worlds."
		Client.ProfileTabs()
		rebirthMenu()
	elseif name == "Guide" then
		title.Text, subtitle.Text = "City guide", "Your next move, controls, and graphics preferences."
		for index, entry in ipairs({{"Route", "HOW TO PLAY"}, {"Settings", "SETTINGS"}, {"Practice", "PRACTICE"}}) do
			button(tabs, entry[2], guideSection == entry[1] and palette.Cyan or palette.Raised, function()
				guideSection = entry[1]
				body.CanvasPosition = Vector2.zero
				renderMenu("Guide")
			end, {Size = UDim2.fromOffset(142, 44), LayoutOrder = index, TextSize = 14, TextColor3 = guideSection == entry[1] and palette.Ink or palette.White})
		end
		guideMenu()
	else
		title.Text = state.Faction and "Switch faction" or "Hack the City"
		subtitle.Text = state.Faction and "Choose carefully. This is a complete progression reset." or "Choose your side. Build your empire. Control the city."
		if state.Faction then Client.ProfileTabs() else tabs.Visible = false layoutMenu() end
		factionMenu()
	end
	local revision = modalRevision
	if Client.ScaleRows then Client.ScaleRows() end
	task.defer(function()
		if not destroyed and revision == modalRevision then
			body.CanvasPosition = preservedScroll
			if Client.SelectMenu then Client.SelectMenu() end
		end
	end)
end

local cashCounter = make("NumberValue", {Value = 0}, gui)
local ramCounter = make("NumberValue", {Value = 0}, gui)
table.insert(connections, cashCounter.Changed:Connect(function(value) cashLabel.Text = "$ " .. number(value) end))
table.insert(connections, ramCounter.Changed:Connect(function(value)
	local capacity = state and state.Capacity or 64
	ramLabel.Text = state and (state.Ram or 0) >= capacity and "FULL RAM!  FOLLOW THE BEAM HOME" or "RAM  " .. data(value) .. " / " .. data(capacity)
end))
applyState = function(snapshot)
	if type(snapshot) ~= "table" then return end
	local initialState = state == nil
	Client.ObserveSuccess(snapshot)
	applySettingsPacket(snapshot)
	state = snapshot
	-- An older economy snapshot must not roll back a newer settings response.
	state.Settings, state.SettingsRevision = table.clone(confirmedSettings), settingsRevision
	if Client.ApplyAccessibility then Client.ApplyAccessibility() end
	if initialState then cashCounter.Value = state.Coins or 0 ramCounter.Value = state.Ram or 0
	else motion(cashCounter, 0.36, {Value = state.Coins or 0}) motion(ramCounter, 0.24, {Value = state.Ram or 0}) end
	rebirthLabel.Text = tostring(state.Rebirths or 0) .. " REBIRTHS"
	local world = Config.GetWorld(state.World or 1)
	local terrOwner = state.Territory and state.Territory[state.World or 1]
	local terrOwned = state.Faction and terrOwner == state.Faction
	worldLabel.Text = string.upper(world.Name) .. "  |  x" .. tostring(world.Multiplier) .. (terrOwned and "  |  +15% TERRITORY" or "")
	local capacity = math.max(1, tonumber(state.Capacity) or 64)
	local ratio = math.clamp((state.Ram or 0) / capacity, 0, 1)
	motion(ramFill, 0.18, {Size = UDim2.fromScale(ratio, 1), BackgroundColor3 = ratio >= 1 and palette.Gold or palette.Cyan})
	ramLabel.Text = ratio >= 1 and "FULL RAM!  FOLLOW THE BEAM HOME" or "RAM  " .. data(ramCounter.Value) .. " / " .. data(capacity)
	footerCash.Text = "$ " .. number(state.Coins) .. " BANKED"
	footerRam.Text = data(capacity) .. " CAPACITY"
	factionStripe.BackgroundColor3 = factionColor()
	local ocUntil = (Client.Expansion().Overclock or {}).Until or 0
	local ocLeft = math.max(0, ocUntil - os.time())
	infoLabel.Text = (ocLeft > 0 and ("OVERCLOCK x2 (" .. ocLeft .. "s)  |  ") or "") .. "$ " .. number(state.Income) .. "/s base  |  " .. data(state.UploadRate) .. "/s upload"
	if RunService:IsStudio() then infoLabel.Text ..= "  |  " .. tostring(Config.BuildId or "development") end
	if state.SaveStatus == "Studio session only" then infoLabel.Text ..= "  |  Studio session" end
	if Client.UpdateV3HUD then Client.UpdateV3HUD() end
	refreshObjective()
	if not state.Faction and menu ~= "Faction" then renderMenu("Faction")
	elseif menu and signature() ~= menuSignature then renderMenu(menu)
	else for _, callback in ipairs(menuBindings) do callback() end end
end
request = function(action, payload, control)
	if busy[action] then return nil end
	if action ~= "GetState" and not state then return nil end
	busy[action] = true
	local oldText = control and control.Text
	if control then enabled(control, false, "CONNECTING...") end
	local ok, response = pcall(function() return actionRemote:InvokeServer(action, payload or {}) end)
	if destroyed then return nil end
	busy[action] = nil
	if control and control.Parent then enabled(control, true, oldText) end
	if not ok or type(response) ~= "table" then
		notify("Connection interrupted. Try again in a moment.", "error")
		return nil
	end
	if response.State then applyState(response.State) end
	refreshObjective()
	for _, callback in ipairs(menuBindings) do callback() end
	if response.Message and response.Message ~= "" and action ~= "GetState" then
		notify(response.Message, response.Ok and "success" or "error")
	end
	return response
end

updateSettings = function(key, value, manual)
	if destroyed or not settingsReady or settingsPending then return end
	if (key == "LowDetail" or key == "ReducedMotion") and type(value) ~= "boolean" then return end
	if key ~= "LowDetail" and key ~= "ReducedMotion" and key ~= "TextScale" and key ~= "HUDSide" and key ~= "ColorPalette" and key ~= "AmbientVolume" then return end
	if manual and key == "LowDetail" and value == false then suppressRecommendation() end
	if confirmedSettings[key] == value then return end
	settingsPending, settingsPendingKey, settingsMessage = true, key, nil
	settingsPendingValue, settingsPendingRevision = value, settingsRevision
	settingsRequestSerial += 1
	local serial = settingsRequestSerial
	local previousRevision = settingsRevision
	for _, callback in ipairs(menuBindings) do callback() end
	task.delay(10, function()
		if not destroyed and settingsPending and settingsRequestSerial == serial then
			settingsMessage = "Connection is slow. Your confirmed preferences stay active."
			for _, callback in ipairs(menuBindings) do callback() end
		end
	end)
	task.spawn(function()
		local ok, response = pcall(function() return actionRemote:InvokeServer("UpdateSettings", {[key] = value}) end)
		if destroyed or settingsRequestSerial ~= serial then return end
		local confirmed = false
		if ok and type(response) == "table" then
			if response.State then applyState(response.State) end
			if type(response.Result) == "table" then applySettingsPacket(response.Result) end
		end
		-- A newer State event is also an acknowledgement if the RemoteFunction reply was lost.
		confirmed = settingsRevision > previousRevision and confirmedSettings[key] == value
		settingsPending, settingsPendingKey = false, nil
		if confirmed then settingsMessage = nil
		else settingsMessage = "Could not confirm the change. Your last confirmed settings remain active." end
		if state then state.Settings, state.SettingsRevision = table.clone(confirmedSettings), settingsRevision end
		for _, callback in ipairs(menuBindings) do callback() end
		if not confirmed then notify("Preference update was not confirmed. Try again in Settings.", "error") end
	end)
end

local qteLayer = make("Frame", {Name = "ConnectionChallenge", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, ZIndex = 30}, root)
local qteStatus = make("Frame", {AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 70), Size = UDim2.fromOffset(360, 112), BackgroundColor3 = palette.Ink, ZIndex = 31}, qteLayer)
corner(qteStatus, 14)
stroke(qteStatus, palette.Cyan, 2)
surfaceGradient(qteStatus, Color3.fromRGB(170, 203, 231))
local qteTitle = label(qteStatus, "CONNECTING", 18, palette.White, {Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -28, 0, 28), TextXAlignment = Enum.TextXAlignment.Center})
local qteHint = label(qteStatus, "Hit the highlighted key before its ring expires.", 12, palette.Muted, {Position = UDim2.fromOffset(14, 37), Size = UDim2.new(1, -28, 0, 24), TextXAlignment = Enum.TextXAlignment.Center})
local progressTrack = make("Frame", {BackgroundColor3 = palette.Raised, Position = UDim2.fromOffset(14, 70), Size = UDim2.new(1, -28, 0, 9), BorderSizePixel = 0, ZIndex = 32}, qteStatus)
corner(progressTrack, 5)
local progressFill = make("Frame", {BackgroundColor3 = palette.Lime, Size = UDim2.fromScale(0, 1), BorderSizePixel = 0, ZIndex = 33}, progressTrack)
corner(progressFill, 5)
surfaceGradient(progressFill)
local progressCaption = label(qteStatus, "0% CONNECTED", 11, palette.Lime, {Position = UDim2.fromOffset(14, 84), Size = UDim2.new(1, -28, 0, 20), TextXAlignment = Enum.TextXAlignment.Center})
local targetArea = make("Frame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(36, 170), Size = UDim2.new(1, -72, 1, -330), ZIndex = 31}, qteLayer)
local targetHolder = make("Frame", {BackgroundTransparency = 1, Size = UDim2.fromOffset(118, 118), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 32}, targetArea)
local targetScale = make("UIScale", {Scale = 1}, targetHolder)
local targetBacking = make("Frame", {BackgroundColor3 = palette.Ink, BackgroundTransparency = 0.13, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(116, 116), ZIndex = 32}, targetHolder)
corner(targetBacking, 58)
local backingStroke = stroke(targetBacking, palette.Cyan, 1)
backingStroke.Transparency = 0.6
local timerLabel = label(targetHolder, "", 12, palette.White, {Position = UDim2.fromOffset(-21, 122), Size = UDim2.fromOffset(160, 24), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 34})
local function targetFeedback(success)
	local center = targetHolder.AbsolutePosition + targetHolder.AbsoluteSize / 2 - qteLayer.AbsolutePosition
	local tint = success and palette.Lime or palette.Red
	local pulse = make("Frame", {BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(center.X, center.Y), Size = UDim2.fromOffset(108, 108), ZIndex = 36}, qteLayer)
	corner(pulse, 100)
	local outline = stroke(pulse, tint, 3)
	local result = label(pulse, success and "LINKED" or "MISSED", 14, tint, {Position = UDim2.new(0.5, -70, 0, -30), Size = UDim2.fromOffset(140, 24), TextXAlignment = Enum.TextXAlignment.Center})
	if not player:GetAttribute("HTCReducedMotion") then motion(pulse, 0.38, {Size = UDim2.fromOffset(170, 170)}) end
	motion(outline, 0.38, {Transparency = 1, Thickness = 1})
	motion(result, 0.38, {TextTransparency = 1})
	task.delay(0.4, function() pulse:Destroy() end)
end
local timerSegments = {}
for index = 1, 32 do
	local angle = (index - 1) / 32 * math.pi * 2 - math.pi / 2
	local segment = make("Frame", {BackgroundColor3 = palette.Cyan, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(59 + math.cos(angle) * 53, 59 + math.sin(angle) * 53), Size = UDim2.fromOffset(6, 10), Rotation = math.deg(angle) + 90, ZIndex = 33}, targetHolder)
	corner(segment, 3)
	table.insert(timerSegments, segment)
end
local function submitKey(key)
	if not activeQTE or activeQTE.Submitted then return end
	if os.clock() - activeQTE.Started < Config.QTE.MinHitTime then return end
	activeQTE.Submitted = true
	timerLabel.Text = "SENDING..."
	motion(targetScale, 0.12, {Scale = 0.94})
	if activeQTE.Practice then Client.SubmitPractice(key) return end
	qteInputRemote:FireServer({Session = activeQTE.Session, Step = activeQTE.Step, Key = key})
end
local qteKeyNames = {Q = true, W = true, E = true, R = true, A = true, S = true, D = true, F = true}
local function lockQTEControls()
	if qteControlsLocked then return end
	qteControlsLocked = true
	-- Disable clears movement already held before the challenge; Sink alone only catches future events.
	if playerControls then pcall(function() playerControls:Disable() end) end
	ContextActionService:BindActionAtPriority("HTCQTEKeys", function(_, inputState, input)
		if not activeQTE then return Enum.ContextActionResult.Pass end
		if inputState == Enum.UserInputState.Begin then submitKey(Client.GamepadKeys[input.KeyCode.Name] or input.KeyCode.Name) end
		return Enum.ContextActionResult.Sink
	end, false, 3000, Enum.KeyCode.Q, Enum.KeyCode.W, Enum.KeyCode.E, Enum.KeyCode.R, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D, Enum.KeyCode.F,
		Enum.KeyCode.ButtonA, Enum.KeyCode.ButtonB, Enum.KeyCode.ButtonX, Enum.KeyCode.ButtonY, Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonR1, Enum.KeyCode.DPadLeft, Enum.KeyCode.DPadRight)
end
local function unlockQTEControls()
	ContextActionService:UnbindAction("HTCQTEKeys")
	if qteControlsLocked and playerControls then pcall(function() playerControls:Enable() end) end
	qteControlsLocked = false
end
local targetButton = button(targetHolder, "E", palette.Cyan, function()
	if activeQTE and not Client.IsGamepad() then submitKey(activeQTE.Key) end
end, {Size = UDim2.fromOffset(80, 80), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), TextSize = 34, ZIndex = 35})
corner(targetButton, 40)
local function endQTE()
	if activeQTE then lastClosedSession = activeQTE.Session end
	activeQTE = nil
	unlockQTEControls()
	qteLayer.Visible = false
	hud.Visible, infoLabel.Visible, dock.Visible, quick.Visible, objective.Visible = true, true, true, true, true
	infoLabel.Visible = root.AbsoluteSize.Y >= 440
	local camera = workspace.CurrentCamera
	hintPanel.Visible = camera ~= nil and camera.ViewportSize.X >= 1120
	player:SetAttribute("HTCQTEActive", false)
	if Client.PracticeExit then Client.PracticeExit.Visible = false end
	if Client.DodgeButton then Client.DodgeButton.Visible = true end
end
local function handleQTE(packet)
	if type(packet) ~= "table" then return end
	if not packet.Practice and Client.Practice then Client.Practice = nil endQTE() end
	if packet.Type == "End" then
		if packet.Session and activeQTE and packet.Session ~= activeQTE.Session then return end
		endQTE()
		if packet.Message then notify(packet.Message, packet.Success and "success" or "info") end
		return
	end
	if packet.Type == "Progress" then
		if activeQTE and (not packet.Session or packet.Session == activeQTE.Session) then
			motion(progressFill, 0.15, {Size = UDim2.fromScale(math.clamp(packet.Progress or 0, 0, 1), 1)})
			progressCaption.Text = tostring(math.floor(math.clamp(packet.Progress or 0, 0, 1) * 100)) .. "% CONNECTED"
			targetFeedback(not packet.Missed)
			if packet.Missed then
				qteHint.Text, qteHint.TextColor3 = "MISSED  -15% progress. Keep going!", palette.Red
			end
		end
		return
	end
	if packet.Type ~= "Start" and packet.Type ~= "Target" then return end
	if type(packet.Session) ~= "string" or type(packet.Step) ~= "number" or type(packet.Key) ~= "string" then return end
	if not qteKeyNames[packet.Key] or packet.Session == lastClosedSession then return end
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then return end
	if packet.Type == "Target" and (not activeQTE or packet.Session ~= activeQTE.Session) then return end
	if activeQTE and activeQTE.Session == packet.Session and packet.Step <= activeQTE.Step then return end
	if not activeQTE or activeQTE.Session ~= packet.Session then qteSessionStarted = os.clock() end
	closeMenu()
	local focusedInput = UserInputService:GetFocusedTextBox()
	if focusedInput then focusedInput:ReleaseFocus() end
	activeQTE = {Session = packet.Session, Step = packet.Step, Key = packet.Key, Duration = math.max(0.2, packet.Duration or Config.QTE.TargetTime), Started = os.clock(), Submitted = false, Practice = packet.Practice == true}
	refreshRecommendation(false)
	lockQTEControls()
	player:SetAttribute("HTCQTEActive", true)
	player:SetAttribute("HTCPhotoMode", false)
	qteLayer.Visible = true
	if Client.DodgeButton then Client.DodgeButton.Visible = false end
	if Client.PracticeExit then Client.PracticeExit.Visible = packet.Practice == true end
	hud.Visible, infoLabel.Visible, dock.Visible, quick.Visible, hintPanel.Visible, objective.Visible = false, false, false, false, false, false
	qteTitle.Text = string.upper(tostring(packet.ObjectName or "CITY CONNECTION"))
	qteHint.Text = Client.IsGamepad() and "PRESS " .. Client.GamepadHints[packet.Key] .. "  |  CONTROLLER" or Client.LastInput == Enum.UserInputType.Touch and "TAP THE TARGET before the ring runs out" or "PRESS " .. packet.Key .. "  |  Q W E R / A S D F"
	qteHint.TextColor3 = palette.Muted
	targetButton.Text = Client.IsGamepad() and Client.GamepadHints[packet.Key] or Client.LastInput == Enum.UserInputType.Touch and "TAP" or packet.Key
	targetButton.TextSize = #targetButton.Text > 2 and 20 or 34
	targetButton.BackgroundColor3 = factionColor()
	backingStroke.Color = factionColor()
	targetHolder.Position = UDim2.fromScale(math.clamp(packet.X or 0.5, 0.18, 0.82), math.clamp(packet.Y or 0.5, 0.18, 0.82))
	targetScale.Scale = 0.88
	motion(targetScale, 0.18, {Scale = 1})
	progressCaption.Text = tostring(math.floor(math.clamp(packet.Progress or 0, 0, 1) * 100)) .. "% CONNECTED"
	motion(progressFill, 0.12, {Size = UDim2.fromScale(math.clamp(packet.Progress or 0, 0, 1), 1)})
end
function Client.IsGamepad()
	return tostring(Client.LastInput):find("Gamepad") ~= nil
end
function Client.SelectMenu()
	if not menu or not Client.IsGamepad() then return end
	local items = {}
	for _, container in ipairs({tabs, body}) do
		for _, item in ipairs(container:GetDescendants()) do
			if item:IsA("TextButton") and item.Visible and item:GetAttribute("Enabled") ~= false then table.insert(items, item) end
		end
	end
	table.sort(items, function(a, b)
		local ap, bp = a.AbsolutePosition, b.AbsolutePosition
		return math.abs(ap.Y - bp.Y) > 8 and ap.Y < bp.Y or math.abs(ap.Y - bp.Y) <= 8 and ap.X < bp.X
	end)
	if closeButton.Visible then table.insert(items, closeButton) end
	for index, item in ipairs(items) do
		item.NextSelectionUp = items[(index - 2) % #items + 1]
		item.NextSelectionDown = items[index % #items + 1]
	end
	if not GuiService.SelectedObject or not GuiService.SelectedObject:IsDescendantOf(panel) then GuiService.SelectedObject = items[1] end
end
function Client.TrainingMenu()
	local card, description = Client.Card("Connection practice", "Twelve targets. Practice the eight connection keys, controller buttons or touch without risking RAM. Training grants no currency or loot.", 250, palette.Cyan)
	if Client.PracticeResult then
		local result = Client.PracticeResult
		description.Text = result.Hits .. "/12 targets hit  |  " .. math.floor(result.Hits / 12 * 100) .. "% accuracy\nAverage successful reaction: " .. string.format("%.2fs", result.Average) .. "\n" .. (result.Hits >= 10 and "Connection ready. Try a city device next." or "Keep practicing the highlighted target and its timing.")
	end
	Client.CardButton(card, "TRACK TRAINING TERMINAL", function() Client.Route(Client.Position(Client.Activity("TrainingTerminal")), "Training terminal") end)
	for _, difficulty in ipairs({{Name = "RELAXED", Duration = 2.4}, {Name = "CITY TIMING", Duration = Config.QTE.TargetTime}, {Name = "QUICK", Duration = 1.1}}) do
		local item = Client.Card(difficulty.Name, tostring(difficulty.Duration) .. " seconds per target. Start beside the plaza training terminal.", 174)
		Client.CardButton(item, "START PRACTICE", function() Client.StartPractice(difficulty.Duration) end, palette.Lime, nil, nil, "Practice" .. difficulty.Name:gsub(" ", ""))
	end
end
function Client.PracticeNext()
	local session = Client.Practice
	if not session then return end
	if session.Step >= 12 then
		Client.PracticeResult = {Hits = session.Hits, Average = session.Hits > 0 and session.Reaction / session.Hits or 0}
		Client.Practice = nil
		endQTE()
		guideSection = "Practice"
		renderMenu("Guide")
		return
	end
	session.Step += 1
	local key = Config.QTE.Keys[math.random(1, #Config.QTE.Keys)]
	handleQTE({Type = session.Step == 1 and "Start" or "Target", Session = session.Token, Step = session.Step, Key = key, X = 0.18 + math.random() * 0.64, Y = 0.18 + math.random() * 0.64, Duration = session.Duration, Progress = (session.Step - 1) / 12, ObjectName = "PRACTICE  " .. session.Step .. "/12", Practice = true})
	if Client.Resize then Client.Resize() end
end
function Client.StartPractice(duration)
	if activeQTE or not state or not state.Faction or not characterAlive or (Client.Expansion().Mode or "City") ~= "City" then return end
	local rootPart = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local target = Client.Position(Client.Activity("TrainingTerminal"))
	if not rootPart or not target or (rootPart.Position - target).Magnitude > 22 then notify("Walk to the training terminal first. Use its map route from Practice.", "info") return end
	Client.SetPhoto(false)
	Client.Practice = {Token = "Practice:" .. tostring(os.clock()), Step = 0, Hits = 0, Reaction = 0, Duration = duration or Config.QTE.TargetTime}
	Client.PracticeNext()
end
function Client.SubmitPractice(key)
	local session = Client.Practice
	if not session or not activeQTE or activeQTE.Session ~= session.Token then return end
	local hit = key == activeQTE.Key and os.clock() - activeQTE.Started <= activeQTE.Duration
	if hit then session.Hits += 1 session.Reaction += os.clock() - activeQTE.Started end
	activeQTE.Submitted = true
	handleQTE({Type = "Progress", Session = session.Token, Progress = session.Step / 12, Missed = not hit, Practice = true})
	qteHint.Text = hit and "CONNECTED  /  " .. session.Hits .. " correct" or "MISSED  /  Next target incoming"
	task.delay(0.24, function() if not destroyed and Client.Practice == session then Client.PracticeNext() end end)
end
function Client.StopPractice()
	if not Client.Practice then return end
	Client.Practice = nil
	endQTE()
	notify("Practice ended. Your city progress is unchanged.", "info")
end
function Client.SetPhoto(value)
	if value and (activeQTE or not characterAlive or player:GetAttribute("InSafeZone") ~= true or (Client.Expansion().Mode or "City") ~= "City") then notify("Photo mode is available in a safe base while you are outside an activity.", "info") return end
	if value then closeMenu() end
	player:SetAttribute("HTCPhotoMode", value == true)
end
function Client.PhotoVisibility()
	local photo = player:GetAttribute("HTCPhotoMode") == true
	Client.PhotoControls.Enabled = photo
	root.Visible = not photo
	if photo then refreshRecommendation(false) end
end
Client.PhotoControls = make("ScreenGui", {Name = "HTCPhotoControls", ResetOnSpawn = false, IgnoreGuiInset = false, DisplayOrder = 100, Enabled = false}, player.PlayerGui)
Client.PhotoFrame = make("Frame", {Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 100}, Client.PhotoControls)
Client.PhotoExit = button(Client.PhotoFrame, "EXIT PHOTO  /  P", palette.Cyan, function() Client.SetPhoto(false) end, {Name = "ExitPhotoMode", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -18), Size = UDim2.fromOffset(218, 48), TextSize = 14, ZIndex = 100})
Client.PracticeExit = button(qteLayer, "END PRACTICE", palette.Raised, Client.StopPractice, {Name = "EndPractice", Visible = false, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -10), Size = UDim2.fromOffset(170, 44), TextSize = 13, TextColor3 = palette.White, ZIndex = 39})
function Client.Dodge()
	if menu or activeQTE or player:GetAttribute("HTCPhotoMode") or not characterAlive then return end
	Client.Action("Dodge", {})
end
Client.DodgeButton = button(quick, "DODGE  /  SHIFT", palette.Gold, Client.Dodge, {Name = "DodgeAction", Size = UDim2.new(1, 0, 0, 44), Position = UDim2.fromOffset(0, 170), TextSize = 13})
table.insert(connections, player:GetAttributeChangedSignal("HTCPhotoMode"):Connect(Client.PhotoVisibility))
table.insert(connections, UserInputService.LastInputTypeChanged:Connect(function(inputType)
	Client.LastInput = inputType
	if menu then Client.SelectMenu() end
	if activeQTE then
		targetButton.Text = Client.IsGamepad() and Client.GamepadHints[activeQTE.Key] or inputType == Enum.UserInputType.Touch and "TAP" or activeQTE.Key
		qteHint.Text = Client.IsGamepad() and "PRESS " .. Client.GamepadHints[activeQTE.Key] .. "  |  CONTROLLER" or inputType == Enum.UserInputType.Touch and "TAP THE TARGET" or "PRESS " .. activeQTE.Key .. "  |  Q W E R / A S D F"
	end
end))
table.insert(connections, GuiService:GetPropertyChangedSignal("SelectedObject"):Connect(function()
	local selected = GuiService.SelectedObject
	if not menu or not selected or not selected:IsDescendantOf(body) then return end
	local top, bottom = selected.AbsolutePosition.Y - body.AbsolutePosition.Y, selected.AbsolutePosition.Y + selected.AbsoluteSize.Y - body.AbsolutePosition.Y
	local delta = top < 6 and top - 6 or bottom > body.AbsoluteSize.Y - 6 and bottom - body.AbsoluteSize.Y + 6 or 0
	if delta ~= 0 then body.CanvasPosition = Vector2.new(0, math.max(0, body.CanvasPosition.Y + delta)) end
end))
ContextActionService:BindActionAtPriority("HTCGameplayControls", function(_, inputState, input)
	if inputState ~= Enum.UserInputState.Begin or UserInputService:GetFocusedTextBox() or coreMenuOpen then return Enum.ContextActionResult.Pass end
	local key = input.KeyCode
	if key == Enum.KeyCode.P or key == Enum.KeyCode.ButtonSelect then
		if Client.Practice then Client.StopPractice() elseif player:GetAttribute("HTCPhotoMode") then Client.SetPhoto(false) elseif not activeQTE then renderMenu("Map") end
		return Enum.ContextActionResult.Sink
	end
	if activeQTE or player:GetAttribute("HTCPhotoMode") then return Enum.ContextActionResult.Pass end
	if menu then
		if key == Enum.KeyCode.ButtonB then closeMenu() return Enum.ContextActionResult.Sink end
		return Enum.ContextActionResult.Pass
	end
	if key == Enum.KeyCode.ButtonR2 then attack()
	elseif key == Enum.KeyCode.ButtonB or key == Enum.KeyCode.LeftShift then Client.Dodge()
	elseif key == Enum.KeyCode.ButtonY then renderMenu("Map")
	elseif key == Enum.KeyCode.M or key == Enum.KeyCode.DPadUp then if Client.ToggleMinimap then Client.ToggleMinimap() end
	elseif key == Enum.KeyCode.ButtonX then renderMenu("Operations")
	elseif key == Enum.KeyCode.One or key == Enum.KeyCode.ButtonL1 then if Client.UseSkill then Client.UseSkill(1) end
	elseif key == Enum.KeyCode.Two or key == Enum.KeyCode.ButtonR1 then if Client.UseSkill then Client.UseSkill(2) end
	elseif key == Enum.KeyCode.Three or key == Enum.KeyCode.DPadDown then if Client.UseSkill then Client.UseSkill(3) end
	elseif key == Enum.KeyCode.Four or key == Enum.KeyCode.DPadRight then if Client.UseSkill then Client.UseSkill(4) end
	else return Enum.ContextActionResult.Pass end
	return Enum.ContextActionResult.Sink
end, false, 2000, Enum.KeyCode.ButtonR2, Enum.KeyCode.ButtonB, Enum.KeyCode.ButtonY, Enum.KeyCode.ButtonX, Enum.KeyCode.ButtonSelect, Enum.KeyCode.LeftShift, Enum.KeyCode.M, Enum.KeyCode.P,
	Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonR1, Enum.KeyCode.DPadUp, Enum.KeyCode.DPadDown, Enum.KeyCode.DPadRight)
table.insert(connections, UserInputService.GamepadDisconnected:Connect(function()
	Client.LastInput = UserInputService.TouchEnabled and Enum.UserInputType.Touch or Enum.UserInputType.Keyboard
	GuiService.SelectedObject = nil
	if Client.UpdateV3HUD then Client.UpdateV3HUD() end
	notify("Controller disconnected. Switched to keyboard/touch controls.", "info")
end))
table.insert(connections, UserInputService.GamepadConnected:Connect(function()
	Client.LastInput = Enum.UserInputType.Gamepad1
	if Client.UpdateV3HUD then Client.UpdateV3HUD() end
	notify("Controller connected.", "info")
end))
table.insert(connections, ProximityPromptService.PromptTriggered:Connect(function(prompt, triggeringPlayer)
	if triggeringPlayer and triggeringPlayer ~= player then return end
	if prompt.Name == "PracticePrompt" and prompt:IsDescendantOf(workspace:FindFirstChild("HackTheCity") or workspace) then Client.StartPractice(Config.QTE.TargetTime)
	elseif prompt.Name == "VendorPrompt" and state and state.Faction then renderMenu("Vendor") end
end))
table.insert(connections, UserInputService.InputBegan:Connect(function(input, processed)
	if processed or UserInputService:GetFocusedTextBox() then return end
	if input.KeyCode == Enum.KeyCode.Escape and menu then closeMenu() end
	if input.UserInputType == Enum.UserInputType.MouseButton1 and not activeQTE then attack() end
end))

local function resize()
	local camera = workspace.CurrentCamera
	local size = camera and camera.ViewportSize or Vector2.new(1280, 720)
	if size.X <= 1 or size.Y <= 1 then size = root.AbsoluteSize end
	if size.X <= 1 or size.Y <= 1 then size = Vector2.new(1280, 720) end
	if root.AbsoluteSize.Y > 1 and root.AbsoluteSize.X > 1 then size = Vector2.new(math.min(size.X, root.AbsoluteSize.X), math.min(size.Y, root.AbsoluteSize.Y)) end
	local compact = size.X < 700
	local short = size.Y < 440
	panel.Size = UDim2.fromOffset(math.min(820, size.X - 24), math.max(250, math.min(700, size.Y - 28)))
	title.TextSize = size.X < 380 and 20 or compact and 22 or 27
	layoutMenu()
	for _, control in ipairs(tabs:GetChildren()) do
		if control:IsA("TextButton") then
			control.Size = UDim2.fromOffset(142, 44)
		end
	end
	hud.Size = UDim2.fromOffset(math.min(370, size.X - 28), 120)
	infoLabel.Size = UDim2.fromOffset(math.min(420, size.X - 44), 24)
	infoLabel.Visible = not activeQTE and not short
	objective.Position = UDim2.fromOffset(14, short and 137 or 167)
	objective.Size = UDim2.fromOffset(math.min(370, size.X - 28), short and 44 or 79)
	objectiveDetail.Visible = not short
	objectiveTitle.Position = UDim2.fromOffset(12, short and 3 or 7)
	objective.Visible = not activeQTE and not (compact and recommendation.Visible)
	if compact then
		recommendation.Size = UDim2.fromOffset(math.min(344, size.X - 28), 158)
		recommendation.Position = UDim2.fromOffset(14, 167)
		recommendationHasSpace = size.Y >= 640
	elseif size.Y < 510 then
		recommendation.Size = UDim2.fromOffset(math.max(240, math.min(344, size.X - 566)), 158)
		recommendation.Position = UDim2.fromOffset(400, 14)
		recommendationHasSpace = size.X >= 840 and size.Y >= 280
	else
		recommendation.Size = UDim2.fromOffset(344, 158)
		recommendation.Position = UDim2.new(0, 14, 1, -246)
		recommendationHasSpace = true
	end
	hintPanel.Visible = not activeQTE and not compact and size.X >= 1120
	toastStack.Size = UDim2.fromOffset(math.min(340, size.X - 28), 300)
	toastStack.Position = UDim2.new(1, -14, 0, compact and 165 or 60)
	local shortQTE = size.Y < 340
	local shortPractice = shortQTE and Client.Practice ~= nil
	qteStatus.Size = UDim2.fromOffset(math.min(360, size.X - 28), shortPractice and 64 or shortQTE and 92 or 112)
	qteStatus.Position = UDim2.new(0.5, 0, 0, shortPractice and 10 or 20)
	progressTrack.Visible = not shortPractice
	progressCaption.Visible = not shortQTE
	local safePadding = 10
	local halfTargetWidth = targetHolder.Size.X.Offset / 2
	local halfTargetHeight = targetHolder.Size.Y.Offset / 2
	local timerBottom = timerLabel.Position.Y.Offset + timerLabel.Size.Y.Offset - halfTargetHeight
	local horizontalExtent = math.max(halfTargetWidth, math.abs(timerLabel.Position.X.Offset - halfTargetWidth), timerLabel.Position.X.Offset + timerLabel.Size.X.Offset - halfTargetWidth)
	local bottomExtent = math.max(halfTargetHeight, timerBottom)
	local centerBottom = math.max(halfTargetHeight, size.Y - (Client.Practice and 66 or safePadding) - bottomExtent)
	local centerTop = math.min(centerBottom, qteStatus.Position.Y.Offset + qteStatus.Size.Y.Offset + safePadding + halfTargetHeight)
	targetArea.Position = UDim2.fromOffset(horizontalExtent + safePadding, centerTop)
	targetArea.Size = UDim2.fromOffset(math.max(0, size.X - 2 * (horizontalExtent + safePadding)), math.max(0, centerBottom - centerTop))
	if compact and not short then
		dock.Size = UDim2.fromOffset(math.min(360, size.X - 24), 108)
		for index, control in ipairs(dockButtons) do
			local column, line = (index - 1) % 3, math.floor((index - 1) / 3)
			control.Size = UDim2.new(1 / 3, -12, 0, 42)
			control.Position = UDim2.new(column / 3, 7, 0, 8 + line * 50)
			control.TextSize = 16
		end
		quick.Position = UDim2.new(1, -14, 1, -134)
		quick.Size = UDim2.fromOffset(128, 170)
	else
		dock.Size = UDim2.fromOffset(math.min(624, size.X - 24), 60)
		for index, control in ipairs(dockButtons) do
			control.Size = UDim2.new(1 / 6, -8, 0, 44)
			control.Position = UDim2.new((index - 1) / 6, 4, 0, 8)
			control.TextSize = size.X < 620 and 12 or 16
		end
		quick.Position = UDim2.new(1, -18, 1, -88)
		quick.Size = UDim2.fromOffset(short and 132 or 148, 170)
		if short then
			hud.Size = UDim2.fromOffset(math.min(370, size.X - 190), 120)
			objective.Size = UDim2.fromOffset(math.min(370, size.X - 190), 44)
		end
	end
	local left = confirmedSettings.HUDSide == "Left"
	Client.OfferSpace = (size.X < 700 and size.Y >= 740) or (size.X >= 1120 and size.Y >= 550)
	Client.Offer.Size = UDim2.fromOffset(math.min(344, size.X - 28), 232)
	Client.Offer.Position = compact and UDim2.fromOffset(14, 167) or UDim2.new(0, 14, 1, -320)
	if not Client.OfferSpace then Client.HideOffer() end
	quick.AnchorPoint = Vector2.new(left and 0 or 1, 1)
	quick.Position = UDim2.new(left and 0 or 1, left and 14 or -14, 1, compact and not short and -134 or -88)
	quick.Size = UDim2.fromOffset(short and 132 or compact and 128 or 148, short and 178 or 220)
	for index, control in ipairs({homeButton, uploadButton, attackButton, Client.DodgeButton}) do
		control.Position = UDim2.fromOffset(0, (index - 1) * (short and 44 or 55))
		control.Size = UDim2.new(1, 0, 0, short and 38 or 46)
		control.TextSize = math.floor((short and 11 or 13) * (confirmedSettings.TextScale or 1))
	end
	if short and left then
		hud.AnchorPoint, objective.AnchorPoint = Vector2.new(1, 0), Vector2.new(1, 0)
		hud.Position, objective.Position = UDim2.new(1, -14, 0, 14), UDim2.new(1, -14, 0, 137)
	else
		hud.AnchorPoint, objective.AnchorPoint = Vector2.zero, Vector2.zero
		hud.Position, objective.Position = UDim2.fromOffset(14, 14), UDim2.fromOffset(14, short and 137 or 167)
	end
	if Client.ResizeV3 then Client.ResizeV3(size, compact, short, left) end
end
Client.Resize = resize
do
	for _, item in ipairs({cashLabel, rebirthLabel, worldLabel, ramLabel, infoLabel, objectiveTitle, objectiveDetail, hintLabel}) do
		local base = item:GetAttribute("HTCBaseText") or item.TextSize
		item.TextScaled = true
		make("UITextSizeConstraint", {MinTextSize = 8, MaxTextSize = math.floor(base * (confirmedSettings.TextScale or 1) + 0.5)}, item)
	end
	Client.MarketBar = make("Frame", {Name = "MarketTickerBar", BackgroundColor3 = palette.Ink, BackgroundTransparency = 0.08, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 56), Size = UDim2.fromOffset(470, 28), ZIndex = 4}, root)
	corner(Client.MarketBar, 10)
	stroke(Client.MarketBar, palette.Line, 1.2)
	Client.MarketLabel = label(Client.MarketBar, "EXCHANGE  W1 1.00x  |  W2 1.00x  |  W3 1.00x", 11, palette.Cyan, {Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -16, 1, 0), TextXAlignment = Enum.TextXAlignment.Center, TextScaled = true})
	make("UITextSizeConstraint", {MinTextSize = 8, MaxTextSize = 13}, Client.MarketLabel)

	Client.BountyBadge = make("Frame", {Name = "BountyBadge", Visible = false, BackgroundColor3 = palette.Gold, Position = UDim2.fromOffset(14, 138), Size = UDim2.fromOffset(210, 22), ZIndex = 6}, root)
	corner(Client.BountyBadge, 8)
	Client.BountyText = label(Client.BountyBadge, "HIGH-VALUE TARGET", 11, palette.Ink, {Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextScaled = true})
	make("UITextSizeConstraint", {MinTextSize = 8, MaxTextSize = 13}, Client.BountyText)

	Client.Killfeed = make("Frame", {Name = "Killfeed", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 10), Size = UDim2.fromOffset(290, 120), ZIndex = 45}, root)
	make("UIListLayout", {Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Right}, Client.Killfeed)

	Client.Banner = make("Frame", {Name = "EventBanner", Visible = false, BackgroundColor3 = palette.Ink, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 92), Size = UDim2.fromOffset(360, 44), ZIndex = 48}, root)
	corner(Client.Banner, 12)
	Client.BannerStroke = stroke(Client.Banner, palette.Gold, 2)
	Client.BannerText = label(Client.Banner, "", 14, palette.Gold, {Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -20, 1, 0), TextXAlignment = Enum.TextXAlignment.Center, TextScaled = true})
	make("UITextSizeConstraint", {MinTextSize = 9, MaxTextSize = 16}, Client.BannerText)

	Client.SkillBar = make("Frame", {Name = "SkillBar", BackgroundColor3 = palette.Ink, BackgroundTransparency = 0.08, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -82), Size = UDim2.fromOffset(368, 54), ZIndex = 6}, root)
	corner(Client.SkillBar, 14)
	stroke(Client.SkillBar, palette.Line, 1.5)
	Client.SkillButtons = {}
	for slot = 1, 4 do
		local btn = button(Client.SkillBar, "SKILL " .. slot, slot == 4 and palette.Gold or palette.Raised, function()
			if Client.UseSkill then Client.UseSkill(slot) end
		end, {Name = "SkillSlot" .. slot, Size = UDim2.fromOffset(84, 42), Position = UDim2.fromOffset(6 + (slot - 1) * 90, 6), TextSize = 11, TextColor3 = slot == 4 and palette.Ink or palette.White, TextWrapped = true, TextScaled = true})
		make("UITextSizeConstraint", {MinTextSize = 7, MaxTextSize = 12}, btn)
		local cdFill = make("Frame", {Name = "CooldownFill", BackgroundColor3 = palette.Ink, BackgroundTransparency = 0.45, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), ZIndex = btn.ZIndex + 1}, btn)
		corner(cdFill, 10)
		Client.SkillButtons[slot] = {Button = btn, Fill = cdFill}
	end

	Client.MinimapHolder = make("Frame", {Name = "MinimapHolder", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 14, 1, -88), Size = UDim2.fromOffset(150, 178), ZIndex = 6}, root)
	Client.MinimapToggle = button(Client.MinimapHolder, "RADAR [M]", palette.Raised, function()
		if Client.ToggleMinimap then Client.ToggleMinimap() end
	end, {Name = "MinimapToggle", Position = UDim2.fromOffset(0, 0), Size = UDim2.fromOffset(88, 24), TextSize = 10, TextColor3 = palette.White, TextScaled = true})
	make("UITextSizeConstraint", {MinTextSize = 7, MaxTextSize = 11}, Client.MinimapToggle)
	Client.Minimap = make("Frame", {Name = "MinimapFrame", BackgroundColor3 = palette.Ink, BackgroundTransparency = 0.1, Position = UDim2.fromOffset(0, 28), Size = UDim2.fromOffset(150, 150), ClipsDescendants = true, ZIndex = 6}, Client.MinimapHolder)
	corner(Client.Minimap, 14)
	stroke(Client.Minimap, palette.Cyan, 1.5)
	make("Frame", {BackgroundColor3 = palette.Line, BackgroundTransparency = 0.72, BorderSizePixel = 0, Position = UDim2.fromScale(0.5, 0), Size = UDim2.new(0, 1, 1, 0), ZIndex = 7}, Client.Minimap)
	make("Frame", {BackgroundColor3 = palette.Line, BackgroundTransparency = 0.72, BorderSizePixel = 0, Position = UDim2.fromScale(0, 0.5), Size = UDim2.new(1, 0, 0, 1), ZIndex = 7}, Client.Minimap)
	Client.MinimapArrow = label(Client.Minimap, "^", 14, palette.White, {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(18, 18), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 10})
	Client.MinimapDots = {}
	for i = 1, 24 do
		local dot = make("Frame", {Name = "RadarDot" .. i, Visible = false, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(7, 7), BackgroundColor3 = palette.Cyan, BorderSizePixel = 0, ZIndex = 9}, Client.Minimap)
		corner(dot, 4)
		Client.MinimapDots[i] = dot
	end

	function Client.ShowBanner(text, tint)
		Client.Banner.Visible = true
		Client.BannerText.Text = text
		Client.BannerText.TextColor3 = tint or palette.Gold
		Client.BannerStroke.Color = tint or palette.Gold
		Client.BannerSerial = (Client.BannerSerial or 0) + 1
		local serial = Client.BannerSerial
		task.delay(3.6, function()
			if not destroyed and Client.BannerSerial == serial then Client.Banner.Visible = false end
		end)
	end

	function Client.PushKillfeed(text, tint)
		Client.KillfeedSerial = (Client.KillfeedSerial or 0) + 1
		local rowFrame = make("Frame", {Name = "FeedRow", BackgroundColor3 = palette.Ink, BackgroundTransparency = 0.16, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = Client.KillfeedSerial, ZIndex = 46}, Client.Killfeed)
		corner(rowFrame, 6)
		stroke(rowFrame, tint or palette.Red, 1)
		local txt = label(rowFrame, text, 10, tint or palette.White, {Position = UDim2.fromOffset(6, 0), Size = UDim2.new(1, -12, 1, 0), TextXAlignment = Enum.TextXAlignment.Right, TextScaled = true})
		make("UITextSizeConstraint", {MinTextSize = 7, MaxTextSize = 11}, txt)
		local children = {}
		for _, c in ipairs(Client.Killfeed:GetChildren()) do if c:IsA("Frame") then table.insert(children, c) end end
		table.sort(children, function(a, b) return a.LayoutOrder < b.LayoutOrder end)
		while #children > 5 do children[1]:Destroy() table.remove(children, 1) end
		task.delay(6, function() if rowFrame.Parent then rowFrame:Destroy() end end)
	end

	function Client.ToggleMinimap()
		Client.MinimapOn = not Client.MinimapOn
		Client.Minimap.Visible = Client.MinimapOn
		Client.MinimapToggle.Text = Client.MinimapOn and "RADAR [M]" or "RADAR OFF"
	end

	function Client.UseSkill(slot)
		if not state or not state.Faction or activeQTE or menu or player:GetAttribute("HTCPhotoMode") or not characterAlive then return end
		local payload = {Slot = slot}
		local cam = workspace.CurrentCamera
		if cam then
			local look = cam.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			if flat.Magnitude > 0.01 then payload.Direction = flat.Unit end
		end
		request("Skill", payload)
	end

	function Client.UpdateV3HUD()
		local ex = Client.Expansion()
		local now = workspace:GetServerTimeNow()
		local showCombatHUD = state ~= nil and state.Faction ~= nil and not activeQTE and player:GetAttribute("HTCPhotoMode") ~= true
		Client.SkillBar.Visible = showCombatHUD
		Client.MinimapHolder.Visible = showCombatHUD
		Client.Minimap.Visible = showCombatHUD and Client.MinimapOn
		local bounty = player:GetAttribute("HTCBounty") or ex.Bounty or 0
		Client.BountyBadge.Visible = showCombatHUD and bounty > 0
		if bounty > 0 then Client.BountyText.Text = "HIGH-VALUE TARGET  +$" .. number(bounty) end
		local hintsKb = {"1", "2", "3", "4"}
		local hintsGp = {"LB", "RB", "DN", "RT"}
		local isGp = Client.IsGamepad()
		local isTouch = Client.LastInput == Enum.UserInputType.Touch
		local skills = ex.Skills or {}
		local chips = player:GetAttribute("HTCStealthChips") or ex.StealthChips or 0
		for slot = 1, 4 do
			local ui = Client.SkillButtons[slot]
			local sk = skills[slot]
			local readyAt = player:GetAttribute("HTCSkillReady" .. slot) or (sk and sk.ReadyAt) or 0
			local rem = math.max(0, readyAt - now)
			local cdTotal = sk and sk.Cooldown or 10
			local keyPrefix = isTouch and "" or ("[" .. (isGp and hintsGp[slot] or hintsKb[slot]) .. "] ")
			local shortName = slot == 4 and ("CHIP x" .. tostring(chips)) or (sk and sk.Name or ("SKILL " .. slot))
			ui.Button.Text = rem > 0 and (shortName .. "\n" .. math.ceil(rem) .. "s") or (keyPrefix .. shortName)
			ui.Fill.Size = UDim2.fromScale(rem > 0 and math.clamp(rem / math.max(1, cdTotal), 0, 1) or 0, 1)
			ui.Button.BackgroundColor3 = rem > 0 and palette.Panel or (slot == 4 and (chips > 0 and palette.Gold or palette.Raised) or factionColor())
			ui.Button.TextColor3 = (rem <= 0 and (slot ~= 4 or chips > 0)) and palette.Ink or palette.White
		end
		local w1 = workspace:GetAttribute("HTCMarket1") or 1
		local l1 = workspace:GetAttribute("HTCMarketLabel1") or "STABLE"
		local w2 = workspace:GetAttribute("HTCMarket2") or 1
		local l2 = workspace:GetAttribute("HTCMarketLabel2") or "STABLE"
		local w3 = workspace:GetAttribute("HTCMarket3") or 1
		local l3 = workspace:GetAttribute("HTCMarketLabel3") or "STABLE"
		local spW = workspace:GetAttribute("HTCMarketSpikeWorld") or 0
		local spLeft = math.max(0, math.ceil((workspace:GetAttribute("HTCMarketSpikeUntil") or 0) - now))
		if spW > 0 and spLeft > 0 then
			Client.MarketLabel.Text = string.format("ZERO-DAY SPIKE 2.0x W%d (%ds)  |  W1 %.2fx  W2 %.2fx  W3 %.2fx", spW, spLeft, w1, w2, w3)
			Client.MarketLabel.TextColor3 = palette.Gold
		else
			Client.MarketLabel.Text = string.format("EXCHANGE  W1 %.2fx %s  |  W2 %.2fx %s  |  W3 %.2fx %s", w1, l1, w2, l2, w3, l3)
			local curMult = state and workspace:GetAttribute("HTCMarket" .. (state.World or 1)) or 1
			Client.MarketLabel.TextColor3 = curMult >= 1.3 and palette.Lime or curMult <= 0.9 and palette.Red or palette.Cyan
		end
	end

	function Client.UpdateMinimap()
		if not Client.MinimapOn or not Client.Minimap.Visible or not state then return end
		local character = player.Character
		local rootPart = character and character:FindFirstChild("HumanoidRootPart")
		if not rootPart then return end
		local cam = workspace.CurrentCamera
		if cam then
			local look = cam.CFrame.LookVector
			Client.MinimapArrow.Rotation = math.deg(math.atan2(look.X, -look.Z))
		end
		local origin = rootPart.Position
		local range = 160
		local worldId = state.World or 1
		local now = workspace:GetServerTimeNow()
		local used = 0
		local function plotDot(pos, tint, sz)
			if used >= #Client.MinimapDots then return end
			local dx, dz = pos.X - origin.X, pos.Z - origin.Z
			if dx * dx + dz * dz > range * range then return end
			used += 1
			local dot = Client.MinimapDots[used]
			dot.Visible = true
			dot.BackgroundColor3 = tint
			dot.Size = UDim2.fromOffset(sz or 6, sz or 6)
			dot.Position = UDim2.fromScale(math.clamp(0.5 + dx / (range * 2), 0.05, 0.95), math.clamp(0.5 + dz / (range * 2), 0.05, 0.95))
		end
		for _, rival in ipairs(Players:GetPlayers()) do
			local target = rival.Character and rival.Character:FindFirstChild("HumanoidRootPart")
			if rival ~= player and target and rival:GetAttribute("Faction") and rival:GetAttribute("Faction") ~= state.Faction then
				local revealed = (rival:GetAttribute("HTCRevealedUntil") or 0) > now
				local cloaked = (rival:GetAttribute("HTCCloakedUntil") or 0) > now
				if revealed or not cloaked then
					local bounty = rival:GetAttribute("HTCBounty") or 0
					plotDot(target.Position, bounty > 0 and palette.Gold or palette.Red, bounty > 0 and 9 or 8)
				end
			end
		end
		local registry = ReplicatedStorage:FindFirstChild("HTCMapRegistry")
		if registry then
			for _, node in ipairs(registry:GetChildren()) do
				if used >= #Client.MinimapDots then break end
				if node:GetAttribute("WorldId") == worldId then
					local k = node:GetAttribute("Kind")
					if (k == "Courier" or k == "Event") and node:GetAttribute("Active") ~= true then continue end
					local pos = node:GetAttribute("Position")
					if tostring(typeof(pos)) == "Vector3" then
						local tint = k == "Upload" and palette.Lime or (k == "Vendor" or k == "Courier" or k == "Event") and palette.Gold or palette.Cyan
						plotDot(pos, tint, k == "Courier" and 9 or 6)
					end
				end
			end
		end
		for i = used + 1, #Client.MinimapDots do Client.MinimapDots[i].Visible = false end
	end

	function Client.ResizeV3(size, compact, short, left)
		Client.MarketBar.Visible = not activeQTE and not short
		if compact then
			Client.MarketBar.AnchorPoint = Vector2.new(0.5, 0)
			Client.MarketBar.Size = UDim2.fromOffset(math.min(340, size.X - 24), 22)
			Client.MarketBar.Position = UDim2.new(0.5, 0, 0, 138)
		elseif size.X >= 1260 then
			Client.MarketBar.AnchorPoint = Vector2.new(0.5, 0)
			Client.MarketBar.Size = UDim2.fromOffset(480, 26)
			Client.MarketBar.Position = UDim2.new(0.5, 0, 0, 14)
		else
			Client.MarketBar.AnchorPoint = Vector2.zero
			Client.MarketBar.Size = UDim2.fromOffset(math.max(220, math.min(480, size.X - 416)), 26)
			Client.MarketBar.Position = UDim2.fromOffset(396, 14)
		end
		Client.BountyBadge.Position = UDim2.fromOffset(14, compact and 164 or 136)
		Client.Killfeed.Visible = not activeQTE and not short
		Client.Killfeed.Size = UDim2.fromOffset(compact and 210 or 290, compact and 88 or 120)
		Client.Killfeed.Position = UDim2.new(1, -14, 0, compact and 165 or 46)
		toastStack.Position = UDim2.new(1, -14, 0, compact and 255 or 170)
		if compact and not short then
			local oppLeft = not left
			Client.SkillBar.AnchorPoint = Vector2.new(oppLeft and 0 or 1, 1)
			Client.SkillBar.Position = UDim2.new(oppLeft and 0 or 1, oppLeft and 14 or -14, 1, -134)
			Client.SkillBar.Size = UDim2.fromOffset(192, 86)
			for slot = 1, 4 do
				local col, r = (slot - 1) % 2, math.floor((slot - 1) / 2)
				Client.SkillButtons[slot].Button.Size = UDim2.fromOffset(88, 36)
				Client.SkillButtons[slot].Button.Position = UDim2.fromOffset(6 + col * 92, 5 + r * 40)
			end
			Client.MinimapHolder.AnchorPoint = Vector2.new(oppLeft and 0 or 1, 1)
			Client.MinimapHolder.Position = UDim2.new(oppLeft and 0 or 1, oppLeft and 14 or -14, 1, -228)
			Client.MinimapHolder.Size = UDim2.fromOffset(102, 126)
			Client.Minimap.Size = UDim2.fromOffset(100, 100)
			Client.Minimap.Position = UDim2.fromOffset(0, 26)
		else
			Client.SkillBar.AnchorPoint = Vector2.new(0.5, 1)
			Client.SkillBar.Position = UDim2.new(0.5, 0, 1, -80)
			Client.SkillBar.Size = UDim2.fromOffset(math.min(368, size.X - 280), 50)
			local btnW = math.floor((Client.SkillBar.Size.X.Offset - 26) / 4)
			for slot = 1, 4 do
				Client.SkillButtons[slot].Button.Size = UDim2.fromOffset(btnW, 38)
				Client.SkillButtons[slot].Button.Position = UDim2.fromOffset(5 + (slot - 1) * (btnW + 5), 6)
			end
			local oppLeft = not left
			Client.MinimapHolder.AnchorPoint = Vector2.new(oppLeft and 0 or 1, 1)
			Client.MinimapHolder.Position = UDim2.new(oppLeft and 0 or 1, oppLeft and 14 or -14, 1, -88)
			local mapDim = short and 96 or math.clamp(math.floor(size.Y - 88 - 254 - 28), 80, 150)
			Client.MinimapHolder.Size = UDim2.fromOffset(mapDim, mapDim + 28)
			Client.Minimap.Size = UDim2.fromOffset(mapDim, mapDim)
			Client.Minimap.Position = UDim2.fromOffset(0, 28)
		end
	end

	table.insert(connections, Client.VfxRemote.OnClientEvent:Connect(function(eventType, dataTable)
		if type(dataTable) ~= "table" then return end
		if eventType == "OpenVendor" and state and state.Faction then
			renderMenu("Vendor")
		elseif eventType == "Killfeed" then
			local line = tostring(dataTable.AttackerName or "?") .. " > " .. tostring(dataTable.TargetName or "?")
			if (dataTable.Amount or 0) > 0 then line ..= " (" .. data(dataTable.Amount) .. ")" end
			if (dataTable.Bounty or 0) > 0 then line ..= " +$" .. number(dataTable.Bounty) end
			Client.PushKillfeed(line, (dataTable.Bounty or 0) > 0 and palette.Gold or palette.Red)
		elseif eventType == "Streak" then
			Client.ShowBanner(tostring(dataTable.Name) .. " ON A " .. tostring(dataTable.Streak) .. "x STREAK!", palette.Gold)
		elseif eventType == "Achievement" and dataTable.UserId == player.UserId then
			Client.ShowBanner("ACHIEVEMENT: " .. tostring(dataTable.Name), palette.Lime)
		end
	end))

	pcall(function()
		local tcs = game:GetService("TextChatService")
		if tcs and tcs.ChatVersion == Enum.ChatVersion.TextChatService then
			tcs.OnIncomingMessage = function(message)
				local props = Instance.new("TextChatMessageProperties")
				local src = message.TextSource
				if src then
					local speaker = Players:GetPlayerByUserId(src.UserId)
					local titleText = speaker and speaker:GetAttribute("HTCAchievementTitle")
					if type(titleText) == "string" and titleText ~= "" then
						props.PrefixText = "<font color='#FFD053'>[" .. titleText .. "]</font> " .. (message.PrefixText or "")
					end
				end
				return props
			end
		end
	end)
end
local viewportConnection
local function connectCamera()
	if viewportConnection then viewportConnection:Disconnect() end
	if workspace.CurrentCamera then viewportConnection = workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(resize) end
	resize()
end
table.insert(connections, workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(connectCamera))
table.insert(connections, root:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize))
connectCamera()
table.insert(connections, stateRemote.OnClientEvent:Connect(applyState))
table.insert(connections, notifyRemote.OnClientEvent:Connect(notify))
table.insert(connections, qteRemote.OnClientEvent:Connect(handleQTE))
local deathConnection
local function characterAdded(character)
	if deathConnection then deathConnection:Disconnect() deathConnection = nil end
	characterAlive = false
	Client.OfferState.LastDeath = os.clock()
	Client.HideOffer()
	Client.Practice = nil
	Client.SetPhoto(false)
	resetFrameAdvisor(frameAdvisor, 20)
	refreshRecommendation(false)
	endQTE()
	attackReady = 0
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid and not destroyed and character == player.Character then
		characterAlive = humanoid.Health > 0
		deathConnection = humanoid.Died:Connect(function()
			characterAlive = false
			Client.OfferState.LastDeath = os.clock()
			Client.HideOffer()
			Client.Practice = nil
			Client.SetPhoto(false)
			resetFrameAdvisor(frameAdvisor, 20)
			refreshRecommendation(false)
			endQTE()
			closeMenu(true)
		end)
	end
end
table.insert(connections, player.CharacterAdded:Connect(characterAdded))
table.insert(connections, player.CharacterRemoving:Connect(function()
	characterAlive = false
	Client.Practice = nil
	Client.SetPhoto(false)
	resetFrameAdvisor(frameAdvisor, 20)
	refreshRecommendation(false)
	endQTE()
	closeMenu(true)
end))
if player.Character then task.spawn(characterAdded, player.Character) end
local lastAttackText = ""
local previewElapsed = 0
Client.Elapsed = 0
table.insert(connections, RunService.RenderStepped:Connect(function(dt)
	local eligible = settingsReady and state and state.Faction ~= nil and characterAlive and windowFocused and not coreMenuOpen and not menu and not veil.Visible and not activeQTE and not Client.Offer.Visible and not player:GetAttribute("HTCPhotoMode") and not settingsPending and recommendationHasSpace and not UserInputService:GetFocusedTextBox()
	if stepFrameAdvisor(frameAdvisor, dt, eligible) then recommendationWanted = true end
	refreshRecommendation(eligible)
	previewElapsed += dt
	local previewInterval = player:GetAttribute("HTCVisualQuality") == "Lite" and 0.1 or 0.05
	if previewElapsed >= previewInterval then previewElapsed %= previewInterval updatePreviews(os.clock()) end
	if activeQTE and os.clock() - qteSessionStarted > Config.QTE.MaxSessionTime + 2 then
		endQTE()
		notify("Connection timed out. Walk up to a device to start again.", "info")
	end
	if activeQTE and activeQTE.Practice and not activeQTE.Submitted and os.clock() - activeQTE.Started >= activeQTE.Duration then Client.SubmitPractice("") end
	if activeQTE then
		local fraction = math.clamp(1 - (os.clock() - activeQTE.Started) / activeQTE.Duration, 0, 1)
		for index, segment in ipairs(timerSegments) do
			segment.BackgroundTransparency = index / #timerSegments <= fraction and 0 or 0.9
			segment.BackgroundColor3 = fraction < 0.3 and palette.Red or palette.Cyan
		end
		targetButton.BackgroundTransparency = activeQTE.Submitted and 0.45 or 0
		if not activeQTE.Submitted then timerLabel.Text = string.format("%.1fs", fraction * activeQTE.Duration) end
	end
	local remaining = math.max(0, attackReady - os.clock())
	local text = remaining > 0 and "READY IN " .. math.ceil(remaining) .. "s" or player:GetAttribute("InSafeZone") and "SAFE ZONE" or "ATTACK"
	if text ~= lastAttackText then attackButton.Text = text lastAttackText = text end
	Client.MinimapElapsed = (Client.MinimapElapsed or 0) + dt
	if Client.MinimapElapsed >= 0.2 then
		Client.MinimapElapsed %= 0.2
		if Client.UpdateMinimap then Client.UpdateMinimap() end
	end
	Client.Elapsed += dt
	if Client.Elapsed >= 0.3 then
		Client.Elapsed %= 0.3
		if menu == "Map" then Client.UpdateMap() end
		if menu == "Operations" or menu == "Shop" or menu == "Vendor" or menu == "Profile" or menu == "Drones" then for _, callback in ipairs(menuBindings) do callback() end end
		Client.UpdateOffer()
		if Client.UpdateV3HUD then Client.UpdateV3HUD() end
		if state then
			local delay = Client.Until(Client.Expansion().DodgeReadyAt)
			Client.DodgeButton.Text = delay > 0 and "DODGE IN " .. delay .. "s" or Client.IsGamepad() and "DODGE  /  B" or Client.LastInput == Enum.UserInputType.Touch and "DODGE" or "DODGE  /  SHIFT"
			if Client.Expansion().Mode ~= "City" or player:GetAttribute("HTCNavTarget") then refreshObjective() end
		end
	end
end))
table.insert(connections, UserInputService.WindowFocusReleased:Connect(function()
	windowFocused = false
	Client.StopPractice()
	Client.SetPhoto(false)
	resetFrameAdvisor(frameAdvisor, 3)
	refreshRecommendation(false)
end))
table.insert(connections, UserInputService.WindowFocused:Connect(function()
	windowFocused = true
	resetFrameAdvisor(frameAdvisor, 3)
end))
table.insert(connections, GuiService.MenuOpened:Connect(function()
	coreMenuOpen = true
	resetFrameAdvisor(frameAdvisor, 3)
	refreshRecommendation(false)
end))
table.insert(connections, GuiService.MenuClosed:Connect(function() coreMenuOpen = false end))
for _, attribute in ipairs({"Uploading", "InSafeZone"}) do
	table.insert(connections, player:GetAttributeChangedSignal(attribute):Connect(function()
		refreshObjective()
		if player:GetAttribute("HTCPhotoMode") and player:GetAttribute("InSafeZone") ~= true then Client.SetPhoto(false) end
		if menu == "Guide" then for _, callback in ipairs(menuBindings) do callback() end end
	end))
end
table.insert(connections, player:GetAttributeChangedSignal("HTCActivityMode"):Connect(function()
	if player:GetAttribute("HTCActivityMode") ~= "City" then Client.StopPractice() Client.SetPhoto(false) end
end))
Client.LastInput = UserInputService:GetLastInputType()
local mapCity = workspace:FindFirstChild("HackTheCity")
if mapCity then for _, object in ipairs(mapCity:GetDescendants()) do Client.CacheMap(object) end end
table.insert(connections, workspace.DescendantAdded:Connect(function(object)
	if object:IsA("Model") or object.Name == "UploadTerminal" or object:GetAttribute("PublicUpload") then
		task.defer(function() if not destroyed and object.Parent then Client.CacheMap(object) end end)
	end
end))
table.insert(connections, workspace.DescendantRemoving:Connect(function(object) Client.WorldObjects[object] = nil end))
task.spawn(function()
	local scripts = player:WaitForChild("PlayerScripts", 10)
	local module = scripts and scripts:WaitForChild("PlayerModule", 10)
	if not module or destroyed then return end
	local ok, controls = pcall(function() return require(module):GetControls() end)
	if not ok or destroyed or not controls then return end
	playerControls = controls
	if qteControlsLocked then pcall(function() playerControls:Disable() end) end
end)
task.spawn(function()
	for attempt = 1, 8 do
		if destroyed then break end
		request("GetState", {})
		if state then break end
		if attempt == 8 then notify("Your profile is still loading. The server will connect you automatically.", "info") end
		task.wait(math.min(attempt, 3))
	end
end)
script.Destroying:Connect(function()
	destroyed = true
	modalRevision += 1
	settingsRequestSerial += 1
	unlockQTEControls()
	ContextActionService:UnbindAction("HTCGameplayControls")
	Client.ClearMenu()
	Client.Practice = nil
	player:SetAttribute("HTCPhotoMode", false)
	player:SetAttribute("HTCNavTarget", nil)
	player:SetAttribute("HTCNavLabel", nil)
	Client.PhotoControls:Destroy()
	table.clear(Client.WorldObjects)
	if viewportConnection then viewportConnection:Disconnect() end
	if deathConnection then deathConnection:Disconnect() end
	for _, connection in ipairs(connections) do connection:Disconnect() end
	for _, entry in pairs(uiTweens) do entry.Tween:Cancel() entry.Cleanup() end
	table.clear(uiTweens)
	cleanPreviews()
	player:SetAttribute("HTCQTEActive", false)
	player:SetAttribute("HTCMenuOpen", false)
	player:SetAttribute("HTCSettingsReady", false)
	gui:Destroy()
end)
