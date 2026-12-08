-- READ-ONLY REAL ROBLOX CATALOG diagnostic. No prompts or receipt calls.
-- Run only in a temporary Studio CLI fixture alongside production modules.
assert(game:GetService("RunService"):IsStudio(),"Studio diagnostic only")
local Marketplace=game:GetService("MarketplaceService")
local Players=game:GetService("Players")
local Config=require(game.ReplicatedStorage:WaitForChild("1_GameConfig"))
local Data=require(game.ServerScriptService:WaitForChild("4_DataAndFactionManager"))
local checks=0
local function check(ok,message) checks+=1 assert(ok,message) end
check(#Config.Monetization.Products==12,"Exactly twelve configured developer products")
local ids={}
for _,product in ipairs(Config.Monetization.Products) do
    check(product.ProductId>0 and not ids[product.ProductId],"Unique configured product: "..product.Key)
    ids[product.ProductId]=true
    local ok,info
    for attempt=1,3 do
        ok,info=pcall(function() return Marketplace:GetProductInfoAsync(product.ProductId,Enum.InfoType.Product) end)
        if ok and type(info)=="table" then break end
        task.wait(attempt)
    end
    check(ok and type(info)=="table","Actual Marketplace lookup: "..product.Key.." / "..tostring(info))
    check(type(info.Name)=="string" and #info.Name>0,"Actual name present: "..product.Key)
    check(info.PriceInRobux==product.Price,"Actual configured price: "..product.Key.." got "..tostring(info.PriceInRobux))
    check(info.PriceInRobux>=5 and info.PriceInRobux<=99,"Authorized price range: "..product.Key)
    -- Roblox's developer-product response may omit this field. A returned
    -- explicit false means the item cannot be offered; nil is logged as omitted.
    check(info.IsForSale==nil or info.IsForSale==true,"Actual product not marked off-sale: "..product.Key)
    if info.ProductId~=nil then check(info.ProductId==product.ProductId,"Returned product identity: "..product.Key) end
    print("[HTC CATALOG]",product.Key,product.ProductId,info.Name,info.PriceInRobux,"IsForSale="..tostring(info.IsForSale))
    task.wait(.1)
end
local accounts=0
for _,player in ipairs(Players:GetPlayers()) do
    local snapshot=Data.Snapshot(player)
    if snapshot then
        accounts+=1
        check(type(snapshot.Monetization)=="table" and snapshot.Monetization.Receipts==nil,"Client snapshot strips receipt identifiers")
        check(type(snapshot.Monetization.Owned)=="table" and type(snapshot.Monetization.Selected)=="table","Client entitlement view exists")
    end
end
check(accounts>=1,"At least one loaded account inspected")
print("[HTC CATALOG PASS]",checks,"assertions; actual Marketplace metadata; no purchase or prompt")
