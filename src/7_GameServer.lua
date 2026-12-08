-- The only network entry point. Currency, combat and progression stay on the server.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Teams = game:GetService("Teams")
local RunService = game:GetService("RunService")
local MarketplaceService = game:GetService("MarketplaceService")
local DataStoreService = game:GetService("DataStoreService")
local Config = require(ReplicatedStorage:WaitForChild("1_GameConfig"))

local remotesFolder = Instance.new("Folder")
remotesFolder.Name = "HTCRemotes"
remotesFolder.Parent = ReplicatedStorage
local remotes = {}
for _, name in ipairs({"Action","State","QTE","QTEInput","VFX","Notify"}) do
    local remote = Instance.new(name == "Action" and "RemoteFunction" or "RemoteEvent")
    remote.Name = name
    remote.Parent = remotesFolder
    remotes[name] = remote
end

local Data = require(ServerScriptService:WaitForChild("4_DataAndFactionManager"))
local Tycoon = require(ServerScriptService:WaitForChild("5_TycoonEngine"))
local City = require(ServerScriptService:WaitForChild("6_CityHackingAndPvP"))
local started = false
local shuttingDown = false
local pendingState = {}
local rateBuckets = {}
local loadedPlayers = {}
local characterConnections = {}
local lastError = {}
local shop = {Cache={}, Pending={}}

local function finite(value)
    return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function smallInteger(value, lower, upper)
    return finite(value) and value == math.floor(value) and value >= lower and value <= upper
end

local function shortString(value, maximum)
    return type(value) == "string" and #value > 0 and #value <= maximum
end

local function isAlive(player)
    local character = player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    return humanoid ~= nil and humanoid.Health > 0
end

local function response(ok, message, result)
    return {Ok=ok == true, Message=message or "", Result=result}
end

function shop.Product(key)
    for _, product in ipairs(Config.Monetization and Config.Monetization.Products or {}) do
        if product.SKU==key then return product end
    end
    return nil
end

function shop.Enabled()
    return Config.Monetization and game.GameId==Config.Monetization.UniverseId and not RunService:IsStudio()
end

function shop.IsPending(player)
    local request=shop.Pending[player]
    return request~=nil and (request.Prompted or request.Until>os.clock())
end

function shop.Fetch(product)
    local id=product and product.ProductId
    if not finite(id) or id<=0 or id%1~=0 then return nil end
    local cached=shop.Cache[id]
    if cached and os.clock()-cached.Time<300 then return cached end
    local ok, info=pcall(MarketplaceService.GetProductInfoAsync,MarketplaceService,id,Enum.InfoType.Product)
    if not ok or type(info)~="table" or not finite(info.PriceInRobux) then return nil end
    cached={Time=os.clock(),Price=info.PriceInRobux,Available=info.IsForSale~=false,Name=info.Name}
    shop.Cache[id]=cached
    return cached
end

function shop.Snapshot(profile)
    local items={}
    for _,product in ipairs(Config.Monetization and Config.Monetization.Products or {}) do
        local info=shop.Cache[product.ProductId]
        table.insert(items,{Key=product.SKU,SKU=product.SKU,Name=product.Name,Description=product.Description or "",
            ProductId=product.ProductId,Kind=product.Kind,Category=product.Category,CosmeticId=product.CosmeticId,Duration=product.Duration,
            Price=info and info.Price or nil,Available=shop.Enabled() and info~=nil and info.Available,
            Owned=product.Kind=="Cosmetic" and profile.Monetization and profile.Monetization.Owned[product.CosmeticId]==true or false})
    end
    return items
end

function shop.CanPrompt(player,product)
    local profile=Data.Get(player)
    if not profile or not isAlive(player) then return false,"Wait until your character is ready." end
    if not shop.Enabled() then return false,"Purchases are available in the published test experience." end
    if not product or product.ProductId<=0 then return false,"This product is not available yet." end
    local canPurchase,purchaseMessage=Data.CanPurchase(player,product.SKU)
    if not canPurchase then return false,purchaseMessage end
    if (player:GetAttribute("HTCActivityMode") or "City")~="City" or not Tycoon.IsSafe(player)
        or player:GetAttribute("Hacking") or player:GetAttribute("Uploading")
        or (player:GetAttribute("CombatUntil") or 0)>workspace:GetServerTimeNow()
        or (player:GetAttribute("StunnedUntil") or 0)>workspace:GetServerTimeNow() then
        return false,"Return to a safe zone after your current activity to open a purchase."
    end
    local paid=profile.Monetization or {Owned={},Boosts={}}
    if product.Kind=="Cosmetic" and paid.Owned[product.CosmeticId] then return false,"You already own this cosmetic. Equip it in the Shop." end
    if product.Kind=="Boost" and (paid.Boosts[product.Category.."Until"] or 0)>os.time()+86400-(product.Duration or 900) then
        return false,"Your boost duration is already close to its 24-hour maximum."
    end
    return true,""
end

local function snapshot(player)
    local state = Data.Snapshot(player)
    if not state then
        return nil
    end
    local plot = started and Tycoon.GetPlot(player)
    state.Capacity = Config.GetCapacity(state)
    state.Income = started and Tycoon.GetIncome(player) or 0
    state.PlotId = plot and plot:GetAttribute("Id") or 0
    state.FloorCount = Config.GetFloorCount(state.Rebirths)
    state.RebirthCost = Config.GetRebirthCost(state.Rebirths)
    state.SaveStatus = player:GetAttribute("SaveStatus") or "Loading"
    state.DataMultiplier = Config.GetDataMultiplier(state)
    state.UploadRate = Config.GetUploadRate(state)
    state.DroneBonuses = Config.GetDroneBonuses(state)
    state.ServerTime = workspace:GetServerTimeNow()
    state.BuildId = Config.BuildId
    state.Market = Config.GetMarket(state.ServerTime)
    local htc = workspace:FindFirstChild("HackTheCity")
    state.Territory = {
        htc and (htc:GetAttribute("ContestOwner_1") or htc:GetAttribute("ContestOwner1")) or "Neutral",
        htc and (htc:GetAttribute("ContestOwner_2") or htc:GetAttribute("ContestOwner2")) or "Neutral",
        htc and (htc:GetAttribute("ContestOwner_3") or htc:GetAttribute("ContestOwner3")) or "Neutral",
    }
    state.Traits = Config.GetDroneTraits(state)
    state.Expansion = started and City.ExpansionSnapshot(player) or nil
    state.PurchasePreviews = started and Tycoon.GetPurchasePreviews(player) or {}
    state.Shop=shop.Snapshot(state)
    state.PurchasePending=state.PurchasePending or shop.IsPending(player)
    return state
end

local function pushState(player)
    if pendingState[player] or shuttingDown then
        return
    end
    pendingState[player] = true
    task.delay(.12, function()
        pendingState[player] = nil
        if player.Parent and Data.Get(player) then
            local state = snapshot(player)
            if state then
                remotes.State:FireClient(player, state)
            end
        end
    end)
end

local function sendNotice(player, message, kind)
    if player.Parent then
        remotes.Notify:FireClient(player, message, kind or "info")
    end
end

local function applyFaction(player)
    local profile = Data.Get(player)
    if not profile then
        return
    end
    local faction = Config.Factions[profile.Faction]
    player.Team = faction and Teams:FindFirstChild(profile.Faction) or nil
    player.Neutral = faction == nil
    local character = player.Character
    if not character then
        return
    end
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if humanoid and (player:GetAttribute("StunnedUntil") or 0) <= workspace:GetServerTimeNow() then
        local mult = City.SpeedMultiplier and City.SpeedMultiplier(player) or 1
        humanoid.WalkSpeed = player:GetAttribute("HTCActivityMode")=="Arena" and 18 or math.clamp(Config.GetWalkSpeed(profile) * mult, 6, 40)
    end
    local highlight = character:FindFirstChild("FactionOutline")
    if faction then
        if not highlight then
            highlight = Instance.new("Highlight")
            highlight.Name = "FactionOutline"
            highlight.FillTransparency = 1
            highlight.OutlineTransparency = .35
            highlight.DepthMode = Enum.HighlightDepthMode.Occluded
            highlight.Parent = character
        end
        highlight.OutlineColor = faction.Color
    elseif highlight then
        highlight:Destroy()
    end
end

local function resetPlayer(player)
    City.Cleanup(player)
    player:SetAttribute("StunnedUntil", 0)
    player:SetAttribute("Hacking", false)
    local plot = Tycoon.GetPlot(player)
    if plot then
        Tycoon.Rebuild(player)
    else
        Tycoon.AssignPlot(player)
    end
    applyFaction(player)
    Tycoon.TeleportHome(player, true)
    pushState(player)
end

local rates = {
    GetState = {Rate=2, Burst=4},
    UpdateSettings = {Rate=3, Burst=6},
    Expansion = {Rate=5, Burst=8},
    ApplyDecor = {Rate=2, Burst=3},
    PurchaseProduct = {Rate=.1, Burst=1},
    ChooseFaction = {Rate=.5, Burst=2},
    SwitchFaction = {Rate=.05, Burst=1},
    BuyUpgrade = {Rate=3, Burst=4},
    BuyTycoon = {Rate=4, Burst=5},
    Rebirth = {Rate=.2, Burst=1},
    EquipBest = {Rate=2, Burst=2},
    EquipDrone = {Rate=3, Burst=4},
    UnequipDrone = {Rate=3, Burst=4},
    RollCapsule = {Rate=.5, Burst=1},
    Teleport = {Rate=.4, Burst=1},
    Home = {Rate=.4, Burst=1},
    Upload = {Rate=1, Burst=2},
    Attack = {Rate=3, Burst=3},
    Skill = {Rate=3, Burst=3},
    QTEInput = {Rate=12, Burst=14},
}

local function allowed(player, action)
    local policy = rates[action]
    if not policy then
        return false
    end
    local all = rateBuckets[player]
    if not all then
        all = {}
        rateBuckets[player] = all
    end
    local now = os.clock()
    local bucket = all[action]
    if not bucket then
        bucket = {Tokens=policy.Burst, Time=now}
        all[action] = bucket
    end
    bucket.Tokens = math.min(policy.Burst, bucket.Tokens + (now-bucket.Time)*policy.Rate)
    bucket.Time = now
    if bucket.Tokens < 1 then
        return false
    end
    bucket.Tokens -= 1
    return true
end

local function availablePlot()
    local city = workspace:FindFirstChild("HackTheCity")
    local plots = city and city:FindFirstChild("Plots")
    if not plots then
        return false
    end
    for _, plot in ipairs(plots:GetChildren()) do
        local owner = plot:GetAttribute("OwnerUserId")
        if owner == nil or owner == 0 then
            return true
        end
    end
    return false
end

local handlers = {}

function handlers.PurchaseProduct(player,payload)
    if not shortString(payload.Key,48) then return response(false,"Unknown product.") end
    local product=shop.Product(payload.Key)
    local ready,message=shop.CanPrompt(player,product)
    if not ready then return response(false,message) end
    if shop.IsPending(player) then return response(false,"Finish or close the current purchase window first.") end
    local profile=Data.Get(player)
    local revision=profile.SessionRevision
    local pending={Until=os.clock()+60,Prompted=false,ProductId=product.ProductId}
    shop.Pending[player]=pending
    local info=shop.Fetch(product)
    if shop.Pending[player]~=pending then return response(false,"This purchase request has expired. Use the current window.") end
    ready,message=shop.CanPrompt(player,product)
    if not info or not info.Available or not ready or Data.Get(player)~=profile or profile.SessionRevision~=revision then
        shop.Pending[player]=nil
        return response(false,not ready and message or "The product could not be verified. Please try again shortly.")
    end
    pending.Prompted=true
    local ok=pcall(MarketplaceService.PromptProductPurchase,MarketplaceService,player,product.ProductId)
    if not ok then shop.Pending[player]=nil;return response(false,"Roblox could not open the purchase window.") end
    return response(true,"Review the item and final price in Roblox's purchase window.")
end

function handlers.GetState(player)
    local state = snapshot(player)
    return {Ok=state ~= nil, Message=state and "" or "Your profile is loading.", State=state}
end

function handlers.UpdateSettings(player, payload)
    return response(Data.UpdateSettings(player, payload))
end

function handlers.Expansion(player, payload)
    if not shortString(payload.Op, 32) then return response(false,"Choose an operation.") end
    return response(City.ExpansionAction(player,payload))
end

function handlers.ApplyDecor(player,payload)
    if not shortString(payload.Id,48) then return response(false,"Choose a decoration.") end
    return response(Tycoon.ApplyDecor(player,payload))
end

function handlers.ChooseFaction(player, payload)
    local profile = Data.Get(player)
    if profile.Faction then
        return response(false, "Use Switch Faction to change sides.")
    end
    if not availablePlot() then
        return response(false, "All six bases are occupied. Join another server.")
    end
    return response(Data.SetFaction(player, payload.Faction, false))
end

function handlers.SwitchFaction(player, payload)
    if payload.Confirm ~= "RESET" then
        return response(false, "Type RESET to confirm erasing all progression.")
    end
    if not Data.Get(player).Faction then
        return response(false, "Choose your first faction first.")
    end
    return response(Data.SetFaction(player, payload.Faction, true))
end

function handlers.BuyUpgrade(player, payload)
    if payload.Category ~= "Internet" and payload.Category ~= "Gadget" and payload.Category ~= "Backpack" then
        return response(false, "Unknown upgrade category.")
    end
    if not smallInteger(payload.Tier, 1, 20) then
        return response(false, "Invalid upgrade tier.")
    end
    local ok, message = City.BuyUpgrade(player, payload.Category, payload.Tier)
    if ok then
        applyFaction(player)
    end
    return response(ok, message)
end

function handlers.BuyTycoon(player, payload)
    if not shortString(payload.Id, 40) then
        return response(false, "Invalid build button.")
    end
    return response(Tycoon.Purchase(player, payload.Id))
end

function handlers.Rebirth(player)
    return response(Data.Rebirth(player))
end

function handlers.EquipBest(player)
    local ok, message = City.EquipBest(player)
    if ok then
        applyFaction(player)
    end
    return response(ok, message)
end

function handlers.EquipDrone(player, payload)
    if not shortString(payload.Uid, 80) then
        return response(false, "Invalid drone.")
    end
    return response(City.EquipDrone(player, payload.Uid))
end

function handlers.UnequipDrone(player, payload)
    if not shortString(payload.Uid, 80) then
        return response(false, "Invalid drone.")
    end
    return response(City.UnequipDrone(player, payload.Uid))
end

function handlers.RollCapsule(player, payload)
    if not smallInteger(payload.Id, 1, #Config.Capsules) then
        return response(false, "Invalid capsule.")
    end
    return response(City.RollCapsule(player, payload.Id))
end

function handlers.Teleport(player, payload)
    if not smallInteger(payload.WorldId, 1, #Config.Worlds) then
        return response(false, "Unknown destination.")
    end
    if (player:GetAttribute("CombatUntil") or 0) > workspace:GetServerTimeNow() then
        return response(false, "Leave combat before teleporting.")
    end
    City.Cleanup(player, true)
    return response(City.Teleport(player, payload.WorldId))
end

function handlers.Home(player)
    if (player:GetAttribute("CombatUntil") or 0) > workspace:GetServerTimeNow() then
        return response(false, "Leave combat before returning home.")
    end
    City.Cleanup(player, true)
    local ok, message = Tycoon.TeleportHome(player)
    if ok then
        local profile = Data.Get(player)
        profile.World = 1
        Data.Touch(player)
    end
    return response(ok, message)
end

function handlers.Upload(player)
    return response(Tycoon.Upload(player))
end

function handlers.Attack(player, payload)
    if not smallInteger(payload.TargetUserId, -1e12, 1e12) then
        return response(false, "Select a rival hacker in the city.")
    end
    return response(City.Attack(player, payload.TargetUserId))
end

function handlers.Skill(player, payload)
    if not smallInteger(payload.Slot, 1, 4) then
        return response(false, "Choose skill slot 1 to 4.")
    end
    local dir = nil
    if tostring(typeof(payload.Direction)) == "Vector3" and finite(payload.Direction.X) and finite(payload.Direction.Z) then
        dir = payload.Direction
    end
    return response(City.UseSkill(player, payload.Slot, {Direction = dir}))
end

local function dispatch(player, action, payload)
    if type(action) ~= "string" or not handlers[action] then
        return response(false, "Unknown action.")
    end
    if not allowed(player, action) then
        return response(false, "Slow down for a moment.")
    end
    if not started or shuttingDown then
        return response(false, "The city is starting. Please wait.")
    end
    local profile = Data.Get(player)
    if not profile then
        return response(false, "Your profile is loading.")
    end
    if payload ~= nil and type(payload) ~= "table" then
        return response(false, "Invalid request.")
    end
    payload = payload or {}
    if action ~= "GetState" and action ~= "ChooseFaction" and action ~= "UpdateSettings" and not profile.Faction then
        return response(false, "Choose your faction to begin.")
    end
    local requiresCharacter = action ~= "GetState" and action ~= "UpdateSettings"
    if requiresCharacter and not isAlive(player) then
        return response(false, "Wait until your character respawns.")
    end
    if requiresCharacter and action ~= "Skill" and (player:GetAttribute("StunnedUntil") or 0) > workspace:GetServerTimeNow() then
        return response(false, "You are stunned!")
    end
    local canPerform, modeMessage = City.CanPerform(player, action)
    if not canPerform then return response(false, modeMessage) end
    local result = handlers[action](player, payload)
    if action ~= "GetState" then
        result.State = snapshot(player)
    end
    return result
end

remotes.Action.OnServerInvoke = function(player, action, payload)
    local ok, result = xpcall(function()
        return dispatch(player, action, payload)
    end, debug.traceback)
    if not ok then
        local now = os.clock()
        if not lastError[player] or now - lastError[player] > 5 then
            lastError[player] = now
            warn("[HTC] Action failed: " .. tostring(result))
        end
        return response(false, "That action could not complete. Please try again.")
    end
    return result
end

remotes.QTEInput.OnServerEvent:Connect(function(player, payload)
    if not started or not allowed(player, "QTEInput") or type(payload) ~= "table" then
        return
    end
    if not shortString(payload.Session, 80) or not smallInteger(payload.Step, 1, 1000)
        or not shortString(payload.Key, 16) then
        return
    end
    City.HandleQTE(player, payload)
end)

local function onCharacter(player, character)
    local humanoid = character:WaitForChild("Humanoid", 15)
    local root = character:WaitForChild("HumanoidRootPart", 15)
    if not humanoid or not root or player.Character ~= character then
        return
    end
    player:SetAttribute("StunnedUntil", 0)
    player:SetAttribute("Hacking", false)
    humanoid.Died:Connect(function()
        if player.Character == character then
            City.Cleanup(player)
            local profile = Data.Get(player)
            if profile and profile.Ram > 0 then
                local lost = Data.RemoveRam(player, profile.Ram)
                Data.RecordEvent(player,"Loss",lost,"Respawn")
                sendNotice(player, "Signal lost: " .. Config.FormatData(lost) .. " of unbanked RAM was lost on respawn.", "error")
            end
        end
    end)
    local deadline = os.clock() + 20
    while player.Parent and not Data.Get(player) and os.clock() < deadline do
        task.wait(.1)
    end
    if not player.Parent or player.Character ~= character then
        return
    end
    applyFaction(player)
    if Tycoon.GetPlot(player) then
        Tycoon.TeleportHome(player, true)
        local profile = Data.Get(player)
        if profile then
            profile.World = 1
            Data.Touch(player)
        end
    end
    pushState(player)
end

local function onPlayer(player)
    if loadedPlayers[player] then
        return
    end
    loadedPlayers[player] = true
    characterConnections[player] = player.CharacterAdded:Connect(function(character)
        task.spawn(onCharacter, player, character)
    end)
    if player.Character then
        task.spawn(onCharacter, player, player.Character)
    end
    local profile = Data.Load(player)
    if not profile then
        return
    end
    if profile.Faction then
        if not Tycoon.AssignPlot(player) then
            player:Kick("All six plots are occupied. Please join another server.")
            return
        end
        applyFaction(player)
        if player.Character then
            Tycoon.TeleportHome(player, true)
        end
    end
    pushState(player)
    sendNotice(player, "Welcome to Hack the City. Start with a conveyor, then hack the streets!", "info")
end

local world = workspace:WaitForChild("HackTheCity", 90)
assert(world, "WorldBuilder did not create HackTheCity")
local buildDeadline = os.clock() + 120
while not world:GetAttribute("Ready") and os.clock() < buildDeadline do
    task.wait(.1)
end
assert(world:GetAttribute("Ready"), "WorldBuilder did not finish in time")
Config.Validate()

for name, faction in pairs(Config.Factions) do
    local team = Instance.new("Team")
    team.Name = name
    team.AutoAssignable = false
    team.TeamColor = BrickColor.new(faction.Color)
    team.Parent = Teams
end

Data.Init({OnChanged=pushState, OnReset=resetPlayer, OnEvent=function(player,kind,amount,detail)
    if started then City.RecordEvent(player,kind,amount,detail) end
end})
MarketplaceService.ProcessReceipt=function(receipt)
    local ok,granted=pcall(Data.ProcessReceipt,receipt)
    if ok and granted then
        local customer=Players:GetPlayerByUserId(receipt.PlayerId)
        if customer then pushState(customer) end
        return Enum.ProductPurchaseDecision.PurchaseGranted
    end
    if not ok then warn("[HTC] Purchase receipt will retry; no client-side grant was made.") end
    return Enum.ProductPurchaseDecision.NotProcessedYet
end
MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId,productId)
    local customer=Players:GetPlayerByUserId(userId)
    if customer then
        local pending=shop.Pending[customer]
        if pending and pending.ProductId==productId then shop.Pending[customer]=nil end
        pushState(customer)
    end
end)
Tycoon.Init(Data, remotes)
City.Init(Data, Tycoon, remotes)
started = true
workspace:SetAttribute("HTCServerReady", true)
workspace:SetAttribute("HTCBuildId", Config.BuildId)
task.spawn(function()
    while not shuttingDown do
        for _,product in ipairs(Config.Monetization and Config.Monetization.Products or {}) do
            if shuttingDown then return end
            shop.Fetch(product)
        end
        for _,customer in ipairs(Players:GetPlayers()) do pushState(customer) end
        task.wait(300)
    end
end)

Players.PlayerAdded:Connect(function(player)
    task.spawn(onPlayer, player)
end)
Players.PlayerRemoving:Connect(function(player)
    City.Cleanup(player)
    Tycoon.Release(player)
    pendingState[player] = nil
    rateBuckets[player] = nil
    lastError[player] = nil
    loadedPlayers[player] = nil
    shop.Pending[player] = nil
    local connection = characterConnections[player]
    if connection then
        connection:Disconnect()
        characterConnections[player] = nil
    end
    Data.Release(player)
end)
for _, player in ipairs(Players:GetPlayers()) do
    task.spawn(onPlayer, player)
end

local movementAccumulator = 0
local marketAccumulator = 1
local lastSpikeSlot = -1
local marketTickers = {}
for _, desc in ipairs(world:GetDescendants()) do
    if desc:IsA("TextLabel") and desc.Name == "MarketTicker" then
        table.insert(marketTickers, desc)
    end
end

local function updateLocalLeaderboard()
    local lb = world:FindFirstChild("LeaderboardHologram", true)
    if not lb then return end
    local categories = {
        {Key = "Coins", Get = function(p) return math.floor(p.Coins or 0) end},
        {Key = "Rebirths", Get = function(p) return math.floor(p.Rebirths or 0) end},
        {Key = "Steals", Get = function(p) return math.floor((p.Stats and p.Stats.Steals) or 0) end},
    }
    for _, cat in ipairs(categories) do
        local board = lb:FindFirstChild("Board_" .. cat.Key)
        local gui = board and board:FindFirstChild("LeaderboardGui")
        if gui then
            local rows = {}
            for _, plr in ipairs(Players:GetPlayers()) do
                local prof = Data.Get(plr)
                if prof then
                    table.insert(rows, {Name = plr.DisplayName or plr.Name, Value = cat.Get(prof)})
                end
            end
            table.sort(rows, function(a, b)
                if a.Value ~= b.Value then return a.Value > b.Value end
                return a.Name < b.Name
            end)
            for i = 1, 5 do
                local rl = gui:FindFirstChild("Row" .. i)
                if rl and rl:IsA("TextLabel") then
                    local entry = rows[i]
                    rl.Text = entry and (tostring(i) .. ". " .. entry.Name .. "  " .. Config.FormatNumber(entry.Value)) or (tostring(i) .. ". ---")
                end
            end
        end
    end
end

local function syncGlobalLeaderboard()
    local lb = world:FindFirstChild("LeaderboardHologram", true)
    if not lb then return end
    local offline = RunService:IsStudio() or game.PlaceId == 0
    local categories = {
        {Key = "Coins", Get = function(p) return math.floor(p.Coins or 0) end},
        {Key = "Rebirths", Get = function(p) return math.floor(p.Rebirths or 0) end},
        {Key = "Steals", Get = function(p) return math.floor((p.Stats and p.Stats.Steals) or 0) end},
    }
    for _, cat in ipairs(categories) do
        local board = lb:FindFirstChild("Board_" .. cat.Key)
        local gui = board and board:FindFirstChild("LeaderboardGui")
        local gl = gui and gui:FindFirstChild("Global")
        if gl and gl:IsA("TextLabel") then
            if offline then
                gl.Text = "GLOBAL: OFFLINE IN STUDIO"
            else
                local okStore, ods = pcall(function()
                    return DataStoreService:GetOrderedDataStore("HackTheCity_Codex_LB_v3_" .. cat.Key)
                end)
                if okStore and ods then
                    for _, plr in ipairs(Players:GetPlayers()) do
                        local prof = Data.Get(plr)
                        if prof and plr:GetAttribute("SaveStatus") == "Saved" then
                            pcall(function()
                                ods:SetAsync(tostring(plr.UserId), math.max(0, cat.Get(prof)))
                            end)
                        end
                    end
                    local okTop, pages = pcall(function()
                        return ods:GetSortedAsync(false, 3)
                    end)
                    if okTop and pages then
                        local okPage, items = pcall(function() return pages:GetCurrentPage() end)
                        if okPage and type(items) == "table" and #items > 0 then
                            local parts = {}
                            for idx, entry in ipairs(items) do
                                table.insert(parts, "#" .. idx .. " " .. Config.FormatNumber(entry.value))
                            end
                            gl.Text = "GLOBAL: " .. table.concat(parts, " | ")
                        else
                            gl.Text = "GLOBAL: NO ENTRIES YET"
                        end
                    end
                end
            end
        end
    end
end

task.spawn(function()
    task.wait(2)
    local globalTicks = 0
    while not shuttingDown do
        updateLocalLeaderboard()
        if globalTicks % 8 == 0 then
            syncGlobalLeaderboard()
        end
        globalTicks += 1
        task.wait(15)
    end
end)

RunService.Heartbeat:Connect(function(dt)
    marketAccumulator += dt
    if marketAccumulator >= 1 then
        marketAccumulator = 0
        local now = workspace:GetServerTimeNow()
        local market = Config.GetMarket(now)
        workspace:SetAttribute("HTCMarketNextAt", market.NextAt)
        workspace:SetAttribute("HTCMarketSpikeWorld", market.SpikeWorld)
        workspace:SetAttribute("HTCMarketSpikeUntil", market.SpikeUntil)
        local segments = {}
        for w = 1, #Config.Worlds do
            local wi = market.Worlds[w]
            workspace:SetAttribute("HTCMarket" .. w, wi.Multiplier)
            workspace:SetAttribute("HTCMarketLabel" .. w, wi.Label)
            table.insert(segments, string.format("W%d %.2fx %s", w, wi.Multiplier, wi.Label))
        end
        local tickerLine = "EXCHANGE  " .. table.concat(segments, "  |  ")
        for _, lbl in ipairs(marketTickers) do
            if lbl.Parent then lbl.Text = tickerLine end
        end
        if market.SpikeWorld > 0 and lastSpikeSlot ~= market.Slot then
            lastSpikeSlot = market.Slot
            local wDef = Config.GetWorld(market.SpikeWorld)
            for _, plr in ipairs(Players:GetPlayers()) do
                sendNotice(plr, "ZERO-DAY SPIKE (2.0x) active in " .. (wDef and wDef.Name or "District") .. " for 60s!", "success")
            end
        end
    end
    movementAccumulator += dt
    if movementAccumulator < .5 then
        return
    end
    movementAccumulator = 0
    for _, player in ipairs(Players:GetPlayers()) do
        local profile = Data.Get(player)
        if profile then
            player:SetAttribute("InSafeZone", Tycoon.IsSafe(player))
            local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
            if humanoid and humanoid.Health > 0
                and (player:GetAttribute("StunnedUntil") or 0) <= workspace:GetServerTimeNow() then
                local mult = City.SpeedMultiplier and City.SpeedMultiplier(player) or 1
                humanoid.WalkSpeed = player:GetAttribute("HTCActivityMode")=="Arena" and 18 or math.clamp(Config.GetWalkSpeed(profile) * mult, 6, 40)
            end
        end
    end
end)

game:BindToClose(function()
    shuttingDown = true
    for _, player in ipairs(Players:GetPlayers()) do
        City.Cleanup(player)
        Tycoon.Release(player)
    end
    Data.Shutdown()
end)

print("[HTC] READY (" .. Config.BuildId .. "): 3 worlds, 6 plots, " .. #Config.TycoonButtons .. " tycoon upgrades, " .. #Config.Drones .. " drones.")
