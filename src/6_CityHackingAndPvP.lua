-- City actions run on the server; client packets are input, never rewards.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local Config = require(ReplicatedStorage:WaitForChild("1_GameConfig"))
local Models = require(ReplicatedStorage:WaitForChild("2_ProceduralModels"))

local City = {}
local Data
local Tycoon
local Remotes
local World
local initialized = false
local random = Random.new()
local sessions = {}
local points = {}
local stuns = {}
local attackCooldowns = {}
local attackAttempts = {}
local stunImmunity = {}
local capsuleCooldowns = {}
local portalCooldowns = {}
local characterConnections = {}
local deathConnections = {}
local boundPortals = {}
local boundCapsules = {}
local boundUploads = {}
local tickAccumulator = 0
local activities = {}
local arenaQueue = {}
local arenaMatch
local heist = {Phase="Idle",Members={},Stage="Vault",Progress=0,Required=12}
local escort
local cityEvent = {Kind="Quiet",EndsAt=0,Progress=0,Target=20,Contributions={}}
local factionTotals = {Offensive=0,Defensive=0}
local factionContributors = {Offensive={},Defensive={}}
local dodgeReady = {}
local dodgeUntil = {}
local pendingAttacks = {}
local activityActions = {}
local expansionAccumulator = 0
local eventSerial = 0
local expansionPushTime = 0
local lastEventProgress = -1
local lastEventKind = ""
local travelLocks = {}
local V3 = {
    Totals = {{Offensive=0,Defensive=0}, {Offensive=0,Defensive=0}, {Offensive=0,Defensive=0}},
    Contributors = {{Offensive={},Defensive={}}, {Offensive={},Defensive={}}, {Offensive={},Defensive={}}},
    Owner = {"Neutral", "Neutral", "Neutral"},
    SkillReady = {},
    Cloaks = {},
    Domes = {},
    SlowUntil = {},
    JamUntil = {},
    BoostUntil = {},
    TrafficMod = {},
    RevealedUntil = {},
    Streaks = {},
    CameraScanAt = 0,
    BoundVendors = {},
    HeistDifficulty = "Standard",
    HeistAlarm = 0,
    HeistDisabled = {Laser = 0, Turret = 0},
    HeistConsoleReady = {},
    HeistHitCooldown = {},
    HeistPatrolsRevealed = false,
}

local function releaseTravel(player)
    local lock=travelLocks[player]
    travelLocks[player]=nil
    if lock and lock.Root.Parent then lock.Root.Anchored=lock.Anchored end
end

local function streamTravel(player,character,root,cf)
    releaseTravel(player)
    local lock={Root=root,Anchored=root.Anchored==true,Character=character}
    travelLocks[player]=lock
    root.Anchored=true
    root.AssemblyLinearVelocity=Vector3.zero root.AssemblyAngularVelocity=Vector3.zero
    character:PivotTo(cf)
    task.spawn(function()
        pcall(function() player:RequestStreamAroundAsync(cf.Position,3) end)
        if travelLocks[player]==lock then releaseTravel(player) end
    end)
end

local function finite(value)
    return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function clock()
    return workspace:GetServerTimeNow()
end

local function notify(player, message, kind)
    if player.Parent == Players then
        Remotes.Notify:FireClient(player, message, kind or "info")
    end
end

local function liveCharacter(player)
    local character = player.Character
    if not character then
        return nil, nil, nil
    end
    local root = character:FindFirstChild("HumanoidRootPart")
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if not root or not humanoid or humanoid.Health <= 0 then
        return nil, nil, nil
    end
    return character, root, humanoid
end

local function canAct(player, allowActivity)
    local profile = Data.Get(player)
    if not profile or not profile.Faction then
        return nil, "Choose a faction first."
    end
    if not allowActivity and City.CanPerform then
        local allowed, message = City.CanPerform(player,"City")
        if not allowed then return nil,message end
    end
    local _, root = liveCharacter(player)
    if not root then
        return nil, "Wait for your character to respawn."
    end
    if (player:GetAttribute("StunnedUntil") or 0) > clock() then
        return nil, "You cannot do that while stunned."
    end
    return profile, nil
end

local function interactionPart(model)
    if model:IsA("BasePart") then
        return model
    end
    if model:IsA("Model") then
        return model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
    end
    return nil
end

local function makePrompt(part, name, title, action, callback)
    local prompt = Instance.new("ProximityPrompt")
    prompt.Name = name
    prompt.ObjectText = title
    prompt.ActionText = action
    prompt.KeyboardKeyCode = Enum.KeyCode.E
    prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
    prompt.MaxActivationDistance = 13
    prompt.HoldDuration = 0.25
    prompt.RequiresLineOfSight = false
    prompt.Parent = part
    prompt.Triggered:Connect(callback)
    return prompt
end

local function pointLabel(part, model)
    local gui = Instance.new("BillboardGui")
    gui.Name = "CityStatus"
    gui.Size = UDim2.fromOffset(156, 44)
    local anchor = model:FindFirstChild("StatusAnchor", true)
    gui.Adornee = anchor or part
    gui.StudsOffsetWorldSpace = anchor and Vector3.zero or Vector3.new(0, 3.2, 0)
    -- The client tests line of sight before showing the entire card; individual
    -- letters must not disappear into a facade at oblique camera angles.
    gui.AlwaysOnTop = true
    gui.LightInfluence = 0
    gui.MaxDistance = 58
    gui:SetAttribute("HTCManagedLabel", true)
    gui:SetAttribute("HTCLodRange", 58)
    gui:SetAttribute("HTCLabelPriority", 2)
    gui:SetAttribute("HTCLabelGroup", "City")
    gui.Parent = part
    local card = Instance.new("Frame")
    card.Name = "StatusCard"
    card.BackgroundColor3 = Color3.fromRGB(14, 25, 39)
    card.BackgroundTransparency = 0.1
    card.BorderSizePixel = 0
    card.Size = UDim2.fromScale(1, 1)
    card.Parent = gui
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 7)
    corner.Parent = card
    local border = Instance.new("UIStroke")
    border.Name = "StateBorder"
    border.Color = Color3.fromRGB(95, 123, 148)
    border.Transparency = 0.4
    border.Parent = card
    local text = Instance.new("TextLabel")
    text.Name = "StateText"
    text.BackgroundTransparency = 1
    text.Position = UDim2.fromOffset(10, 5)
    text.Size = UDim2.new(1, -20, 0, 17)
    text.Font = Enum.Font.GothamBold
    text.TextSize = 13
    text.TextTruncate = Enum.TextTruncate.AtEnd
    text.TextXAlignment = Enum.TextXAlignment.Left
    text.Parent = card
    local detail = Instance.new("TextLabel")
    detail.Name = "Detail"
    detail.BackgroundTransparency = 1
    detail.Position = UDim2.fromOffset(10, 24)
    detail.Size = UDim2.new(1, -20, 0, 14)
    detail.Font = Enum.Font.GothamMedium
    detail.TextSize = 11
    detail.TextColor3 = Color3.fromRGB(190, 209, 224)
    detail.TextXAlignment = Enum.TextXAlignment.Left
    detail.TextTruncate = Enum.TextTruncate.AtEnd
    detail.Parent = card
    return text
end

local function stateForFaction(faction)
    return faction == "Offensive" and "HACKED" or "PROTECTED"
end

local function statusColor(status)
    if status == "HACKED" then
        return Config.Factions.Offensive.Color
    elseif status == "PROTECTED" then
        return Config.Factions.Defensive.Color
    end
    return Color3.fromRGB(231, 245, 255)
end

local function refreshPoint(point, now)
    if not point.Model.Parent then
        return
    end
    local status = point.Model:GetAttribute("State") or "NEUTRAL"
    local symbol = status == "HACKED" and "☠ " or status == "PROTECTED" and "◈ " or "◇ "
    local detail
    if point.LockedBy then
        detail = "Connection active"
    elseif point.CooldownUntil > now then
        detail = "Rebooting · " .. math.ceil(point.CooldownUntil - now) .. "s"
    else
        detail = point.Definition.Name
    end
    point.Label.Text = symbol .. status
    point.Label.TextColor3 = statusColor(status)
    point.Label.Parent.Detail.Text = detail
    point.Label.Parent.StateBorder.Color = statusColor(status)
    point.Prompt.ObjectText = point.Definition.Name .. " · " .. status
    point.Prompt.Enabled = point.LockedBy == nil and point.CooldownUntil <= now
    local registry = ReplicatedStorage:FindFirstChild("HTCMapRegistry")
    local entry = registry and type(point.ObjectId) == "string" and registry:FindFirstChild(point.ObjectId) or nil
    if entry then
        entry:SetAttribute("State", status)
        entry:SetAttribute("CooldownUntil", point.CooldownUntil)
    end
end

local function updateObjectAppearance(point)
    local model = point.Model
    local status = model:GetAttribute("State") or "NEUTRAL"
    local color = statusColor(status)
    if point.ObjectType == "Billboard" then
        Models.SetDisplay(model, status == "HACKED" and "☠ SYSTEM OVERRIDDEN" or status == "PROTECTED" and "◈ NETWORK SECURED" or "DOWNTOWN ONLINE", color)
    elseif point.ObjectType == "TrafficLight" then
        for _, part in ipairs(model:GetDescendants()) do
            if part:IsA("BasePart") then
                local role = part:GetAttribute("LightRole") or part.Name
                if role == "Red" or role == "RedLamp" then
                    part.Color = status == "HACKED" and Color3.fromRGB(255, 55, 74) or Color3.fromRGB(70, 20, 27)
                    part.Material = status == "HACKED" and Enum.Material.Neon or Enum.Material.SmoothPlastic
                elseif role == "Green" or role == "GreenLamp" then
                    part.Color = status == "PROTECTED" and Color3.fromRGB(110, 255, 166) or Color3.fromRGB(20, 65, 42)
                    part.Material = status == "PROTECTED" and Enum.Material.Neon or Enum.Material.SmoothPlastic
                elseif role == "Amber" or role == "AmberLamp" then
                    part.Color = status == "NEUTRAL" and Color3.fromRGB(255, 199, 73) or Color3.fromRGB(66, 48, 21)
                    part.Material = status == "NEUTRAL" and Enum.Material.Neon or Enum.Material.SmoothPlastic
                end
            end
        end
    elseif point.ObjectType == "PowerBox" then
        local origin = model:FindFirstChild("SparkOrigin", true) or point.Part
        local sparkles = origin:FindFirstChild("HackSparks")
        if not sparkles then
            sparkles = Instance.new("Sparkles")
            sparkles.Name = "HackSparks"
            sparkles.Parent = origin
        end
        sparkles.SparkleColor = color
        sparkles.Enabled = status == "HACKED"
    end
    local indicator = point.Part:FindFirstChild("NetworkStateLight")
    if not indicator then
        indicator = Instance.new("PointLight")
        indicator.Name = "NetworkStateLight"
        indicator.Range = 7
        indicator.Brightness = 0.45
        indicator.Parent = point.Part
    end
    indicator.Color = color
end

local function finishSession(player, success, message)
    local session = sessions[player]
    if not session then
        return
    end
    sessions[player] = nil
    local point = session.Point
    if point.LockedBy == player then
        point.LockedBy = nil
        if point.Model.Parent then
            point.Model:SetAttribute("LockedByUserId", nil)
            refreshPoint(point, clock())
        end
    end
    if player.Parent == Players then
        player:SetAttribute("Hacking", false)
        Remotes.QTE:FireClient(player, {
            Type = "End",
            Session = session.Token,
            Success = success,
            Message = message,
        })
    end
    Remotes.VFX:FireAllClients("HackEnd", { UserId = player.UserId })
end

local function sessionFailure(player, session, now)
    local profile = Data.Get(player)
    if not profile or profile.SessionRevision ~= session.Revision or profile.Faction ~= session.Faction then
        return "Connection ended because your profile changed."
    end
    local character, root = liveCharacter(player)
    if not character or character ~= session.Character then
        return "Connection ended. Respawn and try again."
    end
    if (player:GetAttribute("StunnedUntil") or 0) > now then
        return "Connection interrupted by an EMP hit."
    end
    if not session.Point.Model.Parent or not session.Point.Part.Parent
        or session.Point.LockedBy ~= player then
        return "This connection is no longer available."
    end
    local maxRange = Config.QTE.Range * Config.GetDroneTraits(profile).Reach
    if (root.Position - session.Point.Part.Position).Magnitude > maxRange then
        return "Connection lost. Stay close to the object."
    end
    if profile.World ~= session.Point.WorldId then
        return "Connection ended when you left this district."
    end
    if now - session.Started > Config.QTE.MaxSessionTime then
        return "Connection timed out. Try the object again."
    end
    return nil
end

local function issueTarget(player, session, isFirst)
    local now = clock()
    session.Step += 1
    session.Key = Config.QTE.Keys[random:NextInteger(1, #Config.QTE.Keys)]
    session.Issued = now
    session.Deadline = now + Config.QTE.TargetTime
    session.X = random:NextNumber(0.18, 0.82)
    session.Y = random:NextNumber(0.18, 0.82)
    Remotes.QTE:FireClient(player, {
        Type = isFirst and "Start" or "Target",
        Session = session.Token,
        Step = session.Step,
        Key = session.Key,
        X = session.X,
        Y = session.Y,
        Duration = Config.QTE.TargetTime,
        Progress = session.Progress,
        ObjectName = session.Point.Definition.Name,
    })
end

local function validateQTEReply(session, payload, now)
    if type(payload) ~= "table" or type(payload.Session) ~= "string"
        or payload.Session ~= session.Token or payload.Step ~= session.Step then
        return "stale"
    end
    if not finite(now) or now < session.Issued then
        return "stale"
    end
    if now - session.Issued < Config.QTE.MinHitTime then
        return "early"
    end
    if now > session.Deadline then
        return "miss"
    end
    if type(payload.Key) ~= "string" or payload.Key ~= session.Key then
        return "miss"
    end
    return "hit"
end

local function completeHack(player, session)
    local now = clock()
    local failure = sessionFailure(player, session, now)
    if failure then
        finishSession(player, false, failure)
        return
    end
    local profile = Data.Get(player)
    local point = session.Point
    local previous = point.Model:GetAttribute("State") or "NEUTRAL"
    local desired = stateForFaction(profile.Faction)
    local intercepted = previous ~= "NEUTRAL" and previous ~= desired
    local world = Config.GetWorld(point.WorldId)
    local owner = V3.Owner[point.WorldId] or "Neutral"
    local territoryMult = Config.TerritoryMultiplier(owner, profile.Faction)
    local multiplier = Config.GetDataMultiplier(profile) * world.Multiplier * territoryMult
    if intercepted then
        multiplier *= 1.5
    end
    local reward = math.max(1, math.floor(point.Definition.Reward * multiplier))
    local accepted = Data.AddRam(player, reward)
    profile.TotalHacks += 1
    point.CooldownUntil = now + point.Definition.Cooldown
    point.Model:SetAttribute("State", desired)
    point.Model:SetAttribute("CapturedBy", player.UserId)
    point.Model:SetAttribute("CooldownUntil", point.CooldownUntil)
    if point.ObjectType == "TrafficLight" then
        point.Model:SetAttribute("WaveUntil", now + 30)
        point.Model:SetAttribute("WaveFaction", profile.Faction)
        Remotes.VFX:FireAllClients("TrafficWave", {
            WorldId = point.WorldId,
            Position = point.Part.Position,
            Faction = profile.Faction,
            Duration = 30,
        })
    end
    Data.Touch(player)
    Data.RecordEvent(player,"Hack",1,session.Point.ObjectType)
    updateObjectAppearance(point)
    local text = "+" .. Config.FormatData(accepted)
    if territoryMult > 1 then
        text ..= " • TERRITORY +15%"
    end
    if intercepted then
        text ..= " • INTERCEPT x1.5"
    end
    if accepted < reward then
        text ..= " • FULL RAM! Upload at your base."
    end
    finishSession(player, true, text)
    Remotes.VFX:FireAllClients("Capture", {
        UserId = player.UserId,
        Object = point.Model,
        Amount = accepted,
    })
    notify(player, text, "success")
end

local function missTarget(player, session)
    session.Progress = math.max(0, session.Progress - Config.QTE.MissPenalty)
    Remotes.QTE:FireClient(player, {
        Type = "Progress",
        Session = session.Token,
        Progress = session.Progress,
        Missed = true,
    })
    Remotes.VFX:FireAllClients("Miss", { UserId = player.UserId })
    issueTarget(player, session, false)
end

local function beginHack(player, point)
    local profile, reason = canAct(player)
    if not profile then
        notify(player, reason, "error")
        return
    end
    if sessions[player] then
        notify(player, "Finish your active connection first.", "info")
        return
    end
    if player:GetAttribute("Uploading") then
        notify(player, "Finish your upload before opening a connection.", "error")
        return
    end
    local character, root = liveCharacter(player)
    local maxRange = Config.QTE.Range * Config.GetDroneTraits(profile).Reach
    if not root or not point.Model.Parent or (root.Position - point.Part.Position).Magnitude > maxRange then
        return
    end
    if V3.BreakCloak then V3.BreakCloak(player) end
    local now = clock()
    if point.LockedBy or point.CooldownUntil > now then
        notify(player, "This network is busy rebooting. Try another object.", "info")
        return
    end
    if profile.Rebirths < point.RequiredRebirths or profile.World ~= point.WorldId then
        notify(player, "Unlock this district before connecting.", "error")
        return
    end
    if profile.Ram >= Config.GetCapacity(profile) then
        notify(player, "FULL RAM! Upload your data at your base.", "error")
        return
    end
    local baseSteps = Config.GetQTESteps(profile, point.ObjectType)
    if (profile.StimUntil or 0) > os.time() then
        baseSteps = math.max(2, math.ceil(baseSteps / 1.3))
    end
    local session = {
        Token = HttpService:GenerateGUID(false),
        Step = 0,
        Progress = 0,
        RequiredSteps = math.max(1, math.floor(baseSteps)),
        Point = point,
        Character = character,
        Faction = profile.Faction,
        Revision = profile.SessionRevision,
        Started = now,
    }
    sessions[player] = session
    point.LockedBy = player
    point.Model:SetAttribute("LockedByUserId", player.UserId)
    player:SetAttribute("Hacking", true)
    refreshPoint(point, now)
    Remotes.VFX:FireAllClients("Hack", { UserId = player.UserId, Object = point.Model })
    issueTarget(player, session, true)
end

function City.HandleQTE(player, payload)
    local session = sessions[player]
    if not session then
        return
    end
    local now = clock()
    local failure = sessionFailure(player, session, now)
    if failure then
        finishSession(player, false, failure)
        return
    end
    local result = validateQTEReply(session, payload, now)
    if result == "stale" or result == "early" then
        return
    end
    if result == "miss" then
        missTarget(player, session)
        return
    end
    session.Progress = math.min(1, session.Progress + 1 / session.RequiredSteps)
    Remotes.QTE:FireClient(player, {
        Type = "Progress",
        Session = session.Token,
        Progress = session.Progress,
        Missed = false,
    })
    if session.Progress >= 1 - 0.000001 then
        completeHack(player, session)
    else
        issueTarget(player, session, false)
    end
end

local function bindHackable(model)
    if not model:IsA("Model") or points[model] or not model:GetAttribute("ObjectId") then
        return
    end
    local objectType = model:GetAttribute("ObjectType")
    local definition = Config.Objects[objectType]
    local part = interactionPart(model)
    local worldId = model:GetAttribute("WorldId")
    if not definition or not part or not Config.GetWorld(worldId) then
        warn("HackTheCity: invalid hackable " .. model:GetFullName())
        return
    end
    local point = {
        Model = model,
        Part = part,
        ObjectId = model:GetAttribute("ObjectId"),
        ObjectType = objectType,
        Definition = definition,
        WorldId = worldId,
        RequiredRebirths = model:GetAttribute("RequiredRebirths") or Config.GetWorld(worldId).RequiredRebirths,
        CooldownUntil = 0,
        Label = pointLabel(part, model),
    }
    point.Prompt = makePrompt(part, "HackPrompt", definition.Name, "Connect / Secure", function(player)
        beginHack(player, point)
    end)
    points[model] = point
    model:SetAttribute("State", model:GetAttribute("State") or "NEUTRAL")
    refreshPoint(point, clock())
    updateObjectAppearance(point)
end

function City.BuyUpgrade(player, category, tier)
    local profile, reason = canAct(player)
    if not profile then
        return false, reason
    end
    local categories = {
        Internet = Config.Internet,
        Gadget = Config.Gadgets,
        Backpack = Config.Backpacks,
    }
    if type(category) ~= "string" or not categories[category] then
        return false, "Unknown shop category."
    end
    if not finite(tier) or tier % 1 ~= 0 then
        return false, "Invalid upgrade tier."
    end
    local catalog = categories[category]
    if tier ~= profile[category] + 1 or not catalog[tier] then
        return false, "Purchase the next tier in order."
    end
    local upgrade = catalog[tier]
    if not Data.SpendCoins(player, upgrade.Cost) then
        return false, "You need more BitCash for " .. upgrade.Name .. "."
    end
    profile[category] = tier
    Data.Touch(player)
    Data.RecordEvent(player,"Purchase",1,upgrade.Name)
    Data.RecordEvent(player,"Spend",upgrade.Cost,upgrade.Name)
    return true, upgrade.Name .. " equipped."
end

local function ownedDrone(profile, uid)
    for _, owned in ipairs(profile.OwnedDrones) do
        if owned.Uid == uid then
            return owned
        end
    end
    return nil
end

local function validUid(uid)
    return type(uid) == "string" and #uid > 0 and #uid <= 80
end

function City.EquipDrone(player, uid)
    local profile = Data.Get(player)
    if not profile or not profile.Faction or not validUid(uid) then
        return false, "Invalid drone."
    end
    local owned = ownedDrone(profile, uid)
    if not owned or not Config.GetDrone(owned.Id) then
        return false, "You do not own this drone."
    end
    if table.find(profile.EquippedDrones, uid) then
        return true, "This drone is already following you."
    end
    if #profile.EquippedDrones >= Config.MaxEquippedDrones then
        return false, "Unequip a drone first. You can equip three."
    end
    table.insert(profile.EquippedDrones, uid)
    Data.Touch(player)
    return true, "Drone equipped."
end

function City.UnequipDrone(player, uid)
    local profile = Data.Get(player)
    if not profile or not validUid(uid) then
        return false, "Invalid drone."
    end
    local index = table.find(profile.EquippedDrones, uid)
    if not index then
        return false, "This drone is not equipped."
    end
    table.remove(profile.EquippedDrones, index)
    Data.Touch(player)
    return true, "Drone returned to inventory."
end

function City.EquipBest(player)
    local profile = Data.Get(player)
    if not profile or not profile.Faction then
        return false, "Choose your faction first."
    end
    local choices = {}
    for _, owned in ipairs(profile.OwnedDrones) do
        local definition = Config.GetDrone(owned.Id)
        if definition then
            table.insert(choices, {
                Uid = owned.Uid,
                Score = (definition.IncomeBonus + definition.DataBonus + definition.SpeedBonus)
                    * (1 + ((profile.DroneLevels or {})[owned.Uid] or 0) * Config.Expansion.DroneLevelBonus),
                Rarity = Config.Rarities[definition.Rarity].Order,
            })
        end
    end
    table.sort(choices, function(a, b)
        if a.Score ~= b.Score then
            return a.Score > b.Score
        end
        if a.Rarity ~= b.Rarity then
            return a.Rarity > b.Rarity
        end
        return a.Uid < b.Uid
    end)
    table.clear(profile.EquippedDrones)
    for index = 1, math.min(Config.MaxEquippedDrones, #choices) do
        table.insert(profile.EquippedDrones, choices[index].Uid)
    end
    Data.Touch(player)
    return true, #choices > 0 and "Your strongest drones are equipped." or "Open a capsule to find your first drone."
end

local function nearCapsule(player, capsuleId, worldId)
    local _, root = liveCharacter(player)
    if not root then
        return false
    end
    local profile = Data.Get(player)
    local reach = 18 * (profile and Config.GetDroneTraits(profile).Reach or 1)
    for model in pairs(boundCapsules) do
        if model.Parent and model:GetAttribute("CapsuleId") == capsuleId
            and model:GetAttribute("WorldId") == worldId then
            local part = interactionPart(model)
            if part and (root.Position - part.Position).Magnitude <= reach then
                return true
            end
        end
    end
    return false
end

local function rollDrone(capsule)
    local buckets = {}
    local total = 0
    for rarity, weight in pairs(capsule.Weights) do
        if finite(weight) and weight > 0 then
            local candidates = {}
            for _, drone in ipairs(Config.Drones) do
                if drone.Rarity == rarity then
                    table.insert(candidates, drone)
                end
            end
            if #candidates > 0 then
                total += weight
                table.insert(buckets, { Weight = weight, Candidates = candidates, Rarity = rarity })
            end
        end
    end
    if total <= 0 then
        return nil
    end
    table.sort(buckets, function(a, b)
        return Config.Rarities[a.Rarity].Order < Config.Rarities[b.Rarity].Order
    end)
    local roll = random:NextNumber(0, total)
    local cumulative = 0
    for index, bucket in ipairs(buckets) do
        cumulative += bucket.Weight
        if roll < cumulative or index == #buckets then
            return bucket.Candidates[random:NextInteger(1, #bucket.Candidates)]
        end
    end
    return nil
end

function City.RollCapsule(player, capsuleId)
    local profile, reason = canAct(player)
    if not profile then
        return false, reason
    end
    if not finite(capsuleId) or capsuleId % 1 ~= 0 then
        return false, "Invalid capsule."
    end
    local capsule = Config.Capsules[capsuleId]
    if not capsule or capsule.Id ~= capsuleId then
        return false, "Unknown capsule."
    end
    local now = clock()
    if (capsuleCooldowns[player] or 0) > now then
        return false, "Wait for the current capsule to open."
    end
    if profile.Rebirths < capsule.RequiredRebirths or profile.World ~= capsule.WorldId then
        return false, "Unlock this capsule's district first."
    end
    if #profile.OwnedDrones >= 200 then
        return false, "Your drone collection has reached its 200-drone limit."
    end
    if not nearCapsule(player, capsuleId, capsule.WorldId) then
        return false, "Stand beside this capsule machine to open it."
    end
    local pity = (profile.CapsulePity or {})[tostring(capsuleId)] or 0
    local drone = rollDrone(capsule)
    if pity + 1 >= Config.Expansion.PityThreshold and (not drone or Config.Rarities[drone.Rarity].Order<Config.Rarities[Config.Expansion.PityRarity].Order) then
        local guaranteed = {}
        for _,entry in ipairs(Config.Drones) do
            if entry.Rarity==Config.Expansion.PityRarity then table.insert(guaranteed,entry) end
        end
        if #guaranteed>0 then drone=guaranteed[random:NextInteger(1,#guaranteed)] end
    end
    if not drone then
        return false, "This capsule has no available drones."
    end
    local uid = HttpService:GenerateGUID(false)
    local purchased,message=Data.Transact(player,"Capsule",function(draft)
        if draft.Coins<capsule.Cost then return false,"You need more BitCash for this capsule." end
        if #draft.OwnedDrones>=Config.MaxDroneInventory then return false,"Drone collection full." end
        draft.Coins-=capsule.Cost
        table.insert(draft.OwnedDrones,{Uid=uid,Id=drone.Id})
        if #draft.EquippedDrones<Config.MaxEquippedDrones then table.insert(draft.EquippedDrones,uid) end
        draft.CapsulePity[tostring(capsuleId)]=Config.Rarities[drone.Rarity].Order>=Config.Rarities[Config.Expansion.PityRarity].Order and 0 or pity+1
        return true,""
    end)
    if not purchased then return false,message end
    capsuleCooldowns[player] = now + 1.25
    Data.RecordEvent(player,"Capsule",capsule.Cost,capsule.Name)
    Remotes.VFX:FireAllClients("Capsule", {
        UserId = player.UserId,
        DroneId = drone.Id,
        CapsuleId = capsuleId,
    })
    local result = { Uid = uid, Id = drone.Id, Name = drone.Name, Rarity = drone.Rarity }
    return true, drone.Rarity .. " • " .. drone.Name .. " joined your collection!", result
end

local function nearPortal(player, destination, currentWorld)
    local _, root = liveCharacter(player)
    if not root then
        return false
    end
    for model in pairs(boundPortals) do
        if model.Parent and model:GetAttribute("Destination") == destination
            and model:GetAttribute("WorldId") == currentWorld then
            local part = interactionPart(model)
            if part and (root.Position - part.Position).Magnitude <= 20 then
                return true
            end
        end
    end
    return false
end

function City.Teleport(player, worldId)
    local profile, reason = canAct(player)
    if not profile then
        return false, reason
    end
    if not finite(worldId) or worldId % 1 ~= 0 then
        return false, "Invalid district."
    end
    local destination = Config.GetWorld(worldId)
    if not destination then
        return false, "Unknown district."
    end
    if profile.Rebirths < destination.RequiredRebirths then
        return false, destination.Name .. " requires " .. destination.RequiredRebirths .. " rebirths."
    end
    if worldId == profile.World then
        return true, "You are already in this district."
    end
    local now = clock()
    if (portalCooldowns[player] or 0) > now then
        return false, "Portal cooling down."
    end
    if (player:GetAttribute("CombatUntil") or 0) > now then
        return false, "Wait until the combat timer ends before using a portal."
    end
    if sessions[player] then
        return false, "Finish your current connection before traveling."
    end
    if not nearPortal(player, worldId, profile.World) then
        return false, "Approach a portal to travel to this district."
    end
    local spawn = World:FindFirstChild("WorldSpawn" .. worldId)
    local character, root = liveCharacter(player)
    if not spawn or not spawn:IsA("BasePart") or not character then
        return false, "The destination is still loading."
    end
    portalCooldowns[player] = now + 1
    streamTravel(player,character,root,spawn.CFrame + Vector3.new(0, 1, 0))
    profile.World = worldId
    Data.Touch(player)
    return true, "Welcome to " .. destination.Name .. "."
end

local function calculateTransfer(victimRam, attackerRam, capacity, fraction)
    if not finite(victimRam) or not finite(attackerRam) or not finite(capacity) or not finite(fraction) then
        return 0
    end
    local available = math.max(0, capacity - math.max(0, attackerRam))
    local requested = math.floor(math.max(0, victimRam) * math.clamp(fraction, 0, 1))
    return math.min(requested, available)
end

local function restoreStun(player)
    local stun = stuns[player]
    if not stun then
        return
    end
    stuns[player] = nil
    local humanoid = stun.Humanoid
    if humanoid.Parent and player.Character == stun.Character then
        humanoid.WalkSpeed = stun.WalkSpeed
        humanoid.JumpPower = stun.JumpPower
        humanoid.JumpHeight = stun.JumpHeight
        humanoid.AutoRotate = stun.AutoRotate
    end
    if player.Parent then
        player:SetAttribute("StunnedUntil", 0)
    end
end

local function stunPlayer(player, now)
    local character, root, humanoid = liveCharacter(player)
    if not character then
        return
    end
    local untilTime = now + Config.PvP.StunDuration
    stuns[player] = {
        Character = character,
        Humanoid = humanoid,
        WalkSpeed = humanoid.WalkSpeed,
        JumpPower = humanoid.JumpPower,
        JumpHeight = humanoid.JumpHeight,
        AutoRotate = humanoid.AutoRotate,
        Until = untilTime,
    }
    humanoid.WalkSpeed = 0
    humanoid.JumpPower = 0
    humanoid.JumpHeight = 0
    humanoid.AutoRotate = false
    humanoid.Jump = false
    root.AssemblyLinearVelocity = Vector3.zero
    player:SetAttribute("StunnedUntil", untilTime)
    Remotes.VFX:FireAllClients("Stun", { UserId = player.UserId, Duration = Config.PvP.StunDuration })
end

function City.Attack(player, targetUserId, resolving)
    local profile, reason = canAct(player,true)
    if not profile then
        return false, reason
    end
    if not finite(targetUserId) or targetUserId % 1 ~= 0 or targetUserId == player.UserId then
        return false, "Choose an opposing player in the city."
    end
    if activities[player] and activities[player].Mode=="Arena" then return City.ArenaAttack(player,targetUserId,resolving) end
    if activities[player] then return false,"Leave the activity before attacking." end
    local now = clock()
    if (attackAttempts[player] or 0) > now then
        return false, "Aim at an opposing player nearby."
    end
    attackAttempts[player] = now + 0.12
    if (attackCooldowns[player] or 0) > now then
        return false, "Weapon cooling down: " .. math.ceil(attackCooldowns[player] - now) .. "s."
    end
    local target = Players:GetPlayerByUserId(targetUserId)
    if target and activities[target] then return false,"That player is in an activity." end
    local targetProfile = target and Data.Get(target)
    if not targetProfile or not targetProfile.Faction or targetProfile.Faction == profile.Faction then
        return false, "Your weapon only affects the opposing faction."
    end
    local character, root = liveCharacter(player)
    local targetCharacter, targetRoot = liveCharacter(target)
    if not character or not targetCharacter or profile.World ~= targetProfile.World then
        return false, "Target unavailable."
    end
    if Tycoon.IsSafe(player) or Tycoon.IsSafe(target) then
        return false, "Safe zones protect everyone from combat."
    end
    local distance = (root.Position - targetRoot.Position).Magnitude
    if distance > Config.PvP.Range then
        return false, "Move closer to your target."
    end
    if (stunImmunity[target] or 0) > now then
        return false, "This player is temporarily immune to another stun."
    end
    local origin = root.Position + Vector3.new(0, 1, 0)
    local direction = targetRoot.Position + Vector3.new(0, 1, 0) - origin
    if direction.Magnitude < 0.01 then
        direction = root.CFrame.LookVector * 0.1
    end
    local parameters = RaycastParams.new()
    parameters.FilterType = Enum.RaycastFilterType.Exclude
    parameters.FilterDescendantsInstances = { character }
    parameters.IgnoreWater = true
    local hit = workspace:Raycast(origin, direction, parameters)
    if hit and not hit.Instance:IsDescendantOf(targetCharacter) then
        return false, "Your target is behind cover."
    end
    if not resolving then
        if pendingAttacks[player] then return false,"Your attack is already charging." end
        if V3 and V3.BreakCloak then V3.BreakCloak(player) end
        local token={Character=character,Revision=profile.SessionRevision,Target=targetCharacter}
        pendingAttacks[player]=token
        Remotes.VFX:FireAllClients("AttackTelegraph",{Attacker=player.UserId,Target=targetUserId,Duration=Config.Expansion.Telegraph})
        task.delay(Config.Expansion.Telegraph,function()
            if pendingAttacks[player]~=token then return end
            pendingAttacks[player]=nil
            local current=Data.Get(player)
            if current and current.SessionRevision==token.Revision and player.Character==token.Character and target.Character==token.Target then
                City.Attack(player,targetUserId,true)
            end
        end)
        return true,"Attack charging!"
    end
    if V3 and V3.BreakCloak then V3.BreakCloak(player) end
    local atkCooldown = Config.PvP.Cooldown * Config.GetDroneTraits(profile).AttackCooldown
    if (dodgeUntil[target] or 0)>now then
        attackCooldowns[player]=now+atkCooldown
        player:SetAttribute("AttackReadyAt",attackCooldowns[player])
        return false,"Your rival dodged the signal."
    end
    attackCooldowns[player] = now + atkCooldown
    stunImmunity[target] = now + Config.PvP.Immunity
    player:SetAttribute("AttackReadyAt", attackCooldowns[player])
    target:SetAttribute("StunImmuneUntil", stunImmunity[target])
    player:SetAttribute("CombatUntil", now + Config.PvP.Cooldown)
    target:SetAttribute("CombatUntil", now + Config.PvP.Cooldown)
    finishSession(player, false, "Connection closed while using your weapon.")
    finishSession(target, false, "Connection interrupted by an enemy hit.")
    local requested = calculateTransfer(targetProfile.Ram, profile.Ram, Config.GetCapacity(profile), Config.PvP.StealFraction)
    if requested>0 and (targetProfile.InsuranceCharges or 0)>0 then
        targetProfile.InsuranceCharges-=1
        requested *= 1-Config.Expansion.InsuranceFraction
        notify(target,"Insurance protected 25% of the data at risk.","success")
    end
    local targetResist = Config.GetDroneTraits(targetProfile).StealResist
    if requested > 0 and targetResist > 0 then
        requested *= (1 - targetResist)
    end
    local domeHit = false
    if V3 and V3.IsProtectedByDome and V3.IsProtectedByDome(target, now) then
        domeHit = true
        requested = Config.ApplyDome(requested, true)
        V3.JamUntil[player] = now + Config.Skills.Defensive[1].Interrupt
        player:SetAttribute("HTCJammedUntil", V3.JamUntil[player])
        local _, _, attackerHum = liveCharacter(player)
        if attackerHum and attackerHum.Health > 15 then
            attackerHum:TakeDamage(Config.Skills.Defensive[1].Damage)
        end
        notify(target, "EMP Dome blocked 50% of incoming RAM steal!", "success")
        notify(player, "EMP Dome disrupted your attack!", "error")
    end
    local removed = Data.RemoveRam(target, requested)
    local transferred = Data.AddRam(player, removed)
    if transferred < removed then
        Data.AddRam(target, removed - transferred)
    end
    if transferred>0 then Data.RecordEvent(target,"Loss",transferred,"City combat") Data.RecordEvent(player,"Steal",transferred,"City combat") end
    stunPlayer(target, now)
    if V3 and V3.OnCityStun then V3.OnCityStun(player, target, transferred, now) end
    Remotes.VFX:FireAllClients("Attack", { Attacker = player.UserId, Target = target.UserId, Dome = domeHit })
    local verb = profile.Faction == "Offensive" and "Stole " or "Confiscated "
    notify(target, "EMP HIT! " .. Config.FormatData(transferred) .. " transferred. Stunned for 2.5s.", "error")
    local message = verb .. Config.FormatData(transferred) .. ". Target stunned for 2.5s."
    if transferred == 0 and profile.Ram >= Config.GetCapacity(profile) then
        message = "Target stunned. Your full backpack could not take any data."
    end
    return true, message
end

function City.Cleanup(player, preserveCooldowns)
    releaseTravel(player)
    if City.CleanupExpansion then City.CleanupExpansion(player) end
    pendingAttacks[player]=nil
    finishSession(player, false, "Connection ended.")
    if not preserveCooldowns then
        restoreStun(player)
        dodgeReady[player]=nil
        dodgeUntil[player]=nil
        attackCooldowns[player] = nil
        attackAttempts[player] = nil
        stunImmunity[player] = nil
        capsuleCooldowns[player] = nil
        portalCooldowns[player] = nil
        V3.SkillReady[player] = nil
        V3.HeistConsoleReady[player] = nil
        V3.HeistHitCooldown[player] = nil
        V3.Streaks[player] = nil
    end
    for _, point in pairs(points) do
        if point.LockedBy == player then
            point.LockedBy = nil
            if point.Model.Parent then
                point.Model:SetAttribute("LockedByUserId", nil)
                refreshPoint(point, clock())
            end
        end
    end
    if player.Parent then
        player:SetAttribute("Hacking", false)
        if not preserveCooldowns then
            player:SetAttribute("StunnedUntil", 0)
            player:SetAttribute("AttackReadyAt", 0)
            player:SetAttribute("StunImmuneUntil", 0)
            player:SetAttribute("CombatUntil", 0)
            for s = 1, 4 do player:SetAttribute("HTCSkillReady" .. s, 0) end
        end
    end
end

local function bindPortal(model)
    if not model:IsA("Model") or boundPortals[model] then
        return
    end
    local destinationId = model:GetAttribute("Destination")
    local destination = Config.GetWorld(destinationId)
    local part = interactionPart(model)
    if not destination or not part then
        return
    end
    boundPortals[model] = true
    local action = destination.RequiredRebirths > 0 and "Travel • " .. destination.RequiredRebirths .. " Rebirths" or "Travel to Downtown"
    makePrompt(part, "TravelPrompt", destination.Name, action, function(player)
        local ok, message = City.Teleport(player, destinationId)
        notify(player, message, ok and "success" or "error")
    end)
end

local function bindCapsule(model)
    if not model:IsA("Model") or boundCapsules[model] then
        return
    end
    local capsuleId = model:GetAttribute("CapsuleId")
    local capsule = capsuleId and Config.Capsules[capsuleId]
    local part = interactionPart(model)
    if not capsule or not part then
        return
    end
    boundCapsules[model] = true
    makePrompt(part, "CapsulePrompt", capsule.Name, "Open • $" .. Config.FormatNumber(capsule.Cost), function(player)
        local ok, message = City.RollCapsule(player, capsuleId)
        notify(player, message, ok and "success" or "error")
    end)
end

local function bindPublicUpload(model)
    if boundUploads[model] or model:GetAttribute("RapidUpload") ~= true then
        return
    end
    local part = interactionPart(model)
    if not part then
        return
    end
    boundUploads[model] = true
    local worldId = model:GetAttribute("WorldId") or 2
    local worldDef = Config.GetWorld(worldId)
    part:SetAttribute("PublicUpload", true)
    part:SetAttribute("WorldId", worldId)
    makePrompt(part, "RapidUploadPrompt", (worldDef and worldDef.Name or "District") .. " rapid upload", "Upload data • 3x speed", function(player)
        local ok, message = Tycoon.UploadAt(player, part, 3)
        notify(player, message, ok and "success" or "error")
    end)
end

local function bindVendor(model)
    if V3.BoundVendors[model] or not model:GetAttribute("VendorWorld") then
        return
    end
    local part = interactionPart(model)
    if not part then
        return
    end
    V3.BoundVendors[model] = true
    local worldId = model:GetAttribute("VendorWorld")
    makePrompt(part, "VendorPrompt", "Black-Market Vendor", "Browse timed deals", function(player)
        Remotes.VFX:FireClient(player, "OpenVendor", { WorldId = worldId })
    end)
end

local function bindCharacter(player, character)
    City.Cleanup(player)
    if deathConnections[player] then
        deathConnections[player]:Disconnect()
        deathConnections[player] = nil
    end
    task.spawn(function()
        local humanoid = character:WaitForChild("Humanoid", 10)
        if humanoid and player.Parent == Players and player.Character == character then
            deathConnections[player] = humanoid.Died:Connect(function()
                City.Cleanup(player)
            end)
        end
    end)
end

local function bindPlayer(player)
    if characterConnections[player] then
        return
    end
    characterConnections[player] = player.CharacterAdded:Connect(function(character)
        bindCharacter(player, character)
    end)
    if player.Character then
        bindCharacter(player, player.Character)
    end
end

local function stepSessions(now)
    for player, session in pairs(sessions) do
        local failure = sessionFailure(player, session, now)
        if failure then
            finishSession(player, false, failure)
        elseif now > session.Deadline then
            missTarget(player, session)
        end
    end
end

local function stepStuns(now)
    for player, stun in pairs(stuns) do
        if now >= stun.Until or player.Character ~= stun.Character
            or not stun.Humanoid.Parent or stun.Humanoid.Health <= 0 then
            restoreStun(player)
        else
            stun.Humanoid.WalkSpeed = 0
            stun.Humanoid.JumpPower = 0
            stun.Humanoid.JumpHeight = 0
            stun.Humanoid.Jump = false
        end
    end
end

-- Expansion controllers share the existing nine-script runtime. All clocks and
-- rewards below are server owned; snapshots contain presentation data only.
local function station(name)
    local folder=World and World:FindFirstChild("Activities")
    local item=folder and folder:FindFirstChild(name,true)
    return item and interactionPart(item)
end

V3.MirrorDynamic = function(name, attrs)
    local registry = ReplicatedStorage and ReplicatedStorage.FindFirstChild and ReplicatedStorage:FindFirstChild("HTCMapRegistry")
    local node = registry and registry:FindFirstChild(name)
    if not node then return end
    for k, v in pairs(attrs) do
        node:SetAttribute(k, v)
    end
end

V3.CheckAchievements = function(player)
    local profile = Data.Get(player)
    if not profile then return end
    local unlocked = Config.EvaluateAchievements(profile)
    if #unlocked == 0 then return end
    local nowUnix = os.time()
    for _, id in ipairs(unlocked) do
        local def = Config.GetAchievement(id)
        if def then
            profile.Achievements[id] = nowUnix
            if def.Title and def.Title ~= "" then
                profile.Titles[id] = true
            end
            if (def.Reward or 0) > 0 then
                Data.AddCoins(player, def.Reward)
            end
            if Remotes and Remotes.VFX and Remotes.VFX.FireAllClients then
                Remotes.VFX:FireAllClients("Achievement", {
                    UserId = player.UserId,
                    Id = id,
                    Name = def.Name,
                    Title = def.Title or "",
                    Reward = def.Reward or 0,
                })
            end
            notify(player, "Achievement Unlocked: " .. def.Name .. " (+" .. Config.FormatNumber(def.Reward or 0) .. " BitCash)", "success")
        end
    end
    Data.Touch(player)
end

V3.AdvanceDaily = function(player, kind, amount, detail)
    local profile = Data.Get(player)
    if not profile or not finite(amount) or amount <= 0 then return end
    local day = Config.GetDayKey(os.time())
    profile.Daily = Config.RollDaily(profile.Daily, day)
    local quests = Config.GetDailyQuests(day)
    for i, q in ipairs(quests) do
        if not profile.Daily.Claimed[i] then
            local matches = false
            if q.Kind == "HackType" and kind == "Hack" and detail == q.Detail then
                matches = true
            elseif q.Kind == kind then
                matches = true
            end
            if matches then
                profile.Daily.Progress[i] = math.min(q.Target, (profile.Daily.Progress[i] or 0) + amount)
            end
        end
    end
end

V3.BreakCloak = function(player)
    local cloak = V3.Cloaks[player]
    if not cloak then return end
    V3.Cloaks[player] = nil
    for part, orig in pairs(cloak.Parts) do
        if part.Parent then
            part.Transparency = orig
        end
    end
    if cloak.Humanoid and cloak.Humanoid.Parent and Enum.HumanoidDisplayDistanceType then
        cloak.Humanoid.DisplayDistanceType = cloak.DisplayType or Enum.HumanoidDisplayDistanceType.Viewer
    end
    if player.Parent then
        player:SetAttribute("HTCCloakedUntil", 0)
    end
end

V3.ApplyCloak = function(player, duration, transparency, now)
    V3.BreakCloak(player)
    local character, root, humanoid = liveCharacter(player)
    if not character or not root then return false end
    local saved = {}
    if character.GetDescendants then
        for _, desc in ipairs(character:GetDescendants()) do
            if desc:IsA("BasePart") and desc ~= root and desc.Transparency < 0.99 then
                saved[desc] = desc.Transparency
                desc.Transparency = transparency
            end
        end
    end
    local prevDisplay = humanoid.DisplayDistanceType
    if Enum.HumanoidDisplayDistanceType then
        humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
    end
    local untilTime = now + duration
    V3.Cloaks[player] = {
        Until = untilTime,
        Character = character,
        Humanoid = humanoid,
        DisplayType = prevDisplay,
        Parts = saved,
    }
    player:SetAttribute("HTCCloakedUntil", untilTime)
    return true
end

V3.IsProtectedByDome = function(target, now)
    local targetProfile = Data.Get(target)
    local _, targetRoot = liveCharacter(target)
    if not targetProfile or not targetRoot then return false end
    for owner, dome in pairs(V3.Domes) do
        if dome.Until <= now then
            V3.Domes[owner] = nil
        elseif dome.Faction == targetProfile.Faction and (targetRoot.Position - dome.Position).Magnitude <= dome.Radius then
            return true, owner
        end
    end
    return false, nil
end

V3.OnCityStun = function(attacker, target, transferred, now)
    V3.Streaks[target] = 0
    target:SetAttribute("HTCStreak", 0)
    local streak = (V3.Streaks[attacker] or 0) + 1
    V3.Streaks[attacker] = streak
    attacker:SetAttribute("HTCStreak", streak)
    local ap = Data.Get(attacker)
    local bounty = target:GetAttribute("HTCBounty") or 0
    if ap and ap.Stats then
        ap.Stats.Stuns = (ap.Stats.Stuns or 0) + 1
        if transferred > 0 then
            ap.Stats.Steals = (ap.Stats.Steals or 0) + 1
            V3.AdvanceDaily(attacker, "Steal", 1, "PvP")
        end
        if bounty > 0 then
            Data.AddCoins(attacker, bounty)
            ap.Stats.BountiesClaimed = (ap.Stats.BountiesClaimed or 0) + 1
            Data.RecordEvent(attacker, "Reward", bounty, "Bounty")
            target:SetAttribute("HTCBounty", 0)
            notify(attacker, "BOUNTY CLAIMED! +" .. Config.FormatNumber(bounty) .. " BitCash!", "success")
        end
    end
    Remotes.VFX:FireAllClients("Killfeed", {
        Attacker = attacker.UserId,
        Target = target.UserId,
        AttackerName = attacker.DisplayName or attacker.Name,
        TargetName = target.DisplayName or target.Name,
        Amount = transferred,
        Bounty = bounty,
        Streak = streak,
    })
    if streak == 3 or streak == 5 or streak == 10 then
        Remotes.VFX:FireAllClients("Streak", {
            UserId = attacker.UserId,
            Name = attacker.DisplayName or attacker.Name,
            Streak = streak,
        })
    end
    V3.CheckAchievements(attacker)
end

V3.NearVendor = function(player, worldId)
    local _, root = liveCharacter(player)
    local vendorFolder = World and World:FindFirstChild("Vendors")
    if not root or not vendorFolder or not vendorFolder.GetChildren then return false end
    for _, model in ipairs(vendorFolder:GetChildren()) do
        if model:GetAttribute("VendorWorld") == worldId then
            local p = interactionPart(model)
            if p and (root.Position - p.Position).Magnitude <= 18 then
                return true
            end
        end
    end
    return false
end

V3.ResetHeistHazards = function()
    V3.HeistAlarm = 0
    V3.HeistDisabled = {Laser = 0, Turret = 0}
    V3.HeistConsoleReady = {}
    V3.HeistHitCooldown = {}
    V3.HeistPatrolsRevealed = false
    V3.HeistDifficulty = "Standard"
    local heistModel = World and World.Activities and World.Activities:FindFirstChild("Heist")
    local hazards = heistModel and heistModel:FindFirstChild("Hazards")
    if not hazards or not hazards.GetChildren then return end
    for _, hazard in ipairs(hazards:GetChildren()) do
        if hazard:GetAttribute("HazardKind") == "Laser" then
            hazard:SetAttribute("Active", false)
            for _, child in ipairs(hazard:GetChildren()) do
                if child:IsA("BasePart") and child.Name == "LaserBeam" then
                    child.Transparency = 0.88
                end
            end
        elseif hazard:GetAttribute("HazardKind") == "Turret" then
            hazard:SetAttribute("DisabledUntil", 0)
        end
    end
end

V3.TriggerHazardHit = function(member, originPos, now, sourceName)
    if (V3.HeistHitCooldown[member] or 0) > now then return end
    V3.HeistHitCooldown[member] = now + Config.Heist.HitCooldown
    V3.HeistAlarm += 1
    heist.EndsAt = math.max(now + 1, (heist.EndsAt or now) - Config.Heist.AlarmPenalty)
    local _, root = liveCharacter(member)
    if root and originPos then
        local delta = root.Position - originPos
        local flat = Vector3.new(delta.X, 0, delta.Z)
        local dir = flat.Magnitude > 0.01 and (flat * (1 / flat.Magnitude)) or Vector3.new(0, 0, -1)
        root.AssemblyLinearVelocity = dir * 34 + Vector3.new(0, 14, 0)
    end
    Remotes.VFX:FireAllClients("Alarm", {
        UserId = member.UserId,
        Source = sourceName,
        Alarm = V3.HeistAlarm,
        Penalty = Config.Heist.AlarmPenalty,
    })
    for crewMember in pairs(heist.Members) do
        notify(crewMember, sourceName .. " triggered! -" .. Config.Heist.AlarmPenalty .. "s heist timer (Alarm " .. V3.HeistAlarm .. ")", "error")
    end
end

V3.StepHeistHazards = function(now)
    if heist.Phase ~= "Running" then return end
    local heistModel = World and World.Activities and World.Activities:FindFirstChild("Heist")
    local hazards = heistModel and heistModel:FindFirstChild("Hazards")
    if not hazards or not hazards.GetChildren then return end
    local diff = Config.Heist.Difficulties[V3.HeistDifficulty] or Config.Heist.Difficulties.Standard
    local laserDisabled = now < (V3.HeistDisabled.Laser or 0)
    local turretDisabled = now < (V3.HeistDisabled.Turret or 0)
    for _, hazard in ipairs(hazards:GetChildren()) do
        local kind = hazard:GetAttribute("HazardKind")
        if kind == "Laser" then
            local phase = hazard:GetAttribute("Phase") or 0
            local active = not laserDisabled and (((now + phase) % diff.LaserPeriod) < diff.LaserPeriod * 0.55)
            hazard:SetAttribute("Active", active)
            for _, child in ipairs(hazard:GetChildren()) do
                if child:IsA("BasePart") and child.Name == "LaserBeam" then
                    child.Transparency = active and 0.1 or 0.88
                end
            end
            local vol = hazard:FindFirstChild("Volume")
            if active and vol then
                for member in pairs(heist.Members) do
                    local _, root = liveCharacter(member)
                    if root then
                        local rel = vol.CFrame:PointToObjectSpace(root.Position)
                        if math.abs(rel.X) <= vol.Size.X * 0.5 + 1.2 and math.abs(rel.Y) <= vol.Size.Y * 0.5 + 1.5 and math.abs(rel.Z) <= vol.Size.Z * 0.5 + 1.2 then
                            V3.TriggerHazardHit(member, vol.Position, now, "Laser Grid")
                        end
                    end
                end
            end
        elseif kind == "Turret" then
            hazard:SetAttribute("DisabledUntil", V3.HeistDisabled.Turret or 0)
            local head = hazard:FindFirstChild("Head")
            if head then
                local basePos = head:GetAttribute("BasePosition") or head.Position
                local a = hazard:GetAttribute("PatrolA") or -45
                local b = hazard:GetAttribute("PatrolB") or 45
                local yaw = a + (b - a) * (0.5 + 0.5 * math.sin(now * diff.TurretSpeed))
                if not turretDisabled then
                    head.CFrame = CFrame.new(basePos) * CFrame.Angles(0, math.rad(yaw), 0)
                end
                if not turretDisabled then
                    local range = hazard:GetAttribute("Range") or 40
                    local halfFovCos = math.cos(math.rad((hazard:GetAttribute("FOV") or 60) * 0.5))
                    local look = head.CFrame.LookVector
                    for member in pairs(heist.Members) do
                        local character, root = liveCharacter(member)
                        if root then
                            local toPlayer = root.Position - head.Position
                            local dist = toPlayer.Magnitude
                            if dist > 0.5 and dist <= range then
                                local dir = toPlayer * (1 / dist)
                                if dir:Dot(look) >= halfFovCos then
                                    local params = RaycastParams.new()
                                    params.FilterType = Enum.RaycastFilterType.Exclude
                                    params.FilterDescendantsInstances = {hazard}
                                    local hit = workspace:Raycast(head.Position, toPlayer, params)
                                    if not hit or hit.Instance:IsDescendantOf(character) then
                                        V3.TriggerHazardHit(member, head.Position, now, "Sentinel Turret")
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end

function City.SpeedMultiplier(player)
    if player:GetAttribute("HTCActivityMode") == "Arena" then
        return 1
    end
    local now = clock()
    local mult = 1
    if (V3.SlowUntil[player] or 0) > now then
        mult *= 0.75
    end
    if (V3.BoostUntil[player] or 0) > now then
        mult *= 1.3
    end
    local tMod = V3.TrafficMod[player]
    if tMod and tMod.Until > now then
        mult *= tMod.Mult
    end
    if heist.Phase == "Running" and heist.Stage == "Extract" and heist.Members[player] and heist.Members[player].Role == "Carrier" then
        mult *= Config.Heist.CarrierSpeed
    end
    return mult
end

function City.UseSkill(player, slot, payload)
    local profile = Data.Get(player)
    if not profile or not profile.Faction then
        return false, "Choose a faction first."
    end
    local skill = Config.GetSkill(profile.Faction, slot, profile.SkillLoadout)
    if not skill then
        return false, "Invalid skill slot."
    end
    local character, root = liveCharacter(player)
    if not character or not root then
        return false, "Wait for your character to respawn."
    end
    local now = clock()
    if skill.Id ~= "Aegis" and (player:GetAttribute("StunnedUntil") or 0) > now then
        return false, "You cannot use that skill while stunned."
    end
    local mode = player:GetAttribute("HTCActivityMode") or "City"
    local readyTable = V3.SkillReady[player] or {}
    V3.SkillReady[player] = readyTable
    local canUse, reason = Config.CanUseSkill(profile.Faction, slot, mode, Tycoon.IsSafe(player), now, readyTable[slot] or 0, profile.SkillLoadout)
    if not canUse then
        return false, reason
    end
    if slot == 4 then
        local spent, msg = Data.Transact(player, "StealthChip", function(draft)
            if (draft.StealthChips or 0) < 1 then
                return false, "No Stealth Chips in inventory. Buy one from a Black-Market Vendor."
            end
            draft.StealthChips -= 1
            return true, ""
        end)
        if not spent then
            return false, msg
        end
    end
    local vfxData = {
        UserId = player.UserId,
        Skill = skill.Id,
        Position = root.Position,
        Radius = skill.Radius or 0,
        Duration = skill.Duration or 0,
    }
    if skill.Id == "DDoS" then
        for _, other in ipairs(Players:GetPlayers()) do
            local op = Data.Get(other)
            local _, otherRoot = liveCharacter(other)
            if other ~= player and op and op.Faction and op.Faction ~= profile.Faction
                and op.World == profile.World and otherRoot and not activities[other]
                and not Tycoon.IsSafe(other) and (otherRoot.Position - root.Position).Magnitude <= skill.Radius then
                V3.JamUntil[other] = now + skill.Duration
                V3.SlowUntil[other] = now + skill.Duration
                other:SetAttribute("HTCJammedUntil", V3.JamUntil[other])
                other:SetAttribute("HTCSlowUntil", V3.SlowUntil[other])
                notify(other, "DDoS Surge! Slowed and upload speed halved for " .. skill.Duration .. "s.", "error")
            end
        end
    elseif skill.Id == "Cloak" or skill.Id == "StealthChip" then
        V3.ApplyCloak(player, skill.Duration, skill.Transparency or 0.78, now)
    elseif skill.Id == "Dash" then
        local rawDir = type(payload) == "table" and payload.Direction
        local dir = root.CFrame.LookVector
        if tostring(typeof(rawDir)) == "Vector3" and finite(rawDir.X) and finite(rawDir.Z) then
            local flat = Vector3.new(rawDir.X, 0, rawDir.Z)
            if flat.Magnitude > 0.01 then
                dir = flat * (1 / flat.Magnitude)
            end
        else
            local flat = Vector3.new(dir.X, 0, dir.Z)
            dir = flat.Magnitude > 0.01 and (flat * (1 / flat.Magnitude)) or Vector3.new(0, 0, -1)
        end
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = {character}
        params.IgnoreWater = true
        local dist = skill.Distance
        local hit = workspace:Raycast(root.Position + Vector3.new(0, 0.5, 0), dir * dist, params)
        if hit then
            dist = math.max(0, (hit.Position - root.Position).Magnitude - 2.5)
        end
        local dest = root.Position + dir * dist
        local worldDef = Config.GetWorld(profile.World)
        if worldDef and (Vector3.new(dest.X - worldDef.Center.X, 0, dest.Z - worldDef.Center.Z)).Magnitude > worldDef.Size * 0.52 then
            return false, "Cannot dash outside district boundaries."
        end
        if Tycoon.IsSafe(dest) then
            local myPlot = Tycoon.GetPlot(player)
            local allowedSafe = false
            if myPlot then
                local origin = myPlot:GetAttribute("Origin")
                if tostring(typeof(origin)) == "CFrame" then
                    local rel = origin:PointToObjectSpace(dest)
                    allowedSafe = math.abs(rel.X) <= 46 and math.abs(rel.Z) <= 47
                end
            end
            if not allowedSafe then
                return false, "Cannot Packet Dash into another player's safe zone."
            end
        end
        vfxData.From = root.Position
        vfxData.To = dest
        character:PivotTo(CFrame.new(dest) * root.CFrame.Rotation)
    elseif skill.Id == "EMPDome" then
        V3.Domes[player] = {
            Until = now + skill.Duration,
            Position = root.Position,
            Radius = skill.Radius,
            Faction = profile.Faction,
        }
    elseif skill.Id == "Aegis" then
        restoreStun(player)
        V3.SlowUntil[player] = 0
        V3.JamUntil[player] = 0
        player:SetAttribute("HTCSlowUntil", 0)
        player:SetAttribute("HTCJammedUntil", 0)
        V3.BoostUntil[player] = now + skill.Duration
        player:SetAttribute("HTCBoostUntil", V3.BoostUntil[player])
    elseif skill.Id == "TracePing" then
        for _, other in ipairs(Players:GetPlayers()) do
            local op = Data.Get(other)
            if other ~= player and op and op.Faction == "Offensive" and op.World == profile.World and liveCharacter(other) then
                V3.RevealedUntil[other] = now + skill.Duration
                other:SetAttribute("HTCRevealedUntil", V3.RevealedUntil[other])
            end
        end
    end
    readyTable[slot] = now + skill.Cooldown
    player:SetAttribute("HTCSkillReady" .. slot, readyTable[slot])
    local latest = Data.Get(player)
    if latest and latest.Stats then
        latest.Stats.SkillsUsed = (latest.Stats.SkillsUsed or 0) + 1
    end
    V3.AdvanceDaily(player, "Skill", 1, skill.Id)
    V3.CheckAchievements(player)
    Remotes.VFX:FireAllClients("Skill", vfxData)
    Data.Touch(player)
    return true, skill.Name .. " activated!"
end

local function nearby(player,name,range)
    local _,root=liveCharacter(player)
    local part=station(name)
    return root and part and (root.Position-part.Position).Magnitude <= (range or 20)
end

local function moveTo(player,part,offset)
    if not part then return false end
    local character,root,humanoid=liveCharacter(player)
    if not character then return false end
    streamTravel(player,character,root,part.CFrame+Vector3.new(offset or 0,4,0))
    local profile = Data.Get(player)
    local baseSpeed = player:GetAttribute("HTCActivityMode")=="Arena" and Config.Expansion.ArenaSpeed or (profile and Config.GetWalkSpeed(profile) or Config.DefaultWalkSpeed)
    humanoid.WalkSpeed = player:GetAttribute("HTCActivityMode")=="Arena" and Config.Expansion.ArenaSpeed or math.clamp(baseSpeed * City.SpeedMultiplier(player), 6, 40)
    return true
end

local function enterActivity(player,mode)
    local profile=Data.Get(player)
    finishSession(player,false,"Activity started.")
    restoreStun(player)
    activities[player]={Mode=mode,Revision=profile.SessionRevision,Character=player.Character}
    player:SetAttribute("HTCActivityEpoch",(player:GetAttribute("HTCActivityEpoch") or 0)+1)
    player:SetAttribute("HTCActivityMode",mode)
    player:SetAttribute("HTCArenaWalkSpeed",mode=="Arena" and Config.Expansion.ArenaSpeed or nil)
    pendingAttacks[player]=nil
    Data.Touch(player)
end

local function exitActivity(player,returnHome)
    releaseTravel(player)
    activities[player]=nil
    local epoch=(player:GetAttribute("HTCActivityEpoch") or 0)+1
    player:SetAttribute("HTCActivityEpoch",epoch)
    pendingAttacks[player]=nil
    player:SetAttribute("HTCActivityMode","City")
    player:SetAttribute("HTCArenaWalkSpeed",nil)
    local _,_,humanoid=liveCharacter(player)
    local profile=Data.Get(player)
    if humanoid and profile then humanoid.WalkSpeed=Config.GetWalkSpeed(profile) end
    if returnHome and player.Parent==Players and profile and profile.Faction then
        local character,revision=player.Character,profile.SessionRevision
        -- Completion must detach every participant without yielding. A delayed
        -- old home return must never erase or teleport a newer activity.
        task.defer(function()
            local current=Data.Get(player)
            if current and current.SessionRevision==revision and player.Character==character
                and player.Parent==Players and player:GetAttribute("HTCActivityEpoch")==epoch and not activities[player] then
                Tycoon.TeleportHome(player,true)
            end
        end)
    end
    if profile then Data.Touch(player) end
end

function City.CanPerform(player,action)
    local activity=activities[player]
    if activity and action=="Skill" then
        return false, activity.Mode=="Arena" and "Skills are disabled in the Fair Arena." or "Skills are disabled during a heist."
    end
    if activity and action~="GetState" and action~="UpdateSettings" and action~="Expansion" and action~="Attack" then
        return false,"Leave "..activity.Mode.." before using city actions."
    end
    if activity and action=="Attack" and activity.Mode~="Arena" then return false,"Weapons are disabled during a heist." end
    return true,""
end

local function eligibleActivity(player)
    local profile,message=canAct(player)
    if not profile then return nil,message end
    if profile.World~=1 then return nil,"Return to Downtown for this activity." end
    if profile.Ram>0 then return nil,"Upload your RAM before joining an activity." end
    if (player:GetAttribute("CombatUntil") or 0)>clock() then return nil,"Wait until combat ends." end
    if player:GetAttribute("Uploading") then return nil,"Finish your upload first." end
    return profile
end

local function reward(player,amount,kind)
    local accepted=Data.AddCoins(player,amount)
    Data.RecordEvent(player,kind,1,kind)
    Data.RecordEvent(player,"Reward",accepted,kind)
end

function City.RecordEvent(player,kind,amount,detail)
    local profile=Data.Get(player)
    if not profile or not finite(amount) or amount<=0 then return end
    local contracts=profile.Contracts
    local story=Config.StoryContracts[contracts.Story]
    if story and story.Kind==kind then contracts.Progress=math.min(story.Target,contracts.Progress+amount) end
    if contracts.Choice==kind then contracts.ChoiceProgress=math.min(Config.Expansion.ChoiceTarget[kind],contracts.ChoiceProgress+amount) end
    if kind=="Heist" then profile.Stats.Heists+=1 elseif kind=="ArenaWin" then profile.Stats.ArenaWins+=1 elseif kind=="Escort" then profile.Stats.Escorts+=1 end
    V3.AdvanceDaily(player, kind, kind=="Capsule" and 1 or amount, detail)
    if kind=="Hack" and profile.Faction and not activities[player] then
        local w = math.clamp(profile.World or 1, 1, #Config.Worlds)
        V3.Totals[w][profile.Faction] += amount
        V3.Contributors[w][profile.Faction][player.UserId] = true
        factionTotals[profile.Faction]+=amount
        factionContributors[profile.Faction][player.UserId]=true
        local contributes=cityEvent.Kind=="SignalRush"
            or cityEvent.Kind=="Blackout" and (detail=="PowerBox" or detail=="Tower")
            or cityEvent.Kind=="FirewallSiege" and (detail=="Camera" or detail=="Telecom" or detail=="Bank")
        if contributes and clock()<cityEvent.EndsAt then
            cityEvent.Progress=math.min(cityEvent.Target,cityEvent.Progress+amount)
            cityEvent.Contributions[player]=(cityEvent.Contributions[player] or 0)+amount
        end
    elseif kind=="Upload" and (cityEvent.Kind=="UploadDrive" or cityEvent.Kind=="NetworkRecovery") and clock()<cityEvent.EndsAt then
        cityEvent.Progress=math.min(cityEvent.Target,cityEvent.Progress+amount)
        cityEvent.Contributions[player]=(cityEvent.Contributions[player] or 0)+amount
    end
    if kind=="Hack" or kind=="Purchase" or kind=="Heist" or kind=="ArenaWin" or kind=="Escort" then
        V3.CheckAchievements(player)
    end
end

local function endHeist(success,message)
    local members=heist.Members
    local diff = Config.Heist.Difficulties[V3.HeistDifficulty] or Config.Heist.Difficulties.Standard
    local hasCarrierAtExtract = false
    if success then
        for player, entry in pairs(members) do
            if entry.Role == "Carrier" and nearby(player, "Extract", 25) then
                hasCarrierAtExtract = true
                break
            end
        end
    end
    local payout = math.floor(diff.Reward * (hasCarrierAtExtract and Config.Heist.CarrierLoot or 1))
    local isHighSec = diff.Id == "HighSecurity"
    heist={Phase="Idle",Members={},Stage="Vault",Progress=0,Required=12}
    V3.ResetHeistHazards()
    for player in pairs(members) do
        exitActivity(player,true)
        local p = Data.Get(player)
        if success and p then
            p.Materials = math.min(1e9, (p.Materials or 0) + (diff.Materials or 0))
            if isHighSec then
                p.Stats.HighSecHeists = (p.Stats.HighSecHeists or 0) + 1
                if diff.Trophy and p.Decor and p.Decor.Owned then
                    p.Decor.Owned[diff.Trophy] = true
                end
            end
            reward(player,payout,"Heist")
            V3.CheckAchievements(player)
        end
        notify(player,message,success and "success" or "info")
    end
end

local function memberCount(members)
    local n=0 for _ in pairs(members) do n+=1 end return n
end

local function endArena(winner,message)
    local match=arenaMatch
    if not match then return end
    arenaMatch=nil
    for _,player in ipairs(match.Players) do
        exitActivity(player,true)
        player:SetAttribute("AttackReadyAt",0)
        if player==winner and Data.Get(player) then reward(player,Config.Expansion.ArenaReward,"ArenaWin") end
        notify(player,message,winner==player and "success" or "info")
    end
end

local function startArena()
    if arenaMatch or #arenaQueue<2 then return end
    local a,b=table.remove(arenaQueue,1),table.remove(arenaQueue,1)
    local spawnA,spawnB=station("SpawnA"),station("SpawnB")
    if not spawnA or not spawnB then return end
    local pa,pb=eligibleActivity(a),eligibleActivity(b)
    if not pa or not pb then
        if pa then table.insert(arenaQueue,a) end
        if pb then table.insert(arenaQueue,b) end
        return
    end
    arenaMatch={Players={a,b},Scores={[a]=0,[b]=0},Cooldowns={},EndsAt=clock()+Config.Expansion.ArenaDuration,Token=HttpService:GenerateGUID(false)}
    enterActivity(a,"Arena") enterActivity(b,"Arena")
    moveTo(a,spawnA) moveTo(b,spawnB)
    notify(a,"Arena: equal gear. First to five hits wins!","info")
    notify(b,"Arena: equal gear. First to five hits wins!","info")
end

function City.ArenaAttack(player,targetId,resolving)
    local match=arenaMatch
    if not match or match.Scores[player]==nil then return false,"No active arena match." end
    local target=match.Players[1]==player and match.Players[2] or match.Players[1]
    if target.UserId~=targetId then return false,"Target your arena opponent." end
    local now=clock()
    if (match.Cooldowns[player] or 0)>now then return false,"Arena weapon cooling down." end
    local character,root=liveCharacter(player)
    local targetCharacter,targetRoot=liveCharacter(target)
    if not root or not targetRoot then return false,"Opponent unavailable." end
    if (root.Position-targetRoot.Position).Magnitude>Config.Expansion.ArenaRange then return false,"Move closer to your opponent." end
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude params.FilterDescendantsInstances={character}
    local hit=workspace:Raycast(root.Position,targetRoot.Position-root.Position,params)
    if hit and not hit.Instance:IsDescendantOf(targetCharacter) then return false,"Opponent behind cover." end
    if not resolving then
        if pendingAttacks[player] then return false,"Attack charging." end
        local token=match.Token
        pendingAttacks[player]=token
        Remotes.VFX:FireAllClients("AttackTelegraph",{Attacker=player.UserId,Target=targetId,Duration=Config.Expansion.Telegraph})
        task.delay(Config.Expansion.Telegraph,function()
            if arenaMatch~=match or pendingAttacks[player]~=token then return end
            pendingAttacks[player]=nil
            City.ArenaAttack(player,targetId,true)
        end)
        return true,"Attack charging!"
    end
    match.Cooldowns[player]=now+Config.Expansion.ArenaCooldown
    player:SetAttribute("AttackReadyAt",match.Cooldowns[player])
    if (dodgeUntil[target] or 0)>now then return true,"Opponent dodged." end
    match.Scores[player]+=1
    Remotes.VFX:FireAllClients("Attack",{Attacker=player.UserId,Target=targetId})
    if match.Scores[player]>=Config.Expansion.ArenaScoreToWin then endArena(player,player.Name.." wins the arena!")
    else
        match.Cooldowns[target]=now+.8
        moveTo(target,station(match.Players[1]==target and "SpawnA" or "SpawnB"))
        Data.Touch(player) Data.Touch(target)
    end
    return true,"Arena point!"
end

local function endEscort(success,message)
    local run=escort
    if not run then return end
    escort=nil
    if run.Model then run.Model:Destroy() end
    for player,seconds in pairs(run.Members) do
        if success and seconds>=5 and Data.Get(player) then reward(player,Config.Expansion.EscortReward,"Escort") end
        notify(player,message,success and "success" or "info")
    end
end

function City.CleanupExpansion(player)
    for i=#arenaQueue,1,-1 do if arenaQueue[i]==player then table.remove(arenaQueue,i) end end
    if arenaMatch and arenaMatch.Scores[player]~=nil then endArena(nil,"Arena ended: a participant left or respawned.") end
    if heist.Members[player] then
        if heist.Phase=="Running" then endHeist(false,"Heist cancelled: a crew member left or respawned.")
        else heist.Members[player]=nil if next(heist.Members)==nil then heist.Phase="Idle" end end
    end
    if escort then escort.Members[player]=nil end
    if activities[player] then exitActivity(player,false) end
    V3.BreakCloak(player)
    V3.Domes[player] = nil
    V3.SlowUntil[player] = nil
    V3.JamUntil[player] = nil
    V3.BoostUntil[player] = nil
    V3.TrafficMod[player] = nil
    V3.RevealedUntil[player] = nil
    V3.Streaks[player] = 0
    if player.Parent then
        player:SetAttribute("HTCStreak", 0)
        player:SetAttribute("HTCBounty", 0)
        player:SetAttribute("HTCRevealedUntil", 0)
    end
    dodgeUntil[player]=nil activityActions[player]=nil
    cityEvent.Contributions[player]=nil
end

function City.ExpansionAction(player,payload)
    if type(payload)~="table" or type(payload.Op)~="string" then return false,"Invalid activity request." end
    local op=payload.Op
    local profile=Data.Get(player)
    if not profile then return false,"Profile loading." end
    if op=="LeaveArena" then
        if activities[player] and activities[player].Mode~="Arena" then return false,"You are in a heist." end
        if not (arenaMatch and arenaMatch.Scores[player]~=nil) and not table.find(arenaQueue,player) then return false,"You have not joined the arena." end
        City.CleanupExpansion(player) return true,"Arena queue or match left."
    elseif op=="LeaveHeist" then
        if activities[player] and activities[player].Mode~="Heist" then return false,"You are in the arena." end
        if not heist.Members[player] then return false,"You have not joined a heist." end
        City.CleanupExpansion(player) return true,"Heist left."
    elseif op=="LeaveEscort" then
        if escort then escort.Members[player]=nil end return true,"Escort left."
    end
    local active=activities[player]
    if active and op~="Dodge" and op~="HeistInteract" and op~="HeistConsole" then return false,"Finish or leave your activity first." end
    local ready,reason=canAct(player,true)
    if not ready then return false,reason end
    if op=="Dodge" then
        if active and active.Mode=="Heist" then return false,"No dodge needed during a heist." end
        if (dodgeReady[player] or 0)>clock() then return false,"Dodge cooling down." end
        dodgeReady[player]=clock()+Config.Expansion.DodgeCooldown dodgeUntil[player]=clock()+Config.Expansion.DodgeWindow
        player:SetAttribute("DodgeReadyAt",dodgeReady[player])
        Remotes.VFX:FireAllClients("Dodge",{UserId=player.UserId,Duration=Config.Expansion.DodgeWindow})
        return true,"Dodge window active."
    elseif op=="SelectCosmetic" then
        return Data.SelectCosmetic(player,payload)
    elseif op=="Decor" then
        return Tycoon.ApplyDecor(player,payload)
    elseif op=="Specialize" then
        if not Config.Specializations[payload.Id] then return false,"Choose a valid specialization." end
        if profile.Rebirths<1 then return false,"Specializations unlock after your first rebirth." end
        return Data.Transact(player,"Specialize",function(p) p.Specialization=payload.Id return true,"Specialization selected." end)
    elseif op=="BuyInsurance" then
        return Data.Transact(player,"Insurance",function(p)
            if p.InsuranceCharges>=1 then return false,"You already have insurance." end
            if p.Coins<Config.Expansion.InsuranceCost then return false,"Not enough BitCash." end
            p.Coins-=Config.Expansion.InsuranceCost p.InsuranceCharges=1
            return true,"Next city hit protects 25% of RAM at risk."
        end)
    elseif op=="Favorite" or op=="Salvage" or op=="UpgradeDrone" then
        if not validUid(payload.Uid) then return false,"Choose an owned drone." end
        return Data.Transact(player,op,function(p)
            local drone=ownedDrone(p,payload.Uid)
            if not drone then return false,"That drone is no longer owned." end
            if op=="Favorite" then p.DroneFavorites[payload.Uid]=not p.DroneFavorites[payload.Uid] or nil return true,"Favorite updated." end
            if op=="UpgradeDrone" then
                local level=p.DroneLevels[payload.Uid] or 0
                if level>=Config.Expansion.DroneMaxLevel then return false,"Drone is fully upgraded." end
                local cost=Config.Expansion.DroneUpgradeBase*(level+1)
                if p.Materials<cost then return false,"Need "..cost.." salvage materials." end
                p.Materials-=cost p.DroneLevels[payload.Uid]=level+1 return true,"Drone upgraded."
            end
            if p.DroneFavorites[payload.Uid] or table.find(p.EquippedDrones,payload.Uid) then return false,"Unequip and unfavorite before salvaging." end
            local count=0 for _,entry in ipairs(p.OwnedDrones) do if entry.Id==drone.Id then count+=1 end end
            if count<2 then return false,"Only duplicate drones can be salvaged." end
            local definition=Config.GetDrone(drone.Id)
            for index,entry in ipairs(p.OwnedDrones) do if entry.Uid==payload.Uid then table.remove(p.OwnedDrones,index) break end end
            p.Materials+=Config.Expansion.SalvageYield[definition.Rarity]
            p.DroneLevels[payload.Uid]=nil
            for _,list in ipairs(p.DroneLoadouts) do for i=#list,1,-1 do if list[i]==payload.Uid then table.remove(list,i) end end end
            return true,"Duplicate salvaged."
        end)
    elseif op=="SaveLoadout" or op=="EquipLoadout" then
        if not finite(payload.Slot) or payload.Slot%1~=0 or payload.Slot<1 or payload.Slot>3 then return false,"Choose loadout 1–3." end
        return Data.Transact(player,op,function(p)
            if op=="SaveLoadout" then p.DroneLoadouts[payload.Slot]=table.clone(p.EquippedDrones)
            else
                local list=p.DroneLoadouts[payload.Slot]
                if #list==0 then return false,"Save some equipped drones into this loadout first." end
                p.EquippedDrones=table.clone(list)
            end
            return true,"Loadout updated."
        end)
    elseif op=="ClaimStory" then
        return Data.Transact(player,"Story",function(p)
            local entry=Config.StoryContracts[p.Contracts.Story]
            if not entry or p.Contracts.Progress<entry.Target then return false,"Complete the current story objective first." end
            if p.Coins>Config.MaxCoins-entry.Reward then return false,"Your BitCash balance is full." end
            p.Coins+=entry.Reward p.LifetimeEarned=math.min(Config.MaxCoins,p.LifetimeEarned+entry.Reward)
            p.Contracts.Story+=1 p.Contracts.Progress=0 return true,"Story reward claimed."
        end)
    elseif op=="ChooseContract" then
        if payload.Id~="Hack" and payload.Id~="Upload" then return false,"Choose Hack or Upload." end
        return Data.Transact(player,"ContractChoice",function(p)
            if p.Contracts.Choice==payload.Id then return true,"Contract already selected." end
            p.Contracts.Choice=payload.Id p.Contracts.ChoiceProgress=0 return true,"New route selected; route progress restarted."
        end)
    elseif op=="ClaimChoice" then
        return Data.Transact(player,"ContractReward",function(p)
            if p.Contracts.ChoiceProgress<Config.Expansion.ChoiceTarget[p.Contracts.Choice] then return false,"Complete your chosen contract first." end
            if p.Coins>Config.MaxCoins-Config.Expansion.ChoiceReward then return false,"Your BitCash balance is full." end
            p.Coins+=Config.Expansion.ChoiceReward p.LifetimeEarned=math.min(Config.MaxCoins,p.LifetimeEarned+Config.Expansion.ChoiceReward)
            p.Contracts.ChoiceProgress=0 p.Contracts.ChoiceCycle+=1 return true,"Contract paid. A fresh contract is ready."
        end)
    elseif op=="JoinHeist" then
        local eligible,message=eligibleActivity(player) if not eligible then return false,message end
        if heist.Phase=="Running" then return false,"A heist is already underway." end
        if heist.Members[player] then return true,"Already in the crew." end
        if memberCount(heist.Members)>=4 then return false,"The crew is full." end
        local taken={} for _,member in pairs(heist.Members) do taken[member.Role]=true end
        local role="Breacher" for _,candidate in ipairs(Config.Expansion.HeistRoles) do if not taken[candidate] then role=candidate break end end
        heist.Phase="Lobby" heist.Members[player]={Role=role,Ready=false,Contribution=0,Last=0}
        for i=#arenaQueue,1,-1 do if arenaQueue[i]==player then table.remove(arenaQueue,i) end end
        return true,"Crew joined as "..(Config.Heist.RoleNames[role] or role)..". Choose a role, then Ready."
    elseif op=="HeistRole" or op=="ReadyHeist" then
        local member=heist.Members[player]
        if heist.Phase~="Lobby" or not member then return false,"Join a heist lobby first." end
        if op=="ReadyHeist" then member.Ready=not member.Ready return true,member.Ready and "Ready!" or "Not ready." end
        local mappedRole = Config.Heist.LegacyRoleMap[payload.Id] or payload.Id
        if not table.find(Config.Expansion.HeistRoles,mappedRole) then return false,"Choose a crew role." end
        for other,entry in pairs(heist.Members) do if other~=player and entry.Role==mappedRole then return false,"That role is taken." end end
        member.Role=mappedRole member.Ready=false return true,"Role selected: "..(Config.Heist.RoleNames[mappedRole] or mappedRole).."."
    elseif op=="HeistDifficulty" then
        if heist.Phase~="Lobby" or not heist.Members[player] then return false,"Join the heist lobby first." end
        local diff = Config.Heist.Difficulties[payload.Id]
        if not diff then return false,"Choose Standard or HighSecurity." end
        for m in pairs(heist.Members) do
            local mp = Data.Get(m)
            if not mp or mp.Rebirths < diff.RequiredRebirths then
                return false,"All crew members need at least "..diff.RequiredRebirths.." rebirths for "..diff.Name.."."
            end
        end
        V3.HeistDifficulty = diff.Id
        for _, entry in pairs(heist.Members) do entry.Ready = false end
        return true,"Heist difficulty set to "..diff.Name.."."
    elseif op=="StartHeist" then
        if heist.Phase~="Lobby" or not heist.Members[player] or memberCount(heist.Members)<2 then return false,"A heist needs 2-4 players." end
        if not station("Entry") or not station("Vault") or not station("Extract") then return false,"Heist stations unavailable." end
        local diff = Config.Heist.Difficulties[V3.HeistDifficulty] or Config.Heist.Difficulties.Standard
        for member,entry in pairs(heist.Members) do
            local mp = eligibleActivity(member)
            if not entry.Ready or not mp or mp.Rebirths < diff.RequiredRebirths then
                return false,"Every crew member must be ready with empty RAM in Downtown and meet rebirth requirements."
            end
        end
        heist.Phase="Running" heist.Stage="Vault" heist.Progress=0 heist.Required=12
        heist.EndsAt=clock()+Config.Expansion.HeistDuration heist.Token=HttpService:GenerateGUID(false)
        V3.HeistAlarm=0 V3.HeistDisabled={Laser=0,Turret=0} V3.HeistConsoleReady={} V3.HeistHitCooldown={} V3.HeistPatrolsRevealed=false
        local i=0
        for member in pairs(heist.Members) do
            i+=1 enterActivity(member,"Heist") moveTo(member,station("Entry"),(i-2)*4)
            if Data.Get(member).Specialization=="Support" then heist.EndsAt+=10 end
        end
        return true,"Reach the vault, bypass security hazards, and extract together!"
    elseif op=="HeistConsole" then
        local member = heist.Members[player]
        if heist.Phase~="Running" or not member or not active or active.Mode~="Heist" then return false,"No active heist." end
        if member.Role~="TechSpecialist" then return false,"Only the Tech Specialist can override security consoles." end
        local kind = payload.Id=="Turret" and "Turret" or payload.Id=="Laser" and "Laser" or nil
        if not kind then return false,"Choose Laser or Turret console." end
        local consoleName = kind=="Laser" and "LaserConsole" or "TurretConsole"
        if not nearby(player, consoleName, 14) then return false,"Move closer to the "..kind.." override console." end
        local now = clock()
        if (V3.HeistConsoleReady[player] or 0) > now then
            return false,"Override tool recharging: "..math.ceil(V3.HeistConsoleReady[player]-now).."s."
        end
        V3.HeistConsoleReady[player] = now + Config.Heist.ConsoleCooldown
        V3.HeistDisabled[kind] = now + Config.Heist.ConsoleDisable
        member.Contribution += 1
        Remotes.VFX:FireAllClients("ConsoleBypass", {UserId = player.UserId, Kind = kind, Duration = Config.Heist.ConsoleDisable})
        for crewMember in pairs(heist.Members) do
            notify(crewMember, kind.." security disabled for "..Config.Heist.ConsoleDisable.."s by Tech Specialist!", "success")
        end
        return true, kind.." security disabled for "..Config.Heist.ConsoleDisable.."s."
    elseif op=="HeistInteract" then
        local member=heist.Members[player]
        if heist.Phase~="Running" or not member or not active or active.Mode~="Heist" then return false,"No active heist." end
        if not nearby(player,heist.Stage,20) then return false,"Move to the "..heist.Stage.." terminal." end
        if clock()<member.Last+1.5 then return false,"Terminal processing. Wait a moment." end
        member.Last=clock() member.Contribution+=1
        local power = member.Role=="Breacher" and Config.Heist.BreacherSpeed or 1
        heist.Progress+=power
        if heist.Progress>=heist.Required then
            if heist.Stage=="Vault" then
                heist.Stage="Extract" heist.Progress=0 heist.Required=8
                local hasLookout = false
                for _, entry in pairs(heist.Members) do if entry.Role == "Lookout" then hasLookout = true break end end
                if hasLookout then
                    heist.EndsAt += Config.Heist.LookoutExtend
                    V3.HeistPatrolsRevealed = true
                    for crewMember in pairs(heist.Members) do
                        notify(crewMember, "Lookout extended extraction +"..Config.Heist.LookoutExtend.."s and revealed patrol paths!", "info")
                    end
                end
            else
                for other,entry in pairs(heist.Members) do if entry.Contribution<1 or not nearby(other,"Extract",25) then return true,"Bring the full crew to extraction; everyone must contribute." end end
                endHeist(true,"Heist complete! Crew payment received.")
            end
        end
        return true,"Terminal progress recorded."
    elseif op=="Fuse" then
        local nextRarity = Config.FusionNextRarity(payload.Rarity)
        if not nextRarity then return false,"This rarity is already at Cyber-Apex maximum." end
        local candidates = {}
        for _, d in ipairs(Config.Drones) do if d.Rarity == nextRarity then table.insert(candidates, d) end end
        if #candidates == 0 then return false,"No target drones available for fusion." end
        local chosen = candidates[random:NextInteger(1, #candidates)]
        local newUid = HttpService:GenerateGUID(false)
        local sourceIds = {}
        local refund = 0
        local ok, msg = Data.Transact(player, "DroneFusion", function(draft)
            local picked, err = Config.SelectFusionCandidates(draft, payload.Rarity)
            if not picked then return false, err end
            local removeSet = {}
            local levels = {}
            for _, uid in ipairs(picked) do
                removeSet[uid] = true
                table.insert(levels, (draft.DroneLevels or {})[uid] or 0)
            end
            for i = #draft.OwnedDrones, 1, -1 do
                local entry = draft.OwnedDrones[i]
                if removeSet[entry.Uid] then
                    table.insert(sourceIds, entry.Id)
                    table.remove(draft.OwnedDrones, i)
                end
            end
            for uid in pairs(removeSet) do
                draft.DroneLevels[uid] = nil
                draft.DroneFavorites[uid] = nil
                for _, list in ipairs(draft.DroneLoadouts) do
                    for i = #list, 1, -1 do if list[i] == uid then table.remove(list, i) end end
                end
            end
            refund = Config.FusionRefund(levels)
            draft.Materials = math.min(1e9, (draft.Materials or 0) + refund)
            table.insert(draft.OwnedDrones, {Uid = newUid, Id = chosen.Id})
            draft.Fusion.Count = (draft.Fusion.Count or 0) + 1
            draft.Fusion.Last = chosen.Id
            draft.Stats.Fusions = (draft.Stats.Fusions or 0) + 1
            return true, "Fused 3 " .. payload.Rarity .. " drones into " .. nextRarity .. " " .. chosen.Name .. "!"
        end)
        if not ok then return false, msg end
        Remotes.VFX:FireAllClients("Fusion", {UserId = player.UserId, Sources = sourceIds, ResultId = chosen.Id, Rarity = nextRarity})
        V3.CheckAchievements(player)
        return true, msg, {Uid = newUid, Id = chosen.Id, Name = chosen.Name, Rarity = nextRarity, Refund = refund}
    elseif op=="ClaimDaily" then
        local idx = payload.Index
        if not finite(idx) or idx % 1 ~= 0 or idx < 1 or idx > 3 then return false,"Invalid daily mission." end
        local day = Config.GetDayKey(os.time())
        local quests = Config.GetDailyQuests(day)
        local q = quests[idx]
        if not q then return false,"Mission unavailable." end
        local ok, msg = Data.Transact(player, "DailyQuest", function(draft)
            draft.Daily = Config.RollDaily(draft.Daily, day)
            if draft.Daily.Claimed[idx] then return false,"Already claimed today." end
            if (draft.Daily.Progress[idx] or 0) < q.Target then return false,"Complete this mission before claiming." end
            draft.Daily.Claimed[idx] = true
            draft.Coins = math.min(Config.MaxCoins, draft.Coins + q.Reward)
            draft.LifetimeEarned = math.min(Config.MaxCoins, draft.LifetimeEarned + q.Reward)
            draft.Materials = math.min(1e9, (draft.Materials or 0) + q.Materials)
            draft.Stats.DailyClaims = (draft.Stats.DailyClaims or 0) + 1
            return true, "Daily mission claimed! +" .. Config.FormatNumber(q.Reward) .. " BitCash, +" .. q.Materials .. " Mat."
        end)
        if ok then V3.CheckAchievements(player) end
        return ok, msg
    elseif op=="ClaimStreak" then
        local today = Config.GetDayKey(os.time())
        local bonusDrone = nil
        local ok, msg = Data.Transact(player, "LoginStreak", function(draft)
            local nextStreak, already = Config.NextLoginStreak(draft.Login.LastDay, draft.Login.Streak, today)
            if already then return false,"Daily login reward already claimed today." end
            local rewardDef = Config.LoginRewards[nextStreak] or Config.LoginRewards[1]
            draft.Login.LastDay = today
            draft.Login.Streak = nextStreak
            draft.Login.Best = math.max(draft.Login.Best or 0, nextStreak)
            draft.Coins = math.min(Config.MaxCoins, draft.Coins + rewardDef.Coins)
            draft.LifetimeEarned = math.min(Config.MaxCoins, draft.LifetimeEarned + rewardDef.Coins)
            draft.Materials = math.min(1e9, (draft.Materials or 0) + rewardDef.Materials)
            if rewardDef.Capsule and #draft.OwnedDrones < Config.MaxDroneInventory then
                local bestCapsule = Config.Capsules[1]
                for _, cap in ipairs(Config.Capsules) do
                    if draft.Rebirths >= cap.RequiredRebirths then bestCapsule = cap end
                end
                local rolled = rollDrone(bestCapsule)
                if rolled then
                    local uid = HttpService:GenerateGUID(false)
                    table.insert(draft.OwnedDrones, {Uid = uid, Id = rolled.Id})
                    bonusDrone = {Uid = uid, Id = rolled.Id, Name = rolled.Name, Rarity = rolled.Rarity, CapsuleId = bestCapsule.Id}
                end
            end
            return true, "Day " .. nextStreak .. " streak claimed! +" .. Config.FormatNumber(rewardDef.Coins) .. " BitCash."
        end)
        if ok then
            if bonusDrone then
                Remotes.VFX:FireAllClients("Capsule", {UserId = player.UserId, DroneId = bonusDrone.Id, CapsuleId = bonusDrone.CapsuleId})
            end
            V3.CheckAchievements(player)
        end
        return ok, msg, bonusDrone
    elseif op=="SelectTitle" then
        if type(payload.Id) ~= "string" then return false,"Choose a valid title." end
        return Data.Transact(player, "SelectTitle", function(draft)
            if payload.Id == "" then
                draft.SelectedTitle = ""
                return true,"Title cleared."
            end
            if not draft.Titles[payload.Id] then return false,"Unlock this achievement title first." end
            draft.SelectedTitle = payload.Id
            return true,"Title equipped: " .. Config.GetTitleName(payload.Id)
        end)
    elseif op=="VendorBuy" then
        if type(payload.DealId) ~= "string" then return false,"Choose a vendor deal." end
        if not V3.NearVendor(player, profile.World) then return false,"Stand beside a Black-Market Vendor kiosk to buy." end
        local slot = math.floor(clock() / 600)
        local deals = Config.GetVendorDeals(profile.World, slot)
        local targetDeal = nil
        for _, d in ipairs(deals) do if d.Id == payload.DealId then targetDeal = d break end end
        if not targetDeal then return false,"Deal expired or unavailable." end
        return Data.Transact(player, "VendorBuy", function(draft)
            if draft.VendorPurchases.Slot ~= slot then
                draft.VendorPurchases = {Slot = slot, Bought = {}}
            end
            if draft.VendorPurchases.Bought[targetDeal.Id] then
                return false,"Already purchased this deal in the current rotation."
            end
            if targetDeal.Kind == "StealthChip" and (draft.StealthChips or 0) >= Config.StealthChip.Max then
                return false,"Stealth Chips full (max " .. Config.StealthChip.Max .. ")."
            end
            if targetDeal.CoinsCost > 0 then
                if draft.Coins < targetDeal.CoinsCost then return false,"Need " .. Config.FormatNumber(targetDeal.CoinsCost) .. " BitCash." end
                draft.Coins -= targetDeal.CoinsCost
            elseif targetDeal.MaterialsCost > 0 then
                if (draft.Materials or 0) < targetDeal.MaterialsCost then return false,"Need " .. targetDeal.MaterialsCost .. " Salvage Materials." end
                draft.Materials -= targetDeal.MaterialsCost
            end
            draft.VendorPurchases.Bought[targetDeal.Id] = true
            if targetDeal.Kind == "Stim" then
                draft.StimUntil = math.max(os.time(), draft.StimUntil or 0) + (targetDeal.Duration or 180)
                return true,"QTE Speed Stim active (+30% speed for 3 min)!"
            elseif targetDeal.Kind == "StealthChip" then
                draft.StealthChips = math.min(Config.StealthChip.Max, (draft.StealthChips or 0) + (targetDeal.Amount or 1))
                return true,"Stealth Chip added to Slot 4!"
            else
                draft.Materials = math.min(1e9, (draft.Materials or 0) + (targetDeal.Amount or 25))
                return true,"+" .. tostring(targetDeal.Amount or 25) .. " Salvage Materials purchased!"
            end
        end)
    elseif op=="Overclock" then
        return Tycoon.Overclock(player, payload.Pay == true)
    elseif op=="ReorderSkills" then
        return Data.Transact(player, "ReorderSkills", function(draft)
            local list = draft.SkillLoadout
            if type(list) == "table" and #list == 3 then
                draft.SkillLoadout = {list[2], list[3], list[1]}
            end
            return true,"Skill loadout rotated."
        end)
    elseif op=="QueueArena" then
        local eligible,message=eligibleActivity(player) if not eligible then return false,message end
        if heist.Members[player] then return false,"Leave the heist lobby first." end
        if not table.find(arenaQueue,player) then table.insert(arenaQueue,player) end
        startArena() return true,"Arena queue joined. Two players start a fair match."
    elseif op=="JoinEscort" then
        local eligible,message=eligibleActivity(player) if not eligible then return false,message end
        if not nearby(player,"EscortStart",30) and not (escort and escort.Model and nearby(player,"EscortCargo",30)) then return false,"Meet the courier at Escort Start or its current position." end
        if not escort then
            local start,finish=station("EscortStart"),station("EscortEnd")
            if not start or not finish then return false,"Escort route unavailable." end
            local cargo=Instance.new("Part") cargo.Name="EscortCargo" cargo.Size=Vector3.new(5,3,4) cargo.Anchored=true cargo.CanCollide=false cargo.CanQuery=false cargo.CanTouch=false cargo.Material=Enum.Material.Neon cargo.Color=Config.Factions[profile.Faction].Color cargo.CFrame=start.CFrame+Vector3.new(0,3,0) cargo.Parent=World.Activities
            escort={Members={},Faction=profile.Faction,Progress=0,EndsAt=clock()+Config.Expansion.EscortDuration,Start=start.Position,Finish=finish.Position,Model=cargo,Intercept=0}
        end
        if escort.Faction~=profile.Faction then return false,"This is a rival courier. Stay near it to intercept." end
        escort.Members[player]=escort.Members[player] or 0 return true,"Stay within 28 studs of the courier. Rivals can interrupt it."
    end
    return false,"Unknown activity action."
end

local function factionScores(worldId)
    if worldId and V3.Totals[worldId] then
        local off = Config.NormalizedScore(V3.Totals[worldId].Offensive, memberCount(V3.Contributors[worldId].Offensive))
        local def = Config.NormalizedScore(V3.Totals[worldId].Defensive, memberCount(V3.Contributors[worldId].Defensive))
        local owner = Config.ResolveDistrictOwner(V3.Owner[worldId], off, def)
        V3.Owner[worldId] = owner
        return {Offensive=off, Defensive=def, Owner=owner}
    end
    local scores={Offensive=0,Defensive=0,Owner="Neutral"}
    for _,faction in ipairs({"Offensive","Defensive"}) do
        local count=memberCount(factionContributors[faction])
        scores[faction]=count>0 and factionTotals[faction]/count or 0
    end
    if scores.Offensive>scores.Defensive then scores.Owner="Offensive" elseif scores.Defensive>scores.Offensive then scores.Owner="Defensive" end
    return scores
end

function City.ExpansionSnapshot(player)
    local p=Data.Get(player) if not p then return nil end
    local saved=Data.Snapshot(player)
    local now = clock()
    local members={}
    for who,member in pairs(heist.Members) do table.insert(members,{UserId=who.UserId,Name=who.DisplayName or who.Name,Role=member.Role,RoleName=Config.Heist.RoleNames[member.Role] or member.Role,Ready=member.Ready}) end
    table.sort(members,function(a,b) return a.UserId<b.UserId end)
    local target=heist.Phase=="Running" and station(heist.Stage) or station("Entry")
    local arena={Queued=table.find(arenaQueue,player)~=nil,Active=false,EndsAt=0,Score=0,OpponentScore=0,Opponent="",QueueCount=#arenaQueue}
    if arenaMatch and arenaMatch.Scores[player]~=nil then
        local other=arenaMatch.Players[1]==player and arenaMatch.Players[2] or arenaMatch.Players[1]
        arena={Queued=false,Active=true,EndsAt=arenaMatch.EndsAt,Score=arenaMatch.Scores[player],OpponentScore=arenaMatch.Scores[other],Opponent=other.Name,OpponentUserId=other.UserId,QueueCount=#arenaQueue}
    end
    local districts = {}
    for w = 1, #Config.Worlds do
        local ds = factionScores(w)
        districts[w] = {WorldId = w, Name = Config.Worlds[w].Name, Offensive = ds.Offensive, Defensive = ds.Defensive, Owner = ds.Owner}
    end
    local day = Config.GetDayKey(os.time())
    local rolledDaily = Config.RollDaily(p.Daily, day)
    local dailyQuests = Config.GetDailyQuests(day)
    local dailyList = {}
    for i, q in ipairs(dailyQuests) do
        table.insert(dailyList, {
            Index = i, Id = q.Id, Name = q.Name, Description = q.Description,
            Target = q.Target, Progress = rolledDaily.Progress[i] or 0,
            Claimed = rolledDaily.Claimed[i] == true, Reward = q.Reward, Materials = q.Materials,
        })
    end
    local readyTable = V3.SkillReady[player] or {}
    local skillsSnap = {}
    for slot = 1, 4 do
        local def = Config.GetSkill(p.Faction, slot, p.SkillLoadout)
        if def then
            table.insert(skillsSnap, {
                Slot = slot, Id = def.Id, Name = def.Name, Cooldown = def.Cooldown,
                ReadyAt = readyTable[slot] or 0, Description = def.Description or "",
            })
        end
    end
    local vSlot = math.floor(now / 600)
    local vendorBought = (p.VendorPurchases and p.VendorPurchases.Slot == vSlot and p.VendorPurchases.Bought) and table.clone(p.VendorPurchases.Bought) or {}
    local ocIncome = Tycoon and Tycoon.GetIncome and Tycoon.GetIncome(player) or 0
    local ocCost = math.max(Config.Overclock.MinSkipCost, math.ceil(ocIncome * Config.Overclock.SkipSeconds))
    local nextStreak, streakClaimed = Config.NextLoginStreak(p.Login.LastDay, p.Login.Streak, day)
    return {Mode=activities[player] and activities[player].Mode or "City",Specialization=p.Specialization,Materials=p.Materials,
        DroneFavorites=table.clone(p.DroneFavorites),DroneLevels=table.clone(p.DroneLevels),DroneLoadouts={table.clone(p.DroneLoadouts[1]),table.clone(p.DroneLoadouts[2]),table.clone(p.DroneLoadouts[3])},
        CapsulePity=table.clone(p.CapsulePity),Contracts=table.clone(p.Contracts),InsuranceCharges=p.InsuranceCharges,
        History=saved.EconomyHistory,Stats=table.clone(p.Stats),Decor=saved.Decor,
        Heist={Phase=heist.Phase,Members=members,EndsAt=heist.EndsAt or 0,Stage=heist.Stage,Progress=heist.Progress,Required=heist.Required,Target=target and target.Position,Label=heist.Stage,
            Difficulty=V3.HeistDifficulty,Alarm=V3.HeistAlarm,DisabledUntil=table.clone(V3.HeistDisabled),PatrolsRevealed=V3.HeistPatrolsRevealed,ConsoleReadyAt=V3.HeistConsoleReady[player] or 0},
        Arena=arena,
        Event={Kind=cityEvent.Kind,EndsAt=cityEvent.EndsAt,Progress=cityEvent.Progress,Target=cityEvent.Target,Description=cityEvent.Kind=="Blackout" and "Restore power: connect Power Boxes or Towers." or cityEvent.Kind=="FirewallSiege" and "Repel the siege: connect Cameras, Telecoms or Banks." or cityEvent.Kind=="SignalRush" and "Hack devices together for a city bonus." or cityEvent.Kind=="NetworkRecovery" and "Restore the network by uploading data." or "The next city event starts soon."},
        Escort={Active=escort~=nil,Joined=escort and escort.Members[player]~=nil or false,Position=escort and escort.Model.Position or station("EscortStart") and station("EscortStart").Position,Progress=escort and escort.Progress or 0,Faction=escort and escort.Faction or "",EndsAt=escort and escort.EndsAt or 0},
        FactionScores=districts[p.World or 1] or factionScores(),
        Districts=districts,
        Daily={Day=day, Quests=dailyList},
        Login={Streak=p.Login.Streak, Best=p.Login.Best, NextStreak=nextStreak, ClaimedToday=streakClaimed},
        Achievements=table.clone(p.Achievements),
        Titles=table.clone(p.Titles),
        SelectedTitle=p.SelectedTitle,
        Fusion=table.clone(p.Fusion),
        Skills=skillsSnap,
        StealthChips=p.StealthChips or 0,
        StimUntil=p.StimUntil or 0,
        Vendor={WorldId=p.World or 1, Slot=vSlot, EndsAt=(vSlot+1)*600, Deals=Config.GetVendorDeals(p.World or 1, vSlot), Bought=vendorBought},
        Overclock={Until=p.OverclockUntil or 0, ReadyAt=p.OverclockReadyAt or 0, Cost=ocCost},
        Bounty=player:GetAttribute("HTCBounty") or 0,
        Streak=V3.Streaks[player] or 0,
        Market=Config.GetMarket(now),
        DodgeReadyAt=dodgeReady[player] or 0}
end

local function stepExpansion(dt,now)
    expansionAccumulator+=dt
    if expansionAccumulator<.25 then return end
    local elapsed=math.min(expansionAccumulator,1) expansionAccumulator=0
    for player,activity in pairs(activities) do
        local p=Data.Get(player)
        local _,root=liveCharacter(player)
        if not p or not root or player.Character~=activity.Character or p.SessionRevision~=activity.Revision or player.Parent~=Players then City.CleanupExpansion(player) end
    end
    startArena()
    if arenaMatch then
        local bounds=station("Bounds")
        for i,player in ipairs(arenaMatch.Players) do
            local _,root=liveCharacter(player)
            if root and bounds then
                local relative=bounds.CFrame:PointToObjectSpace(root.Position)
                if math.abs(relative.X)>bounds.Size.X/2 or math.abs(relative.Z)>bounds.Size.Z/2 or root.Position.Y<bounds.Position.Y-bounds.Size.Y then moveTo(player,station(i==1 and "SpawnA" or "SpawnB")) end
            end
        end
        if now>=arenaMatch.EndsAt then
            local a,b=arenaMatch.Players[1],arenaMatch.Players[2]
            local winner=arenaMatch.Scores[a]>arenaMatch.Scores[b] and a or arenaMatch.Scores[b]>arenaMatch.Scores[a] and b or nil
            endArena(winner,winner and winner.Name.." wins on points!" or "Arena draw. Play again!")
        end
    end
    if heist.Phase=="Running" then
        V3.StepHeistHazards(now)
        if now>=heist.EndsAt then endHeist(false,"Heist time expired. Regroup and try again.") end
    end
    for player, cloak in pairs(V3.Cloaks) do
        if now >= cloak.Until or player.Character ~= cloak.Character or not player.Parent then
            V3.BreakCloak(player)
        end
    end
    for owner, dome in pairs(V3.Domes) do
        if now >= dome.Until or not owner.Parent then V3.Domes[owner] = nil end
    end
    for _, player in ipairs(Players:GetPlayers()) do
        local p = Data.Get(player)
        if p then
            local worldDef = Config.GetWorld(p.World or 1) or Config.Worlds[1]
            local bounty = (not activities[player] and p.Faction) and Config.GetBounty(p.Ram, Config.GetCapacity(p), worldDef.Multiplier) or 0
            if player:GetAttribute("HTCBounty") ~= bounty then
                player:SetAttribute("HTCBounty", bounty)
            end
        end
    end
    if points then
        local scanCameras = now >= V3.CameraScanAt
        if scanCameras then V3.CameraScanAt = now + 10 end
        for _, pt in pairs(points) do
            if pt.Model.Parent then
                if pt.ObjectType == "TrafficLight" then
                    local waveUntil = pt.Model:GetAttribute("WaveUntil") or 0
                    if waveUntil > now then
                        local waveFaction = pt.Model:GetAttribute("WaveFaction")
                        for _, player in ipairs(Players:GetPlayers()) do
                            local p = Data.Get(player)
                            local _, root = liveCharacter(player)
                            if p and p.Faction and root and p.World == pt.WorldId and not activities[player] and (root.Position - pt.Part.Position).Magnitude <= 30 then
                                V3.TrafficMod[player] = {Until = now + 0.6, Mult = p.Faction == waveFaction and 1.15 or 0.85}
                            end
                        end
                    end
                elseif scanCameras and pt.ObjectType == "Camera" then
                    local st = pt.Model:GetAttribute("State")
                    local camFaction = st == "HACKED" and "Offensive" or st == "PROTECTED" and "Defensive" or nil
                    if camFaction then
                        for _, player in ipairs(Players:GetPlayers()) do
                            local p = Data.Get(player)
                            local _, root = liveCharacter(player)
                            if p and p.Faction and p.Faction ~= camFaction and root and p.World == pt.WorldId and not activities[player] and (root.Position - pt.Part.Position).Magnitude <= 60 then
                                local revUntil = math.max(V3.RevealedUntil[player] or 0, now + 4)
                                V3.RevealedUntil[player] = revUntil
                                player:SetAttribute("HTCRevealedUntil", revUntil)
                            end
                        end
                    end
                end
            end
        end
    end
    if escort then
        local run=escort local allies=0 local rivals={}
        for _,player in ipairs(Players:GetPlayers()) do
            local p=Data.Get(player) local _,root=liveCharacter(player)
            if p and root and not activities[player] and p.World==1 and (root.Position-run.Model.Position).Magnitude<=28 then
                if p.Faction==run.Faction and run.Members[player]~=nil then allies+=1 run.Members[player]+=elapsed
                elseif p.Faction and p.Faction~=run.Faction then table.insert(rivals,player) end
            end
        end
        if #rivals>0 then run.Intercept+=elapsed else run.Intercept=math.max(0,run.Intercept-elapsed) end
        if run.Intercept>=8 then
            for _,rival in ipairs(rivals) do reward(rival,math.floor(Config.Expansion.EscortReward/2),"Intercept") end
            endEscort(false,"Courier intercepted by the rival faction.")
        elseif allies>0 and #rivals==0 then
            run.Progress=math.min(1,run.Progress+elapsed/35)
            run.Model.CFrame=CFrame.new(run.Start:Lerp(run.Finish,run.Progress)+Vector3.new(0,3,0))
        end
        if escort and escort.Model then
            V3.MirrorDynamic("Dynamic_Courier", {Active = true, Position = escort.Model.Position, Label = "Data Courier (" .. math.floor(escort.Progress * 100) .. "%)"})
        else
            V3.MirrorDynamic("Dynamic_Courier", {Active = false})
        end
        if escort and run.Progress>=1 then endEscort(true,"Courier delivered! Escort payment received.")
        elseif escort and now>=run.EndsAt then endEscort(false,"Courier delivery timed out.") end
    else
        V3.MirrorDynamic("Dynamic_Courier", {Active = false})
    end
    if cityEvent.Kind=="Quiet" and now>=cityEvent.EndsAt then
        eventSerial+=1
        local kinds={"Blackout","NetworkRecovery","FirewallSiege","SignalRush"}
        local kind=kinds[(eventSerial-1)%#kinds+1]
        cityEvent={Kind=kind,EndsAt=now+Config.Expansion.EventDuration,Progress=0,
            Target=kind=="NetworkRecovery" and math.max(150,#Players:GetPlayers()*100) or math.max(4,#Players:GetPlayers()*2),Contributions={}}
        factionTotals={Offensive=0,Defensive=0} factionContributors={Offensive={},Defensive={}}
        for w = 1, #Config.Worlds do
            V3.Totals[w] = {Offensive=0,Defensive=0}
            V3.Contributors[w] = {Offensive={},Defensive={}}
        end
    elseif cityEvent.Kind~="Quiet" and (now>=cityEvent.EndsAt or cityEvent.Progress>=cityEvent.Target) then
        local event=cityEvent
        cityEvent={Kind="Quiet",EndsAt=now+Config.Expansion.EventInterval,Progress=0,Target=0,Contributions={}}
        if event.Progress>=event.Target then
            for player,contribution in pairs(event.Contributions) do if contribution>0 and Data.Get(player) then reward(player,250,"CityEvent") notify(player,"City event complete! +250 BitCash","success") end end
        end
    end
    V3.MirrorDynamic("Dynamic_Event", {Active = cityEvent.Kind ~= "Quiet", Label = cityEvent.Kind ~= "Quiet" and ("Event: " .. cityEvent.Kind) or "City Event"})
    for worldId=1,#Config.Worlds do
        local ds = factionScores(worldId)
        World:SetAttribute("ContestOwner"..worldId, ds.Owner)
        World:SetAttribute("ContestOwner_"..worldId, ds.Owner)
        World:SetAttribute("ContestScore"..worldId.."Offensive", ds.Offensive)
        World:SetAttribute("ContestScore"..worldId.."Defensive", ds.Defensive)
    end
    workspace:SetAttribute("HTCEventKind",cityEvent.Kind)
    expansionPushTime+=elapsed
    if expansionPushTime>=1 then
        expansionPushTime=0
        local eventChanged=cityEvent.Kind~=lastEventKind or cityEvent.Progress~=lastEventProgress
        lastEventKind=cityEvent.Kind lastEventProgress=cityEvent.Progress
        for _,player in ipairs(Players:GetPlayers()) do
            if eventChanged or activities[player] or heist.Members[player] or table.find(arenaQueue,player) or escort and escort.Members[player] then Data.Touch(player) end
        end
    end
end

function City.Init(data, tycoon, remotes)
    if initialized then
        return
    end
    initialized = true
    Data = data
    Tycoon = tycoon
    Remotes = remotes
    World = workspace:WaitForChild("HackTheCity")
    cityEvent.EndsAt=clock()+30
    for _,name in ipairs({"Vault","Extract","EscortStart","LaserConsole","TurretConsole"}) do
        local part=station(name)
        if part then
            local op = name=="EscortStart" and "JoinEscort" or (name=="LaserConsole" or name=="TurretConsole") and "HeistConsole" or "HeistInteract"
            local payloadId = name=="LaserConsole" and "Laser" or name=="TurretConsole" and "Turret" or nil
            local actionText = name=="EscortStart" and "Escort" or payloadId and ("Override " .. payloadId) or "Work terminal"
            makePrompt(part,"Expansion"..name,name,actionText,function(player)
                local ok,message=City.ExpansionAction(player,{Op=op,Id=payloadId})
                notify(player,message,ok and "success" or "error")
            end)
        end
    end
    for _, model in ipairs(World.Hackables:GetDescendants()) do
        bindHackable(model)
    end
    for _, model in ipairs(World.Portals:GetDescendants()) do
        bindPortal(model)
    end
    for _, model in ipairs(World.Capsules:GetDescendants()) do
        bindCapsule(model)
    end
    local vendorFolder = World:FindFirstChild("Vendors")
    if vendorFolder then
        for _, model in ipairs(vendorFolder:GetChildren()) do
            bindVendor(model)
        end
        vendorFolder.ChildAdded:Connect(bindVendor)
    end
    for _, model in ipairs(World:GetDescendants()) do
        bindPublicUpload(model)
    end
    World.Hackables.DescendantAdded:Connect(bindHackable)
    World.Portals.DescendantAdded:Connect(bindPortal)
    World.Capsules.DescendantAdded:Connect(bindCapsule)
    World.DescendantAdded:Connect(bindPublicUpload)
    Players.PlayerAdded:Connect(bindPlayer)
    for _, player in ipairs(Players:GetPlayers()) do
        bindPlayer(player)
    end
    Players.PlayerRemoving:Connect(function(player)
        City.Cleanup(player)
        if characterConnections[player] then
            characterConnections[player]:Disconnect()
            characterConnections[player] = nil
        end
        if deathConnections[player] then
            deathConnections[player]:Disconnect()
            deathConnections[player] = nil
        end
    end)
    local displayTime = 0
    RunService.Heartbeat:Connect(function(dt)
        tickAccumulator += dt
        if tickAccumulator < 0.05 then
            return
        end
        local elapsed = tickAccumulator
        tickAccumulator = 0
        local now = clock()
        stepSessions(now)
        stepStuns(now)
        stepExpansion(elapsed,now)
        displayTime += elapsed
        if displayTime >= 1 then
            displayTime = 0
            for model, point in pairs(points) do
                if not model.Parent then
                    if point.LockedBy then
                        finishSession(point.LockedBy, false, "This network went offline.")
                    end
                    points[model] = nil
                else
                    refreshPoint(point, now)
                end
            end
        end
    end)
end

return City
