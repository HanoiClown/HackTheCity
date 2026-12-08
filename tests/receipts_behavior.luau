-- Whole production Data module, deterministic service boundary. This tests
-- delivery policy and storage failure ordering, not Roblox billing transport.
local checks=0
local function check(ok,message) checks+=1 assert(ok,message) end
local function copy(value)
    if type(value)~='table' then return value end
    local result={} for key,item in pairs(value) do result[key]=copy(item) end return result
end
local function equal(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~='table' then return a==b end
    for key,value in pairs(a) do if not equal(value,b[key]) then return false end end
    for key in pairs(b) do if a[key]==nil then return false end end
    return true
end
function Players:GetPlayerByUserId(id)
    for _,player in ipairs(players) do if player.UserId==id and player.Parent==Players then return player end end
end
game.GameId=Config.Monetization.UniverseId
game.JobId='receipts-test'
services.RunService.IsStudio=function() return false end
local records,writes={},0
local behavior='normal'
local db={}
function db:UpdateAsync(key,transform)
    writes+=1
    local mode=behavior behavior='normal'
    if mode=='beforeError' then error('injected transport failure before commit') end
    if mode=='pause' then coroutine.yield('before commit') end
    if mode=='repeatCallback' then transform(copy(records[key])) end
    local result=transform(copy(records[key]))
    if result then records[key]=copy(result) end
    if mode=='afterError' then error('injected lost response after commit') end
    return copy(result)
end
services.DataStoreService.GetDataStore=function() return db end
local guid=0 services.HttpService.GenerateGUID=function() guid+=1 return tostring(guid) end
local Data=loadDataModule() Data.Init()
local accountId=400
local function account()
    accountId+=1 local player=makePlayer(accountId)
    local profile=Data.Load(player) check(profile~=nil,'published account loads')
    return player,profile,'Player_'..accountId
end
local serial=0
local products={} local ids={}
for _,product in ipairs(Config.Monetization.Products) do
    check(product.ProductId>0 and not ids[product.ProductId],'catalog configured with unique real product ID')
    check(product.Price>=5 and product.Price<=99,'catalog baseline price within authorized range')
    ids[product.ProductId]=true products[product.Key]=product
end
check(#Config.Monetization.Products==12,'exact twelve-product catalog')
local function receipt(player,key,id)
    serial+=1 return {PurchaseId=id or 'receipt-'..serial,PlayerId=player.UserId,ProductId=products[key].ProductId,CurrencySpent=products[key].Price}
end
local function start(fn)
    local thread=coroutine.create(fn)
    local ok,why=coroutine.resume(thread) check(ok,'coroutine starts: '..tostring(why))
    return thread
end
local function resume(thread)
    local ok,why=coroutine.resume(thread) check(ok,'coroutine resumes: '..tostring(why))
end
local p,profile,key=account()
local r=receipt(p,'CyanTrail')
behavior='pause'
local granted
local thread=start(function() granted=Data.ProcessReceipt(r) end)
check(coroutine.status(thread)=='suspended','receipt storage can yield')
check(not profile.Monetization.Owned.CyanTrail and not records[key].Profile.Monetization.Owned.CyanTrail,'no entitlement before durable commit')
check(Data.Snapshot(p).PurchasePending and Data.Snapshot(p).Monetization.Receipts==nil,'pending snapshot omits internal receipt ledger')
check(not Data.ProcessReceipt(receipt(p,'Tip5')),'parallel receipt retries while first write pending')
check(not Data.Save(p),'normal save cannot race pending receipt')
check(not Data.SelectCosmetic(p,{Slot='Trail',Id='CyanTrail'}),'selection waits during receipt')
resume(thread)
check(granted and profile.Monetization.Owned.CyanTrail and records[key].Profile.Monetization.Owned.CyanTrail,'grant follows confirmed durable commit')
check(not Data.Snapshot(p).PurchasePending,'pending state clears after success')
local count=writes
check(Data.ProcessReceipt(r) and writes==count,'exact receipt redelivery acknowledges without storage or benefit replay')
check(not Data.CanPurchase(p,'CyanTrail'),'owned cosmetic cannot be offered again')
local dup=receipt(p,'CyanTrail')
check(Data.ProcessReceipt(dup) and records[key].Profile.Monetization.Receipts[dup.PurchaseId]~=nil,'separate duplicate cosmetic purchase durably acknowledged')
check(not Data.ProcessReceipt(receipt(p,'Tip5',r.PurchaseId)),'purchase identity cannot be reassigned to another product')
check(Data.SelectCosmetic(p,{Category='Trail',Id='CyanTrail'}) and p:GetAttribute('HTCTrailCosmetic')=='CyanTrail','owned cosmetic selection publishes agreed attribute')
check(not Data.SelectCosmetic(p,{Slot='Title',Id='CyanTrail'}),'wrong slot rejected')
check(not Data.SelectCosmetic(p,{Slot='Trail',Id='AuroraTrail'}),'unowned selection rejected')
check(Data.SelectCosmetic(p,{Slot='Trail',Id=''}) and p:GetAttribute('HTCTrailCosmetic')=='','clear selection supported')
local before=copy(profile.Monetization)
check(Data.Transact(p,'attempt grant',function(draft)
    draft.Monetization.Owned.AuroraTrail=true draft.Monetization.Boosts.IncomeUntil=epoch+900
    draft.Monetization.Tips=999 draft.Monetization.Receipts={}
    return true
end) and equal(profile.Monetization,before),'ordinary transaction cannot grant/remove paid rights or receipt history')
check(not Data.Transact(p,'attempt selection',function(draft)
    draft.Monetization.Owned.AuroraTrail=true draft.Monetization.Selected.Trail='AuroraTrail' return true
end),'ordinary transaction cannot select a forged entitlement')

local failed=receipt(p,'GoldTitle') behavior='beforeError'
check(not Data.ProcessReceipt(failed) and not profile.Monetization.Owned.GoldTitle,'failed store write grants nothing')
check(Data.ProcessReceipt(failed) and profile.Monetization.Owned.GoldTitle,'same failed receipt retries successfully')
local unknown=receipt(p,'NeonDecor') behavior='afterError'
check(not Data.ProcessReceipt(unknown) and not profile.Monetization.Owned.NeonDecor,'unknown successful write remains ungranted locally')
check(records[key].Profile.Monetization.Owned.NeonDecor,'unknown successful write exists durably')
Data.AddCoins(p,17)
check(Data.Save(p),'ordinary save after unknown receipt succeeds')
check(records[key].Profile.Monetization.Receipts[unknown.PurchaseId] and records[key].Profile.Monetization.Owned.NeonDecor,'ordinary save never erases a committed unknown receipt')
check(profile.Monetization.Owned.NeonDecor,'confirmed ordinary save recovers durable entitlement locally')
count=writes
check(Data.ProcessReceipt(unknown) and writes==count,'recovered receipt is idempotently acknowledged')

local boost=receipt(p,'UploadBoost') behavior='afterError'
check(not Data.ProcessReceipt(boost) and profile.Monetization.Boosts.UploadUntil==0,'unknown boost write grants no speculative duration')
local deadline=records[key].Profile.Monetization.Boosts.UploadUntil
check(Data.ProcessReceipt(boost) and profile.Monetization.Boosts.UploadUntil==deadline and deadline==epoch+900,'retry recovers duration exactly once')
local rate=Config.Internet[profile.Internet].Rate
-- Compare actual helper before/after expiration; no duplicated multiplier formula.
local rateActive=Config.GetUploadRate(profile)
epoch+=901
check(math.abs(rateActive/Config.GetUploadRate(profile)-1.25)<1e-9,'upload boost only multiplies actual rate by 1.25 and expires offline')
epoch-=901
behavior='repeatCallback'
check(Data.ProcessReceipt(receipt(p,'IncomeBoost')) and profile.Monetization.Boosts.IncomeUntil==epoch+900,'repeated UpdateAsync callback does not stack a single receipt')
check(Data.ProcessReceipt(receipt(p,'IncomeBoost')) and profile.Monetization.Boosts.IncomeUntil==epoch+1800,'different receipt extends duration additively')
local income=Config.GetIncomeMultiplier(profile)
epoch+=1801
check(math.abs(income/Config.GetIncomeMultiplier(profile)-1.25)<1e-9,'income multiplier expires and never stacks power')
epoch-=1801
profile.Monetization.Boosts.IncomeUntil=epoch+Config.Monetization.MaxBoostSeconds-100
check(not Data.CanPurchase(p,'IncomeBoost'),'offers stop before maximum duration')
local queued=receipt(p,'IncomeBoost')
local beforeCap=profile.Monetization.Boosts.IncomeUntil
check(not Data.ProcessReceipt(queued) and profile.Monetization.Boosts.IncomeUntil==beforeCap and not records[key].Profile.Monetization.Receipts[queued.PurchaseId],'delayed paid receipt remains pending instead of granting a partial duration at cap')
epoch+=800
check(Data.ProcessReceipt(queued) and profile.Monetization.Boosts.IncomeUntil==beforeCap+900,'pending receipt delivers full paid duration when headroom exists')
local tip=receipt(p,'Tip10') tip.CurrencySpent=7
check(Data.ProcessReceipt(tip) and profile.Monetization.Tips==7,'tip records actual receipt currency instead of catalog baseline')
check(Data.ProcessReceipt(tip) and profile.Monetization.Tips==7,'tip redelivery does not double total')
local ledger=copy(profile.Monetization)
Data.SetFaction(p,'Offensive',true)
profile=Data.Get(p)
check(equal(profile.Monetization,ledger),'hard faction reset preserves paid rights and ledger')
profile.Coins=Config.GetRebirthCost(profile.Rebirths)
check(Data.Rebirth(p) and equal(profile.Monetization,ledger),'rebirth preserves paid rights and ledger')
Data.Release(p)
check(records[key].Session==nil,'leave releases profile lease')
profile=Data.Load(p)
check(equal(profile.Monetization,ledger),'leave and reload preserve all paid state')
count=writes
check(Data.ProcessReceipt(tip) and writes==count,'duplicate receipt after rejoin is already durable')
local snap=Data.Snapshot(p) snap.Monetization.Owned.CyanTrail=false
check(profile.Monetization.Owned.CyanTrail and snap.Monetization.Receipts==nil,'client snapshot is isolated and strips receipt identifiers')

local p2,d2,k2=account()
behavior='pause'
local concurrent=receipt(p2,'AuroraTrail')
thread=start(function() granted=Data.ProcessReceipt(concurrent) end)
Data.AddCoins(p2,31) local coins=d2.Coins
Data.UpdateSettings(p2,{ReducedMotion=true})
Data.SetFaction(p2,'Defensive',true) local replacement=Data.Get(p2)
Data.AddCoins(p2,55) local resetCoins=replacement.Coins
resume(thread)
check(granted and Data.Get(p2)==replacement and replacement.Coins==resetCoins,'receipt finishing after hard reset cannot restore old progression')
check(replacement.Faction=='Defensive' and replacement.Settings.ReducedMotion and replacement.Monetization.Owned.AuroraTrail,'inflight receipt merges rights into current reset profile')
check(Data.Save(p2) and records[k2].Profile.Coins==resetCoins and records[k2].Profile.Faction=='Defensive','follow-up save persists concurrent gameplay changes')
local p3,d3,k3=account()
behavior='pause'
thread=start(function() granted=Data.ProcessReceipt(receipt(p3,'SunsetTrail')) end)
local release=start(function() Data.Release(p3) end)
check(coroutine.status(release)=='suspended' and Data.Get(p3)==d3,'release waits for in-flight purchase storage')
resume(thread) resume(release)
check(granted and Data.Get(p3)==nil and records[k3].Session==nil and records[k3].Profile.Monetization.Owned.SunsetTrail,'release after receipt preserves durable entitlement and unlocks record')

local p4,d4,k4=account()
records[k4].Session.Id='different-server'
local previous=copy(records[k4])
check(not Data.ProcessReceipt(receipt(p4,'Tip5')) and equal(previous,records[k4]) and d4.Monetization.Tips==0,'foreign lease rejects receipt without overwrite or grant')
check(p4.KickReason and not Data.Save(p4),'lease loss stops later normal saves')
local p5,d5,k5=account()
records[k5].Profile.Version=Config.Version+1 previous=copy(records[k5])
check(not Data.ProcessReceipt(receipt(p5,'Tip5')) and equal(previous,records[k5]) and d5.Monetization.Tips==0,'newer schema rejects receipt without destructive downgrade')
check(p5.KickReason and not Data.Save(p5),'future-version session cannot later overwrite newer data')
local p6,d6,k6=account()
behavior='pause'
thread=start(function() Data.Save(p6) end)
check(not Data.ProcessReceipt(receipt(p6,'Tip5')),'receipt waits for an ordinary in-flight save')
resume(thread)
count=writes
check(not Data.ProcessReceipt({PurchaseId='bad',PlayerId=p6.UserId,ProductId=1}),'unconfigured product rejected')
check(not Data.ProcessReceipt({PurchaseId='',PlayerId=p6.UserId,ProductId=products.Tip5.ProductId}),'empty receipt identity rejected')
check(not Data.ProcessReceipt({PurchaseId='absent',PlayerId=99999,ProductId=products.Tip5.ProductId}),'unloaded account retries')
check(not Data.ProcessReceipt({PurchaseId='nan',PlayerId=0/0,ProductId=products.Tip5.ProductId}),'nonfinite identity rejected')
game.GameId=1
check(not Data.ProcessReceipt(receipt(p6,'Tip5')) and not Data.CanPurchase(p6,'Tip5'),'product cannot be offered or granted in another universe')
game.GameId=Config.Monetization.UniverseId
check(writes==count,'invalid receipts never write storage')
local many=Data.NewProfile()
for i=1,10001 do many.Monetization.Receipts['historic-'..i]={ProductId=products.Tip5.ProductId,GrantedAt=epoch,SKU='Tip5'} end
local normalized=Data.NormalizeProfile(many) count=0
for _ in pairs(normalized.Monetization.Receipts) do count+=1 end
check(count==10001,'normalization never truncates old receipt tombstones')
d6.Monetization.Receipts=normalized.Monetization.Receipts
check(not Data.CanPurchase(p6,'Tip5'),'storage capacity prevents new purchase offers')
check(not Data.ProcessReceipt(receipt(p6,'Tip5')),'unoffered over-capacity purchase remains pending rather than acknowledged without delivery')
services.RunService.IsStudio=function() return true end
local studioData=loadDataModule() studioData.Init() local studioPlayer=makePlayer(999)
studioData.Load(studioPlayer)
check(not studioData.ProcessReceipt(receipt(studioPlayer,'Tip5')),'temporary Studio profile cannot acknowledge a paid receipt')
print('PASS receipt durability: '..checks..' assertions (mocked service boundary; no paid transaction)')
