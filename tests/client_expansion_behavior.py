"""Exercise extracted production helpers; never modifies the game or its artifact."""
from pathlib import Path
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / "src/8_ClientUIAndQTE.lua").read_text(encoding="utf-8-sig")

def block(name):
    match = re.search(r"(?s)-- BEGIN " + name + r"[^\n]*\n(.*?)-- END " + name, source)
    assert match, name
    return match.group(1)

def helper(name):
    match = re.search(r"(?ms)^local function " + name + r"\(.*?^end", source)
    assert match, name
    return match.group(0)

def method(name):
    match = re.search(r"(?ms)^function Client\." + name + r"\(.*?^end", source)
    assert match, name
    return match.group(0)

harness = r'''
local Client = {}
local checks = 0
local function check(value, message) checks += 1 assert(value, message) end
''' + block("CLIENT_SETTINGS_POLICY") + block("CLIENT_EXPANSION_POLICY") + block("CLIENT_OFFER_POLICY") + r'''
local valid = {LowDetail=false, ReducedMotion=true, TextScale=1.3, HUDSide="Left", ColorPalette="Protanopia", AmbientVolume=0}
local accepted, revision, changed = acceptSettingsRevision({}, -1, {Settings=valid,SettingsRevision=3})
check(changed and revision==3 and accepted.HUDSide=="Left" and accepted.TextScale==1.3 and accepted.AmbientVolume==0,"All saved accessibility values apply")
valid.TextScale=1
check(accepted.TextScale==1.3,"Accessibility packet is copied")
for _, case in ipairs({{"TextScale",0.84},{"TextScale",1.31},{"TextScale","large"},{"TextScale",0/0},{"AmbientVolume",-0.1},{"AmbientVolume",1.1},{"AmbientVolume",false},{"HUDSide","Center"},{"HUDSide",false},{"ColorPalette","Unknown"}}) do
    local settings=table.clone(valid) settings[case[1]]=case[2]
    local _,_,ok=acceptSettingsRevision(accepted,3,{Settings=settings,SettingsRevision=4})
    check(not ok,"Reject invalid accessibility field: "..case[1])
end
local _,_,stale=acceptSettingsRevision(accepted,3,{Settings=valid,SettingsRevision=2})
check(not stale,"Accessibility cannot roll back on a stale snapshot")
local x,y=Client.MapPoint(800,-400,800,-400,600)
check(x==.5 and y==.5,"Remote world center maps to center")
x,y=Client.MapPoint(999999,-999999,0,0,600)
check(x==.96 and y==.04,"Out-of-view destinations are bounded")
x,y=Client.MapPoint(0,0,0,0,0)
check(x==.5 and y==.5,"Zero extent cannot divide by zero")
for _,count in ipairs({0,1,8,9,200}) do
    for _,page in ipairs({-4,1,2,99}) do
        local first,last,current,pages=Client.PageBounds(count,page,8)
        check(current>=1 and current<=pages and first>=1 and last<=count and last-first<8,"Pagination stays within the collection and rendering budget")
    end
end
local owned={{Uid="a",Id="same"},{Uid="b",Id="same"},{Uid="c",Id="unique"}}
check(Client.SalvageAllowed(owned,{}, {},"a"),"Unprotected duplicate is recyclable")
check(not Client.SalvageAllowed(owned,{"a"},{},"a"),"Active drone is protected")
check(not Client.SalvageAllowed(owned,{}, {a=true},"a"),"Favorite is protected")
check(not Client.SalvageAllowed(owned,{}, {},"c"),"Last copy is protected")
check(not Client.SalvageAllowed(owned,{}, {},"foreign"),"Foreign UID is protected")
local mapped={}
for _,key in pairs(Client.GamepadKeys) do
    check(not mapped[key] and string.find("QWERASDF",key,1,true),"Controller maps one physical input to one allowed server key")
    mapped[key]=true
end
check(#(function() local a={} for key in pairs(mapped) do table.insert(a,key) end return a end)()==8,"All eight server keys have gamepad controls")

-- Optional offers require sustained safe context and a recent real success.
local offer={Suppressed=false,Count=0,LastShown=-math.huge,LastDeath=0}
local context={LoadedAt=0,Safe=true,Alive=true,Focused=true,Space=true,Menu=false,QTE=false,Photo=false,Combat=false,Activity=false,PurchasePending=false,OtherSuggestion=false,SuccessAt=179}
check(not Client.OfferEligible(offer,179,context),"No offer before three minutes loaded")
check(Client.OfferEligible(offer,180,context),"Safe successful player can view an optional offer after warmup")
for _,field in ipairs({"Safe","Alive","Focused","Space"}) do
    local blocked=table.clone(context) blocked[field]=false
    check(not Client.OfferEligible(offer,180,blocked),"Offer requires "..field)
end
for _,field in ipairs({"Menu","QTE","Photo","Combat","Activity","PurchasePending","OtherSuggestion"}) do
    local blocked=table.clone(context) blocked[field]=true
    check(not Client.OfferEligible(offer,180,blocked),"Offer does not interrupt "..field)
end
local noSuccess=table.clone(context) noSuccess.SuccessAt=nil
check(not Client.OfferEligible(offer,180,noSuccess),"No offer without a real success")
check(not Client.OfferEligible(offer,360,context),"Old successes expire")
local recentDeath=table.clone(offer) recentDeath.LastDeath=150
check(not Client.OfferEligible(recentDeath,180,context),"Death receives a sixty second quiet period")
local capped=table.clone(offer) capped.Count=2
check(not Client.OfferEligible(capped,180,context),"At most two offers per session")
local quiet=table.clone(offer) quiet.Suppressed=true
check(not Client.OfferEligible(quiet,180,context),"Do not show again lasts for this session")
local shown=table.clone(offer) shown.Count=1 shown.LastShown=180
local later=table.clone(context) later.SuccessAt=650
check(not Client.OfferEligible(shown,659,later) and Client.OfferEligible(shown,660,later),"Eight minute cooldown is exact")
local listing={Available=true,ProductId=12345}
check(Client.ValidShopPrice(listing,{PriceInRobux=19,IsForSale=true}),"Actual Roblox regional price is accepted")
check(Client.ValidShopPrice(listing,{PriceInRobux=0}),"A valid zero price is not treated as missing")
for _,invalid in ipairs({{PriceInRobux=-1},{PriceInRobux=math.huge},{PriceInRobux=0/0},{PriceInRobux="19"},{PriceInRobux=19,IsForSale=false},{}}) do
    check(not Client.ValidShopPrice(listing,invalid),"Unavailable or invalid marketplace price cannot open a sale")
end
check(not Client.ValidShopPrice({Available=true,ProductId=0},{PriceInRobux=19}),"Unconfigured product IDs never sell")
check(not Client.ValidShopPrice({Available=false,ProductId=12345},{PriceInRobux=19}),"Server-disabled catalog entry never sells")

-- Execute the actual explicit-purchase gate without any Marketplace side effects.
local state={PurchasePending=false}
local prompts,notices={},0
local request=function(action,payload) table.insert(prompts,{Action=action,Key=payload.Key}) end
local notify=function() notices+=1 end
local listing={Key="CyanTrail",ProductId=12345,Available=true}
Client.ShopItem=function() return listing end
Client.Prices={}
''' + method("BuyProduct") + r'''
Client.BuyProduct("CyanTrail")
check(#prompts==0 and notices==1,"No purchase remote without a verified regional price")
Client.Prices[12345]={Price=19}
state.PurchasePending=true
Client.BuyProduct("CyanTrail")
check(#prompts==0,"Pending Roblox dialog prevents another purchase")
state.PurchasePending=false listing.Available=false
Client.BuyProduct("CyanTrail")
check(#prompts==0,"A disabled catalog item never sends a purchase request")
listing.Available=true
Client.BuyProduct("CyanTrail")
check(#prompts==1 and prompts[1].Action=="PurchaseProduct" and prompts[1].Key=="CyanTrail","Explicit enabled action sends only its stable server catalog key")

-- Execute the actual submit function: practice must never reach the server.
local activeQTE, serverPackets, practicePackets=nil,{},{}
local Config={QTE={MinHitTime=.12}}
local timerLabel,targetScale={},{}
local function motion() end
local qteInputRemote={FireServer=function(_,packet) table.insert(serverPackets,packet) end}
Client.SubmitPractice=function(key) table.insert(practicePackets,key) end
''' + helper("submitKey") + r'''
submitKey("Q") check(#serverPackets==0,"No response outside a QTE")
activeQTE={Session="practice",Step=1,Key="W",Started=os.clock()-1,Practice=true}
submitKey("W") submitKey("W")
check(#practicePackets==1 and #serverPackets==0,"Practice is local and duplicate input is ignored")
activeQTE={Session="server",Step=9,Key="D",Started=os.clock()-1}
submitKey("D") submitKey("D")
check(#serverPackets==1 and serverPackets[1].Session=="server" and serverPackets[1].Step==9 and serverPackets[1].Key=="D","Live input preserves server session and sends exactly once")
activeQTE={Session="server",Step=10,Key="F",Started=os.clock()+1}
submitKey("F") check(#serverPackets==1,"Minimum reaction time remains enforced")

-- Run production resize against desktop/portrait/short-landscape geometry.
local Vector2={new=function(x,y)return {X=x,Y=y}end,zero={X=0,Y=0}}
local UDim2={new=function(a,b,c,d)return {X={Scale=a,Offset=b},Y={Scale=c,Offset=d}}end}
UDim2.fromOffset=function(x,y)return UDim2.new(0,x,0,y)end
local workspace={CurrentCamera={ViewportSize=Vector2.new(1920,1080)}}
local root,panel,title,hud,infoLabel,objective,objectiveDetail,objectiveTitle={},{},{},{},{},{},{},{}
local recommendation,hintPanel,toastStack,qteStatus,progressCaption,progressTrack={Visible=false},{},{},{},{},{}
local targetHolder={Size=UDim2.fromOffset(118,118)}
local timerLabel={Position=UDim2.fromOffset(-21,122),Size=UDim2.fromOffset(160,24)}
local targetArea,dock,quick,homeButton,uploadButton,attackButton={},{},{},{},{},{}
Client.DodgeButton={}
Client.Offer={}
Client.HideOffer=function() Client.Offer.Visible=false end
local dockButtons={{},{},{},{},{},{}}
local tabs={GetChildren=function()return {}end}
local function layoutMenu()end
local confirmedSettings={TextScale=1,HUDSide="Right"}
local recommendationHasSpace,menu=true,nil
''' + helper("resize") + r'''
for _,size in ipairs({{1920,1080},{390,844},{844,390},{891,300},{360,640}}) do
    for _,side in ipairs({"Left","Right"}) do
        for _,scale in ipairs({.85,1,1.3}) do
            for _,practice in ipairs({false,true}) do
                Client.Practice=practice and {} or nil
                confirmedSettings.HUDSide,confirmedSettings.TextScale=side,scale
                workspace.CurrentCamera.ViewportSize=Vector2.new(size[1],size[2])
                root.AbsoluteSize=workspace.CurrentCamera.ViewportSize
                resize()
                check(panel.Size.X.Offset<=size[1]-24 and panel.Size.Y.Offset<=size[2],"Modal fits the available viewport")
                local targetTop=targetArea.Position.Y.Offset+targetArea.Size.Y.Offset*.18-59
                local timerBottom=targetArea.Position.Y.Offset+targetArea.Size.Y.Offset*.82+87
                check(targetTop>=qteStatus.Position.Y.Offset+qteStatus.Size.Y.Offset+6,"Targets do not overlap their status panel")
                check(timerBottom<=size[2]-(practice and 66 or 10)+.001,"Timer stays above screen edge and training exit")
                local quickBottom=size[2]+quick.Position.Y.Offset-quick.Size.Y.Offset+Client.DodgeButton.Position.Y.Offset+Client.DodgeButton.Size.Y.Offset
                check(quickBottom<=size[2]-dock.Size.Y.Offset-14,"Dodge does not overlap the navigation dock")
                check(quick.AnchorPoint.X==(side=="Left" and 0 or 1),"Saved handedness changes action placement")
            end
        end
    end
end
print("[HTC CLIENT EXPANSION] PASS",checks,"assertions; real settings, map, pagination, safeguards, live/practice isolation, responsive geometry, optional offer and regional-price safeguards")
'''

with tempfile.TemporaryDirectory(prefix="client-expansion-", dir=ROOT / "tests") as temp:
    path = Path(temp) / "behavior.luau"
    path.write_text(harness, encoding="utf-8")
    subprocess.run([str(ROOT / "tools/luau/luau.exe"), str(path)], check=True)
