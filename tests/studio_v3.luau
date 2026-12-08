-- Temporary two-client Studio v3.0 verification fixture. Never embed in production rbxlx.
--[====[V3_LOCAL_SOURCE
assert(game:GetService("RunService"):IsStudio())
local player = game.Players.LocalPlayer
local remotes = game.ReplicatedStorage:WaitForChild("HTCRemotes")
local action = remotes:WaitForChild("Action")
local qteRemote = remotes:WaitForChild("QTE")
local qteInput = remotes:WaitForChild("QTEInput")
local folder = game.ReplicatedStorage:WaitForChild("HTCV3Diagnostic", 30)
local control = folder:WaitForChild("Control")
local notifyRemote = remotes:WaitForChild("Notify")
local lastNotify = nil
notifyRemote.OnClientEvent:Connect(function(msg, kind)
    lastNotify = tostring(kind) .. ":" .. tostring(msg)
    print("[V3 CLIENT NOTIFY]", player.Name, lastNotify)
end)
local autoQTE = false
local lastQTEEnd = nil
local qteConn = qteRemote.OnClientEvent:Connect(function(pkt)
    if type(pkt) == "table" then
        print("[V3 CLIENT QTE]", player.Name, pkt.Type, pkt.Step, pkt.Success, pkt.Message)
    end
    if not autoQTE or type(pkt) ~= "table" then return end
    if pkt.Type == "Start" or pkt.Type == "Target" then
        task.delay(0.25, function()
            if autoQTE then
                qteInput:FireServer({Session = pkt.Session, Step = pkt.Step, Key = pkt.Key})
            end
        end)
    elseif pkt.Type == "End" then
        lastQTEEnd = pkt
    end
end)
local function overlap(a, b)
    local ap, as = a.AbsolutePosition, a.AbsoluteSize
    local bp, bs = b.AbsolutePosition, b.AbsoluteSize
    return ap.X < bp.X + bs.X - 1 and ap.X + as.X > bp.X + 1 and ap.Y < bp.Y + bs.Y - 1 and ap.Y + as.Y > bp.Y + 1
end
local function runClientUI()
    local gui = player.PlayerGui:WaitForChild("HackTheCityUI", 20)
    local root = gui:WaitForChild("Root")
    local origSize = root.Size
    local checks = 0
    local function check(cond, msg) checks += 1 assert(cond, "CLIENT V3 FAIL: " .. tostring(msg)) end
    local skillBar = gui:FindFirstChild("SkillBar", true)
    local minimap = gui:FindFirstChild("MinimapFrame", true)
    local minimapToggle = gui:FindFirstChild("MinimapToggle", true)
    local marketBar = gui:FindFirstChild("MarketTickerBar", true)
    local quick = gui:FindFirstChild("QuickActions", true)
    local dock = gui:FindFirstChild("MenuDock", true)
    check(skillBar ~= nil and skillBar.Visible, "SkillBar exists and is visible")
    check(minimap ~= nil and minimapToggle ~= nil, "Minimap and toggle exist")
    check(marketBar ~= nil, "MarketTickerBar exists")
    -- Toggle minimap via GUI click simulation (or Activated)
    local beforeVis = minimap.Visible
    local virtual = game:GetService("UserInputService"):CreateVirtualInput()
    local guiService = game:GetService("GuiService")
    local function clickBtn(btn)
        local c = btn.AbsolutePosition + btn.AbsoluteSize / 2 + guiService:GetGuiInset()
        virtual:SendMousePosition(c)
        virtual:SendMouseButton(c, Enum.UserInputType.MouseButton1, true)
        task.wait(0.06)
        virtual:SendMouseButton(c, Enum.UserInputType.MouseButton1, false)
        task.wait(0.15)
    end
    clickBtn(minimapToggle)
    if minimap.Visible == beforeVis then
        local c = minimapToggle.AbsolutePosition + minimapToggle.AbsoluteSize / 2
        virtual:SendMousePosition(c)
        virtual:SendMouseButton(c, Enum.UserInputType.MouseButton1, true)
        task.wait(0.06)
        virtual:SendMouseButton(c, Enum.UserInputType.MouseButton1, false)
        task.wait(0.15)
    end
    check(minimap.Visible ~= beforeVis, "Minimap toggle switches visibility")
    clickBtn(minimapToggle)
    -- Open Global Map and verify World 3 unstreamed markers render while standing in World 1
    local mapBtn
    for _, b in ipairs(dock:GetDescendants()) do
        if b:IsA("TextButton") and b.Text == "Map" then mapBtn = b break end
    end
    check(mapBtn ~= nil, "Map dock button found")
    clickBtn(mapBtn)
    task.wait(0.3)
    local w3Btn
    for _, b in ipairs(gui:GetDescendants()) do
        if b:IsA("TextButton") and string.find(b.Text, "Quantum", 1, true) then w3Btn = b break end
    end
    check(w3Btn ~= nil, "World 3 selector exists on Map")
    clickBtn(w3Btn)
    task.wait(0.35)
    local w3Markers = 0
    for _, obj in ipairs(gui:GetDescendants()) do
        if obj.Name == "MapTarget" then w3Markers += 1 end
    end
    check(w3Markers >= 5, "Unstreamed World 3 markers render from HTCMapRegistry (" .. w3Markers .. ")")
    local closeBtn
    for _, b in ipairs(gui:GetDescendants()) do
        if b:IsA("TextButton") and b.Text == "X" and b.Visible then closeBtn = b break end
    end
    if closeBtn then clickBtn(closeBtn) end
    task.wait(0.25)
    -- Test TextScale 1.3 in mobile portrait 390x844 and 360x640
    action:InvokeServer("UpdateSettings", {TextScale = 1.3, HUDSide = "Right"})
    task.wait(0.4)
    for _, dim in ipairs({Vector2.new(390, 844), Vector2.new(360, 640)}) do
        root.Size = UDim2.fromOffset(dim.X, dim.Y)
        task.wait(0.3)
        local mmHolder = gui:FindFirstChild("MinimapHolder", true)
        check(not overlap(skillBar, quick), "SkillBar does not overlap QuickActions at " .. dim.X .. "x" .. dim.Y)
        check(not overlap(skillBar, dock), "SkillBar does not overlap MenuDock at " .. dim.X .. "x" .. dim.Y)
        if mmHolder and mmHolder.Visible then
            check(not overlap(mmHolder, quick), "Minimap does not overlap QuickActions at " .. dim.X .. "x" .. dim.Y)
            check(not overlap(mmHolder, skillBar), "Minimap does not overlap SkillBar at " .. dim.X .. "x" .. dim.Y)
        end
        for _, lbl in ipairs(gui:GetDescendants()) do
            if lbl:IsA("TextLabel") and lbl.Visible and lbl.Text ~= "" and lbl:IsDescendantOf(root) and not lbl:IsDescendantOf(gui:FindFirstChild("Menu") or gui) then
                local ancVisible = true
                local cur = lbl.Parent
                while cur and cur ~= gui do
                    if cur:IsA("GuiObject") and not cur.Visible then ancVisible = false break end
                    cur = cur.Parent
                end
                if ancVisible and lbl.AbsoluteSize.X > 10 and lbl.AbsoluteSize.Y > 10 then
                    check(lbl.TextFits == true, "HUD TextLabel fits at TextScale 1.3 (" .. lbl.Name .. ": " .. lbl.Text .. ")")
                end
            end
        end
    end
    root.Size = origSize
    action:InvokeServer("UpdateSettings", {TextScale = 1.0, HUDSide = "Right"})
    task.wait(0.2)
    return checks
end
local conn
conn = control.OnClientEvent:Connect(function(id, name, payload)
    if name == "Finish" then
        autoQTE = false
        qteConn:Disconnect()
        conn:Disconnect()
        script:Destroy()
        return
    elseif name == "SetAutoQTE" then
        autoQTE = payload == true
        control:FireServer(id, true, autoQTE)
        return
    elseif name == "HoldPrompt" then
        local ok, err = pcall(function()
            local prompt = payload
            assert(typeof(prompt) == "Instance" and prompt:IsA("ProximityPrompt"), "Prompt missing on client")
            task.wait(0.45)
            local gui = player.PlayerGui:FindFirstChild("HackTheCityUI")
            if gui and player:GetAttribute("HTCMenuOpen") then
                local virtual = game:GetService("UserInputService"):CreateVirtualInput()
                local inset = game:GetService("GuiService"):GetGuiInset()
                for _, item in ipairs(gui:GetDescendants()) do
                    if item:IsA("TextButton") and item.Text == "X" and item.Visible then
                        local center = item.AbsolutePosition + item.AbsoluteSize / 2
                        for _, pt in ipairs({center + inset, center}) do
                            virtual:SendMousePosition(pt)
                            virtual:SendMouseButton(pt, Enum.UserInputType.MouseButton1, true)
                            task.wait(0.06)
                            virtual:SendMouseButton(pt, Enum.UserInputType.MouseButton1, false)
                            task.wait(0.2)
                            if not player:GetAttribute("HTCMenuOpen") then break end
                        end
                        break
                    end
                end
            end
            local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
            local part = prompt.Parent
            assert(root and part and part:IsA("BasePart"), "Prompt part or character missing")
            local cam = workspace.CurrentCamera
            if cam then
                cam.CFrame = CFrame.lookAt(part.Position + (root.Position - part.Position).Unit * 8 + Vector3.new(0, 3, 0), part.Position)
            end
            task.wait(0.2)
            assert((root.Position - part.Position).Magnitude <= prompt.MaxActivationDistance, "Client outside prompt range: " .. tostring((root.Position - part.Position).Magnitude))
            assert(prompt.Enabled, "Prompt disabled before hold")
            prompt:InputHoldBegin()
            task.wait(prompt.HoldDuration + 0.25)
            prompt:InputHoldEnd()
        end)
        control:FireServer(id, ok, err)
        return
    elseif name == "GetLastQTE" then
        control:FireServer(id, true, lastQTEEnd)
        return
    elseif name == "RunClientUI" then
        local ok, res = pcall(runClientUI)
        control:FireServer(id, ok, res)
        return
    end
    local ok, res = pcall(function() return action:InvokeServer(name, payload) end)
    control:FireServer(id, ok, res)
end)
control:FireServer("Ready", true)
V3_LOCAL_SOURCE
]====]

assert(game:GetService("RunService"):IsStudio(), "Studio diagnostic only")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("1_GameConfig"))
local Data = require(game.ServerScriptService:WaitForChild("4_DataAndFactionManager"))
local Tycoon = require(game.ServerScriptService:WaitForChild("5_TycoonEngine"))
local City = require(game.ServerScriptService:WaitForChild("6_CityHackingAndPvP"))
local checks = 0
local function check(cond, msg)
    checks += 1
    assert(cond, "STUDIO V3 FAIL: " .. tostring(msg))
end
local function waitFor(pred, msg, secs)
    local deadline = os.clock() + (secs or 20)
    repeat if pred() then return end task.wait(0.1) until os.clock() >= deadline
    error("TIMEOUT: " .. tostring(msg))
end

waitFor(function() return #Players:GetPlayers() >= 2 and workspace:GetAttribute("HTCServerReady") end, "Two players and server ready", 60)
local a, b = Players:GetPlayers()[1], Players:GetPlayers()[2]
waitFor(function()
    return Data.Get(a) and Data.Get(b) and a.Character and b.Character
        and a.Character:FindFirstChild("HumanoidRootPart") and b.Character:FindFirstChild("HumanoidRootPart")
end, "Loaded characters", 30)

local folder = Instance.new("Folder")
folder.Name = "HTCV3Diagnostic"
folder.Parent = ReplicatedStorage
local control = Instance.new("RemoteEvent")
control.Name = "Control"
control.Parent = folder
local replies = {}
local conn = control.OnServerEvent:Connect(function(plr, id, ok, res)
    replies[plr] = replies[plr] or {}
    replies[plr][id] = {Ok = ok, Result = res}
end)
local drivers = {}
for _, plr in ipairs({a, b}) do
    local drv = script.V3Driver:Clone()
    drv.Disabled = false
    drv.Parent = plr:WaitForChild("PlayerGui", 10)
    table.insert(drivers, drv)
end
local serial = 0
local function invoke(plr, actionName, payload)
    serial += 1
    local id = tostring(serial)
    control:FireClient(plr, id, actionName, payload)
    waitFor(function() return replies[plr] and replies[plr][id] ~= nil end, "Client reply " .. actionName, 30)
    local r = replies[plr][id]
    replies[plr][id] = nil
    return r
end

local okRun, errRun = xpcall(function()
    waitFor(function() return replies[a] and replies[a].Ready and replies[b] and replies[b].Ready end, "Both v3 client drivers ready", 25)

    -- 1. BuildId & Global Map Registry across all 3 worlds
    check(Config.BuildId == "full-release-v3.0-20261208", "Config.BuildId matches v3.0 release")
    check(workspace:GetAttribute("HTCBuildId") == Config.BuildId, "Workspace HTCBuildId matches Config")
    local registry = ReplicatedStorage:FindFirstChild("HTCMapRegistry")
    check(registry ~= nil, "HTCMapRegistry exists in ReplicatedStorage")
    local worldCounts = {0, 0, 0}
    local hasVendor, hasLb = 0, false
    for _, node in ipairs(registry:GetChildren()) do
        local w = node:GetAttribute("WorldId")
        if worldCounts[w] then worldCounts[w] += 1 end
        if node:GetAttribute("Kind") == "Vendor" then hasVendor += 1 end
        if node:GetAttribute("Kind") == "Leaderboard" then hasLb = true end
    end
    check(worldCounts[1] > 20 and worldCounts[2] > 20 and worldCounts[3] > 20, "Map registry covers all 3 worlds")
    check(hasVendor == 3 and hasLb, "3 Vendors and Downtown Leaderboard registered")

    -- 2. Market attributes populated
    waitFor(function() return workspace:GetAttribute("HTCMarket1") ~= nil end, "Market ticker attributes set", 10)
    for w = 1, 3 do
        local m = workspace:GetAttribute("HTCMarket" .. w)
        check(type(m) == "number" and m >= 0.7 and m <= 2.0, "HTCMarket" .. w .. " in valid range")
    end

    -- 3. Faction choice, base claim, tycoon build, overclock switch
    for idx, plr in ipairs({a, b}) do
        City.Cleanup(plr)
        local r = invoke(plr, "ChooseFaction", {Faction = idx == 1 and "Offensive" or "Defensive"})
        if not (r.Ok and r.Result and r.Result.Ok) then
            Data.SetFaction(plr, idx == 1 and "Offensive" or "Defensive", true)
        end
    end
    waitFor(function() return Tycoon.GetPlot(a) ~= nil and Tycoon.GetPlot(b) ~= nil end, "Plots assigned", 15)
    local plotA = Tycoon.GetPlot(a)
    check(plotA:FindFirstChild("OverclockSwitch", true) ~= nil, "OverclockSwitch built on plot")
    local buyBelt = invoke(a, "BuyTycoon", {Id = "belt"})
    check(buyBelt.Ok and buyBelt.Result and buyBelt.Result.Ok, "Tycoon purchase succeeded via remote: " .. tostring(buyBelt.Result and buyBelt.Result.Message))

    -- 4. Real QTE hack through production remotes + independent per-district contest
    local worldFolder = workspace:WaitForChild("HackTheCity")
    local atm, prompt
    for _, m in ipairs(worldFolder.Hackables:GetChildren()) do
        local p = m:FindFirstChild("HackPrompt", true)
        if m:GetAttribute("WorldId") == 1 and m:GetAttribute("ObjectType") == "ATM" and p and p.Enabled and not m:GetAttribute("LockedByUserId") then
            atm = m
            prompt = p
            break
        end
    end
    check(atm ~= nil and prompt ~= nil and prompt.Parent:IsA("BasePart"), "Downtown ATM and HackPrompt exist")
    invoke(a, "SetAutoQTE", true)
    local part = prompt.Parent
    pcall(function() a:RequestStreamAroundAsync(part.Position) end)
    local dest = part.Position + part.CFrame.LookVector * 4 + Vector3.new(0, 1, 0)
    a.Character.HumanoidRootPart.AssemblyLinearVelocity = Vector3.zero
    a.Character:PivotTo(CFrame.lookAt(dest, part.Position))
    task.wait(0.35)
    local beforeHacks = Data.Get(a).TotalHacks
    local triggered = false
    local trigConn = prompt.Triggered:Connect(function(who)
        if who == a then triggered = true end
        print("[V3 SERVER PROMPT TRIGGERED]", who.Name, prompt:GetFullName())
    end)
    local holdRes = invoke(a, "HoldPrompt", prompt)
    check(holdRes.Ok, "Client held ATM ProximityPrompt: " .. tostring(holdRes.Result))
    waitFor(function() return Data.Get(a).TotalHacks > beforeHacks end, "Real QTE hack completes via remotes (triggered=" .. tostring(triggered) .. ", hacking=" .. tostring(a:GetAttribute("Hacking")) .. ", ram=" .. tostring(Data.Get(a).Ram) .. ")", 20)
    trigConn:Disconnect()
    invoke(a, "SetAutoQTE", false)
    waitFor(function() return worldFolder:GetAttribute("ContestOwner_1") == "Offensive" end, "World 1 contest flips to Offensive", 5)
    check(worldFolder:GetAttribute("ContestOwner_2") ~= "Offensive" and worldFolder:GetAttribute("ContestOwner_3") ~= "Offensive", "World 2 & 3 remain independent of World 1 hack")

    -- 5. Upload payout reflects Market * Territory
    Data.Transact(a, "StageUpload", function(d) d.Coins = 1000 d.Ram = 100 d.Internet = 6 d.Backpack = 4 return true end)
    local termA = plotA:FindFirstChild("UploadTerminal")
    pcall(function() a:RequestStreamAroundAsync(termA.Position) end)
    a.Character.HumanoidRootPart.AssemblyLinearVelocity = Vector3.zero
    a.Character:PivotTo(termA.CFrame + Vector3.new(0, 3, 0))
    task.wait(0.35)
    local m1 = workspace:GetAttribute("HTCMarket1") or 1
    local expectedPayout = Config.GetUploadPayout(100, m1, 1.15)
    local upRes = invoke(a, "Upload", {})
    check(upRes.Ok and upRes.Result.Ok, "Upload starts at base terminal")
    waitFor(function() return Data.Get(a).Ram <= 0.01 end, "Upload completes", 10)
    check(math.abs((Data.Get(a).Coins - 1000) - expectedPayout) <= 2, "Upload payout matches Market * Territory (" .. tostring(Data.Get(a).Coins - 1000) .. " vs " .. tostring(expectedPayout) .. ")")

    -- 6. Active Skills: cooldowns, EMP Dome 50% steal reduction, Arena skill block
    local arenaSpot = Vector3.new(0, 5, -140)
    a.Character:PivotTo(CFrame.new(arenaSpot))
    b.Character:PivotTo(CFrame.new(arenaSpot + Vector3.new(10, 0, 0)))
    task.wait(0.35)
    local sk1 = invoke(a, "Skill", {Slot = 1})
    check(sk1.Ok and sk1.Result.Ok, "Offensive DDoS skill activates outside safe zone")
    check((a:GetAttribute("HTCSkillReady1") or 0) > workspace:GetServerTimeNow(), "Skill cooldown attribute set")
    local domeRes = invoke(b, "Skill", {Slot = 1})
    check(domeRes.Ok and domeRes.Result.Ok, "Defensive EMP Dome activates")
    Data.Transact(a, "StagePvPA", function(d) d.Ram = 0 d.Backpack = 4 return true end)
    Data.Transact(b, "StagePvPB", function(d) d.Ram = 200 d.Backpack = 4 d.InsuranceCharges = 0 return true end)
    local atkRes = invoke(a, "Attack", {TargetUserId = b.UserId})
    check(atkRes.Ok and atkRes.Result.Ok, "PvP telegraph starts against EMP Dome target")
    waitFor(function() return Data.Get(a).Ram > 0 end, "PvP attack resolves against EMP Dome", 5)
    -- Base 35% of 200 = 70; EMP Dome blocks 50% => 35
    check(math.abs(Data.Get(a).Ram - 35) <= 1, "EMP Dome halves RAM steal (" .. tostring(Data.Get(a).Ram) .. " == 35)")

    -- Verify Arena blocks skills
    Data.Transact(a, "ClearA", function(d) d.Ram = 0 return true end)
    Data.Transact(b, "ClearB", function(d) d.Ram = 0 return true end)
    a:SetAttribute("CombatUntil", 0) b:SetAttribute("CombatUntil", 0)
    a:SetAttribute("StunnedUntil", 0) b:SetAttribute("StunnedUntil", 0)
    task.wait(0.1)
    invoke(a, "Expansion", {Op = "QueueArena"})
    invoke(b, "Expansion", {Op = "QueueArena"})
    waitFor(function() return a:GetAttribute("HTCActivityMode") == "Arena" end, "Arena match starts", 8)
    local blockedSkill = invoke(a, "Skill", {Slot = 2})
    check(blockedSkill.Ok and blockedSkill.Result.Ok == false, "Skills are blocked inside Fair Arena")
    invoke(a, "Expansion", {Op = "LeaveArena"})
    task.wait(0.4)

    -- 7. Drone 3-for-1 Fusion & favorite/equipped protection
    Data.Transact(a, "StageFusion", function(d)
        d.OwnedDrones = {
            {Uid = "f_eq", Id = "bit_bee"},
            {Uid = "f_fav", Id = "bit_bee"},
            {Uid = "f1", Id = "bit_bee"},
            {Uid = "f2", Id = "packet_pup"},
            {Uid = "f3", Id = "cache_cube"},
        }
        d.EquippedDrones = {"f_eq"}
        d.DroneFavorites = {f_fav = true}
        d.DroneLevels = {f1 = 2}
        d.Materials = 0
        return true
    end)
    local fuseRes = invoke(a, "Expansion", {Op = "Fuse", Rarity = "Common"})
    check(fuseRes.Ok and fuseRes.Result.Ok, "3-for-1 Common fusion succeeds")
    local pa = Data.Get(a)
    check(#pa.OwnedDrones == 3 and pa.DroneFavorites.f_fav == true and pa.EquippedDrones[1] == "f_eq", "Equipped and favorite drones preserved during fusion")
    check(pa.Materials == 15, "Fusion refunds 50% of L2 upgrade materials (15)")

    -- 8. Heist 2.0 Hazards (-5s alarm penalty)
    local hazardsFolder = worldFolder.Activities.Heist:FindFirstChild("Hazards")
    check(hazardsFolder ~= nil and #hazardsFolder:GetChildren() == 5, "3 LaserGrids and 2 Sentinel Turrets exist in Heist")
    invoke(a, "Expansion", {Op = "JoinHeist"})
    invoke(b, "Expansion", {Op = "JoinHeist"})
    invoke(a, "Expansion", {Op = "ReadyHeist"})
    invoke(b, "Expansion", {Op = "ReadyHeist"})
    local startH = invoke(a, "Expansion", {Op = "StartHeist"})
    check(startH.Ok and startH.Result.Ok, "Heist 2.0 starts")
    waitFor(function() return a:GetAttribute("HTCActivityMode") == "Heist" and not a.Character.HumanoidRootPart.Anchored end, "Heist active", 10)
    local beforeEnds = City.ExpansionSnapshot(a).Heist.EndsAt
    local grid1 = hazardsFolder:FindFirstChild("LaserGrid1")
    waitFor(function() return grid1:GetAttribute("Active") == true end, "LaserGrid1 activates", 6)
    a.Character:PivotTo(grid1.Volume.CFrame)
    waitFor(function() return City.ExpansionSnapshot(a).Heist.Alarm >= 1 end, "LaserGrid1 triggers alarm", 5)
    local afterEnds = City.ExpansionSnapshot(a).Heist.EndsAt
    check(afterEnds <= beforeEnds - 4, "Heist hazard reduces timer by 5s")
    invoke(a, "Expansion", {Op = "LeaveHeist"})
    task.wait(0.4)

    -- 9. Daily claim & Login streak idempotency
    local today = Config.GetDayKey(os.time())
    local q1 = Config.GetDailyQuests(today)[1]
    Data.Transact(a, "StageDaily", function(d)
        d.Daily = {Day = today, Progress = {q1.Target, 0, 0}, Claimed = {false, false, false}}
        return true
    end)
    local dc1 = invoke(a, "Expansion", {Op = "ClaimDaily", Index = 1})
    local dc2 = invoke(a, "Expansion", {Op = "ClaimDaily", Index = 1})
    check(dc1.Ok and dc1.Result.Ok and dc2.Ok and dc2.Result.Ok == false, "Daily mission claim is idempotent")
    local ls1 = invoke(a, "Expansion", {Op = "ClaimStreak"})
    local ls2 = invoke(a, "Expansion", {Op = "ClaimStreak"})
    check(ls1.Ok and ls1.Result.Ok and ls2.Ok and ls2.Result.Ok == false, "Login streak claim is idempotent")

    -- 10. Plaza Leaderboard populated
    local lb = worldFolder:FindFirstChild("LeaderboardHologram", true)
    check(lb ~= nil, "LeaderboardHologram exists")
    waitFor(function()
        local row1 = lb.Board_Coins.LeaderboardGui.Row1
        return row1.Text ~= "1. ---"
    end, "Leaderboard Row1 populated", 20)

    -- 11. Client UI checks (SkillBar, Minimap toggle, World 3 global map, TextScale 1.3 portrait bounds)
    local uiRes = invoke(a, "RunClientUI", {})
    check(uiRes.Ok and uiRes.Result, "Client UI v3 checks passed: " .. tostring(uiRes.Result))
    checks += tonumber(uiRes.Result) or 0
end, debug.traceback)

for _, plr in ipairs({a, b}) do
    if plr.Parent == Players then
        control:FireClient(plr, "End", "Finish")
        City.Cleanup(plr)
    end
end
conn:Disconnect()
folder:Destroy()
for _, drv in ipairs(drivers) do if drv.Parent then drv:Destroy() end end
assert(okRun, errRun)
print("[HTC V3] PASS", checks, "assertions")
