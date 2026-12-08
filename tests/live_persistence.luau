-- Only embedded in the separately published, private persistence test experience.
-- The first real join stages progress without explicitly saving. Leave normally;
-- the second real join verifies the production PlayerRemoving/BindToClose save.
-- Private build sets Config.SaveInterval=86400; production save/release code is unchanged.
-- Use a fresh server and leave within 10 minutes of STAGED, so autosave cannot explain success.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local RunService = game:GetService("RunService")
local Config = require(ReplicatedStorage:WaitForChild("1_GameConfig"))
local Data = require(ServerScriptService:WaitForChild("4_DataAndFactionManager"))
local Tycoon = require(ServerScriptService:WaitForChild("5_TycoonEngine"))
local token = "HTC_LEAVE_REJOIN_20261016_B"
local expectedCash = 123456.75
local function report(player, phase, message)
    player:SetAttribute("PersistenceTestPhase", phase)
    player:SetAttribute("PersistenceTestMessage", message)
    print("[HTC LIVE SAVE] " .. phase .. " | " .. message)
end
local function check(condition, label)
    assert(condition, label)
end
local function run(player)
    if RunService:IsStudio() then
        report(player, "LIVE CLIENT REQUIRED", "This fixture runs in the Roblox app after publishing the private test experience.")
        return
    end
    if game.CreatorType ~= Enum.CreatorType.User or player.UserId ~= game.CreatorId then
        return
    end
    local deadline = os.clock() + 40
    while player.Parent and (not Data.Get(player) or not workspace:GetAttribute("HTCServerReady")) and os.clock() < deadline do
        task.wait(.1)
    end
    if not player.Parent then return end
    local profile = Data.Get(player)
    check(profile ~= nil, "Profile loaded from real DataStoreService")
    check(Config.DataStoreName == "HackTheCity_Codex_PrivateTest_20261016_B", "Isolated datastore name")
    check(player:GetAttribute("SaveStatus") ~= "Studio session only", "Real persistent session")
    check(Config.SaveInterval == 86400, "Private test defers autosave for 24 hours")
    check(os.clock() < 3600, "Use a fresh test server; autosave must not be due")
    local marker = false
    for _, drone in ipairs(profile.OwnedDrones) do
        if drone.Uid == token then marker = true end
    end
    if marker then
        local plotDeadline = os.clock() + 20
        while player.Parent and not Tycoon.GetPlot(player) and os.clock() < plotDeadline do task.wait(.1) end
        check(Tycoon.GetPlot(player) ~= nil, "Production join assigned restored plot")
        check(profile.Faction == "Offensive", "Faction survived leave/rejoin")
        check(math.abs(profile.Coins - expectedCash) < .001, "Exact fractional cash survived")
        check(profile.Rebirths == 3, "Rebirths survived")
        check(profile.Internet == 2 and profile.Gadget == 3 and profile.Backpack == 3, "All three upgrade tiers survived")
        check(profile.Ram == 0, "Unbanked RAM is deliberately discarded on leave")
        check(profile.Purchases.belt == true, "Tycoon purchase survived")
        check(#profile.OwnedDrones == 3 and #profile.EquippedDrones == 2, "Drone inventory and equipment survived")
        check(profile.OwnedDrones[1].Uid == token and profile.OwnedDrones[1].Id == Config.Drones[1].Id, "Drone identity survived")
        check(profile.EquippedDrones[1] == token, "Equipped UID survived")
        check(profile.LifetimeEarned == 876543 and profile.TotalHacks == 37, "Lifetime stats survived")
        local plot = Tycoon.GetPlot(player)
        check(plot:GetAttribute("FloorCount") == 3, "Three floors rebuilt after rejoin")
        check(plot:FindFirstChild("Tycoon") and plot.Tycoon.BuiltUpgrades:FindFirstChild("belt"), "Purchased conveyor rebuilt")
        report(player, "PASS — REJOIN RESTORED", "Real cloud save verified: cash 123456.75; faction; 3 rebirths; tiers 2/3/3; conveyor; 3 drones / 2 equipped; lifetime stats. RAM correctly returned to zero.")
        return
    end
    check(profile.Faction == nil and profile.Coins == Config.StartingCoins and #profile.OwnedDrones == 0, "Test datastore starts empty")
    -- No SetFaction/Save here: this stages dirty progress for the actual leave path.
    profile.Faction = "Offensive"
    profile.Coins = expectedCash
    profile.Rebirths = 3
    profile.Internet = 2
    profile.Gadget = 3
    profile.Backpack = 3
    profile.World = 1
    profile.Ram = 123
    profile.Purchases = {belt=true}
    profile.OwnedDrones = {
        {Uid=token, Id=Config.Drones[1].Id},
        {Uid=token .. "_B", Id=Config.Drones[5].Id},
        {Uid=token .. "_C", Id=Config.Drones[17].Id},
    }
    profile.EquippedDrones = {token, token .. "_C"}
    profile.LifetimeEarned = 876543
    profile.TotalHacks = 37
    profile.SessionRevision += 1
    Data.Touch(player)
    local plot = Tycoon.AssignPlot(player)
    check(plot ~= nil, "Staged faction receives a plot without SetFaction or Save")
    local characterDeadline = os.clock() + 15
    while player.Parent and (not player.Character or not player.Character:FindFirstChild("HumanoidRootPart")) and os.clock() < characterDeadline do
        task.wait(.1)
    end
    check(Tycoon.TeleportHome(player, true), "Staged character starts at assigned base")
    report(player, "STAGED — LEAVE NOW", "Progress staged without explicit Save; private autosave is deferred 24 hours. Leave now, within 10 minutes, then rejoin. Expected: 123456.75 cash, 3 rebirths, tiers 2/3/3, conveyor, 3 drones / 2 equipped. RAM 123 is intentionally unsaved.")
end
local function dispatch(player)
    task.spawn(function()
        local ok, problem = xpcall(function() run(player) end, debug.traceback)
        if not ok then report(player, "FAIL", tostring(problem)) end
    end)
end
Players.PlayerAdded:Connect(dispatch)
for _, player in ipairs(Players:GetPlayers()) do dispatch(player) end

