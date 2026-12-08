"""Run actual server shop/dispatch functions against deterministic API boundaries.

No MarketplaceService call reaches Roblox and no purchase window is opened.
The production functions are extracted afresh on each run; only external services,
account eligibility and scheduler/network boundaries are replaced.
"""
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / "src/7_GameServer.lua").read_text(encoding="utf-8-sig")
config = (ROOT / "src/1_GameConfig.lua").read_text(encoding="utf-8-sig")

def function(name):
    match = re.search(r"(?ms)^(?:local )?function " + re.escape(name) + r"\(.*?^end", source)
    assert match, "Production function missing: " + name
    return match[0]

script = '''local Color3={fromRGB=function(r,g,b) return {R=r/255,G=g/255,B=b/255} end}
local Vector3={new=function(x,y,z) return {X=x,Y=y,Z=z} end}
local Config=(function()
''' + config + '\nend)()\n'
script += '''
local now, unix = 1000, 2000000
local os={clock=function() return now end,time=function() return unix end}
local game={GameId=Config.Monetization.UniverseId}
local Enum={InfoType={Product="Product"},ProductPurchaseDecision={PurchaseGranted="GRANTED",NotProcessedYet="RETRY"}}
local RunService={Studio=false,IsStudio=function(self) return self.Studio end}
local workspace={GetServerTimeNow=function() return now end}
local shop={Cache={},Pending={}}
local started,shuttingDown=true,false
local handlers={}
local prompts,fetches,checks,pushes=0,0,0,0
local fetchHook,fetchFailure,promptFailure,fetchInfo,receiptFailure,receiptResult
local accountReady,safe,rateAllowed,modeAllowed=true,true,true,true
local profile
local player={UserId=123,Attributes={}}
function player:GetAttribute(name) return self.Attributes[name] end
local function freshCharacter()
    return {Humanoid={Health=100},FindFirstChildOfClass=function(self) return self.Humanoid end}
end
local Players={GetPlayerByUserId=function(_,id) return id==player.UserId and player or nil end}
local Data={Get=function() return profile end,CanPurchase=function() return accountReady,"Account blocked" end}
Data.ProcessReceipt=function()
    if receiptFailure then error("Receipt boundary failure") end
    return receiptResult
end
local Tycoon={IsSafe=function() return safe end}
local City={CanPerform=function() return modeAllowed,"Activity blocked" end}
local function allowed() return rateAllowed end
local function pushState() pushes+=1 end
local function warn() end
local MarketplaceService={}
function MarketplaceService:GetProductInfoAsync(id,kind)
    fetches+=1
    local hook=fetchHook;fetchHook=nil
    if hook then hook() end
    if fetchFailure then error("Product information unavailable") end
    return fetchInfo or {PriceInRobux=49,IsForSale=true,Name="Verified Roblox product"}
end
function MarketplaceService:PromptProductPurchase(customer,id)
    if promptFailure then error("Prompt unavailable") end
    assert(customer==player and type(id)=="number","Only resolved player/catalog ID may reach Marketplace")
    prompts+=1
end
local finishedCallback
MarketplaceService.PromptProductPurchaseFinished={Connect=function(_,callback) finishedCallback=callback end}
local function check(value,message) checks+=1 assert(value,message) end
local function reset()
    now,unix=1000,2000000
    profile={Faction="Offensive",SessionRevision=1,Monetization={Owned={},Boosts={IncomeUntil=0,UploadUntil=0}}}
    player.Attributes={HTCActivityMode="City"}
    player.Character=freshCharacter()
    player.Parent=Players
    shop.Cache,shop.Pending={},{}
    fetchHook,fetchFailure,promptFailure,fetchInfo=nil,false,false,nil
    receiptFailure,receiptResult=false,false
    accountReady,safe,rateAllowed,modeAllowed=true,true,true,true
    started,shuttingDown=true,false
    prompts,fetches,pushes=0,0,0
    RunService.Studio=false
    game.GameId=Config.Monetization.UniverseId
end
'''
for name in ("finite", "shortString", "isAlive", "response", "shop.Product", "shop.Enabled", "shop.Fetch", "shop.Snapshot", "shop.IsPending", "shop.CanPrompt"):
    script += function(name) + '\n'
script += 'local function snapshot() return profile and {Shop=shop.Snapshot(profile)} or nil end\n'
for name in ("handlers.PurchaseProduct", "handlers.GetState", "dispatch"):
    script += function(name) + '\n'
receipt = re.search(r"(?ms)^MarketplaceService\.ProcessReceipt=function\(receipt\).*?^end", source)
finished = re.search(r"(?ms)^MarketplaceService\.PromptProductPurchaseFinished:Connect\(function\(.*?^end\)", source)
assert receipt and finished, "Receipt/prompt completion adapter missing"
script += receipt[0] + '\n' + finished[0] + '\n'
script += '''
local sku="NeonDecor"
local function buy(payload) if payload==nil then payload={Key=sku} end return dispatch(player,"PurchaseProduct",payload) end
reset()
local product=shop.Product(sku)
check(product~=nil,"Use the actual configured cosmetic")
shop.Fetch(product)
shop.Snapshot(profile)
handlers.GetState(player)
check(prompts==0,"Catalog fetch, shop snapshot and GetState never open a purchase automatically")
local result=buy()
check(result.Ok and prompts==1,"An explicit valid click opens one marketplace prompt")
check(not profile.Monetization.Owned.NeonDecor,"Opening a prompt grants no entitlement")
check(not buy().Ok and prompts==1,"A second click is blocked while purchase is pending")
now+=600
check(not buy().Ok and prompts==1,"An open marketplace window remains pending after the fetch timeout")
finishedCallback(player.UserId+1,product.ProductId,false)
check(shop.IsPending(player),"Another player's canceled prompt cannot clear this user's purchase")
finishedCallback(player.UserId,product.ProductId,false)
check(shop.Pending[player]==nil and not profile.Monetization.Owned.NeonDecor,"Cancellation clears pending without granting the item")

for _,payload in ipairs({false,12,"NeonDecor",{Key=false},{Key=12},{Key=""},{Key=string.rep("x",49)},{Key="not-a-product"},{ProductId=product.ProductId}}) do
    reset()
    check(not buy(payload).Ok and prompts==0 and fetches==0,"Malformed/unknown SKU cannot fetch or prompt")
end
reset();RunService.Studio=true
check(not buy().Ok and fetches==0 and prompts==0,"Studio cannot trigger a paid purchase")
reset();game.GameId=0
check(not buy().Ok and fetches==0,"Wrong universe cannot fetch purchase info")
reset();accountReady=false
check(not buy().Ok and fetches==0,"Lease/storage/account eligibility is checked before yielding for price")
reset();profile.Monetization.Owned.NeonDecor=true
check(not buy().Ok and fetches==0,"Owned cosmetic cannot be purchased again")
reset();profile.Monetization.Boosts.IncomeUntil=unix+86400
check(not buy({Key="IncomeBoost"}).Ok and fetches==0,"Boost duration cap prevents another purchase")

for _,change in ipairs({
    function() safe=false end,
    function() player.Attributes.HTCActivityMode="Arena" end,
    function() player.Attributes.HTCActivityMode="Heist" end,
    function() player.Attributes.Hacking=true end,
    function() player.Attributes.Uploading=true end,
    function() player.Attributes.CombatUntil=now+10 end,
    function() player.Attributes.StunnedUntil=now+10 end,
    function() player.Character.Humanoid.Health=0 end,
    function() player.Character=nil end,
    function() modeAllowed=false end,
    function() profile.Faction=nil end,
    function() shuttingDown=true end,
    function() started=false end,
    function() rateAllowed=false end,
}) do
    reset();change()
    check(not buy().Ok and fetches==0 and prompts==0,"Unsafe/busy/unready/rate-blocked request never reaches the marketplace")
end

for _,change in ipairs({
    function() safe=false end,
    function() player.Attributes.HTCActivityMode="Arena" end,
    function() player.Attributes.Hacking=true end,
    function() player.Attributes.Uploading=true end,
    function() player.Attributes.CombatUntil=now+10 end,
    function() player.Attributes.StunnedUntil=now+10 end,
    function() player.Character.Humanoid.Health=0 end,
    function() accountReady=false end,
    function() profile.Monetization.Owned.NeonDecor=true end,
    function() profile.SessionRevision+=1 end,
    function() profile={Faction="Offensive",SessionRevision=1,Monetization={Owned={},Boosts={}}} end,
    function() profile=nil end,
}) do
    reset();fetchHook=change
    check(not buy().Ok and fetches==1 and prompts==0 and shop.Pending[player]==nil,"Conditions changed during price loading cancel and release the request")
end
reset();fetchFailure=true
check(not buy().Ok and shop.Pending[player]==nil and prompts==0,"Failed price loading releases pending without a prompt")
reset();fetchInfo={PriceInRobux=49,IsForSale=false}
check(not buy().Ok and prompts==0,"Off-sale item does not prompt")
reset();fetchInfo={PriceInRobux=0/0,IsForSale=true}
check(not buy().Ok and prompts==0,"Non-finite marketplace price is rejected")
reset();promptFailure=true
check(not buy().Ok and shop.Pending[player]==nil,"Failed Marketplace prompt releases pending")
reset()
local nested
fetchHook=function() nested=buy() end
check(buy().Ok and not nested.Ok and prompts==1 and fetches==1,"An in-flight price request cannot be reentered by another click")

reset()
shop.Pending[player]={Until=now+10,Prompted=true,ProductId=product.ProductId}
receiptResult=false
check(MarketplaceService.ProcessReceipt({PlayerId=player.UserId})==Enum.ProductPurchaseDecision.NotProcessedYet and shop.Pending[player]~=nil,"Unpersisted receipt is retried")
receiptFailure=true
check(MarketplaceService.ProcessReceipt({PlayerId=player.UserId})==Enum.ProductPurchaseDecision.NotProcessedYet,"Receipt errors never acknowledge delivery")
receiptFailure=false;receiptResult=true
check(MarketplaceService.ProcessReceipt({PlayerId=player.UserId})==Enum.ProductPurchaseDecision.PurchaseGranted and shop.Pending[player]~=nil,"Durable success acknowledges delivery without clearing a potentially newer prompt")
check(prompts==0,"Receipt acknowledgement never opens another purchase window")

reset()
local oldProduct=shop.Product("Tip5")
check(buy({Key="Tip5"}).Ok,"First explicit product request opens")
finishedCallback(player.UserId,oldProduct.ProductId,false)
check(buy({Key=sku}).Ok and prompts==2,"A different product can open after the first window closes")
local currentPending=shop.Pending[player]
receiptResult=true
MarketplaceService.ProcessReceipt({PlayerId=player.UserId,ProductId=oldProduct.ProductId})
check(shop.Pending[player]==currentPending,"Delayed receipt for old product preserves newer pending prompt")
finishedCallback(player.UserId,oldProduct.ProductId,false)
check(shop.Pending[player]==currentPending,"Delayed completion for different old product preserves newer prompt")
finishedCallback(player.UserId,product.ProductId,false)
check(shop.Pending[player]==nil and not profile.Monetization.Owned.NeonDecor,"Matching completion clears prompt only; it never grants entitlement")

-- Long product-info latency must not let an obsolete request prompt after a
-- newer request has taken its place. This fails the old timestamp-only guard.
reset()
local second
fetchHook=function()
    now+=61
    second=buy()
end
local first=buy()
check(prompts<=1,"A slow stale price request must never open a second purchase window")
check((second and second.Ok) or first.Ok,"One current explicit purchase may still proceed")
check(not first.Ok and second.Ok and shop.IsPending(player),"Expired fetch cannot clear or replace its newer pending purchase")
print("[HTC SHOP DISPATCH] PASS",checks,"actual production-function assertions")
'''
target = ROOT / "tests/generated_shop_dispatch.luau"
target.write_text(script, encoding="utf-8")
result = subprocess.run([str(ROOT / "tools/luau/luau.exe"), str(target)], capture_output=True, text=True)
print(result.stdout, end="")
print(result.stderr, end="")
raise SystemExit(result.returncode)
