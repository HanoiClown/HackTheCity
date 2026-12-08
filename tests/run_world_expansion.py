"""Exercise production tycoon decision helpers with no Roblox renderer required."""
from pathlib import Path
import re
import subprocess

root = Path(__file__).resolve().parents[1]
source = (root / "src/5_TycoonEngine.lua").read_text(encoding="utf-8-sig")
config = (root / "src/1_GameConfig.lua").read_text(encoding="utf-8-sig")
def helper(name, public=False):
    prefix = "function Tycoon\\." if public else "local function "
    match = re.search(r"(?ms)^" + prefix + re.escape(name) + r"\(.*?^end", source)
    assert match, "Missing production function " + name
    return match.group(0)

script = '''local Color3={fromRGB=function(r,g,b) return {R=r/255,G=g/255,B=b/255} end}
local Vector3={new=function(x,y,z) return {X=x,Y=y,Z=z} end}
local Config=(function()
''' + config + '\nend)()\n'
script += '''
local Tycoon,states={},{}
local player={Mode="City",Epoch=0}
function player:GetAttribute(name) if name=="HTCActivityMode" then return self.Mode elseif name=="HTCActivityEpoch" then return self.Epoch end return nil end
local profile={Faction="Offensive",Rebirths=0,Coins=2000,Purchases={},OwnedDrones={},EquippedDrones={},Decor={Owned={cyan=true,terminal=true,rookie=true},Selected={Theme="cyan",Sign="terminal",Trophy="rookie"}}}
states[player]={}
local inBase,current,applied=true,true,0
local function clock() return 10 end
local function isStateCurrent() return current end
local function atOwnedBase() return inBase end
local function applyBaseDecor() applied+=1 end
local function renderPurchase() end
local function refreshButtons() end
local function copy(t) local out={} for k,v in pairs(t) do out[k]=type(v)=="table" and copy(v) or v end return out end
local Data={Get=function() return profile end}
local travelCallback, pivots = nil, 0
local character={PivotTo=function() pivots+=1 end}
local characterRoot={Parent=character}
player.Character=character
function player:RequestStreamAroundAsync() if travelCallback then travelCallback() end end
local function rootAndHumanoid() return characterRoot end
local function cancelUpload() end
local CFrame={new=function() return {} end}
Data.Touch=function() end
local events={}
Data.RecordEvent=function(_,kind,amount,detail) table.insert(events,{Kind=kind,Amount=amount,Detail=detail}) end
Data.SpendCoins=function(_,cost) if profile.Coins<cost then return false end profile.Coins-=cost return true end
function Data.Transact(_,_,mutator)
    local draft=copy(profile)
    local ok,message,result=mutator(draft)
    if ok then profile=draft end
    return ok,message,result
end
'''
for name in ("cityMode", "activityFailure", "incomeMultiplier", "isPassive", "decorDefinition", "paidNeonSelected", "purchaseFailure"):
    script += helper(name) + '\n'
for name in ("GetIncome", "GetPurchasePreview", "GetPurchasePreviews", "ApplyDecor", "Purchase", "TeleportHome"):
    script += helper(name, True) + '\n'
script += '''
local checks=0
local function check(value,message) assert(value,message) checks+=1 end
local function near(a,b) return math.abs(a-b)<0.000001 end
check(not paidNeonSelected(nil),"missing cosmetic profile fails closed")
check(not paidNeonSelected({Monetization="NeonDecor"}),"malformed cosmetics fail closed")
check(not paidNeonSelected({Monetization={Owned={},Selected={Decor="NeonDecor"}}}),"forged selection without entitlement has no visual grant")
check(not paidNeonSelected({Monetization={Owned={NeonDecor=true},Selected={Decor=""}}}),"owned but unequipped neon remains hidden")
check(paidNeonSelected({Monetization={Owned={NeonDecor=true},Selected={Decor="NeonDecor"}}}),"owned selected neon renders")
local server=Config.GetTycoonButton("server1")
local preview=Tycoon.GetPurchasePreview(player,"server1")
check(near(preview.Increment,server.Income),"passive preview uses real rate")
check(preview.PaybackSeconds==math.ceil(server.Cost/server.Income),"payback uses effective income")
profile.Specialization="Production"
local upgraded=Tycoon.GetPurchasePreview(player,"server1")
check(near(upgraded.Increment,server.Income*Config.GetIncomeMultiplier(profile)),"specialization preview equals payout multiplier")
profile.Purchases.server1=true
check(near(Tycoon.GetIncome(player),upgraded.Increment),"actual passive income matches preview")
profile.Purchases.belt=true
profile.Purchases.dropper1=true
local dropper=Config.GetTycoonButton("dropper1")
local upgrade=Config.GetTycoonButton("upgrade1")
preview=Tycoon.GetPurchasePreview(player,"upgrade1")
check(preview.Mode=="Conveyor estimate","transport is labelled an estimate")
check(near(preview.Increment,dropper.DropValue/dropper.Interval*(upgrade.UpgradeMultiplier-1)*Config.GetIncomeMultiplier(profile)),"upgrader estimates only additional existing dropper yield")
check(Tycoon.GetPurchasePreview(player,"belt").PaybackSeconds==nil,"infrastructure has no fabricated passive payback")
check(Tycoon.GetPurchasePreview(player,"unknown")==nil,"unknown upgrades have no fabricated preview")
local all=Tycoon.GetPurchasePreviews(player)
for _,button in ipairs(Config.TycoonButtons) do check(all[button.Id]~=nil,"every configured button has a preview") end

local before=profile.Coins
check(Tycoon.ApplyDecor(player,{Id="sunset",Cost=-10000})==true,"valid theme bought using catalog price")
check(profile.Coins==before-300 and profile.Decor.Owned.sunset and profile.Decor.Selected.Theme=="sunset","theme purchase is owned, selected and charged once")
check(Tycoon.ApplyDecor(player,{Id="sunset"})==true and profile.Coins==before-300,"reselecting owned theme is free")
check(Tycoon.ApplyDecor(player,{Id="veteran"})==false,"rebirth-gated trophy remains locked")
profile.Coins=0
check(Tycoon.ApplyDecor(player,{Id="rack"})==false and not profile.Decor.Owned.rack,"insufficient balance changes neither ownership nor selection")
check(Tycoon.ApplyDecor(player,{Id="unknown"})==false,"unknown decor rejected")
check(Tycoon.ApplyDecor(player,"sunset")==false,"malformed decor rejected")
inBase=false
check(Tycoon.ApplyDecor(player,{Id="cyan"})==false,"decor must be selected at owned base")
inBase=true
for _,mode in ipairs({"Arena","Heist","Unknown"}) do
    player.Mode=mode
    check(Tycoon.ApplyDecor(player,{Id="cyan"})==false,"activity blocks decoration")
    check(Tycoon.Purchase(player,"server1")==false,"activity blocks purchase before mutation")
    check(Tycoon.TeleportHome(player,false)==false,"activity blocks voluntary home")
end
player.Mode="City"
check(applied==2,"only committed decor transactions alter base visuals")
profile.Purchases.server1=nil
profile.Coins=server.Cost
check(Tycoon.Purchase(player,"server1")==true and profile.Coins==0,"real base purchase deducts its catalog cost")
check(#events==2 and events[1].Kind=="Spend" and events[1].Amount==server.Cost and events[2].Kind=="Purchase" and events[2].Amount==1,"base purchase records exact cash expense separately from objective count")
check(Tycoon.Purchase(player,"server1")==false and #events==2,"duplicate base purchase neither charges nor records another expense")
profile.Ram=0
states[player].Origin=setmetatable({Position={}}, {__mul=function() return {} end})
travelCallback=function() player.Mode="Arena" end
check(Tycoon.TeleportHome(player,true)==false and pivots==0,"forced cleanup home cannot overwrite a new arena started during streaming")
player.Mode="City"
travelCallback=function() player.Mode="Heist" end
check(Tycoon.TeleportHome(player,true)==false and pivots==0,"forced cleanup home cannot overwrite a new heist started during streaming")
player.Mode="City"
travelCallback=function() current=false end
check(Tycoon.TeleportHome(player,true)==false and pivots==0,"forced home rejects a changed session after streaming")
current=true
travelCallback=function() player.Epoch+=2 end
check(Tycoon.TeleportHome(player,true)==false and pivots==0,"home rejects enter-and-leave activity cycle during streaming even when mode returns to City")
travelCallback=nil
check(Tycoon.TeleportHome(player,true)==true and pivots==1,"unchanged forced cleanup home still succeeds")
print("[HTC WORLD EXPANSION] PURE PASS",checks,"assertions")
'''
target = root / "tests/generated_world_expansion.luau"
target.write_text(script, encoding="utf-8")
result = subprocess.run([str(root / "tools/luau/luau.exe"), str(target)], capture_output=True, text=True)
print(result.stdout, end="")
print(result.stderr, end="")
raise SystemExit(result.returncode)
