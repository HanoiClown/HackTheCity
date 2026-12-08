-- Inject as a temporary Script in ServerScriptService during Studio Play.
-- Pre-create a disabled LocalScript child named QTEDriver from the embedded block.
-- Never include this diagnostic Script or its child in the published place.
-- Prompt API reference: https://create.roblox.com/docs/reference/engine/classes/ProximityPrompt
--[====[QTE_LOCAL_SOURCE
assert(game:GetService("RunService"):IsStudio(), "Studio diagnostic driver only")
assert(game:GetService("RunService"):IsClient(), "Driver requires the real client")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer
local folder = ReplicatedStorage:WaitForChild(script:GetAttribute("ControlFolder"), 15)
assert(folder, "Diagnostic control folder did not replicate")
local control = folder:WaitForChild("Control", 10)
local remotes = ReplicatedStorage:WaitForChild("HTCRemotes")
local testId = nil
local solve = false
local activeSession = nil
local answered = {}
local connections = {}
local virtual = game:GetService("UserInputService"):CreateVirtualInput()
local function closeMenu()
    if not player:GetAttribute("HTCMenuOpen") then return end
    local close
    for _, item in ipairs(player.PlayerGui.HackTheCityUI:GetDescendants()) do
        if item:IsA("TextButton") and item.Text == "X" and item.Visible then close = item break end
    end
    assert(close, "Visible menu close button")
    local center = close.AbsolutePosition + close.AbsoluteSize / 2
    local inset = game:GetService("GuiService"):GetGuiInset()
    for _, point in ipairs({center + inset, center}) do
        virtual:SendMousePosition(point)
        virtual:SendMouseButton(point, Enum.UserInputType.MouseButton1, true)
        task.wait(.08)
        virtual:SendMouseButton(point, Enum.UserInputType.MouseButton1, false)
        task.wait(.3)
        if not player:GetAttribute("HTCMenuOpen") then return end
    end
    error("Menu failed to close through its actual button")
end
connections[#connections + 1] = remotes.QTE.OnClientEvent:Connect(function(packet)
    if not solve or type(packet) ~= "table" then return end
    if packet.Type == "Start" or packet.Type == "Target" then
        activeSession = packet.Session
        local identity = packet.Session .. ":" .. tostring(packet.Step)
        if answered[identity] then return end
        answered[identity] = true
        local issuedTest = testId
        control:FireServer({Type="TargetSeen", TestId=issuedTest, Step=packet.Step})
        task.delay(0.25, function()
            if not script.Parent or not solve or testId ~= issuedTest or activeSession ~= packet.Session then return end
            remotes.QTEInput:FireServer({Session=packet.Session, Step=packet.Step, Key=packet.Key})
            control:FireServer({Type="ReplySent", TestId=issuedTest, Step=packet.Step})
        end)
    elseif packet.Type == "End" and packet.Session == activeSession then
        control:FireServer({Type="End", TestId=testId, Success=packet.Success, Message=packet.Message})
        activeSession = nil
        solve = false
    end
end)
connections[#connections + 1] = control.OnClientEvent:Connect(function(command)
    if type(command) ~= "table" then return end
    if command.Type == "Stop" then
        solve = false
        activeSession = nil
        return
    end
    if command.Type ~= "Prompt" then return end
    testId = command.TestId
    solve = command.Solve == true
    activeSession = nil
    table.clear(answered)
    task.spawn(function()
        local ok, problem = pcall(function()
            local prompt = command.Prompt
            assert(typeof(prompt) == "Instance" and prompt:IsA("ProximityPrompt"), "Replicated prompt missing")
            task.wait(0.45)
            closeMenu()
            local character = player.Character
            local root = character and character:FindFirstChild("HumanoidRootPart")
            local part = prompt.Parent
            assert(root and part:IsA("BasePart"), "Prompt/character not ready")
            assert((root.Position - part.Position).Magnitude <= prompt.MaxActivationDistance, "Client is outside prompt range")
            assert(prompt.Enabled, "Prompt is disabled before activation")
            prompt:InputHoldBegin()
            task.wait(prompt.HoldDuration + 0.15)
            prompt:InputHoldEnd()
            control:FireServer({Type="PromptHeld", TestId=testId})
        end)
        if not ok then
            control:FireServer({Type="DriverError", TestId=testId, Message=tostring(problem)})
        end
    end)
end)
script.Destroying:Connect(function()
    solve = false
    for _, connection in ipairs(connections) do connection:Disconnect() end
end)
control:FireServer({Type="Ready"})
QTE_LOCAL_SOURCE]====]

local RunService = game:GetService("RunService")
assert(RunService:IsStudio() and RunService:IsServer(), "Studio SERVER diagnostics only")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local HttpService = game:GetService("HttpService")
local D = require(ServerScriptService["4_DataAndFactionManager"])
local T = require(ServerScriptService["5_TycoonEngine"])
local C = require(ServerScriptService["6_CityHackingAndPvP"])
local cfg = require(ReplicatedStorage["1_GameConfig"])
local player = Players:GetPlayers()[1]
assert(player and D.Get(player), "Loaded test player required")
assert(player:GetAttribute("SaveStatus") == "Studio session only", "Refusing to modify a persistent profile")
local world = workspace:WaitForChild("HackTheCity")
assert(world:GetAttribute("Ready"), "World generation must finish before advanced tests")

local checks = 0
local controlFolder
local controlConnection
local driver
local control
local ready = false
local driverResults = {}

local function check(value, message)
    checks += 1
    assert(value, "[HTC TEST] " .. message)
end

local function log(message)
    print("[HTC TEST] " .. message)
end

local function waitUntil(predicate, seconds, message)
    local deadline = os.clock() + seconds
    repeat
        if predicate() then return end
        task.wait(0.05)
    until os.clock() >= deadline
    check(false, message .. " (timed out after " .. seconds .. "s)")
end

local function root()
    local character = player.Character
    local part = character and character:FindFirstChild("HumanoidRootPart")
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    check(part and humanoid and humanoid.Health > 0, "Living test character required")
    return part
end

local function near(part)
    local destination = part.Position + part.CFrame.LookVector * 4 + Vector3.new(0, 1, 0)
    root().AssemblyLinearVelocity = Vector3.zero
    player.Character:PivotTo(CFrame.lookAt(destination, part.Position))
    task.wait(0.2)
    check((root().Position - part.Position).Magnitude < 12, "Test fixture moved into interaction range")
end

local function findPortal(source, destination)
    for _, portal in ipairs(world.Portals:GetChildren()) do
        if portal:GetAttribute("WorldId") == source and portal:GetAttribute("Destination") == destination then
            return portal
        end
    end
    error("Missing portal " .. source .. " -> " .. destination)
end

local function travel(destination)
    local portal = findPortal(D.Get(player).World, destination)
    near(portal.PrimaryPart)
    task.wait(1.05)
    local ok, message = C.Teleport(player, destination)
    check(ok, message)
    check(D.Get(player).World == destination, "Portal updated the profile district")
    local spawn = world:FindFirstChild("WorldSpawn" .. destination)
    check(spawn and (root().Position - spawn.Position).Magnitude < 10, "Portal placed the character at the actual destination")
    log("Portal traversed into world " .. destination)
end

local function assertFloors(rebirths)
    local plot = T.GetPlot(player)
    local expected = cfg.GetFloorCount(rebirths)
    check(plot and plot:GetAttribute("FloorCount") == expected, "Correct replicated floor count at rebirth " .. rebirths)
    local base = plot:FindFirstChild("Tycoon")
    check(base ~= nil, "Rebuilt base exists")
    for floor = 1, 4 do
        check((base:FindFirstChild("Floor" .. floor) ~= nil) == (floor <= expected), "Actual floor " .. floor .. " geometry at rebirth " .. rebirths)
    end
    for floor = 1, expected do
        check(base:FindFirstChild("Lift" .. floor) ~= nil, "Unlocked floor " .. floor .. " has lift access")
    end
    if expected == 4 then
        check(base:FindFirstChild("Lift5") ~= nil, "Fourth floor unlocks rooftop lift")
    end
    check(T.IsSafe(player), "Rebirth placed the player in a protected base")
    log("Rebirth " .. rebirths .. " rebuilt " .. expected .. " real floor(s)")
end

local function setupDriver()
    local template = script:FindFirstChild("QTEDriver")
    check(template and template:IsA("LocalScript"), "Injection requires the embedded QTEDriver child")
    controlFolder = Instance.new("Folder")
    controlFolder.Name = "HTCStudioAdvanced_" .. HttpService:GenerateGUID(false)
    controlFolder.Parent = ReplicatedStorage
    control = Instance.new("RemoteEvent")
    control.Name = "Control"
    control.Parent = controlFolder
    controlConnection = control.OnServerEvent:Connect(function(sender, report)
        if sender ~= player or type(report) ~= "table" then return end
        if report.Type == "Ready" then ready = true return end
        local result = driverResults[report.TestId]
        if not result then return end
        if report.Type == "TargetSeen" then result.Targets += 1 end
        if report.Type == "ReplySent" then result.Replies += 1 end
        if report.Type == "PromptHeld" then result.PromptHeld = true end
        if report.Type == "DriverError" then result.Error = report.Message end
        if report.Type == "End" then
            result.Ended = true
            result.Success = report.Success
            result.Message = report.Message
        end
    end)
    driver = template:Clone()
    driver.Name = "HTCStudioQTETest"
    driver:SetAttribute("ControlFolder", controlFolder.Name)
    driver.Disabled = true
    driver.Parent = player:WaitForChild("PlayerGui")
    driver.Disabled = false
    waitUntil(function() return ready end, 12, "Real client diagnostic driver initialized")
    log("Real client QTE driver ready")
end

local function runCapture(testId, faction, initialState, desiredState)
    local profile = D.Get(player)
    if profile.Faction == faction then
        check(D.SetFaction(player, faction == "Offensive" and "Defensive" or "Offensive", true), "Prepare a genuine reset")
    end
    check(D.SetFaction(player, faction, true), "Reset into capture test faction")
    profile = D.Get(player)
    profile.Backpack = 3
    profile.Ram = 0
    D.Touch(player)
    local target
    for _, candidate in ipairs(world.Hackables:GetChildren()) do
        local prompt = candidate:FindFirstChild("HackPrompt", true)
        if candidate:GetAttribute("WorldId") == 1 and candidate:GetAttribute("ObjectType") == "ATM"
            and prompt and prompt.Enabled and not candidate:GetAttribute("LockedByUserId")
            and (candidate:GetAttribute("CooldownUntil") or 0) <= workspace:GetServerTimeNow() then
            target = candidate
            break
        end
    end
    check(target ~= nil, "Available world-one ATM for real prompt capture")
    -- This is an explicit Studio fixture for the opposing-faction interception bonus.
    target:SetAttribute("State", initialState)
    local prompt = target:FindFirstChild("HackPrompt", true)
    near(prompt.Parent)
    local expected = math.floor(cfg.Objects.ATM.Reward * cfg.GetDataMultiplier(profile) * cfg.Worlds[1].Multiplier * 1.5)
    local beforeHacks = profile.TotalHacks
    driverResults[testId] = {Targets=0, Replies=0, Ended=false}
    control:FireClient(player, {Type="Prompt", TestId=testId, Prompt=prompt, Solve=true})
    waitUntil(function()
        local result = driverResults[testId]
        return result.Error ~= nil or result.Ended or D.Get(player).TotalHacks > beforeHacks
    end, 18, "Real client completed " .. faction .. " QTE")
    local result = driverResults[testId]
    check(not result.Error, result.Error or "Client prompt driver has no errors")
    waitUntil(function() return result.Ended end, 3, "Server End packet reached client")
    check(result.Success == true, result.Message or "QTE server reported success")
    check(result.Targets >= cfg.GetQTESteps(profile, "ATM"), "Client received the server-selected target sequence")
    check(result.Replies >= cfg.GetQTESteps(profile, "ATM"), "Client sent timed replies through QTEInput")
    check(profile.TotalHacks == beforeHacks + 1, "Server recorded exactly one completed hack")
    check(profile.Ram == expected, "Server awarded the exact x1.5 interception amount")
    check(target:GetAttribute("State") == desiredState, "Real prompt captured point as " .. desiredState)
    check(target:GetAttribute("LockedByUserId") == nil, "QTE completion released the point lock")
    check(player:GetAttribute("Hacking") == false, "QTE completion cleared Hacking")
    log(faction .. " real client QTE captured " .. desiredState .. " and awarded " .. expected .. " MB (x1.5)")
end

local function run()
    C.Cleanup(player)
    local profile = D.Get(player)
    if profile.Faction == "Offensive" then
        check(D.SetFaction(player, "Defensive", true), "Prepare Defensive baseline")
    elseif not profile.Faction then
        check(D.SetFaction(player, "Defensive", false), "Prepare initial faction")
    end
    profile = D.Get(player)
    check(profile.Rebirths == 0 and next(profile.Purchases) == nil, "Run advanced diagnostics after the smoke test's fresh reset")
    check(T.TeleportHome(player, true), "Start at own base")
    assertFloors(0)
    D.AddRam(player, cfg.GetCapacity(profile))
    local fullRam = profile.Ram
    local homeOk = T.TeleportHome(player)
    check(not homeOk and profile.Ram == fullRam, "Full RAM rejects Home without discarding data")
    D.RemoveRam(player, profile.Ram)
    log("Full-RAM Home rejection preserved backpack data")
    near(findPortal(1, 2).PrimaryPart)
    check(not C.Teleport(player, 2), "World two portal remains locked at zero rebirths")
    check(T.TeleportHome(player, true), "Return to floor test base")
    for rebirths = 1, 5 do
        D.AddCoins(player, cfg.GetRebirthCost(D.Get(player).Rebirths))
        local previousRevision = D.Get(player).SessionRevision
        local reborn, message = D.Rebirth(player)
        check(reborn, message)
        profile = D.Get(player)
        check(profile.Rebirths == rebirths and profile.SessionRevision > previousRevision, "Rebirth updates count and revision")
        check(profile.Coins == cfg.StartingCoins and profile.Ram == 0 and next(profile.Purchases) == nil, "Rebirth resets cash, RAM and tycoon purchases")
        assertFloors(rebirths)
        if rebirths == 1 then
            D.AddCoins(player, cfg.GetTycoonButton("rack21").Cost)
            check(T.Purchase(player, "rack21"), "Floor-two purchase actually unlocked")
            check(not T.Purchase(player, "quantum31"), "Floor three still locked at one rebirth")
        elseif rebirths == 2 then
            check(not C.Teleport(player, 2), "Unlocked world still requires standing near its portal")
            travel(2)
            near(findPortal(2, 3).PrimaryPart)
            check(not C.Teleport(player, 3), "World three remains locked at two rebirths")
            local upload
            for _, candidate in ipairs(world:GetDescendants()) do
                if candidate:IsA("BasePart") and candidate:GetAttribute("PublicUpload") == true then upload = candidate break end
            end
            check(upload ~= nil, "World two rapid upload was bound to its actual model")
            near(upload)
            D.AddRam(player, 64)
            local coinsBefore = profile.Coins
            local started = os.clock()
            check(T.UploadAt(player, upload, 3), "Public rapid upload started")
            task.wait(0.35)
            check(profile.Ram > 0 and profile.Ram < 64, "Rapid upload transfers over time")
            waitUntil(function() return profile.Ram <= 0.000001 end, 4, "Rapid upload drained 64 MB")
            check(math.abs(profile.Coins - coinsBefore - 64) < 0.001, "Rapid upload conserves RAM-to-cash conversion")
            check(os.clock() - started < 4.5, "Three-times upload finishes faster than base dial-up")
            log("World two rapid upload banked 64 MB in " .. string.format("%.2f", os.clock() - started) .. "s")
            travel(1)
        elseif rebirths == 3 then
            D.AddCoins(player, cfg.GetTycoonButton("quantum31").Cost)
            check(T.Purchase(player, "quantum31"), "Floor-three purchase actually unlocked")
            check(not T.Purchase(player, "sat41"), "Floor four remains locked at three rebirths")
        elseif rebirths == 5 then
            D.AddCoins(player, cfg.GetTycoonButton("sat41").Cost)
            check(T.Purchase(player, "sat41"), "Fourth-floor satellite purchase actually unlocked")
            local plot = T.GetPlot(player)
            local satellite = plot.Tycoon.BuiltUpgrades:FindFirstChild("sat41")
            local origin = plot:GetAttribute("Origin")
            check(satellite and origin:PointToObjectSpace(satellite:GetPivot().Position).Y > 95, "Satellite was built on the rooftop")
            travel(3)
            travel(1)
        end
    end
    profile = D.Get(player)
    table.clear(profile.OwnedDrones)
    table.clear(profile.EquippedDrones)
    for index = 1, 200 do
        table.insert(profile.OwnedDrones, {Uid="studio-cap-" .. index, Id=cfg.Drones[1].Id})
    end
    D.AddCoins(player, cfg.Capsules[1].Cost)
    D.Touch(player)
    local capsule = world.Capsules:FindFirstChild("Capsule1")
    check(capsule ~= nil, "Downtown capsule exists")
    near(capsule.PrimaryPart)
    local capCoins = profile.Coins
    local capOk, capMessage = C.RollCapsule(player, 1)
    check(not capOk and string.find(capMessage, "200", 1, true), "Capsule inventory cap rejected a 201st drone")
    check(#profile.OwnedDrones == 200 and profile.Coins == capCoins, "Inventory rejection did not charge coins or alter inventory")
    log("Capsule 200-drone inventory limit rejected without charging")
    setupDriver()
    runCapture("defensive_capture", "Defensive", "HACKED", "PROTECTED")
    runCapture("offensive_capture", "Offensive", "PROTECTED", "HACKED")
end

local function restoreStarter()
    if control and control.Parent then control:FireClient(player, {Type="Stop"}) end
    C.Cleanup(player)
    if driver then driver:Destroy() end
    if controlConnection then controlConnection:Disconnect() end
    if controlFolder then controlFolder:Destroy() end
    if D.Get(player).Faction == "Offensive" then
        check(D.SetFaction(player, "Defensive", true), "Final reset preparation")
    end
    check(D.SetFaction(player, "Offensive", true), "Final Offensive reset")
    check(T.TeleportHome(player, true), "Final starter placement")
    local profile = D.Get(player)
    check(profile.Faction == "Offensive" and profile.Coins == cfg.StartingCoins and profile.Ram == 0, "Final fresh Offensive currency and RAM")
    check(profile.Rebirths == 0 and profile.World == 1 and next(profile.Purchases) == nil, "Final fresh Offensive base and rebirths")
    check(profile.Internet == 1 and profile.Gadget == 1 and profile.Backpack == 1, "Final starter upgrade tiers")
    check(#profile.OwnedDrones == 0 and #profile.EquippedDrones == 0, "Final empty starter drone inventory")
    check(T.GetPlot(player):GetAttribute("FloorCount") == 1, "Final one-floor starter base")
    log("Restored clean Offensive starter profile and removed temporary client/control instances")
end

local ok, failure = xpcall(run, debug.traceback)
local restored, restoreFailure = xpcall(restoreStarter, debug.traceback)
if not restored then error("[HTC TEST] ADVANCED RESTORE FAILED: " .. tostring(restoreFailure)) end
if not ok then error("[HTC TEST] ADVANCED FAILED after " .. checks .. " checks: " .. tostring(failure)) end
log("PASS advanced engine checks: " .. checks .. " assertions; floors, portals, rapid upload, inventory limit, Home gate, real-client QTE and x1.5 captures")
