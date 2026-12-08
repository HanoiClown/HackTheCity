-- Temporary two-client Studio integration. Never publish this fixture.
-- Pre-create disabled LocalScript child ExpansionDriver from the marked block.
--[====[EXPANSION_LOCAL_SOURCE
assert(game:GetService("RunService"):IsStudio())
local player=game.Players.LocalPlayer
local folder=game.ReplicatedStorage:WaitForChild("HTCExpansionDiagnostic",20)
local control=folder:WaitForChild("Control")
local action=game.ReplicatedStorage:WaitForChild("HTCRemotes"):WaitForChild("Action")
local connection
connection=control.OnClientEvent:Connect(function(id,name,payload)
    if name=="Finish" then connection:Disconnect() script:Destroy() return end
    local ok,result=pcall(function() return action:InvokeServer(name,payload) end)
    control:FireServer(id,ok,result)
end)
control:FireServer("Ready",true)
EXPANSION_LOCAL_SOURCE
]====]
assert(game:GetService("RunService"):IsStudio(),"Studio diagnostic only")
local Players=game:GetService("Players")
local Data=require(game.ServerScriptService["4_DataAndFactionManager"])
local City=require(game.ServerScriptService["6_CityHackingAndPvP"])
local Tycoon=require(game.ServerScriptService["5_TycoonEngine"])
local Config=require(game.ReplicatedStorage["1_GameConfig"])
local checks=0
local function check(value,message) checks+=1 assert(value,message) end
local function waitFor(predicate,message,seconds)
    local deadline=os.clock()+(seconds or 15)
    repeat if predicate() then return end task.wait(.1) until os.clock()>=deadline
    error(message)
end
waitFor(function() return #Players:GetPlayers()>=2 and workspace:GetAttribute("HTCServerReady") end,"Two ready clients required",60)
local a,b=Players:GetPlayers()[1],Players:GetPlayers()[2]
waitFor(function() return Data.Get(a) and Data.Get(b) and a.Character and b.Character and a.Character:FindFirstChild("HumanoidRootPart") and b.Character:FindFirstChild("HumanoidRootPart") end,"Loaded avatars required",30)
local originals={[a]=Data.Snapshot(a),[b]=Data.Snapshot(b)}
local folder=Instance.new("Folder") folder.Name="HTCExpansionDiagnostic" folder.Parent=game.ReplicatedStorage
local control=Instance.new("RemoteEvent") control.Name="Control" control.Parent=folder
local replies={} local drivers={}
local connection=control.OnServerEvent:Connect(function(player,id,ok,result)
    replies[player]=replies[player] or {} replies[player][id]={Ok=ok,Result=result}
end)
for _,player in ipairs({a,b}) do
    local container=player:WaitForChild("PlayerGui",10)
    check(container~=nil,"PlayerGui available for temporary client driver")
    local driver=script.ExpansionDriver:Clone() driver.Disabled=false driver.Parent=container table.insert(drivers,driver)
end
local serial=0
local function invoke(player,op,payload,action)
    serial+=1 local id=tostring(serial)
    payload=payload or {} if not action then payload.Op=op end
    control:FireClient(player,id,action or "Expansion",payload)
    waitFor(function() return replies[player] and replies[player][id] end,"Client action timeout: "..op)
    local reply=replies[player][id]
    replies[player][id]=nil
    check(reply.Ok and type(reply.Result)=="table","RemoteFunction roundtrip: "..op)
    return reply.Result
end
local function act(player,op,payload)
    local result=invoke(player,op,payload) check(result.Ok,op..": "..tostring(result.Message)) return result
end
local function at(player,name)
    local part=workspace.HackTheCity.Activities:FindFirstChild(name,true)
    check(part and part:IsA("BasePart"),"Generated station "..name)
    player.Character:PivotTo(part.CFrame+Vector3.new(0,5,0))
    player.Character.HumanoidRootPart.AssemblyLinearVelocity=Vector3.zero
end
local success,failure=xpcall(function()
    waitFor(function() return replies[a] and replies[a].Ready and replies[b] and replies[b].Ready end,"Both actual clients connected")
    for i,player in ipairs({a,b}) do
        City.Cleanup(player)
        Data.SetFaction(player,i==1 and "Offensive" or "Defensive",true)
        check(Data.Transact(player,"Fixture",function(p)
            p.Coins=100000 p.Ram=0 p.Rebirths=1 p.World=1 p.Specialization=""
            p.OwnedDrones={{Uid="test-first-"..i,Id="bit_bee"},{Uid="test-duplicate-"..i,Id="bit_bee"}}
            p.EquippedDrones={"test-first-"..i} p.Materials=30 return true
        end),"Stage isolated Studio profile")
        Tycoon.Rebuild(player)
    end
    local p=Data.Get(a)
    act(a,"Favorite",{Uid="test-duplicate-1"})
    check(not invoke(a,"Salvage",{Uid="test-duplicate-1"}).Ok,"Favorite prevents salvage through actual remote")
    act(a,"Favorite",{Uid="test-duplicate-1"}) act(a,"Salvage",{Uid="test-duplicate-1"})
    check(p.Materials==33 and #p.OwnedDrones==1,"Salvage exact inventory/material result")
    act(a,"UpgradeDrone",{Uid="test-first-1"}) check(p.Materials==23 and p.DroneLevels["test-first-1"]==1,"Drone upgrade effect persisted in live profile")
    act(a,"SaveLoadout",{Slot=1}) act(a,"EquipLoadout",{Slot=1})
    act(a,"Specialize",{Id="Hacking"}) check(p.Specialization=="Hacking","Specialization authoritative")
    act(a,"BuyInsurance") check(p.InsuranceCharges==1,"Insurance purchased once")
    local cash=p.Coins check(not invoke(a,"BuyInsurance").Ok and p.Coins==cash,"Duplicate insurance rejected without charge")
    for _,player in ipairs({a,b}) do act(player,"JoinHeist") act(player,"ReadyHeist") end
    act(a,"StartHeist")
    waitFor(function() return a:GetAttribute("HTCActivityMode")=="Heist" and b:GetAttribute("HTCActivityMode")=="Heist" end,"Both crew modes")
    waitFor(function() return not a.Character.HumanoidRootPart.Anchored and not b.Character.HumanoidRootPart.Anchored end,"Stream travel releases anchors",8)
    check(not invoke(a,"Home",{},"Home").Ok,"Remote city travel blocked during heist")
    for _,player in ipairs({a,b}) do at(player,"Vault") end
    local index=1
    while City.ExpansionSnapshot(a).Heist.Stage=="Vault" do
        act(index%2==1 and a or b,"HeistInteract") index+=1 task.wait(1.6)
    end
    check(City.ExpansionSnapshot(a).Heist.Stage=="Extract","Live crew reaches extraction stage")
    for _,player in ipairs({a,b}) do at(player,"Extract") end
    cash=p.Coins
    while City.ExpansionSnapshot(a).Heist.Phase=="Running" do
        act(index%2==1 and a or b,"HeistInteract") index+=1 task.wait(1.6)
    end
    check(p.Coins==cash+Config.Expansion.HeistReward and p.Stats.Heists==1,"Actual cooperative heist pays once")
    check(not invoke(a,"HeistInteract").Ok and p.Coins==cash+Config.Expansion.HeistReward,"Completion replay rejected")
    for _,player in ipairs({a,b}) do act(player,"QueueArena") end
    waitFor(function() return City.ExpansionSnapshot(a).Arena.Active end,"Arena match begins")
    waitFor(function() return not a.Character.HumanoidRootPart.Anchored and not b.Character.HumanoidRootPart.Anchored end,"Arena streaming finished",8)
    check(a.Character.Humanoid.WalkSpeed==18 and b.Character.Humanoid.WalkSpeed==18,"Equal movement in real engine")
    check(not invoke(a,"Upload",{},"Upload").Ok,"Ordinary upload blocked in arena")
    local ramA,ramB=p.Ram,Data.Get(b).Ram
    local arenaRoot=workspace.HackTheCity.Activities.Arena.SpawnA
    local function duelPositions()
        a.Character:PivotTo(arenaRoot.CFrame+Vector3.new(0,5,0))
        b.Character:PivotTo(arenaRoot.CFrame+Vector3.new(12,5,0))
    end
    duelPositions() act(b,"Dodge")
    local result=invoke(a,"Attack",{TargetUserId=b.UserId},"Attack") check(result.Ok,"Telegraphed arena attack accepted")
    task.wait(.7)
    check(City.ExpansionSnapshot(a).Arena.Score==0,"Server dodge prevents arena point")
    cash=p.Coins
    for i=1,Config.Expansion.ArenaScoreToWin do
        task.wait(2.1) duelPositions()
        result=invoke(a,"Attack",{TargetUserId=b.UserId},"Attack") check(result.Ok,"Arena shot "..i)
        task.wait(.8)
    end
    check(not City.ExpansionSnapshot(a).Arena.Active and p.Coins==cash+Config.Expansion.ArenaReward,"Arena completes and pays exact reward")
    check(p.Ram==ramA and Data.Get(b).Ram==ramB,"Arena leaves normal RAM unchanged")
    check(a:GetAttribute("HTCActivityMode")=="City" and b:GetAttribute("HTCActivityMode")=="City","Both clients exit arena mode")
    for _,player in ipairs({a,b}) do act(player,"JoinHeist") act(player,"ReadyHeist") end
    act(a,"StartHeist") act(b,"LeaveHeist")
    check(City.ExpansionSnapshot(a).Heist.Phase=="Idle" and a:GetAttribute("HTCActivityMode")=="City","Crew departure cancels and restores all players")
end,debug.traceback)
for _,player in ipairs({a,b}) do
    City.Cleanup(player)
    local original=originals[player]
    Data.Transact(player,"Restore fixture",function(draft)
        local revision=draft.SessionRevision+1 table.clear(draft)
        for key,value in pairs(original) do draft[key]=value end draft.SessionRevision=revision
        return true
    end)
    Tycoon.Rebuild(player) Tycoon.TeleportHome(player,true)
    control:FireClient(player,"done","Finish")
end
connection:Disconnect()
for _,driver in ipairs(drivers) do driver:Destroy() end
folder:Destroy()
assert(success,failure)
print("[HTC EXPANSION] PASS "..checks.." assertions; two real clients, inventory, insurance, cooperative heist, arena telegraph/dodge, guards, cleanup")
