-- Pure checks: execute this chunk with a table containing the source-extracted
-- Config, Lift, Purchase, and Terminal helpers. With no arguments, inject this
-- as a temporary normal Script in Studio Play to inspect real generated parts.
-- Never publish this diagnostic Script. It restores the session profile.
local context = ...
local assertions = 0
local function check(condition, message)
    assert(condition, "[HTC TYCOON VISUAL] " .. message)
    assertions += 1
end

if type(context) == "table" then
    local Config = context.Config
    for rebirths = 0, 20 do
        local count = Config.GetFloorCount(rebirths)
        local destinations = count == 4 and 5 or count
        for floor = 1, destinations do
            local title, action, target = context.Lift(rebirths, floor)
            check(string.find(title, "LIFT", 1, true) ~= nil, "lift identifies itself")
            if floor < destinations then
                check(target == floor + 1 and type(action) == "string", "open lift has the next actual floor")
                check(not string.find(title, "LOCKED", 1, true), "unlocked floor cannot claim locked")
            elseif floor == 5 then
                check(target == nil and action == nil and string.find(title, "ROOFTOP", 1, true), "rooftop has no imaginary sixth floor")
            else
                local required = Config.Floors[floor + 1].RequiredRebirths
                check(target == nil and action == nil, "locked lift has no active up action")
                check(string.find(title, rebirths .. " / " .. required, 1, true) ~= nil, "locked lift displays exact rebirth progress")
                check(string.find(title, "LOCKED", 1, true) ~= nil, "lock is conveyed in text")
            end
        end
    end
    for _, button in ipairs(Config.TycoonButtons) do
        for _, coins in ipairs({ 0, button.Cost - 0.1, button.Cost, button.Cost + 1 }) do
            local title, action, affordable = context.Purchase(button, coins)
            check(affordable == (coins >= button.Cost), "purchase status matches exact affordability boundary")
            check(string.find(title, button.Name, 1, true) ~= nil, "purchase identifies the actual upgrade")
            check(string.find(title, Config.FormatNumber(button.Cost) .. " BitCash", 1, true) ~= nil, "full price remains visible")
            if affordable then
                check(action == "Build" and string.find(title, "READY TO BUILD", 1, true), "affordable action is build")
            else
                local missing = Config.FormatNumber(math.ceil(button.Cost - coins))
                check(action == "Need " .. missing .. " more", "shortfall rounds up, never zero before affordability")
            end
        end
    end
    -- Exhaust every legal purchase subset on each ten-upgrade floor. The
    -- compact bay has two clear slots; no reachable state needs a third row.
    local legalStates = 0
    for floor = 1, 4 do
        local entries = {}
        for _, button in ipairs(Config.TycoonButtons) do
            if button.Floor == floor then table.insert(entries, button) end
        end
        for mask = 0, 2 ^ #entries - 1 do
            local purchased = {}
            for index, button in ipairs(entries) do
                if bit32.band(mask, bit32.lshift(1, index - 1)) ~= 0 then purchased[button.Id] = true end
            end
            local legal = true
            for _, button in ipairs(entries) do
                if purchased[button.Id] and button.Prerequisite and not purchased[button.Prerequisite] then legal = false end
            end
            if legal then
                legalStates += 1
                local available = 0
                for _, button in ipairs(entries) do
                    if not purchased[button.Id] and (not button.Prerequisite or purchased[button.Prerequisite]) then available += 1 end
                end
                check(available <= 2, "available purchases fit the front bay without entering the machinery area")
            end
        end
    end
    check(legalStates > 40, "branching purchase states were exercised")
    check(context.Terminal({Ram=0, Coins=0}, false) == "UPLOAD DATA\nBackpack empty", "empty terminal status")
    check(context.Terminal({Ram=64, Coins=Config.MaxCoins}, true) == "UPLOAD PAUSED\nSpend BitCash first", "cash cap blocks misleading progress")
    check(string.find(context.Terminal({Ram=64, Coins=0}, true), "remaining", 1, true) ~= nil, "upload reports remaining data")
    check(string.find(context.Terminal({Ram=64, Coins=0}, false), "ready", 1, true) ~= nil, "idle terminal reports carried data")
    print("[HTC TYCOON VISUAL] PURE PASS " .. assertions .. " assertions; " .. legalStates .. " legal purchase states")
    return
end

check(game:GetService("RunService"):IsStudio(), "Studio-only geometry diagnostic")
check(game:GetService("RunService"):IsServer(), "server context required")
local Players = game:GetService("Players")
local Server = game:GetService("ServerScriptService")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("1_GameConfig"))
local Data = require(Server:WaitForChild("4_DataAndFactionManager"))
local Tycoon = require(Server:WaitForChild("5_TycoonEngine"))
local player = Players:GetPlayers()[1]
check(player ~= nil, "a real Studio player must be present")
local profile = Data.Get(player)
check(profile and profile.Faction and Tycoon.GetPlot(player), "select a faction before running")
local saved = {
    Rebirths = profile.Rebirths,
    Coins = profile.Coins,
    Ram = profile.Ram,
    Purchases = profile.Purchases,
}
local function inspect(rebirths, saturated)
    profile.Rebirths = rebirths
    profile.Coins = 0
    profile.Ram = 0
    profile.Purchases = {}
    if saturated then
        for _, button in ipairs(Config.TycoonButtons) do
            if Config.Floors[button.Floor].RequiredRebirths <= rebirths then
                profile.Purchases[button.Id] = true
            end
        end
    end
    Tycoon.Rebuild(player)
    local plot = Tycoon.GetPlot(player)
    local structure = plot:FindFirstChild("Tycoon")
    local origin = plot:GetAttribute("Origin")
    local count = Config.GetFloorCount(rebirths)
    local liftCount = count == 4 and 5 or count
    check(plot:GetAttribute("FloorCount") == count, "floor access threshold preserved")
    check(structure.SafeZoneShield.Transparency == 1, "no translucent shell layered over the glass")
    check(structure.OwnerLaserDoor.CanCollide and structure.OwnerLaserDoor.CollisionGroup == "HTC_Door" .. plot:GetAttribute("Id"), "owner door collision preserved")
    check(Tycoon.IsSafe(origin.Position), "safe-zone gameplay volume preserved")
    local anchor = plot:FindFirstChild("UploadTerminal")
    check(anchor and anchor.Transparency == 1 and not anchor.CanCollide and not anchor.CanQuery, "upload anchor cannot draw a second deck")
    check(structure.UploadStation:FindFirstChild("UploadScreen", true):FindFirstChild("Display", true) ~= nil, "upload status uses the model screen")
    local upCount = 0
    for _, descendant in ipairs(structure:GetDescendants()) do
        if descendant:IsA("BillboardGui") then
            check(descendant.Name == "PurchaseLabel" or descendant.Name == "PassiveIncome", "no competing lift/floor/entry billboards")
            check(descendant.Size.X.Offset == 0 and descendant.Size.Y.Offset == 0 and descendant.Size.X.Scale <= 8, "billboards scale with physical distance")
            check(descendant.MaxDistance <= 42 and not descendant.AlwaysOnTop, "nearby labels respect depth and range")
            check(descendant:GetAttribute("HTCManagedLabel") == true, "billboards participate in screen clutter arbitration")
        elseif descendant:IsA("ProximityPrompt") then
            check(descendant.Exclusivity == Enum.ProximityPromptExclusivity.OneGlobally, "at most one tycoon prompt is shown")
            if descendant.Name == "LiftUp" then upCount += 1 end
        elseif descendant.Name == "BeltStripe" or descendant.Name == "FloorTrace" or descendant.Name == "AisleMark" then
            local localPosition = origin:PointToObjectSpace(descendant.Position)
            local bottom = localPosition.Y - descendant.Size.Y / 2
            local supportTop = descendant.Name == "BeltStripe" and 2.3 or math.floor(localPosition.Y / 24) * 24 + 1
            check(bottom >= supportTop + 0.10, "surface trim has a real noncoplanar gap")
            check(not descendant.CanCollide and not descendant.CanQuery, "visual trim cannot affect transport or ray tests")
        end
    end
    check(upCount == liftCount - 1, "one up control per unlocked destination")
    for floor = 1, liftCount do
        local panel = structure:FindFirstChild("LiftPanel" .. floor)
        check(panel ~= nil, "lift panel exists on every accessible level")
        local screens = 0
        for _, child in ipairs(panel:GetChildren()) do
            if child:IsA("SurfaceGui") then screens += 1 end
        end
        check(screens == 1 and panel.LiftLabel:IsA("SurfaceGui"), "exactly one physical lift dashboard")
        check(not structure:FindFirstChild("NextFloor", true), "no second next-floor overlay")
    end
    for _, pad in ipairs(structure.PurchaseButtons:GetChildren()) do
        local p = origin:PointToObjectSpace(pad.Position)
        check(p.X + pad.Size.X / 2 < -8 and p.Z + pad.Size.Z / 2 < -28, "purchase pads keep the doorway and machinery aisles clear")
        check(pad:GetAttribute("Affordable") == false, "zero-coins construction bay reports shortfall")
        check(string.find(pad.PurchaseLabel.Display.Text, "Need", 1, true) ~= nil, "shortfall is written, not only colored")
    end
    if saturated then
        local conveyor = structure.BuiltUpgrades:FindFirstChild("belt")
        check(conveyor and structure.FunctionalConveyor.CanCollide, "physical transport deck remains present")
        for _, part in ipairs(conveyor:GetDescendants()) do
            if part:IsA("BasePart") and (part.Name == "Belt" or part.Name == "BeltSlat" or part.Name == "Roller") then
                check(part.Transparency == 1 and not part.CanCollide, "decorative conveyor deck cannot duplicate the transport deck")
            end
        end
    end
end
local ok, problem = xpcall(function()
    for _, rebirths in ipairs({0, 1, 3, 5}) do
        inspect(rebirths, false)
        inspect(rebirths, true)
    end
end, debug.traceback)
for key, value in pairs(saved) do profile[key] = value end
Tycoon.Rebuild(player)
Data.Touch(player)
if not ok then error(problem) end
print("[HTC TYCOON VISUAL] STUDIO PASS " .. assertions .. " assertions; floors 0/1/3/5; original profile restored")
