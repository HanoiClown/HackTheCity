-- Server-owned hybrid tycoon, physical transport, floor access, and data deposits.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local PhysicsService = game:GetService("PhysicsService")
local Config = require(ReplicatedStorage:WaitForChild("1_GameConfig"))
local Models = require(ReplicatedStorage:WaitForChild("2_ProceduralModels"))

local Tycoon = {}
local Data
local Remotes
local World
local initialized = false
local states = {}
local plotOwners = {}
local FLOOR_HEIGHT = 24
local SAFE_HEIGHT = 140
local CUBE_LIFETIME = 12
local CUBE_LIMIT = 48
local BELT_SPEED = 12
local SURFACE_GAP = 0.12
local PANEL_COLOR = Color3.fromRGB(16, 24, 36)
local READY_COLOR = Color3.fromRGB(151, 225, 171)
local WAIT_COLOR = Color3.fromRGB(245, 195, 112)
local heartbeatAccumulator = 0
local applyBaseDecor

local function cityMode(player)
    local mode = player:GetAttribute("HTCActivityMode")
    return mode == nil or mode == "" or mode == "City"
end

local function activityFailure(player)
    return not cityMode(player) and "Finish or leave your current activity before using your base." or nil
end

local function finite(value)
    return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function clock()
    return workspace:GetServerTimeNow()
end

local function rootAndHumanoid(player)
    local character = player.Character
    if not character then
        return nil, nil
    end
    local root = character:FindFirstChild("HumanoidRootPart")
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if not root or not humanoid or humanoid.Health <= 0 then
        return nil, nil
    end
    return root, humanoid
end

local function notify(player, message, kind)
    if player.Parent == Players and Remotes and Remotes.Notify then
        Remotes.Notify:FireClient(player, message, kind or "info")
    end
end

local function makePart(parent, name, size, cf, color, material)
    local part = Instance.new("Part")
    part.Name = name
    part.Size = size
    part.CFrame = cf
    part.Color = color
    part.Material = material or Enum.Material.SmoothPlastic
    part.Anchored = true
    part.TopSurface = Enum.SurfaceType.Smooth
    part.BottomSurface = Enum.SurfaceType.Smooth
    part.Parent = parent
    return part
end

local function decorative(part)
    part.CanCollide = false
    part.CanTouch = false
    part.CanQuery = false
    return part
end

-- Roblox's refractive Glass pass can discard world-space UI behind the pane.
-- Tinted, non-refractive glazing preserves normal depth-tested screen text and
-- solid-wall occlusion, without a per-screen raycast or AlwaysOnTop overlay.
local function readableGlazing(parent, name, size, cf, color, transparency)
    local pane = makePart(parent, name, size, cf, color, Enum.Material.SmoothPlastic)
    pane.Transparency = transparency
    pane.Reflectance = 0.025
    -- Only explicit see-through panes may be skipped by managed label rays.
    -- Floors, pillars, frames and invisible gameplay volumes never receive it.
    pane:SetAttribute("HTCLabelTransparent", true)
    return pane
end

-- Stud-sized labels shrink with distance; the client arbitrates the remaining
-- nearby labels. Permanent wayfinding belongs on physical screens instead.
local function labelOn(part, name, title, color, offset, width, height, priority)
    local gui = Instance.new("BillboardGui")
    gui.Name = name
    gui.Size = UDim2.fromScale(width or 6, height or 1.4)
    gui.StudsOffset = offset or Vector3.new(0, 4, 0)
    gui.MaxDistance = priority == 3 and 42 or 30
    gui.AlwaysOnTop = false
    gui.LightInfluence = 0
    gui:SetAttribute("HTCManagedLabel", true)
    gui:SetAttribute("HTCLodRange", gui.MaxDistance)
    gui:SetAttribute("HTCLabelPriority", priority or 1)
    gui.Parent = part
    local text = Instance.new("TextLabel")
    text.Name = "Display"
    text.Size = UDim2.fromScale(1, 1)
    text.BackgroundColor3 = PANEL_COLOR
    text.BackgroundTransparency = 0.08
    text.Text = title
    text.TextColor3 = color
    text.TextScaled = true
    text.TextWrapped = true
    text.Font = Enum.Font.GothamBold
    text.TextStrokeTransparency = 1
    text.Parent = gui
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 5)
    corner.Parent = text
    local padding = Instance.new("UIPadding")
    padding.PaddingLeft = UDim.new(0, 7)
    padding.PaddingRight = UDim.new(0, 7)
    padding.PaddingTop = UDim.new(0, 3)
    padding.PaddingBottom = UDim.new(0, 3)
    padding.Parent = text
    local limit = Instance.new("UITextSizeConstraint")
    limit.MaxTextSize = 22
    limit.MinTextSize = 8
    limit.Parent = text
    return text
end

local function screenOn(part, name, title, color, face, distance)
    local gui = Instance.new("SurfaceGui")
    gui.Name = name
    gui.Face = face or Enum.NormalId.Front
    gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
    gui.PixelsPerStud = 36
    gui.AlwaysOnTop = false
    gui.LightInfluence = 0
    gui.MaxDistance = distance or 60
    gui.Parent = part
    local text = Instance.new("TextLabel")
    text.Name = "Display"
    text.Size = UDim2.fromScale(0.92, 0.84)
    text.Position = UDim2.fromScale(0.04, 0.08)
    text.BackgroundTransparency = 1
    text.TextColor3 = color
    text.Text = title
    text.TextScaled = true
    text.TextWrapped = true
    text.Font = Enum.Font.GothamMedium
    text.Parent = gui
    local limit = Instance.new("UITextSizeConstraint")
    limit.MaxTextSize = 36
    limit.MinTextSize = 10
    limit.Parent = text
    return text
end

local function promptOn(part, name, objectText, actionText, callback)
    local prompt = Instance.new("ProximityPrompt")
    prompt.Name = name
    prompt.ObjectText = objectText
    prompt.ActionText = actionText
    prompt.RequiresLineOfSight = false
    prompt.MaxActivationDistance = 12
    prompt.HoldDuration = 0.25
    prompt.KeyboardKeyCode = Enum.KeyCode.E
    prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
    prompt.Exclusivity = Enum.ProximityPromptExclusivity.OneGlobally
    prompt.UIOffset = Vector2.new(0, 64)
    prompt.Parent = part
    prompt.Triggered:Connect(function(player)
        local failure = activityFailure(player)
        if failure then notify(player, failure, "error") return end
        callback(player)
    end)
    return prompt
end

local function originOf(plot)
    local origin = plot:GetAttribute("Origin")
    if tostring(typeof(origin)) == "CFrame" then
        return origin
    end
    return plot.BasePoint.CFrame
end

local function factionColors(profile)
    local faction = Config.Factions[profile.Faction]
    return faction.Color, faction.Accent
end

local function isStateCurrent(player, state)
    local profile = Data.Get(player)
    return states[player] == state
        and state.Plot.Parent ~= nil
        and state.Plot:GetAttribute("OwnerUserId") == player.UserId
        and profile ~= nil
        and profile.Faction ~= nil
        and profile.SessionRevision == state.Revision
end

local function cancelUpload(player, state, message)
    if not state or not state.Upload then
        return
    end
    state.Upload = nil
    player:SetAttribute("Uploading", false)
    if message then
        notify(player, message, "info")
    end
end

local function clearCubes(state)
    for cube in pairs(state.Cubes) do
        cube:Destroy()
    end
    table.clear(state.Cubes)
    state.CubeCount = 0
end

local function flushIncomeEvent(player, state)
    if (state.EventIncome or 0) > 0 then
        Data.RecordEvent(player, "Income", state.EventIncome, "Production")
    end
    state.EventIncome, state.EventElapsed = 0, 0
end

local function releaseCharacter(state)
    for _, connection in ipairs(state.CharacterConnections) do
        connection:Disconnect()
    end
    table.clear(state.CharacterConnections)
    for part, group in pairs(state.OriginalGroups) do
        if part.Parent then
            part.CollisionGroup = group
        end
    end
    table.clear(state.OriginalGroups)
end

local function bindCharacter(player, state, character)
    releaseCharacter(state)
    local group = "HTC_Owner" .. state.Plot:GetAttribute("Id")
    local function bindPart(part)
        if part:IsA("BasePart") then
            state.OriginalGroups[part] = part.CollisionGroup
            part.CollisionGroup = group
        end
    end
    for _, part in ipairs(character:GetDescendants()) do
        bindPart(part)
    end
    table.insert(state.CharacterConnections, character.DescendantAdded:Connect(bindPart))
    task.spawn(function()
        local humanoid = character:WaitForChild("Humanoid", 10)
        if not humanoid or states[player] ~= state or player.Character ~= character then
            return
        end
        table.insert(state.CharacterConnections, humanoid.Died:Connect(function()
            cancelUpload(player, state)
        end))
    end)
end

local function registerCollisionGroups()
    if not PhysicsService:IsCollisionGroupRegistered("HTC_Data") then
        PhysicsService:RegisterCollisionGroup("HTC_Data")
    end
    if not PhysicsService:IsCollisionGroupRegistered("HTC_Machinery") then
        PhysicsService:RegisterCollisionGroup("HTC_Machinery")
    end
    PhysicsService:CollisionGroupSetCollidable("HTC_Data", "HTC_Data", false)
    PhysicsService:CollisionGroupSetCollidable("HTC_Data", "HTC_Machinery", false)
    for index = 1, 6 do
        local owner = "HTC_Owner" .. index
        local door = "HTC_Door" .. index
        if not PhysicsService:IsCollisionGroupRegistered(owner) then
            PhysicsService:RegisterCollisionGroup(owner)
        end
        if not PhysicsService:IsCollisionGroupRegistered(door) then
            PhysicsService:RegisterCollisionGroup(door)
        end
        PhysicsService:CollisionGroupSetCollidable(owner, door, false)
        PhysicsService:CollisionGroupSetCollidable(owner, "HTC_Data", false)
    end
end

local function incomeMultiplier(profile)
    return Config.GetIncomeMultiplier(profile)
end

local function isPassive(button)
    return button.Kind ~= "Conveyor" and button.Kind ~= "Dropper" and button.Kind ~= "Upgrader"
end

function Tycoon.GetIncome(player)
    local profile = Data and Data.Get(player)
    if not profile or not profile.Faction or not states[player] then
        return 0
    end
    local total = 0
    for _, button in ipairs(Config.TycoonButtons) do
        local floor = Config.Floors[button.Floor]
        if profile.Purchases[button.Id] and isPassive(button) and floor
            and profile.Rebirths >= floor.RequiredRebirths then
            total += math.max(0, button.Income or 0) * floor.Multiplier
        end
    end
    return total * incomeMultiplier(profile)
end

-- Preview is informational: the same effective multiplier drives real income.
-- Conveyor estimates assume packets reach the collector and identify this
-- assumption instead of promising a passive payout from transport equipment.
function Tycoon.GetPurchasePreview(player, id)
    local profile = Data and Data.Get(player)
    local button = type(id) == "string" and Config.GetTycoonButton(id)
    if not profile or not profile.Faction or not button then return nil end
    local multiplier = incomeMultiplier(profile)
    local increment, mode = 0, "Passive"
    if isPassive(button) then
        increment = math.max(0, button.Income or 0) * Config.Floors[button.Floor].Multiplier * multiplier
    else
        mode = "Conveyor estimate"
        local rate, upgrades = 0, 1
        for _, other in ipairs(Config.TycoonButtons) do
            if profile.Purchases[other.Id] then
                if other.Kind == "Upgrader" then upgrades *= math.max(1, other.UpgradeMultiplier or 2)
                elseif other.Kind == "Dropper" then rate += math.max(1, other.DropValue or 5) / math.max(0.35, other.Interval or 2) end
            end
        end
        if button.Kind == "Dropper" then
            increment = math.max(1, button.DropValue or 5) / math.max(0.35, button.Interval or 2) * upgrades * multiplier
        elseif button.Kind == "Upgrader" then
            increment = rate * upgrades * (math.max(1, button.UpgradeMultiplier or 2) - 1) * multiplier
        else mode = "Infrastructure" end
    end
    return {Id = id, Cost = button.Cost, Income = Tycoon.GetIncome(player), Increment = increment,
        PaybackSeconds = increment > 0 and math.ceil(button.Cost / increment) or nil,
        Mode = mode, Owned = profile.Purchases[id] == true}
end

function Tycoon.GetPurchasePreviews(player)
    local result = {}
    for _, button in ipairs(Config.TycoonButtons) do
        local preview = Tycoon.GetPurchasePreview(player, button.Id)
        if preview then result[button.Id] = preview end
    end
    return result
end

function Tycoon.GetPlot(player)
    local state = states[player]
    return state and state.Plot or nil
end

function Tycoon.IsSafe(playerOrVector3)
    local position
    if tostring(typeof(playerOrVector3)) == "Vector3" then
        position = playerOrVector3
    elseif tostring(typeof(playerOrVector3)) == "Instance" and playerOrVector3:IsA("Player") then
        local root = rootAndHumanoid(playerOrVector3)
        position = root and root.Position
    end
    if not position or not World then
        return false
    end
    for _, plot in ipairs(World.Plots:GetChildren()) do
        if plot:IsA("Model") then
            local localPosition = originOf(plot):PointToObjectSpace(position)
            if math.abs(localPosition.X) <= 46 and math.abs(localPosition.Z) <= 47
                and localPosition.Y >= -5 and localPosition.Y <= SAFE_HEIGHT then
                return true
            end
        end
    end
    return false
end

local function purchaseFailure(profile, button, ownedPlot)
    if not profile or not profile.Faction then
        return "Choose your faction first."
    end
    if not ownedPlot then
        return "You need an assigned base to build."
    end
    if not button then
        return "Unknown building upgrade."
    end
    if profile.Purchases[button.Id] then
        return "You already own this upgrade."
    end
    local floor = Config.Floors[button.Floor]
    if not floor or profile.Rebirths < floor.RequiredRebirths then
        return "This floor is locked by rebirths."
    end
    if button.Prerequisite and not profile.Purchases[button.Prerequisite] then
        return "Purchase the previous upgrade first."
    end
    if profile.Coins < button.Cost then
        return "You need more BitCash."
    end
    return nil
end

local function atOwnedBase(player, state)
    local root = rootAndHumanoid(player)
    if not root then
        return false
    end
    local position = state.Origin:PointToObjectSpace(root.Position)
    return math.abs(position.X) <= 55 and math.abs(position.Z) <= 60
        and position.Y >= -5 and position.Y <= SAFE_HEIGHT
end

local function liftPresentation(rebirths, floorIndex)
    if floorIndex == 5 then
        return "LIFT · ROOFTOP\nReturn to ground below", nil, nil
    end
    local heading = "LIFT · FLOOR " .. floorIndex
    local count = Config.GetFloorCount(rebirths)
    if floorIndex < count or (floorIndex == 4 and count == 4) then
        local destination = floorIndex == 4 and "ROOFTOP" or "FLOOR " .. (floorIndex + 1)
        return heading .. "\n" .. destination .. " OPEN", "Go to " .. string.lower(destination), floorIndex + 1
    end
    local required = Config.Floors[floorIndex + 1].RequiredRebirths
    return heading .. "\nFLOOR " .. (floorIndex + 1) .. " LOCKED\n"
        .. rebirths .. " / " .. required .. " " .. (required == 1 and "rebirth" or "rebirths"), nil, nil
end

local function purchasePresentation(button, coins)
    local affordable = coins >= button.Cost
    local status = affordable and "READY TO BUILD" or "Need " .. Config.FormatNumber(math.ceil(button.Cost - coins)) .. " more"
    local title = button.Name .. "\n" .. Config.FormatNumber(button.Cost) .. " BitCash\n" .. status
    return title, affordable and "Build" or status, affordable
end

local function terminalPresentation(profile, uploading)
    local market = Config.GetMarket(clock()).Worlds[1] or {Multiplier = 1, Label = "STABLE"}
    local marketLine = string.format("\nMARKET %.2fx %s", market.Multiplier, market.Label)
    if profile.Ram <= 0.00001 then
        return "UPLOAD DATA\nBackpack empty" .. marketLine
    end
    if profile.Coins >= Config.MaxCoins then
        return "UPLOAD PAUSED\nSpend BitCash first" .. marketLine
    end
    if uploading then
        return "UPLOADING\n" .. Config.FormatData(profile.Ram) .. " remaining" .. marketLine
    end
    return "UPLOAD DATA\n" .. Config.FormatData(profile.Ram) .. " ready" .. marketLine
end

local function buildShell(player, state, profile)
    local origin = state.Origin
    local color, accent = factionColors(profile)
    local structure = state.Structure
    local floorCount = Config.GetFloorCount(profile.Rebirths)
    state.FloorCount = floorCount
    for floorIndex = 1, floorCount do
        local y = (floorIndex - 1) * FLOOR_HEIGHT
        local floor = Instance.new("Model")
        floor.Name = "Floor" .. floorIndex
        floor.Parent = structure
        makePart(floor, "FloorSlab", Vector3.new(88, 2, 88), origin * CFrame.new(0, y, 0), Color3.fromRGB(32, 44, 62))
        for _, x in ipairs({ -43, 43 }) do
            readableGlazing(floor, "SideGlass", Vector3.new(1.5, 21, 87), origin * CFrame.new(x, y + 11.5, 0), color, 0.72)
            for _, z in ipairs({ -42, -14, 14, 42 }) do
                makePart(floor, "Support", Vector3.new(2.1, 23, 2.1), origin * CFrame.new(x, y + 11.5, z), Color3.fromRGB(16, 24, 41))
            end
            decorative(makePart(floor, "FloorTrace", Vector3.new(0.22, 0.12, 85), origin * CFrame.new(x - math.sign(x), y + 1 + SURFACE_GAP + 0.06, 0), accent, Enum.Material.Neon))
        end
        readableGlazing(floor, "RearGlass", Vector3.new(86, 21, 1.5), origin * CFrame.new(0, y + 11.5, 43), color, 0.72)
        if floorIndex == 1 then
            for _, x in ipairs({ -26, 26 }) do
                readableGlazing(floor, "FrontGlass", Vector3.new(34, 21, 1.5), origin * CFrame.new(x, y + 11.5, -43), color, 0.68)
            end
        else
            readableGlazing(floor, "FrontGlass", Vector3.new(86, 21, 1.5), origin * CFrame.new(0, y + 11.5, -43), color, 0.74)
        end
        local sign = decorative(makePart(floor, "FloorSign", Vector3.new(23, 2.5, 0.5), origin * CFrame.new(-25, y + 20, -44.15), PANEL_COLOR))
        local title = Config.Floors[floorIndex].Name .. " · " .. Config.Floors[floorIndex].Multiplier .. "x INCOME"
        screenOn(sign, "FloorLabel", title, accent, nil, 85)
        for _, x in ipairs({ -22, 22 }) do
            local ceilingLight = decorative(makePart(floor, "CeilingLight", Vector3.new(14, 0.25, 1), origin * CFrame.new(x, y + 21.8, 0), Color3.fromRGB(201, 219, 231), Enum.Material.Neon))
            local light = Instance.new("PointLight")
            light.Color = Color3.fromRGB(216, 229, 242)
            light.Range = 30
            light.Brightness = 0.65
            light.Parent = ceilingLight
        end
        for z = -28, 20, 8 do
            decorative(makePart(floor, "AisleMark", Vector3.new(0.22, 0.08, 3), origin * CFrame.new(29, y + 1 + SURFACE_GAP + 0.04, z), Color3.fromRGB(114, 139, 153)))
        end
    end
    local roofY = floorCount * FLOOR_HEIGHT
    makePart(structure, "Roof", Vector3.new(89, 1.5, 89), origin * CFrame.new(0, roofY, 0), Color3.fromRGB(24, 34, 51))
    for _, x in ipairs({ -44, 44 }) do
        makePart(structure, "RoofRail", Vector3.new(1, 3, 88), origin * CFrame.new(x, roofY + 2, 0), PANEL_COLOR, Enum.Material.Metal)
        decorative(makePart(structure, "RoofRailLight", Vector3.new(0.25, 0.12, 87), origin * CFrame.new(x, roofY + 3.5 + SURFACE_GAP + 0.06, 0), accent, Enum.Material.Neon))
    end
    for _, z in ipairs({ -44, 44 }) do
        makePart(structure, "RoofRail", Vector3.new(87, 3, 1), origin * CFrame.new(0, roofY + 2, z), PANEL_COLOR, Enum.Material.Metal)
    end
    local shield = makePart(structure, "SafeZoneShield", Vector3.new(90, roofY + 4, 90), origin * CFrame.new(0, roofY / 2 + 1, 0), color, Enum.Material.ForceField)
    -- Keep the volume marker without drawing a second translucent box over all
    -- glass walls. The actual safe-zone test below is unchanged.
    shield.Transparency = 1
    shield.CanCollide = false
    shield.CanTouch = false
    shield.CanQuery = false
    for _, x in ipairs({ -44.8, 44.8 }) do
        for _, z in ipairs({ -44.8, 44.8 }) do
            decorative(makePart(structure, "SafeZoneBeacon", Vector3.new(0.22, 3.5, 0.22), origin * CFrame.new(x, 2.25, z), accent, Enum.Material.Neon))
        end
    end
    local door = readableGlazing(structure, "OwnerLaserDoor", Vector3.new(17, 20, 0.7), origin * CFrame.new(0, 11, -43), color, 0.90)
    door.CollisionGroup = "HTC_Door" .. state.Plot:GetAttribute("Id")
    door:SetAttribute("OwnerUserId", player.UserId)
    local entrySign = decorative(makePart(structure, "EntrySign", Vector3.new(19, 2, 0.4), origin * CFrame.new(0, 22, -44.15), PANEL_COLOR))
    screenOn(entrySign, "DoorLabel", player.DisplayName .. " · SAFE ZONE\nOWNER ACCESS", accent, nil, 75)
    for x = -6, 6, 4 do
        decorative(makePart(structure, "LaserStripe", Vector3.new(0.08, 19.5, 0.12), origin * CFrame.new(x, 11, -43.35 - SURFACE_GAP - 0.06), accent, Enum.Material.Neon))
    end
    local mat = decorative(makePart(structure, "WelcomeMat", Vector3.new(17, 0.2, 6), origin * CFrame.new(0, 1 + SURFACE_GAP + 0.1, -37), PANEL_COLOR))
    screenOn(mat, "EntryMark", "SAFE ZONE", accent, Enum.NormalId.Top, 30)
    local incomePanel = decorative(makePart(structure, "IncomePanel", Vector3.new(10, 3, 0.5), origin * CFrame.new(29, 4.8, -32), PANEL_COLOR))
    decorative(makePart(structure, "IncomeStand", Vector3.new(0.7, 2.4, 0.7), origin * CFrame.new(29, 2.3, -31.8), Color3.fromRGB(70, 87, 104), Enum.Material.Metal))
    state.IncomeLabel = screenOn(incomePanel, "IncomeCounter", "PASSIVE INCOME\n0 BitCash / sec", READY_COLOR, nil, 45)
end

local function moveToFloor(player, state, source, floorIndex)
    if not cityMode(player) then return end
    local profile = Data.Get(player)
    local root = rootAndHumanoid(player)
    if not profile or not root or not isStateCurrent(player, state) then
        return
    end
    if (root.Position - source.Position).Magnitude > 15 then
        return
    end
    if (player:GetAttribute("StunnedUntil") or 0) > clock() then
        notify(player, "Wait until the stun ends.", "error")
        return
    end
    if floorIndex <= 4 then
        local floor = Config.Floors[floorIndex]
        if not floor or profile.Rebirths < floor.RequiredRebirths then
            notify(player, "Earn more rebirths to unlock this floor.", "error")
            return
        end
    elseif floorIndex ~= 5 or profile.Rebirths < 5 then
        return
    end
    cancelUpload(player, state, "Upload paused while using the lift.")
    root.AssemblyLinearVelocity = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero
    player.Character:PivotTo(state.Origin * CFrame.new(29, (floorIndex - 1) * FLOOR_HEIGHT + 4, 24))
end

local function buildLifts(player, state, profile)
    local color, accent = factionColors(profile)
    local count = state.FloorCount == 4 and 5 or state.FloorCount
    for floorIndex = 1, count do
        local y = (floorIndex - 1) * FLOOR_HEIGHT
        local lift = makePart(state.Structure, "Lift" .. floorIndex, Vector3.new(11, 0.5, 11), state.Origin * CFrame.new(34, y + 1 + SURFACE_GAP + 0.25, 27), PANEL_COLOR, Enum.Material.Metal)
        for _, z in ipairs({ 21.7, 32.3 }) do
            decorative(makePart(lift, "LiftEdge", Vector3.new(10.2, 0.10, 0.15), state.Origin * CFrame.new(34, y + 1.5 + SURFACE_GAP * 2 + 0.05, z), accent, Enum.Material.Neon))
        end
        local panel = decorative(makePart(state.Structure, "LiftPanel" .. floorIndex, Vector3.new(0.6, 4.6, 7.5), state.Origin * CFrame.new(39, y + 6, 27), PANEL_COLOR))
        local title, action, destination = liftPresentation(profile.Rebirths, floorIndex)
        panel:SetAttribute("Floor", floorIndex)
        panel:SetAttribute("NextFloor", destination)
        screenOn(panel, "LiftLabel", title, destination and accent or WAIT_COLOR, Enum.NormalId.Left, 40)
        if destination then
            local up = decorative(makePart(lift, "LiftUpControl", Vector3.new(0.7, 1, 2.2), state.Origin * CFrame.new(38.5, y + 2.8, 24.7), accent))
            promptOn(up, "LiftUp", "Lift", action, function(who)
                if who == player then
                    moveToFloor(player, state, up, destination)
                end
            end)
        end
        if floorIndex > 1 then
            local down = decorative(makePart(state.Structure, "LiftDown" .. floorIndex, Vector3.new(0.7, 1, 2.2), state.Origin * CFrame.new(38.5, y + 2.8, 30), color))
            screenOn(down, "GroundMark", "1 ↓", Color3.fromRGB(235, 242, 247), Enum.NormalId.Left, 18)
            promptOn(down, "LiftDownPrompt", "Lift", "Return to ground", function(who)
                if who == player then
                    moveToFloor(player, state, down, 1)
                end
            end)
        end
    end
end

local function buildTerminal(player, state, profile)
    local color, accent = factionColors(profile)
    local terminal = Models.Create("UploadTerminal", state.Origin * CFrame.new(16, 1.1, -31), {
        Color = color,
        Accent = accent,
        Text = "UPLOAD DATA • 1 MB = 1 BITCASH",
        Faction = profile.Faction,
    })
    terminal.Name = "UploadStation"
    terminal.Parent = state.Structure
    -- The model already owns the visible circular pad. This stable direct child
    -- remains the navigation/interaction anchor without another coplanar deck.
    local access = decorative(makePart(state.Plot, "UploadTerminal", Vector3.new(1, 1, 1), state.Origin * CFrame.new(16, 1.3, -27), accent))
    access.Transparency = 1
    access:SetAttribute("OwnerUserId", player.UserId)
    state.Terminal = access
    -- Player attributes stay replicated when the Atomic plot streams out.
    player:SetAttribute("HTCUploadPosition", access.Position)
    local screen = terminal:FindFirstChild("UploadScreen", true)
    state.UploadLabel = screen and screen:FindFirstChild("Display", true)
    if state.UploadLabel then
        state.UploadLabel.Text = terminalPresentation(profile, false)
    end
    promptOn(access, "UploadPrompt", "Secure data terminal", "Upload backpack", function(who)
        if who ~= player then
            notify(who, "This terminal belongs to another player.", "error")
            return
        end
        local ok, message = Tycoon.Upload(who)
        notify(who, message, ok and "success" or "error")
    end)
    local ocOrigin = state.Origin * CFrame.new(25, 1.1, -31)
    local ocModel = Instance.new("Model")
    ocModel.Name = "OverclockSwitch"
    ocModel.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
    ocModel.Parent = state.Structure
    makePart(ocModel, "OverclockPlinth", Vector3.new(4.2, 0.5, 3.2), ocOrigin * CFrame.new(0, 0.25, 0), PANEL_COLOR, Enum.Material.Metal)
    local ocBody = makePart(ocModel, "OverclockConsole", Vector3.new(3.2, 3.4, 1.8), ocOrigin * CFrame.new(0, 2.1, 0), color)
    local ocLever = makePart(ocModel, "OverclockLever", Vector3.new(0.35, 1.5, 0.35), ocOrigin * CFrame.new(0, 4.1, -0.4) * CFrame.Angles(math.rad(-25), 0, 0), accent, Enum.Material.Neon)
    ocLever.CastShadow = false
    state.OverclockLever = ocLever
    local ocScreen = decorative(makePart(ocModel, "OverclockScreen", Vector3.new(2.8, 1.6, 0.14), ocOrigin * CFrame.new(0, 2.5, -0.98), PANEL_COLOR))
    state.OverclockLabel = screenOn(ocScreen, "OverclockGui", "OVERCLOCK x2\nREADY", accent, nil, 48)
    ocModel.PrimaryPart = ocBody
    promptOn(ocBody, "OverclockPrompt", "Base Overclock (x2)", "Activate (free / paid skip)", function(who)
        if who ~= player then
            notify(who, "This switch belongs to another player.", "error")
            return
        end
        local p = Data.Get(who)
        local needPay = p ~= nil and os.time() < (p.OverclockReadyAt or 0)
        local ok, message = Tycoon.Overclock(who, needPay)
        notify(who, message, ok and "success" or "error")
    end)
end

local function ensureBelt(state, profile)
    if state.Belt then
        return
    end
    local color, accent = factionColors(profile)
    local belt = makePart(state.Structure, "FunctionalConveyor", Vector3.new(42, 1.2, 7), state.Origin * CFrame.new(-12, 1.7, -12), Color3.fromRGB(15, 20, 34), Enum.Material.Metal)
    state.Belt = belt
    for _, z in ipairs({ -16, -8 }) do
        makePart(state.Structure, "ConveyorRail", Vector3.new(44, 2.4, 0.5), state.Origin * CFrame.new(-12, 2.2, z), color)
    end
    for x = -32, 8, 4 do
        decorative(makePart(state.Structure, "BeltStripe", Vector3.new(0.18, 0.06, 6.6), state.Origin * CFrame.new(x, 2.3 + SURFACE_GAP + 0.03, -12), Color3.fromRGB(98, 131, 145)))
    end
    local collector = decorative(makePart(state.Structure, "DataCollector", Vector3.new(4, 5, 8), state.Origin * CFrame.new(11, 3.5, -12), color, Enum.Material.Glass))
    collector.Transparency = 0.82
    local collectorSign = decorative(makePart(state.Structure, "CollectorSign", Vector3.new(7, 1.3, 0.3), state.Origin * CFrame.new(11, 6.8, -16.3), PANEL_COLOR))
    screenOn(collectorSign, "CollectorLabel", "DATA COLLECTOR", accent, nil, 35)
    for _, z in ipairs({ -16.2, -7.8 }) do
        decorative(makePart(state.Structure, "CollectorEdge", Vector3.new(0.18, 4.8, 0.18), state.Origin * CFrame.new(11, 3.5, z), accent, Enum.Material.Neon))
    end
    state.Collector = collector
end

local function renderPurchase(state, profile, button)
    if state.Assets:FindFirstChild(button.Id) then
        return
    end
    local color, accent = factionColors(profile)
    local elevation = (button.Floor - 1) * FLOOR_HEIGHT + 1.1
    if button.Floor == 4 and (button.Kind == "Satellite" or button.Kind == "OrbitalLaser") then
        elevation = 4 * FLOOR_HEIGHT + 1.1
    end
    local position = button.Position + Vector3.new(0, elevation, 0)
    local assetFrame = state.Origin * CFrame.new(position)
    if button.Kind == "Upgrader" then
        assetFrame *= CFrame.Angles(0, math.pi / 2, 0)
    end
    local asset = Models.Create(button.Kind, assetFrame, {
        Color = color,
        Accent = accent,
        Name = button.Name,
        Text = button.Name,
        Faction = profile.Faction,
        Income = button.Income,
        Tier = button.Floor,
    })
    asset.Name = button.Id
    asset:SetAttribute("ButtonId", button.Id)
    asset:SetAttribute("Floor", button.Floor)
    asset.Parent = state.Assets
    if not isPassive(button) then
        for _, part in ipairs(asset:GetDescendants()) do
            if part:IsA("BasePart") then
                part.CollisionGroup = "HTC_Machinery"
            end
        end
    end
    if button.Kind == "Conveyor" then
        for _, part in ipairs(asset:GetDescendants()) do
            if part:IsA("BasePart") and (part.Name == "Belt" or part.Name == "BeltSlat" or part.Name == "Roller") then
                part.Transparency = 1
                decorative(part)
            end
        end
        ensureBelt(state, profile)
    elseif button.Kind == "Dropper" then
        state.DropTimers[button.Id] = 0
        ensureBelt(state, profile)
        local feedX = math.clamp(button.Position.X, -31, -12)
        local feedLength = math.abs(button.Position.Z + 12)
        local feedCenterZ = (button.Position.Z - 12) / 2
        local pipe = makePart(asset, "DeliveryPipe", Vector3.new(1.6, 1.1, math.max(1, feedLength)), state.Origin * CFrame.new(feedX, 5.7, feedCenterZ), color, Enum.Material.Metal)
        pipe.CollisionGroup = "HTC_Machinery"
        local outlet = makePart(asset, "DeliveryOutlet", Vector3.new(2.1, 0.3, 2.1), state.Origin * CFrame.new(feedX, 5.1, -12), accent, Enum.Material.Neon)
        outlet.CollisionGroup = "HTC_Machinery"
    elseif button.Kind == "Upgrader" then
        ensureBelt(state, profile)
    elseif asset.PrimaryPart then
        local amount = button.Income * Config.Floors[button.Floor].Multiplier
        local label = labelOn(asset.PrimaryPart, "PassiveIncome", "+" .. Config.FormatNumber(amount) .. " / SEC", READY_COLOR, Vector3.new(0, 6, 0), 5.2, 1.2, 1)
        state.AssetLabels[button.Id] = label
    end
end

local function refreshButtons(player, state, profile)
    state.Buttons:ClearAllChildren()
    local perFloor = {}
    for _, button in ipairs(Config.TycoonButtons) do
        local floor = Config.Floors[button.Floor]
        if profile.Purchases[button.Id] or profile.Rebirths < floor.RequiredRebirths then
            continue
        end
        if button.Prerequisite and not profile.Purchases[button.Prerequisite] then
            continue
        end
        perFloor[button.Floor] = (perFloor[button.Floor] or 0) + 1
        local slot = perFloor[button.Floor]
        -- Only currently available choices occupy this clear front-left bay.
        -- They cannot hide underneath the machinery they are used to purchase.
        local col = (slot - 1) % 2
        local row = math.floor((slot - 1) / 2)
        local y = (button.Floor - 1) * FLOOR_HEIGHT
        local title, action, affordable = purchasePresentation(button, profile.Coins)
        local color = affordable and READY_COLOR or WAIT_COLOR
        local part = makePart(state.Buttons, button.Id, Vector3.new(9, 0.5, 5), state.Origin * CFrame.new(-29 + col * 12, y + 1 + SURFACE_GAP + 0.25, -32 + row * 7), PANEL_COLOR, Enum.Material.Metal)
        part:SetAttribute("ButtonId", button.Id)
        part:SetAttribute("Affordable", affordable)
        local strip = decorative(makePart(part, "AffordabilityLight", Vector3.new(8.5, 0.1, 0.2), part.CFrame * CFrame.new(0, 0.25 + SURFACE_GAP + 0.05, -2.3), color, Enum.Material.Neon))
        strip:SetAttribute("Decorative", true)
        labelOn(part, "PurchaseLabel", title, color, Vector3.new(0, 3.5, 0), 7.6, 2.8, 3)
        promptOn(part, "BuyPrompt", button.Name, action, function(who)
            if who ~= player then
                notify(who, "Only the base owner can build here.", "error")
                return
            end
            local root = rootAndHumanoid(who)
            if not root or (root.Position - part.Position).Magnitude > 15 then
                return
            end
            local ok, message = Tycoon.Purchase(who, button.Id)
            notify(who, message, ok and "success" or "error")
        end)
    end
end

function Tycoon.Purchase(player, id)
    local modeFailure = activityFailure(player)
    if modeFailure then return false, modeFailure end
    if type(id) ~= "string" or #id > 80 then
        return false, "Invalid building upgrade."
    end
    local profile = Data.Get(player)
    local state = states[player]
    local button = Config.GetTycoonButton(id)
    local failure = purchaseFailure(profile, button, state and isStateCurrent(player, state))
    if failure then
        return false, failure
    end
    if not atOwnedBase(player, state) then
        return false, "Return to your base to build this upgrade."
    end
    if (player:GetAttribute("StunnedUntil") or 0) > clock() then
        return false, "You cannot build while stunned."
    end
    if not Data.SpendCoins(player, button.Cost) then
        return false, "You need more BitCash."
    end
    profile.Purchases[id] = true
    Data.Touch(player)
    renderPurchase(state, profile, button)
    refreshButtons(player, state, profile)
    Data.RecordEvent(player, "Spend", button.Cost, button.Name)
    Data.RecordEvent(player, "Purchase", 1, id)
    return true, button.Name .. " is now online."
end

local function decorDefinition(id)
    for _, entry in ipairs(Config.Decor or {}) do
        if entry.Id == id then return entry end
    end
    return nil
end

local function paidNeonSelected(profile)
    local cosmetics = type(profile) == "table" and profile.Monetization
    return type(cosmetics) == "table" and type(cosmetics.Owned) == "table"
        and type(cosmetics.Selected) == "table" and cosmetics.Owned.NeonDecor == true
        and cosmetics.Selected.Decor == "NeonDecor"
end

local function buildNeonDecor(state, collection, color, accent)
    local display = Instance.new("Model")
    display.Name = "NeonDecor"
    display.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
    display.Parent = collection
    local function detail(name, size, cf, tint, material, level)
        local item = decorative(makePart(display, name, size, state.Origin * cf, tint, material))
        item.CastShadow = false
        item:SetAttribute("HTCDetailLevel", level or 2)
        return item
    end
    -- Thirty cosmetic parts, no lights or emitters. Rear corner displays and
    -- inset edge strips leave the conveyor, upload approach and lift unchanged.
    for _, side in ipairs({-1, 1}) do
        detail("NeonEdgeInlay", Vector3.new(.15, .1, 48), CFrame.new(side * 39, 1.25, 10), accent, Enum.Material.Neon)
        local x, z = side * 34, 38
        local plinth = detail("HologramPlinth", Vector3.new(.32, 5, 5), CFrame.new(x, 1.45, z) * CFrame.Angles(0, 0, math.pi / 2), PANEL_COLOR, Enum.Material.SmoothPlastic)
        plinth.Shape = Enum.PartType.Cylinder
        for index = 1, 8 do
            local angle = (index - 1) * math.pi / 4
            detail("HologramRingSegment", Vector3.new(1.7, .08, .13),
                CFrame.new(x + math.sin(angle) * 2.1, 1.7, z + math.cos(angle) * 2.1) * CFrame.Angles(0, angle, 0), accent, Enum.Material.Neon, 3)
        end
        local core = detail("HologramDiamond", Vector3.new(1.5, 1.5, 1.5),
            CFrame.new(x, 3.5, z) * CFrame.Angles(math.pi / 4, math.pi / 4, math.pi / 4), color, Enum.Material.Neon)
        core.Transparency = .28
        for index = 1, 4 do
            local bar = detail("HologramDataBar", Vector3.new(.18, .42 + index * .18, .18),
                CFrame.new(x - 1.2 + index * .48, 2.2 + index * .07, z - 1.05), accent, Enum.Material.Neon, 3)
            bar.Transparency = .32
        end
    end
end

applyBaseDecor = function(state, profile)
    if not state.Structure then return end
    local previous = state.Structure:FindFirstChild("BaseDecor")
    if previous then previous:Destroy() end
    local collection = Instance.new("Model")
    collection.Name = "BaseDecor"
    collection.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
    collection.Parent = state.Structure
    local selected = profile.Decor and profile.Decor.Selected or {}
    local factionColor, factionAccent = factionColors(profile)
    local theme = decorDefinition(selected.Theme or "cyan")
    local color = theme and theme.Color or factionColor
    local accent = theme and theme.Accent or factionAccent
    for _, item in ipairs(state.Structure:GetDescendants()) do
        if item:IsA("BasePart") then
            if item:GetAttribute("HTCLabelTransparent") then item.Color = color
            elseif item.Name == "FloorTrace" or item.Name == "RoofRailLight" or item.Name == "SafeZoneBeacon" or item.Name == "LaserStripe" then item.Color = accent end
        elseif item:IsA("SurfaceGui") and (item.Name == "FloorLabel" or item.Name == "DoorLabel" or item.Name == "EntryMark") then
            local text = item:FindFirstChild("Display")
            if text then text.TextColor3 = accent end
        end
    end
    local signStyle = selected.Sign or "terminal"
    local sign = decorative(makePart(collection, "PersonalSign", Vector3.new(17, 3, 0.3), state.Origin * CFrame.new(0, 8, 41.8), PANEL_COLOR))
    screenOn(sign, "PersonalSignText", signStyle == "circuit" and "CIRCUIT HOUSE\nBUILD / LINK / REPEAT" or "NETWORK OPERATIONS\nPRIVATE NODE", accent, nil, 45)
    for index = 1, signStyle == "circuit" and 7 or 3 do
        local marker = decorative(makePart(collection, "SignCircuit", Vector3.new(1.2, 0.12, 0.2), state.Origin * CFrame.new((index - (signStyle == "circuit" and 4 or 2)) * 2, 6.2, 41.5), accent, Enum.Material.Neon))
        marker.CastShadow = false
        marker:SetAttribute("HTCDetailLevel", 3)
    end
    local furniture = selected.Furniture
    if furniture == "bench" or furniture == "rack" then
        local model = Models.Create(furniture == "bench" and "DecorBench" or "DecorRack", state.Origin * CFrame.new(-19, 1.1, 36), {Color = color, Accent = accent})
        model.Parent = collection
    end
    local trophy = selected.Trophy or "rookie"
    if trophy == "rookie" or trophy == "veteran" or trophy == "vault" then
        local tier = trophy == "vault" and 3 or trophy == "veteran" and 2 or 1
        local model = Models.Create("DecorTrophy", state.Origin * CFrame.new(8, 1.1, 37), {Color = color, Accent = accent, Tier = tier})
        model.Parent = collection
    end
    if paidNeonSelected(profile) then buildNeonDecor(state, collection, color, accent) end
    -- The lounge is cosmetic and sits behind the machinery; it cannot obstruct
    -- conveyors, lift routes, purchase pads, or the upload approach.
    for _, item in ipairs(collection:GetDescendants()) do
        if item:IsA("BasePart") then decorative(item) end
    end
    state.Plot:SetAttribute("DecorTheme", selected.Theme or "cyan")
    state.Plot:SetAttribute("DecorFurniture", furniture or "none")
end

function Tycoon.ApplyDecor(player, payload)
    local failure = activityFailure(player)
    if failure then return false, failure end
    if type(payload) ~= "table" or type(payload.Id) ~= "string" or #payload.Id > 40 then return false, "Choose an available decoration." end
    local entry = decorDefinition(payload.Id)
    local state = states[player]
    if not entry or not state or not isStateCurrent(player, state) or not atOwnedBase(player, state) then return false, "Return to your base to decorate." end
    if (player:GetAttribute("StunnedUntil") or 0) > clock() then return false, "Wait until the stun ends." end
    local ok, message, result = Data.Transact(player, "BaseDecor", function(draft)
        if not cityMode(player) or not isStateCurrent(player, state) then return false, "Your base session changed." end
        if draft.Rebirths < (entry.RequiredRebirths or 0) then return false, "This decoration requires a rebirth." end
        local owned = draft.Decor.Owned[entry.Id] == true
        if entry.Unlock and not owned then return false, "Unlock " .. entry.Name .. " by completing its challenge." end
        local price = owned and 0 or entry.Cost
        if draft.Coins < price then return false, "You need more BitCash for this decoration." end
        draft.Coins -= price
        draft.Decor.Owned[entry.Id] = true
        draft.Decor.Selected[entry.Slot] = entry.Id
        return true, entry.Name .. " selected.", {Id = entry.Id, Slot = entry.Slot, Cost = price, Owned = true}
    end)
    if ok then applyBaseDecor(state, Data.Get(player)) end
    return ok, message, result
end

function Tycoon.Overclock(player, pay)
    local failure = activityFailure(player)
    if failure then return false, failure end
    local state = states[player]
    local profile = Data.Get(player)
    if not state or not profile or not isStateCurrent(player, state) or not atOwnedBase(player, state) then
        return false, "Stand inside your base to trigger Overclock."
    end
    if (player:GetAttribute("StunnedUntil") or 0) > clock() then
        return false, "Wait until the stun ends."
    end
    local baseIncome = Tycoon.GetIncome(player)
    local ok, message, result = Data.Transact(player, "BaseOverclock", function(draft)
        if not cityMode(player) or not isStateCurrent(player, state) then
            return false, "Your base session changed."
        end
        local nowUnix = os.time()
        if (draft.OverclockUntil or 0) > nowUnix then
            return false, "Base Overclock is already active."
        end
        local ready = nowUnix >= (draft.OverclockReadyAt or 0)
        local cost = 0
        if not ready then
            if pay ~= true then
                return false, "Overclock cooling down: " .. math.ceil((draft.OverclockReadyAt or 0) - nowUnix) .. "s."
            end
            cost = math.max(Config.Overclock.MinSkipCost, math.ceil(baseIncome * Config.Overclock.SkipSeconds))
            if draft.Coins < cost then
                return false, "Need " .. Config.FormatNumber(cost) .. " BitCash to bypass Overclock cooldown."
            end
            draft.Coins -= cost
        end
        draft.OverclockUntil = nowUnix + Config.Overclock.Duration
        draft.OverclockReadyAt = nowUnix + Config.Overclock.Cooldown
        return true, "OVERCLOCK x2 ACTIVE for " .. Config.Overclock.Duration .. "s!", {
            Until = draft.OverclockUntil,
            ReadyAt = draft.OverclockReadyAt,
            Cost = cost,
        }
    end)
    if ok then
        state.Plot:SetAttribute("OverclockUntil", clock() + Config.Overclock.Duration)
        state.OverclockActive = false
    end
    return ok, message, result
end

function Tycoon.Rebuild(player)
    local state = states[player]
    local profile = Data.Get(player)
    if not state or not profile or not profile.Faction then
        return
    end
    cancelUpload(player, state)
    clearCubes(state)
    if state.Revision == profile.SessionRevision then flushIncomeEvent(player, state) end
    state.EventIncome, state.EventElapsed = 0, 0
    state.Revision = profile.SessionRevision
    state.Generation += 1
    state.IncomeCarry = 0
    state.DropTimers = {}
    state.AssetLabels = {}
    state.Belt = nil
    state.Collector = nil
    if state.Structure then
        state.Structure:Destroy()
    end
    if state.Terminal then
        state.Terminal:Destroy()
    end
    local structure = Instance.new("Model")
    structure.Name = "Tycoon"
    structure.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
    structure.Parent = state.Plot
    state.Structure = structure
    local assets = Instance.new("Folder")
    assets.Name = "BuiltUpgrades"
    assets.Parent = structure
    state.Assets = assets
    local buttons = Instance.new("Folder")
    buttons.Name = "PurchaseButtons"
    buttons.Parent = structure
    state.Buttons = buttons
    local cubes = Instance.new("Folder")
    cubes.Name = "PhysicalData"
    cubes.Parent = structure
    state.CubeFolder = cubes
    buildShell(player, state, profile)
    buildLifts(player, state, profile)
    buildTerminal(player, state, profile)
    applyBaseDecor(state, profile)
    for _, button in ipairs(Config.TycoonButtons) do
        if profile.Purchases[button.Id]
            and profile.Rebirths >= Config.Floors[button.Floor].RequiredRebirths then
            renderPurchase(state, profile, button)
        end
    end
    refreshButtons(player, state, profile)
    state.Plot:SetAttribute("Faction", profile.Faction)
    state.Plot:SetAttribute("FloorCount", state.FloorCount)
    Data.Touch(player)
end

function Tycoon.AssignPlot(player)
    if states[player] then
        return states[player].Plot
    end
    local profile = Data.Get(player)
    if not profile or not profile.Faction then
        return nil
    end
    local plots = World.Plots:GetChildren()
    table.sort(plots, function(a, b)
        return (a:GetAttribute("Id") or 99) < (b:GetAttribute("Id") or 99)
    end)
    for _, plot in ipairs(plots) do
        if not plotOwners[plot] then
            plotOwners[plot] = player
            plot:SetAttribute("OwnerUserId", player.UserId)
            plot:SetAttribute("OwnerName", player.DisplayName)
            local state = {
                Plot = plot,
                Origin = originOf(plot),
                Revision = profile.SessionRevision,
                Generation = 0,
                Cubes = {},
                CubeCount = 0,
                DropTimers = {},
                IncomeCarry = 0,
                CharacterConnections = {},
                OriginalGroups = {},
            }
            states[player] = state
            player:SetAttribute("PlotId", plot:GetAttribute("Id"))
            state.CosmeticConnection = player:GetAttributeChangedSignal("HTCDecorCosmetic"):Connect(function()
                local current = Data.Get(player)
                if states[player] == state and current and isStateCurrent(player, state) and state.Structure then
                    applyBaseDecor(state, current)
                end
            end)
            state.CharacterAdded = player.CharacterAdded:Connect(function(character)
                cancelUpload(player, state)
                bindCharacter(player, state, character)
            end)
            if player.Character then
                bindCharacter(player, state, player.Character)
            end
            Tycoon.Rebuild(player)
            return plot
        end
    end
    return nil
end

local function uploadAt(player, part, multiplier)
    local modeFailure = activityFailure(player)
    if modeFailure then return false, modeFailure end
    local state = states[player]
    local profile = Data.Get(player)
    local root = rootAndHumanoid(player)
    if not state or not profile or not profile.Faction or not root then
        return false, "Choose a faction and claim a base first."
    end
    if not part or not part:IsA("BasePart") or not part:IsDescendantOf(World) then
        return false, "This upload terminal is unavailable."
    end
    if (root.Position - part.Position).Magnitude > 14 then
        return false, "Stand on the upload platform to deposit your data."
    end
    if profile.Ram <= 0 then
        return false, "Your backpack is empty."
    end
    if profile.Coins >= Config.MaxCoins then
        return false, "Your BitCash balance is full. Spend some before uploading."
    end
    if (player:GetAttribute("StunnedUntil") or 0) > clock() then
        return false, "You cannot upload while stunned."
    end
    if player:GetAttribute("Hacking") then
        return false, "Finish your current hack before uploading."
    end
    if state.Upload then
        return true, "Your data upload is already running."
    end
    state.Upload = {
        Part = part,
        Multiplier = math.clamp(multiplier or 1, 1, 5),
        Revision = profile.SessionRevision,
        Character = player.Character,
        Deposited = 0,
    }
    player:SetAttribute("Uploading", true)
    if part == state.Terminal and state.UploadLabel then
        state.UploadLabel.Text = terminalPresentation(profile, true)
    end
    return true, "Secure upload started. Stay near the terminal."
end

function Tycoon.Upload(player)
    local state = states[player]
    if not state then
        return false, "You do not have a base yet."
    end
    return uploadAt(player, state.Terminal, 1)
end

function Tycoon.UploadAt(player, part, multiplier)
    local profile = Data.Get(player)
    local worldId = (part and part:GetAttribute("WorldId")) or (part and part.Parent and part.Parent:GetAttribute("WorldId")) or 2
    local worldDef = Config.GetWorld(worldId)
    if not profile or not worldDef or worldId < 2 or profile.World ~= worldId or profile.Rebirths < worldDef.RequiredRebirths then
        return false, "This rapid upload terminal requires " .. (worldDef and worldDef.Name or "higher district") .. " access."
    end
    if not part or part:GetAttribute("PublicUpload") ~= true then
        return false, "Invalid public upload terminal."
    end
    return uploadAt(player, part, multiplier or 3)
end

function Tycoon.TeleportHome(player, spawnTravel)
    if spawnTravel ~= true then
        local modeFailure = activityFailure(player)
        if modeFailure then return false, modeFailure end
    end
    local state = states[player]
    local profile = Data.Get(player)
    local root = rootAndHumanoid(player)
    if not state or not profile or not root then
        return false, "Your base is not ready."
    end
    if profile.Ram > 0 and spawnTravel ~= true then
        return false, "Carry your unbanked data home. Follow the navigation beam when RAM is full."
    end
    if spawnTravel ~= true and (player:GetAttribute("StunnedUntil") or 0) > clock() then
        return false, "You cannot teleport while stunned."
    end
    if spawnTravel ~= true and (player:GetAttribute("CombatUntil") or 0) > clock() then
        return false, "Wait until the combat timer ends before returning home."
    end
    if spawnTravel ~= true and player:GetAttribute("Hacking") then
        return false, "Finish the current hack before returning home."
    end
    cancelUpload(player, state)
    local travelMode = player:GetAttribute("HTCActivityMode")
    local travelEpoch = player:GetAttribute("HTCActivityEpoch")
    pcall(function() player:RequestStreamAroundAsync(state.Origin.Position, 3) end)
    if states[player] ~= state or not isStateCurrent(player, state) or not root.Parent or player.Character ~= root.Parent then return false, "Your character changed during travel." end
    if player:GetAttribute("HTCActivityMode") ~= travelMode or player:GetAttribute("HTCActivityEpoch") ~= travelEpoch then
        return false, "Travel canceled because your activity changed."
    end
    if spawnTravel ~= true and (not cityMode(player) or profile.Ram > 0 or player:GetAttribute("Hacking")
        or (player:GetAttribute("StunnedUntil") or 0) > clock() or (player:GetAttribute("CombatUntil") or 0) > clock()) then
        return false, "Travel canceled because your activity changed."
    end
    root.AssemblyLinearVelocity = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero
    player.Character:PivotTo(state.Origin * CFrame.new(0, 4, -32))
    profile.World = 1
    Data.Touch(player)
    return true, "Welcome back to your safe zone."
end

local function spawnCube(player, state, profile, button)
    if state.CubeCount >= CUBE_LIMIT or not state.Belt then
        return
    end
    local x = math.clamp(button.Position.X, -31, -12)
    local color = Config.Factions[profile.Faction].Accent
    local cube = makePart(state.CubeFolder, "DataPacket", Vector3.new(1.4, 1.4, 1.4), state.Origin * CFrame.new(x, 4.8, -12), color, Enum.Material.Neon)
    cube.Anchored = false
    cube.CanTouch = false
    cube.CollisionGroup = "HTC_Data"
    cube.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0, 0, 1, 1)
    cube:SetNetworkOwner(nil)
    cube.AssemblyLinearVelocity = state.Origin:VectorToWorldSpace(Vector3.new(BELT_SPEED, 0, 0))
    local value = math.max(1, button.DropValue or 5)
    state.Cubes[cube] = {
        Value = value,
        Born = clock(),
        Upgraded = false,
        Generation = state.Generation,
    }
    state.CubeCount += 1
end

local function destroyCube(state, cube)
    state.Cubes[cube] = nil
    state.CubeCount = math.max(0, state.CubeCount - 1)
    cube:Destroy()
end

local function stepConveyor(player, state, profile, dt, now)
    if not state.Belt then
        return
    end
    local upgrade = 1
    for _, button in ipairs(Config.TycoonButtons) do
        if not profile.Purchases[button.Id] then
            continue
        end
        if button.Kind == "Upgrader" then
            upgrade *= math.max(1, button.UpgradeMultiplier or 2)
        elseif button.Kind == "Dropper" then
            local interval = math.max(0.35, button.Interval or 2)
            local accumulated = (state.DropTimers[button.Id] or 0) + dt
            if accumulated >= interval then
                spawnCube(player, state, profile, button)
                accumulated %= interval
            end
            state.DropTimers[button.Id] = accumulated
        end
    end
    for cube, packet in pairs(state.Cubes) do
        if not cube.Parent or now - packet.Born > CUBE_LIFETIME
            or packet.Generation ~= state.Generation then
            destroyCube(state, cube)
            continue
        end
        local position = state.Origin:PointToObjectSpace(cube.Position)
        if position.Y < -4 or position.Y > 15 or math.abs(position.Z + 12) > 9 then
            destroyCube(state, cube)
            continue
        end
        if position.X >= -3 and not packet.Upgraded then
            packet.Upgraded = true
            packet.Value *= upgrade
            cube.Color = Color3.fromRGB(255, 236, 111)
            cube.Size = Vector3.new(1.7, 1.7, 1.7)
        end
        if position.X >= 9 then
            local value = packet.Value * incomeMultiplier(profile)
            destroyCube(state, cube)
            local accepted = Data.AddCoins(player, value)
            state.EventIncome = (state.EventIncome or 0) + accepted
        else
            local verticalVelocity = math.clamp(cube.AssemblyLinearVelocity.Y, -20, 10)
            cube.AssemblyLinearVelocity = state.Origin:VectorToWorldSpace(Vector3.new(BELT_SPEED, verticalVelocity, 0))
            cube.AssemblyAngularVelocity = Vector3.zero
        end
    end
end

local function stepUpload(player, state, profile, dt)
    local upload = state.Upload
    if not upload then
        return
    end
    local root = rootAndHumanoid(player)
    if not root or player.Character ~= upload.Character or not upload.Part.Parent
        or profile.SessionRevision ~= upload.Revision
        or (root.Position - upload.Part.Position).Magnitude > 14
        or (player:GetAttribute("StunnedUntil") or 0) > clock()
        or player:GetAttribute("Hacking") then
        cancelUpload(player, state, "Upload paused. Return to the terminal to continue.")
        return
    end
    local now = clock()
    local worldId = (upload.Part == state.Terminal and 1) or upload.Part:GetAttribute("WorldId") or (upload.Part.Parent and upload.Part.Parent:GetAttribute("WorldId")) or 1
    local marketInfo = Config.GetMarket(now).Worlds[worldId] or {Multiplier = 1, Label = "STABLE"}
    local market = marketInfo.Multiplier
    local owner = World:GetAttribute("ContestOwner_" .. worldId) or World:GetAttribute("ContestOwner" .. worldId)
    local territory = Config.TerritoryMultiplier(owner, profile.Faction)
    local jammed = (player:GetAttribute("HTCJammedUntil") or 0) > now
    local rate = Config.GetUploadRate(profile) * upload.Multiplier * (jammed and 0.5 or 1)
    local payoutScale = math.max(0.01, market * territory)
    local cashSpace = math.max(0, Config.MaxCoins - profile.Coins)
    local requested = math.min(profile.Ram, cashSpace / payoutScale, math.max(0, rate * dt))
    if requested > 0 then
        local removed = Data.RemoveRam(player, requested)
        local exactCoins = removed * payoutScale + (upload.CoinCarry or 0)
        local coins = Config.GetUploadPayout(exactCoins, 1, 1)
        upload.CoinCarry = math.max(0, exactCoins - coins)
        local deposited = coins > 0 and Data.AddCoins(player, coins) or 0
        if deposited < coins then
            Data.AddRam(player, (coins - deposited) / payoutScale)
        end
        upload.Deposited += deposited
        if profile.Portfolio then
            profile.Portfolio.UploadedByWorld[worldId] = (profile.Portfolio.UploadedByWorld[worldId] or 0) + removed
            if market > (profile.Portfolio.BestMultiplier or 1) then
                profile.Portfolio.BestMultiplier = market
            end
            if market >= Config.Market.Spike and not upload.SpikeCounted then
                upload.SpikeCounted = true
                profile.Portfolio.SpikeUploads = (profile.Portfolio.SpikeUploads or 0) + 1
            end
        end
        if profile.Stats then
            profile.Stats.Uploaded = (profile.Stats.Uploaded or 0) + removed
        end
        if removed > 0 then Data.RecordEvent(player, "Upload", removed, upload.Part == state.Terminal and "Base" or "Express") end
    elseif cashSpace <= 0 and profile.Ram > 0 then
        cancelUpload(player, state, "BitCash balance full. Your remaining data is still in your backpack.")
        return
    end
    if profile.Ram <= 0.00001 then
        local finalCarry = math.floor(upload.CoinCarry or 0)
        if finalCarry > 0 then
            upload.Deposited += Data.AddCoins(player, finalCarry)
        end
        local deposited = upload.Deposited
        cancelUpload(player, state)
        notify(player, "Upload complete: +" .. Config.FormatNumber(deposited) .. " BitCash (" .. string.format("%.2fx", payoutScale) .. ").", "success")
    end
end

local function refreshIncomeLabels(player, state, profile)
    local income = Tycoon.GetIncome(player)
    local nowUnix = os.time()
    local ocActive = (profile.OverclockUntil or 0) > nowUnix
    if state.OverclockLabel and state.OverclockLabel.Parent then
        if ocActive then
            state.OverclockLabel.Text = "OVERCLOCK x2\n" .. math.ceil(profile.OverclockUntil - nowUnix) .. "s LEFT"
            state.OverclockLabel.TextColor3 = Color3.fromRGB(255, 204, 70)
        elseif nowUnix >= (profile.OverclockReadyAt or 0) then
            state.OverclockLabel.Text = "OVERCLOCK x2\nREADY (FREE)"
            state.OverclockLabel.TextColor3 = READY_COLOR
        else
            local skipCost = math.max(Config.Overclock.MinSkipCost, math.ceil(income * Config.Overclock.SkipSeconds))
            state.OverclockLabel.Text = "OVERCLOCK CD\n" .. math.ceil(profile.OverclockReadyAt - nowUnix) .. "s / $" .. Config.FormatNumber(skipCost)
            state.OverclockLabel.TextColor3 = WAIT_COLOR
        end
    end
    if state.OverclockActive ~= ocActive then
        state.OverclockActive = ocActive
        local remaining = ocActive and math.max(0, (profile.OverclockUntil or 0) - nowUnix) or 0
        state.Plot:SetAttribute("OverclockUntil", ocActive and (clock() + remaining) or 0)
        if state.Structure then
            for _, desc in ipairs(state.Structure:GetDescendants()) do
                if desc:IsA("BasePart") and desc.Name == "OverclockVent" then
                    desc.Material = ocActive and Enum.Material.Neon or Enum.Material.SmoothPlastic
                    desc.Color = ocActive and Color3.fromRGB(255, 195, 65) or select(2, factionColors(profile))
                end
            end
        end
    end
    if state.IncomeLabel then
        state.IncomeLabel.Text = (ocActive and "OVERCLOCK x2 INCOME\n+" or "PASSIVE INCOME\n+") .. Config.FormatNumber(income) .. " BitCash / sec"
    end
    if state.UploadLabel and state.UploadLabel.Parent then
        local uploadingHere = state.Upload ~= nil and state.Upload.Part == state.Terminal
        state.UploadLabel.Text = terminalPresentation(profile, uploadingHere)
    end
    local multiplier = incomeMultiplier(profile)
    for id, label in pairs(state.AssetLabels) do
        local button = Config.GetTycoonButton(id)
        if label.Parent and button then
            local amount = button.Income * Config.Floors[button.Floor].Multiplier * multiplier
            label.Text = "+" .. Config.FormatNumber(amount) .. " / SEC"
        end
    end
    for _, buttonPart in ipairs(state.Buttons:GetChildren()) do
        local button = Config.GetTycoonButton(buttonPart.Name)
        if button and buttonPart:IsA("BasePart") then
            local title, action, affordable = purchasePresentation(button, profile.Coins)
            local color = affordable and READY_COLOR or WAIT_COLOR
            buttonPart:SetAttribute("Affordable", affordable)
            local light = buttonPart:FindFirstChild("AffordabilityLight")
            if light then
                light.Color = color
            end
            local label = buttonPart:FindFirstChild("Display", true)
            if label then
                label.Text = title
                label.TextColor3 = color
            end
            local prompt = buttonPart:FindFirstChild("BuyPrompt")
            if prompt then
                prompt.ActionText = action
            end
        end
    end
end

function Tycoon.Release(player)
    player:SetAttribute("HTCUploadPosition", nil)
    local state = states[player]
    if not state then
        return
    end
    cancelUpload(player, state)
    flushIncomeEvent(player, state)
    states[player] = nil
    plotOwners[state.Plot] = nil
    clearCubes(state)
    releaseCharacter(state)
    if state.CharacterAdded then
        state.CharacterAdded:Disconnect()
    end
    if state.CosmeticConnection then state.CosmeticConnection:Disconnect() end
    if state.Structure then
        state.Structure:Destroy()
    end
    if state.Terminal then
        state.Terminal:Destroy()
    end
    state.Plot:SetAttribute("OwnerUserId", nil)
    state.Plot:SetAttribute("OwnerName", nil)
    state.Plot:SetAttribute("Faction", nil)
    state.Plot:SetAttribute("FloorCount", nil)
    if player.Parent then
        player:SetAttribute("PlotId", nil)
        player:SetAttribute("InSafeZone", false)
    end
end

function Tycoon.Init(data, remotes)
    if initialized then
        return
    end
    initialized = true
    Data = data
    Remotes = remotes
    World = workspace:WaitForChild("HackTheCity")
    registerCollisionGroups()
    Players.PlayerRemoving:Connect(Tycoon.Release)
    RunService.Heartbeat:Connect(function(deltaTime)
        if not finite(deltaTime) or deltaTime <= 0 then
            return
        end
        heartbeatAccumulator += deltaTime
        if heartbeatAccumulator < 0.1 then
            return
        end
        local dt = math.min(heartbeatAccumulator, 1)
        heartbeatAccumulator = 0
        local now = clock()
        for player, state in pairs(states) do
            if not isStateCurrent(player, state) then
                cancelUpload(player, state)
                clearCubes(state)
                continue
            end
            local profile = Data.Get(player)
            if not cityMode(player) then
                cancelUpload(player, state)
                if not state.ActivityPaused then clearCubes(state) flushIncomeEvent(player, state) end
                state.ActivityPaused = true
                state.IncomeCarry = 0
                state.DropTimers = {}
                continue
            end
            state.ActivityPaused = false
            stepConveyor(player, state, profile, dt, now)
            stepUpload(player, state, profile, dt)
            state.IncomeCarry += dt
            if state.IncomeCarry >= 1 then
                local elapsed = state.IncomeCarry
                state.IncomeCarry = 0
                local income = Tycoon.GetIncome(player)
                if income > 0 then
                    local accepted = Data.AddCoins(player, income * elapsed)
                    state.EventIncome = (state.EventIncome or 0) + accepted
                end
                state.EventElapsed = (state.EventElapsed or 0) + elapsed
                if state.EventElapsed >= 5 then
                    flushIncomeEvent(player, state)
                end
                refreshIncomeLabels(player, state, profile)
            end
        end
        for _, player in ipairs(Players:GetPlayers()) do
            local safe = Tycoon.IsSafe(player)
            if player:GetAttribute("InSafeZone") ~= safe then
                player:SetAttribute("InSafeZone", safe)
            end
        end
    end)
end

return Tycoon
