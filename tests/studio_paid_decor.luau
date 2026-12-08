-- Isolated Studio visual entitlement fixture, never publish. No billing API,
-- receipt callback, datastore write or purchase prompt is invoked. Profile state
-- is staged directly ONLY for verifying production render/equip contracts.
assert(game:GetService("RunService"):IsStudio(),"Studio diagnostic only")
local Players=game:GetService("Players")
local Data=require(game.ServerScriptService:WaitForChild("4_DataAndFactionManager"))
local Tycoon=require(game.ServerScriptService:WaitForChild("5_TycoonEngine"))
local player=Players:GetPlayers()[1]
assert(player and Data.Get(player),"Loaded Studio account required")
assert(player:GetAttribute("SaveStatus")=="Studio session only","Temporary session data required; never stage paid rights in a persistent account")
local function copy(value)
    if type(value)~="table" then return value end
    local result={} for key,item in pairs(value) do result[key]=copy(item) end return result
end
local original=copy(Data.Get(player))
local checks=0
local function check(ok,message) checks+=1 assert(ok,message) end
local function waitFor(predicate,message)
    local deadline=os.clock()+8
    repeat if predicate() then return end task.wait(.1) until os.clock()>=deadline
    error(message)
end
local function decoration()
    local plot=Tycoon.GetPlot(player)
    return plot and plot:FindFirstChild("NeonDecor",true)
end
local success,failure=xpcall(function()
    local profile=Data.Get(player)
    if not profile.Faction then profile.Faction="Offensive" Data.Touch(player) end
    check(Tycoon.AssignPlot(player)~=nil,"Plot assigned for cosmetic fixture")
    profile.Monetization.Owned.NeonDecor=nil profile.Monetization.Selected.Decor=""
    Data.Touch(player) Tycoon.Rebuild(player)
    local plot=Tycoon.GetPlot(player)
    local physicalData=plot:FindFirstChild("PhysicalData",true)
    local income=Tycoon.GetIncome(player)
    check(physicalData~=nil,"Production cube container exists before cosmetic selection")
    check(not decoration(),"Unowned base has no paid decoration")
    check(not Data.SelectCosmetic(player,{Slot="Decor",Id="NeonDecor"}),"Actual selection rejects unowned decoration")
    profile.Monetization.Owned.NeonDecor=true
    Data.Touch(player)
    check(Data.SelectCosmetic(player,{Slot="Decor",Id="NeonDecor"}),"Actual selection accepts staged owned decoration")
    waitFor(function() return decoration()~=nil end,"Paid decoration renders from production attribute listener")
    local display=decoration() local count=0 local lod2,lod3=0,0
    check(display.ModelStreamingMode==Enum.ModelStreamingMode.Atomic,"Paid decoration streams atomically")
    check(plot:FindFirstChild("PhysicalData",true)==physicalData and Tycoon.GetIncome(player)==income,"Equipping cosmetic preserves production container and income")
    for _,item in ipairs(display:GetDescendants()) do
        if item:IsA("BasePart") then
            count+=1
            check(item.Anchored and not item.CanCollide and not item.CanTouch and not item.CanQuery,"Paid trim cannot affect movement or rays")
            check(not item.CastShadow,"Paid trim creates no extra shadow load")
            local level=item:GetAttribute("HTCDetailLevel")
            check(level==2 or level==3,"Paid trim participates in optional detail registry")
            if level==2 then lod2+=1 else lod3+=1 end
        end
        check(not item:IsA("Light") and not item:IsA("ParticleEmitter"),"Paid decor has no unbounded light/particle load")
    end
    check(count==30,"Paid decor is bounded to thirty cosmetic parts")
    check(lod2==6 and lod3==24,"Paid trim uses six medium and twenty-four small optional details")
    local snapshot=Data.Snapshot(player)
    check(snapshot.Monetization.Receipts==nil and snapshot.Monetization.Selected.Decor=="NeonDecor","Sanitized snapshot exposes selected entitlement only")
    check(Data.SelectCosmetic(player,{Slot="Decor",Id=""}),"Actual selection clears paid decoration")
    waitFor(function() return decoration()==nil end,"Paid decoration removed on unequip")
    check(plot:FindFirstChild("PhysicalData",true)==physicalData and Tycoon.GetIncome(player)==income,"Unequipping cosmetic preserves production container and income")
end,debug.traceback)
local profile=Data.Get(player)
table.clear(profile) for key,value in pairs(original) do profile[key]=value end
Data.Touch(player)
if original.Faction then Tycoon.Rebuild(player) else Tycoon.Release(player) end
assert(success,failure)
print("[HTC PAID DECOR PASS]",checks,"assertions; staged Studio ownership restored; no paid transaction")
