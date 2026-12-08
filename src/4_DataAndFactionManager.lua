-- Persistent progression with atomic leases. Studio uses isolated session data.
local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("1_GameConfig"))

local Data = {}
local profiles = {}
local sessions = {}
local callbacks = {}
local initialized = false
local closing = false
local store = nil
local studio = RunService:IsStudio()
local serverId = game.JobId ~= "" and game.JobId or "local"
local MAX_SAVE_ATTEMPTS = 4
local MAX_SETTINGS_REVISION = 9007199254740991
local SETTINGS_SAVE_DELAY = 2

local function finite(value)
    return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function integer(value, fallback, minimum, maximum)
    if not finite(value) then
        return fallback
    end
    return math.clamp(math.floor(value), minimum, maximum)
end

local function amount(value, fallback, minimum, maximum)
    if not finite(value) then
        return fallback
    end
    return math.clamp(value, minimum, maximum)
end

local function deepCopy(value)
    if type(value) ~= "table" then
        return value
    end
    local copy = {}
    for key, item in pairs(value) do
        copy[key] = deepCopy(item)
    end
    return copy
end

local function mergeEntitlements(target, source)
    local changed=false
    for id,receipt in pairs(source.Receipts) do
        if not target.Receipts[id] then target.Receipts[id]=deepCopy(receipt) changed=true end
    end
    for id in pairs(source.Owned) do
        if not target.Owned[id] then target.Owned[id]=true changed=true end
    end
    if source.Tips>target.Tips then target.Tips=source.Tips changed=true end
    for key,value in pairs(source.Boosts) do
        if value>target.Boosts[key] then target.Boosts[key]=value changed=true end
    end
    return changed
end

local function defaultSkillLoadout(faction)
    local list = faction and Config.Skills and Config.Skills[faction]
    if not list then
        return {}
    end
    local out = {}
    for _, skill in ipairs(list) do
        table.insert(out, skill.Id)
    end
    return out
end

function Data.NewProfile(faction)
    local validFaction = Config.Factions[faction] and faction or nil
    return {
        Version = Config.Version,
        Coins = Config.StartingCoins,
        Ram = 0,
        Rebirths = 0,
        Internet = 1,
        Gadget = 1,
        Backpack = 1,
        Faction = validFaction,
        World = 1,
        Purchases = {},
        OwnedDrones = {},
        EquippedDrones = {},
        LifetimeEarned = 0,
        TotalHacks = 0,
        SessionRevision = 1,
        Settings = {LowDetail=false, ReducedMotion=false, TextScale=1, HUDSide="Right", ColorPalette="Default", AmbientVolume=.5},
        SettingsRevision = 0,
        Specialization = "", Materials = 0, DroneFavorites = {}, DroneLevels = {}, DroneLoadouts = {{},{},{}},
        CapsulePity = {}, Contracts = {Story=1,Progress=0,Choice="Hack",ChoiceProgress=0,ChoiceCycle=0},
        InsuranceCharges = 0, EconomyHistory = {},
        Stats = {Heists=0,ArenaWins=0,Escorts=0,Steals=0,Stuns=0,SkillsUsed=0,Uploaded=0,Fusions=0,HighSecHeists=0,BountiesClaimed=0,DailyClaims=0},
        Decor = {Owned={cyan=true,terminal=true,rookie=true},Selected={Theme="cyan",Sign="terminal",Trophy="rookie"}},
        Monetization = {Owned={},Selected={Trail="",Title="",Decor=""},Boosts={IncomeUntil=0,UploadUntil=0},Tips=0,Receipts={}},
        Daily = {Day=0, Progress={0,0,0}, Claimed={false,false,false}},
        Login = {LastDay=-1, Streak=0, Best=0},
        Achievements = {},
        Titles = {},
        SelectedTitle = "",
        Portfolio = {UploadedByWorld={0,0,0}, BestMultiplier=1, SpikeUploads=0},
        Fusion = {Count=0, Last=""},
        SkillLoadout = defaultSkillLoadout(validFaction),
        StealthChips = 0,
        StimUntil = 0,
        OverclockUntil = 0,
        OverclockReadyAt = 0,
        VendorPurchases = {Slot=-1, Bought={}},
    }
end

function Data.MigrateProfile(raw)
    if type(raw) ~= "table" then
        return Data.NewProfile(nil)
    end
    local out = deepCopy(raw)
    local ver = type(out.Version) == "number" and out.Version or 0
    if ver < 3 then
        local defaults = Data.NewProfile(out.Faction)
        for key, value in pairs(defaults) do
            if out[key] == nil then
                out[key] = deepCopy(value)
            end
        end
        if type(out.Stats) == "table" then
            for key, value in pairs(defaults.Stats) do
                if out.Stats[key] == nil then
                    out.Stats[key] = value
                end
            end
        else
            out.Stats = deepCopy(defaults.Stats)
        end
        if type(out.Achievements) ~= "table" then
            out.Achievements = {}
        end
        if type(out.Titles) ~= "table" then
            out.Titles = {}
        end
        local now = os.time()
        for _, id in ipairs(Config.EvaluateAchievements(out)) do
            out.Achievements[id] = now
            if Config.GetTitleName(id) ~= "" then
                out.Titles[id] = true
            end
        end
        out.Version = 3
    end
    return out
end

function Data.NormalizeProfile(raw)
    local profile = Data.NewProfile(nil)
    if type(raw) ~= "table" then
        return profile
    end
    raw = Data.MigrateProfile(raw)
    profile.Coins = amount(raw.Coins, Config.StartingCoins, 0, Config.MaxCoins)
    profile.Rebirths = integer(raw.Rebirths, 0, 0, Config.MaxRebirths)
    profile.Internet = integer(raw.Internet, 1, 1, #Config.Internet)
    profile.Gadget = integer(raw.Gadget, 1, 1, #Config.Gadgets)
    profile.Backpack = integer(raw.Backpack, 1, 1, #Config.Backpacks)
    profile.Ram = amount(raw.Ram, 0, 0, Config.GetCapacity(profile))
    profile.LifetimeEarned = amount(raw.LifetimeEarned, 0, 0, Config.MaxCoins)
    profile.TotalHacks = integer(raw.TotalHacks, 0, 0, 1e12)
    profile.SessionRevision = integer(raw.SessionRevision, 1, 1, 1e12)
    profile.SettingsRevision = integer(raw.SettingsRevision, 0, 0, MAX_SETTINGS_REVISION)
    if type(raw.Settings) == "table" then
        profile.Settings.LowDetail = raw.Settings.LowDetail == true
        profile.Settings.ReducedMotion = raw.Settings.ReducedMotion == true
        profile.Settings.TextScale = amount(raw.Settings.TextScale,1,.85,1.3)
        profile.Settings.AmbientVolume = amount(raw.Settings.AmbientVolume,.5,0,1)
        profile.Settings.HUDSide = raw.Settings.HUDSide == "Left" and "Left" or "Right"
        local palette = raw.Settings.ColorPalette
        if palette == "Deuteranopia" or palette == "Protanopia" or palette == "Tritanopia" then profile.Settings.ColorPalette = palette end
    end
    if type(raw.Faction) == "string" and Config.Factions[raw.Faction] then
        profile.Faction = raw.Faction
    end
    local world = integer(raw.World, 1, 1, #Config.Worlds)
    if Config.Worlds[world].RequiredRebirths <= profile.Rebirths then
        profile.World = world
    end
    if type(raw.Purchases) == "table" then
        for _, item in ipairs(Config.TycoonButtons) do
            local unlocked = Config.Floors[item.Floor].RequiredRebirths <= profile.Rebirths
            local dependency = not item.Prerequisite or profile.Purchases[item.Prerequisite]
            if raw.Purchases[item.Id] == true and unlocked and dependency then
                profile.Purchases[item.Id] = true
            end
        end
    end
    local owned = {}
    if type(raw.OwnedDrones) == "table" then
        for _, entry in ipairs(raw.OwnedDrones) do
            if #profile.OwnedDrones >= Config.MaxDroneInventory then
                break
            end
            if type(entry) == "table" and type(entry.Uid) == "string"
                and #entry.Uid > 0 and #entry.Uid <= 80 and not owned[entry.Uid]
                and type(entry.Id) == "string" and Config.GetDrone(entry.Id) then
                table.insert(profile.OwnedDrones, {Uid=entry.Uid, Id=entry.Id})
                owned[entry.Uid] = true
            end
        end
    end
    local equipped = {}
    if type(raw.EquippedDrones) == "table" then
        for _, uid in ipairs(raw.EquippedDrones) do
            if #profile.EquippedDrones >= Config.MaxEquippedDrones then
                break
            end
            if type(uid) == "string" and owned[uid] and not equipped[uid] then
                table.insert(profile.EquippedDrones, uid)
                equipped[uid] = true
            end
        end
    end
    profile.Specialization = profile.Rebirths >= 1 and Config.Specializations[raw.Specialization] and raw.Specialization or ""
    profile.Materials = integer(raw.Materials,0,0,1e9)
    profile.InsuranceCharges = integer(raw.InsuranceCharges,0,0,1)
    for uid in pairs(owned) do
        if type(raw.DroneFavorites)=="table" and raw.DroneFavorites[uid]==true then profile.DroneFavorites[uid]=true end
        if type(raw.DroneLevels)=="table" then profile.DroneLevels[uid]=integer(raw.DroneLevels[uid],0,0,Config.Expansion.DroneMaxLevel) end
    end
    for slot=1,3 do
        local list = type(raw.DroneLoadouts)=="table" and raw.DroneLoadouts[slot]
        local seen = {}
        if type(list)=="table" then
            for _,uid in ipairs(list) do
                if #profile.DroneLoadouts[slot]>=Config.MaxEquippedDrones then break end
                if type(uid)=="string" and owned[uid] and not seen[uid] then
                    seen[uid]=true table.insert(profile.DroneLoadouts[slot],uid)
                end
            end
        end
    end
    for _,capsule in ipairs(Config.Capsules) do
        local id=tostring(capsule.Id)
        profile.CapsulePity[id]=type(raw.CapsulePity)=="table" and integer(raw.CapsulePity[id],0,0,Config.Expansion.PityThreshold-1) or 0
    end
    if type(raw.Contracts)=="table" then
        local c=raw.Contracts
        profile.Contracts={Story=integer(c.Story,1,1,#Config.StoryContracts+1),Progress=amount(c.Progress,0,0,1e9),
            Choice=c.Choice=="Upload" and "Upload" or "Hack",ChoiceProgress=amount(c.ChoiceProgress,0,0,1e9),ChoiceCycle=integer(c.ChoiceCycle,0,0,1e9)}
    end
    if type(raw.Stats)=="table" then
        for key in pairs(profile.Stats) do profile.Stats[key]=integer(raw.Stats[key],0,0,1e9) end
    end
    if type(raw.EconomyHistory)=="table" then
        for _,entry in ipairs(raw.EconomyHistory) do
            if #profile.EconomyHistory>=40 then break end
            if type(entry)=="table" and type(entry.Kind)=="string" and #entry.Kind<=32 and finite(entry.Amount) then
                table.insert(profile.EconomyHistory,{Kind=entry.Kind,Amount=math.clamp(entry.Amount,-Config.MaxCoins,Config.MaxCoins),
                    Time=integer(entry.Time,0,0,1e12),Detail=type(entry.Detail)=="string" and string.sub(entry.Detail,1,80) or ""})
            end
        end
    end
    if type(raw.Decor)=="table" then
        for _,entry in ipairs(Config.Decor) do
            if type(raw.Decor.Owned)=="table" and raw.Decor.Owned[entry.Id]==true then profile.Decor.Owned[entry.Id]=true end
            if profile.Decor.Owned[entry.Id] and type(raw.Decor.Selected)=="table" and raw.Decor.Selected[entry.Slot]==entry.Id then
                profile.Decor.Selected[entry.Slot]=entry.Id
            end
        end
    end
    if type(raw.Monetization)=="table" then
        local source,mon=raw.Monetization,profile.Monetization
        for _,product in ipairs(Config.Monetization.Products) do
            if product.Kind=="Cosmetic" and type(source.Owned)=="table" and source.Owned[product.CosmeticId]==true then
                mon.Owned[product.CosmeticId]=true
                if type(source.Selected)=="table" and source.Selected[product.Category]==product.CosmeticId then mon.Selected[product.Category]=product.CosmeticId end
            end
        end
        if type(source.Boosts)=="table" then
            mon.Boosts.IncomeUntil=integer(source.Boosts.IncomeUntil,0,0,1e12)
            mon.Boosts.UploadUntil=integer(source.Boosts.UploadUntil,0,0,1e12)
        end
        mon.Tips=integer(source.Tips,0,0,1e12)
        -- Receipt tombstones are never truncated: removing one could regrant a
        -- retried purchase. New sales fail closed at the catalog's storage cap.
        if type(source.Receipts)=="table" then
            for id,receipt in pairs(source.Receipts) do
                if type(id)=="string" and #id>0 and #id<=128 and type(receipt)=="table"
                    and finite(receipt.ProductId) and receipt.ProductId>0 and receipt.ProductId%1==0 then
                    mon.Receipts[id]={ProductId=receipt.ProductId,GrantedAt=integer(receipt.GrantedAt,0,0,1e12),
                        SKU=type(receipt.SKU)=="string" and string.sub(receipt.SKU,1,40) or ""}
                end
            end
        end
    end
    if type(raw.Daily) == "table" then
        profile.Daily.Day = integer(raw.Daily.Day, 0, 0, 1e9)
        for i = 1, 3 do
            profile.Daily.Progress[i] = amount(type(raw.Daily.Progress) == "table" and raw.Daily.Progress[i] or 0, 0, 0, 1e12)
            profile.Daily.Claimed[i] = type(raw.Daily.Claimed) == "table" and raw.Daily.Claimed[i] == true or false
        end
    end
    if type(raw.Login) == "table" then
        profile.Login.LastDay = integer(raw.Login.LastDay, -1, -1, 1e9)
        profile.Login.Streak = integer(raw.Login.Streak, 0, 0, #Config.LoginRewards)
        profile.Login.Best = integer(raw.Login.Best, 0, 0, 1e9)
    end
    if type(raw.Achievements) == "table" then
        for id, ts in pairs(raw.Achievements) do
            if type(id) == "string" and Config.GetAchievement(id) then
                profile.Achievements[id] = integer(ts, 0, 0, 1e12)
                if Config.GetTitleName(id) ~= "" then
                    profile.Titles[id] = true
                end
            end
        end
    end
    if type(raw.Titles) == "table" then
        for id, ownedTitle in pairs(raw.Titles) do
            if type(id) == "string" and ownedTitle == true and Config.GetTitleName(id) ~= "" then
                profile.Titles[id] = true
            end
        end
    end
    if type(raw.SelectedTitle) == "string" and profile.Titles[raw.SelectedTitle] == true then
        profile.SelectedTitle = raw.SelectedTitle
    end
    if type(raw.Portfolio) == "table" then
        for i = 1, #Config.Worlds do
            profile.Portfolio.UploadedByWorld[i] = amount(type(raw.Portfolio.UploadedByWorld) == "table" and raw.Portfolio.UploadedByWorld[i] or 0, 0, 0, 1e15)
        end
        profile.Portfolio.BestMultiplier = amount(raw.Portfolio.BestMultiplier, 1, 1, 5)
        profile.Portfolio.SpikeUploads = integer(raw.Portfolio.SpikeUploads, 0, 0, 1e9)
    end
    if type(raw.Fusion) == "table" then
        profile.Fusion.Count = integer(raw.Fusion.Count, 0, 0, 1e9)
        if type(raw.Fusion.Last) == "string" and Config.GetDrone(raw.Fusion.Last) then
            profile.Fusion.Last = raw.Fusion.Last
        end
    end
    if profile.Faction and Config.Skills[profile.Faction] then
        local validIds = {}
        for _, skill in ipairs(Config.Skills[profile.Faction]) do
            validIds[skill.Id] = true
        end
        local seenSkill = {}
        local loadout = {}
        if type(raw.SkillLoadout) == "table" then
            for _, sid in ipairs(raw.SkillLoadout) do
                if type(sid) == "string" and validIds[sid] and not seenSkill[sid] then
                    seenSkill[sid] = true
                    table.insert(loadout, sid)
                end
            end
        end
        for _, skill in ipairs(Config.Skills[profile.Faction]) do
            if not seenSkill[skill.Id] then
                table.insert(loadout, skill.Id)
            end
        end
        profile.SkillLoadout = loadout
    else
        profile.SkillLoadout = {}
    end
    profile.StealthChips = integer(raw.StealthChips, 0, 0, Config.StealthChip.Max)
    profile.StimUntil = integer(raw.StimUntil, 0, 0, 1e12)
    profile.OverclockUntil = integer(raw.OverclockUntil, 0, 0, 1e12)
    profile.OverclockReadyAt = integer(raw.OverclockReadyAt, 0, 0, 1e12)
    if type(raw.VendorPurchases) == "table" then
        profile.VendorPurchases.Slot = integer(raw.VendorPurchases.Slot, -1, -1, 1e9)
        if type(raw.VendorPurchases.Bought) == "table" then
            local validDeals = {}
            for _, deal in ipairs(Config.VendorDeals) do
                validDeals[deal.Id] = true
            end
            for dealId, bought in pairs(raw.VendorPurchases.Bought) do
                if type(dealId) == "string" and validDeals[dealId] and bought == true then
                    profile.VendorPurchases.Bought[dealId] = true
                end
            end
        end
    end
    return profile
end

local function createStat(parent, name)
    local existing = parent:FindFirstChild(name)
    if existing then
        return existing
    end
    local stat = Instance.new("NumberValue")
    stat.Name = name
    stat.Parent = parent
    return stat
end

local function syncPlayer(player, profile)
    if not player.Parent then
        return
    end
    local stats = player:FindFirstChild("leaderstats")
    if not stats then
        stats = Instance.new("Folder")
        stats.Name = "leaderstats"
        stats.Parent = player
    end
    createStat(stats, "BitCash").Value = math.floor(profile.Coins)
    createStat(stats, "Rebirths").Value = profile.Rebirths
    createStat(stats, "Hacks").Value = profile.TotalHacks
    player:SetAttribute("Faction", profile.Faction or "")
    player:SetAttribute("Rebirths", profile.Rebirths)
    player:SetAttribute("Ram", profile.Ram)
    player:SetAttribute("Capacity", Config.GetCapacity(profile))
    player:SetAttribute("Internet", profile.Internet)
    player:SetAttribute("Gadget", profile.Gadget)
    player:SetAttribute("Backpack", profile.Backpack)
    player:SetAttribute("World", profile.World)
    player:SetAttribute("SessionRevision", profile.SessionRevision)
    local mon=profile.Monetization
    player:SetAttribute("HTCTrailCosmetic",mon.Selected.Trail)
    player:SetAttribute("HTCTitleCosmetic",mon.Selected.Title)
    player:SetAttribute("HTCDecorCosmetic",mon.Selected.Decor)
    player:SetAttribute("HTCIncomeBoostUntil",mon.Boosts.IncomeUntil)
    player:SetAttribute("HTCUploadBoostUntil",mon.Boosts.UploadUntil)
    player:SetAttribute("HTCAchievementTitle", Config.GetTitleName(profile.SelectedTitle))
    player:SetAttribute("HTCStealthChips", profile.StealthChips)
    player:SetAttribute("HTCStimUntil", profile.StimUntil)
    local byUid = {}
    for _, drone in ipairs(profile.OwnedDrones) do
        byUid[drone.Uid] = drone.Id
    end
    local ids = {}
    for _, uid in ipairs(profile.EquippedDrones) do
        if byUid[uid] then
            table.insert(ids, byUid[uid])
        end
    end
    player:SetAttribute("EquippedDroneIds", table.concat(ids, ","))
    player:SetAttribute("DataReady", true)
    local session = sessions[player]
    player:SetAttribute("SaveStatus", session and session.Status or "Loading")
end

function Data.Get(player)
    return profiles[player]
end

function Data.Snapshot(player)
    local profile = profiles[player]
    if not profile then return nil end
    local snapshot=deepCopy(profile)
    snapshot.Monetization.Receipts=nil
    snapshot.PurchasePending=sessions[player] and sessions[player].ReceiptBusy==true or false
    return snapshot
end

function Data.Touch(player)
    local profile = profiles[player]
    local session = sessions[player]
    if not profile or not session or session.Releasing then
        return
    end
    session.Generation += 1
    syncPlayer(player, profile)
    if callbacks.OnChanged then
        callbacks.OnChanged(player)
    end
end

-- Mutators run on a private draft. A yielded or failed mutator never commits.
function Data.Transact(player, reason, mutator)
    local profile, session = profiles[player], sessions[player]
    if not profile or not session or session.Loading or session.Releasing or session.LeaseLost or closing or session.Transacting then
        return false,"Your profile is not ready."
    end
    if type(mutator)~="function" then return false,"Invalid transaction." end
    session.Transacting=true
    local draft=deepCopy(profile)
    local thread=coroutine.create(mutator)
    local ran,ok,message,result=coroutine.resume(thread,draft)
    if coroutine.status(thread)~="dead" then
        coroutine.close(thread)
        session.Transacting=false
        return false,"Transaction must finish without waiting."
    end
    session.Transacting=false
    if not ran or ok~=true then return false,ran and (message or "No changes made.") or "Transaction could not complete." end
    local normalizedOk,normalized=pcall(Data.NormalizeProfile,draft)
    if not normalizedOk then return false,"Invalid profile transaction." end
    if sessions[player]~=session or profiles[player]~=profile then return false,"Your session changed." end
    -- Ordinary progression transactions may select owned cosmetics, but cannot
    -- grant, discard or roll back a purchase ledger or paid entitlement.
    normalized.Monetization.Owned=deepCopy(profile.Monetization.Owned)
    normalized.Monetization.Boosts=deepCopy(profile.Monetization.Boosts)
    normalized.Monetization.Tips=profile.Monetization.Tips
    normalized.Monetization.Receipts=deepCopy(profile.Monetization.Receipts)
    for _,id in pairs(normalized.Monetization.Selected) do
        if id~="" and not normalized.Monetization.Owned[id] then return false,"That cosmetic is not owned." end
    end
    local coinDelta=normalized.Coins-profile.Coins
    table.clear(profile)
    for key,value in pairs(normalized) do profile[key]=value end
    Data.Touch(player)
    if coinDelta~=0 then Data.RecordEvent(player,coinDelta>0 and "Reward" or "Spend",math.abs(coinDelta),reason) end
    return true,message or "",result
end

function Data.RecordEvent(player, kind, value, detail)
    local profile=profiles[player]
    if not profile or type(kind)~="string" or not finite(value) or value<=0 then return end
    local now=os.time()
    local signed=(kind=="Spend" or kind=="Loss") and -value or value
    local history=profile.EconomyHistory
    local aggregated=false
    for _,entry in ipairs(history) do
        if entry.Kind==kind and entry.Detail==(detail or "") and now-entry.Time<30 then
            entry.Amount=math.clamp(entry.Amount+signed,-Config.MaxCoins,Config.MaxCoins) aggregated=true break
        end
    end
    if not aggregated then
        table.insert(history,1,{Kind=string.sub(kind,1,32),Amount=math.clamp(signed,-Config.MaxCoins,Config.MaxCoins),Time=now,Detail=type(detail)=="string" and string.sub(detail,1,80) or ""})
        while #history>40 do table.remove(history) end
    end
    if callbacks.OnEvent then callbacks.OnEvent(player,kind,value,detail) end
    Data.Touch(player)
end

local function scheduleSettingsSave(player, session)
    if session.SettingsSaveScheduled or session.Releasing or session.LeaseLost or closing then
        return
    end
    session.SettingsSaveScheduled = true
    task.delay(SETTINGS_SAVE_DELAY, function()
        -- A player can release/reload while this timer is waiting. Bind the
        -- timer to the session object, never only to the Player key.
        if sessions[player] ~= session or session.Releasing or session.LeaseLost or closing then
            return
        end
        session.SettingsSaveScheduled = false
        local profile = profiles[player]
        if not profile or session.SettingsSavedRevision >= profile.SettingsRevision then
            return
        end
        if session.Saving then
            scheduleSettingsSave(player, session)
            return
        end
        Data.Save(player)
        if sessions[player] == session and profiles[player]
            and session.SettingsSavedRevision < profiles[player].SettingsRevision then
            scheduleSettingsSave(player, session)
        end
    end)
end

function Data.UpdateSettings(player, patch)
    local profile = profiles[player]
    local session = sessions[player]
    if not initialized or not profile or not session or session.Loading
        or session.Releasing or session.LeaseLost or closing then
        return false, "Your profile is not ready for settings changes."
    end
    if type(patch) ~= "table" then
        return false, "Invalid settings request."
    end
    local changed = false
    for key, value in pairs(patch) do
        local valid = (key=="LowDetail" or key=="ReducedMotion") and type(value)=="boolean"
            or key=="TextScale" and finite(value) and value>=.85 and value<=1.3
            or key=="AmbientVolume" and finite(value) and value>=0 and value<=1
            or key=="HUDSide" and (value=="Right" or value=="Left")
            or key=="ColorPalette" and (value=="Default" or value=="Deuteranopia" or value=="Protanopia" or value=="Tritanopia")
        if not valid then
            return false, "Invalid preference name or value."
        end
        changed = changed or profile.Settings[key] ~= value
    end
    if changed then
        if profile.SettingsRevision >= MAX_SETTINGS_REVISION then
            return false, "This settings revision cannot be updated."
        end
        for key, value in pairs(patch) do
            profile.Settings[key] = value
        end
        profile.SettingsRevision += 1
        Data.Touch(player)
        scheduleSettingsSave(player, session)
    end
    return true, changed and "Settings updated." or "", {
        Settings=deepCopy(profile.Settings), SettingsRevision=profile.SettingsRevision,
    }
end

function Data.AddCoins(player, value)
    local profile = profiles[player]
    if not profile or not finite(value) or value <= 0 then
        return 0
    end
    local accepted = math.min(value, Config.MaxCoins - profile.Coins)
    profile.Coins += accepted
    profile.LifetimeEarned = math.min(Config.MaxCoins, profile.LifetimeEarned + accepted)
    Data.Touch(player)
    return accepted
end

function Data.SpendCoins(player, cost)
    local profile = profiles[player]
    if not profile or not finite(cost) or cost < 0 or profile.Coins < cost then
        return false
    end
    profile.Coins -= cost
    Data.Touch(player)
    return true
end

function Data.AddRam(player, value)
    local profile = profiles[player]
    if not profile or not finite(value) or value <= 0 then
        return 0
    end
    local accepted = math.max(0, math.min(value, Config.GetCapacity(profile) - profile.Ram))
    profile.Ram += accepted
    Data.Touch(player)
    return accepted
end

function Data.RemoveRam(player, value)
    local profile = profiles[player]
    if not profile or not finite(value) or value <= 0 then
        return 0
    end
    local removed = math.min(value, profile.Ram)
    profile.Ram -= removed
    Data.Touch(player)
    return removed
end

local function notifyReset(player, oldFaction)
    if callbacks.OnReset then
        callbacks.OnReset(player, oldFaction)
    end
    Data.Touch(player)
    task.defer(function()
        if profiles[player] then
            Data.Save(player)
        end
    end)
end

function Data.SetFaction(player, faction, hardReset)
    local old = profiles[player]
    if not old then
        return false, "Your profile is still loading."
    end
    if type(faction) ~= "string" or not Config.Factions[faction] then
        return false, "Choose Offensive or Defensive."
    end
    if old.Faction == faction then
        return true, "You already belong to this faction."
    end
    if old.Faction and hardReset ~= true then
        return false, "Switching faction requires confirmation and erases ALL progress."
    end
    local previousFaction = old.Faction
    local fresh = Data.NewProfile(faction)
    fresh.SessionRevision = old.SessionRevision + 1
    fresh.Settings = deepCopy(old.Settings)
    fresh.SettingsRevision = old.SettingsRevision
    fresh.Monetization = deepCopy(old.Monetization)
    fresh.Achievements = deepCopy(old.Achievements)
    fresh.Titles = deepCopy(old.Titles)
    fresh.SelectedTitle = old.SelectedTitle
    fresh.Login = deepCopy(old.Login)
    profiles[player] = fresh
    notifyReset(player, previousFaction)
    return true, previousFaction and "Faction switched. All progress has been reset." or "Welcome to your faction!"
end

function Data.Rebirth(player)
    local profile = profiles[player]
    if not profile or not profile.Faction then
        return false, "Choose a faction first."
    end
    if profile.Rebirths >= Config.MaxRebirths then
        return false, "You have reached the rebirth limit."
    end
    local cost = Config.GetRebirthCost(profile.Rebirths)
    if profile.Coins < cost then
        return false, "Rebirth requires " .. Config.FormatNumber(cost) .. " BitCash."
    end
    profile.Coins = Config.StartingCoins
    profile.Ram = 0
    profile.Purchases = {}
    profile.Rebirths += 1
    profile.World = 1
    profile.SessionRevision += 1
    notifyReset(player, profile.Faction)
    return true, "Rebirth complete! Your upgrades and drones are retained."
end

local function storeKey(player)
    return "Player_" .. tostring(player.UserId)
end

local function setSaveStatus(player, status)
    local session = sessions[player]
    if not session then
        return
    end
    session.Status = status
    if player.Parent then
        player:SetAttribute("SaveStatus", status)
        if callbacks.OnChanged then
            callbacks.OnChanged(player)
        end
    end
end

function Data.Load(player)
    if profiles[player] then
        return profiles[player]
    end
    if sessions[player] or closing then
        return nil
    end
    local session = {
        Generation=0, SavedGeneration=0, Saving=false, Releasing=false, Loading=true,
        SettingsSavedRevision=0, SettingsSaveScheduled=false, LeaseLost=false, DurableReceipts={}, ReceiptBusy=false,
        Status="Loading", Token=serverId .. ":" .. HttpService:GenerateGUID(false),
    }
    sessions[player] = session
    if studio then
        session.Loading = false
        profiles[player] = Data.NewProfile(nil)
        session.Status = "Studio session only"
        Data.Touch(player)
        return profiles[player]
    end
    local loaded = nil
    local reason = "Your data could not be loaded. Please rejoin in a moment."
    local key = storeKey(player)
    for attempt=1,MAX_SAVE_ATTEMPTS do
        if not player.Parent or closing then
            break
        end
        local lockDenied = false
        local futureVersion = false
        local legacySeed = nil
        local legacyOk = true
        if type(store.GetAsync) == "function" and type(Config.LegacyDataStoreNames) == "table" and #Config.LegacyDataStoreNames > 0 then
            local pOk, pRec = pcall(function()
                return store:GetAsync(key)
            end)
            if not pOk then
                legacyOk = false
            elseif pRec == nil then
                for _, legacyName in ipairs(Config.LegacyDataStoreNames) do
                    local lOk, lRec = pcall(function()
                        return DataStoreService:GetDataStore(legacyName):GetAsync(key)
                    end)
                    if not lOk then
                        legacyOk = false
                        break
                    end
                    if type(lRec) == "table" then
                        legacySeed = lRec.Profile or lRec
                        break
                    end
                end
            end
        end
        local ok, result = false, nil
        if legacyOk then
            ok, result = pcall(function()
                return store:UpdateAsync(key, function(record)
                    local isEmpty = record == nil
                    if type(record) ~= "table" then
                        record = {}
                    end
                    local lease = record.Session
                    if type(lease) == "table" and lease.Id ~= session.Token
                        and finite(lease.ExpiresAt) and lease.ExpiresAt > os.time() then
                        lockDenied = true
                        return nil
                    end
                    local raw = (isEmpty and legacySeed ~= nil) and legacySeed or (record.Profile or record)
                    if type(raw) ~= "table" then
                        raw = {}
                    end
                    if type(raw.Version) == "number" and raw.Version > Config.Version then
                        futureVersion = true
                        return nil
                    end
                    return {
                        Profile=Data.NormalizeProfile(raw),
                        Session={Id=session.Token, ExpiresAt=os.time()+Config.SessionLockSeconds},
                        SavedAt=os.time(),
                    }
                end)
            end)
        end
        if ok and type(result) == "table" and result.Session and result.Session.Id == session.Token then
            loaded = result.Profile
            break
        end
        if futureVersion then
            reason = "Your save uses a newer game version. Join a current server."
            break
        end
        if lockDenied then
            reason = "Your previous session is still closing. Please rejoin shortly."
        end
        if attempt < MAX_SAVE_ATTEMPTS then
            task.wait(attempt * 1.5)
        end
    end
    if not loaded then
        sessions[player] = nil
        if player.Parent then
            player:Kick(reason)
        end
        return nil
    end
    session.Loading = false
    profiles[player] = Data.NormalizeProfile(loaded)
    for id,receipt in pairs(profiles[player].Monetization.Receipts) do session.DurableReceipts[id]=receipt.ProductId end
    session.SettingsSavedRevision = profiles[player].SettingsRevision
    profiles[player].Ram = 0
    session.Status = "Saved"
    if not player.Parent or closing or session.LeftDuringLoad then
        Data.Release(player)
        return nil
    end
    Data.Touch(player)
    return profiles[player]
end

local function saveRecord(player, releaseLease)
    local profile = profiles[player]
    local session = sessions[player]
    if not profile or not session or session.LeaseLost then
        return false
    end
    if studio then
        session.SavedGeneration = session.Generation
        session.SettingsSavedRevision = profile.SettingsRevision
        setSaveStatus(player, "Studio session only")
        return true
    end
    if session.Saving then
        return false
    end
    session.Saving = true
    local generation = session.Generation
    local snapshot = deepCopy(profile)
    snapshot.Ram = 0 -- Unbanked data belongs to this play session; reconnecting cannot bank it.
    local saved = false
    local lostLease = false
    setSaveStatus(player, "Saving")
    for attempt=1,MAX_SAVE_ATTEMPTS do
        local ok, result = pcall(function()
            return store:UpdateAsync(storeKey(player), function(record)
                if type(record) ~= "table" or type(record.Session) ~= "table"
                    or record.Session.Id ~= session.Token then
                    lostLease = true
                    return nil
                end
                if type(record.Profile)=="table" and finite(record.Profile.Version) and record.Profile.Version>Config.Version then
                    lostLease=true return nil
                end
                -- A prior receipt write may have committed despite returning a
                -- transport error. Ordinary saves must never erase that grant.
                mergeEntitlements(snapshot.Monetization,Data.NormalizeProfile(record.Profile).Monetization)
                return {
                    Profile=snapshot,
                    Session=not releaseLease and {Id=session.Token, ExpiresAt=os.time()+Config.SessionLockSeconds} or nil,
                    SavedAt=os.time(),
                }
            end)
        end)
        if ok and result ~= nil and not lostLease then
            saved = true
            break
        end
        if lostLease then
            break
        end
        if attempt < MAX_SAVE_ATTEMPTS then
            task.wait(attempt)
        end
    end
    session.Saving = false
    if sessions[player] ~= session then
        return saved
    end
    if saved then
        session.SavedGeneration = generation
        session.SettingsSavedRevision = snapshot.SettingsRevision
        for id,receipt in pairs(snapshot.Monetization.Receipts) do session.DurableReceipts[id]=receipt.ProductId end
        local current=profiles[player]
        if current and mergeEntitlements(current.Monetization,snapshot.Monetization) then Data.Touch(player) end
        setSaveStatus(player, "Saved")
    else
        session.LeaseLost = lostLease
        setSaveStatus(player, lostLease and "Session expired" or "Save retry pending")
        if lostLease and player.Parent then
            player:Kick("Your data session changed. Rejoin to safely reload your progress.")
        elseif not lostLease then
            warn("[HTC] Save unavailable for " .. player.UserId .. "; existing datastore record preserved.")
        end
    end
    if saved and session.Generation ~= generation and not session.Releasing and not closing then
        task.delay(6, function()
            if sessions[player] == session and not session.Releasing then
                Data.Save(player)
            end
        end)
    end
    return saved
end

function Data.Save(player)
    return saveRecord(player, false)
end

local function catalogProduct(key, productId)
    for _,product in ipairs(Config.Monetization.Products) do
        if (key and product.Key==key) or (productId and product.ProductId>0 and product.ProductId==productId) then return product end
    end
    return nil
end

function Data.CanPurchase(player, key)
    local profile,session=profiles[player],sessions[player]
    local product=type(key)=="string" and catalogProduct(key)
    if not profile or not session or session.Loading or session.Releasing or session.LeaseLost or closing or session.ReceiptBusy then return false,"Your account is not ready for a purchase." end
    if not product or product.ProductId<=0 or game.GameId~=Config.Monetization.UniverseId then return false,"This product is not available in this experience." end
    if product.Kind=="Cosmetic" and profile.Monetization.Owned[product.CosmeticId] then return false,"You already own this cosmetic." end
    local count=0 for _ in pairs(profile.Monetization.Receipts) do count+=1 end
    if count>=Config.Monetization.MaxReceipts then return false,"Account purchase storage is full. Existing purchases remain available." end
    if product.Kind=="Boost" and profile.Monetization.Boosts[product.Category.."Until"]>=os.time()+Config.Monetization.MaxBoostSeconds-product.Duration then
        return false,"Your boost already has the maximum queued duration."
    end
    return true,""
end

function Data.SelectCosmetic(player, payload)
    if type(payload)~="table" then return false,"Invalid cosmetic selection." end
    local slot,id=payload.Slot or payload.Category,payload.Id
    if (slot~="Trail" and slot~="Title" and slot~="Decor") or type(id)~="string" or #id>40 then return false,"Choose a valid cosmetic slot." end
    local session=sessions[player]
    if not session or session.ReceiptBusy then return false,"Wait for the current purchase to finish." end
    if id~="" then
        local product=catalogProduct(id)
        if not product or product.Kind~="Cosmetic" or product.Category~=slot then return false,"That cosmetic does not fit this slot." end
    end
    return Data.Transact(player,"Select cosmetic",function(profile)
        if id~="" and not profile.Monetization.Owned[id] then return false,"That cosmetic is not owned." end
        profile.Monetization.Selected[slot]=id
        return true,id=="" and "Cosmetic removed." or "Cosmetic selected."
    end)
end

-- Receipt handling is deliberately separate from ordinary draft transactions:
-- entitlement changes stay private until UpdateAsync confirms the durable record.
-- The receipt and benefit are written together under the existing session lease.
function Data.ProcessReceipt(receipt)
    if type(receipt)~="table" or type(receipt.PurchaseId)~="string" or #receipt.PurchaseId<1 or #receipt.PurchaseId>128
        or not finite(receipt.PlayerId) or receipt.PlayerId%1~=0 or not finite(receipt.ProductId) or receipt.ProductId<=0 or receipt.ProductId%1~=0 then
        return false,"Invalid purchase receipt."
    end
    local player=Players:GetPlayerByUserId(receipt.PlayerId)
    local profile=player and profiles[player]
    local session=player and sessions[player]
    if not profile or not session or session.Loading or session.Releasing or session.LeaseLost or closing then return false,"Waiting for the account session." end
    if session.DurableReceipts[receipt.PurchaseId]==receipt.ProductId then return true,"Purchase already recorded." end
    local product=catalogProduct(nil,receipt.ProductId)
    if not product or game.GameId~=Config.Monetization.UniverseId then return false,"Unconfigured product." end
    if studio or not store then return false,"Purchases require a persistent published session." end
    if session.Saving or session.ReceiptBusy then return false,"Another save is in progress." end
    session.ReceiptBusy=true session.Saving=true
    local generation=session.Generation
    local snapshot=deepCopy(profile)
    snapshot.Ram=0
    local lostLease,futureVersion,conflict=false,false,false
    setSaveStatus(player,"Saving")
    local ok,result=pcall(function()
        return store:UpdateAsync(storeKey(player),function(record)
            if type(record)~="table" or type(record.Session)~="table" or record.Session.Id~=session.Token then lostLease=true return nil end
            if type(record.Profile)=="table" and finite(record.Profile.Version) and record.Profile.Version>Config.Version then futureVersion=true return nil end
            local mon=Data.NormalizeProfile(record.Profile).Monetization
            -- Recover an unknown prior write without adding the benefit twice.
            -- Merge durable/live account rights monotonically; selection is not a grant.
            for id,entry in pairs(snapshot.Monetization.Receipts) do if not mon.Receipts[id] then mon.Receipts[id]=deepCopy(entry) end end
            for id in pairs(snapshot.Monetization.Owned) do mon.Owned[id]=true end
            mon.Tips=math.max(mon.Tips,snapshot.Monetization.Tips)
            for key,value in pairs(snapshot.Monetization.Boosts) do mon.Boosts[key]=math.max(mon.Boosts[key],value) end
            mon.Selected=deepCopy(snapshot.Monetization.Selected)
            local prior=mon.Receipts[receipt.PurchaseId]
            if prior and prior.ProductId~=receipt.ProductId then conflict=true return nil end
            if not prior then
                local count=0 for _ in pairs(mon.Receipts) do count+=1 end
                if count>=Config.Monetization.MaxReceipts then return nil end
                local now=os.time()
                if product.Kind=="Cosmetic" then
                    mon.Owned[product.CosmeticId]=true
                elseif product.Kind=="Boost" then
                    local key=product.Category.."Until"
                    local extended=math.max(now,mon.Boosts[key])+product.Duration
                    -- An older paid receipt can arrive after a newer purchase.
                    -- Wait for enough headroom rather than acknowledge a partial
                    -- duration: the receipt remains pending and safe to retry.
                    if extended>now+Config.Monetization.MaxBoostSeconds then return nil end
                    mon.Boosts[key]=extended
                elseif product.Kind=="Tip" then
                    local paid=finite(receipt.CurrencySpent) and math.max(0,math.floor(receipt.CurrencySpent)) or product.Price
                    mon.Tips=math.min(1e12,mon.Tips+paid)
                else return nil end
                mon.Receipts[receipt.PurchaseId]={ProductId=receipt.ProductId,GrantedAt=now,SKU=product.Key}
            end
            local candidate=deepCopy(snapshot)
            candidate.Monetization=mon
            return {Profile=candidate,Session={Id=session.Token,ExpiresAt=os.time()+Config.SessionLockSeconds},SavedAt=os.time()}
        end)
    end)
    if sessions[player]~=session then session.ReceiptBusy=false session.Saving=false return false,"Session changed while saving." end
    local saved=ok and type(result)=="table" and type(result.Profile)=="table"
        and type(result.Profile.Monetization)=="table" and type(result.Profile.Monetization.Receipts)=="table"
        and result.Profile.Monetization.Receipts[receipt.PurchaseId]
        and result.Profile.Monetization.Receipts[receipt.PurchaseId].ProductId==receipt.ProductId
    if not saved then
        session.ReceiptBusy=false session.Saving=false
        session.LeaseLost=lostLease or futureVersion
        setSaveStatus(player,session.LeaseLost and "Session expired" or "Save retry pending")
        if session.LeaseLost and player.Parent then player:Kick("Your purchase is safe. Rejoin a current server to finish delivery.") end
        return false,conflict and "Receipt identity conflict." or "Purchase delivery will retry after saving is available."
    end
    local current=profiles[player]
    if not current then session.ReceiptBusy=false session.Saving=false return false,"Account unloaded." end
    local changed=session.Generation~=generation or current~=profile
    current.Monetization=Data.NormalizeProfile(result.Profile).Monetization
    for id,entry in pairs(current.Monetization.Receipts) do session.DurableReceipts[id]=entry.ProductId end
    session.SettingsSavedRevision=snapshot.SettingsRevision
    session.ReceiptBusy=false session.Saving=false
    Data.Touch(player)
    session.SavedGeneration=changed and generation or session.Generation
    setSaveStatus(player,"Saved")
    if changed and not session.Releasing and not closing then
        task.delay(2,function() if sessions[player]==session and not session.Releasing then Data.Save(player) end end)
    end
    return true,"Purchase delivered."
end

function Data.Release(player)
    local session = sessions[player]
    if not session or session.Releasing then
        return
    end
    if session.Loading then
        session.LeftDuringLoad = true
        return
    end
    session.Releasing = true
    local deadline = os.clock() + 20
    while session.Saving and os.clock() < deadline do
        task.wait(.1)
    end
    if not session.Saving and profiles[player] then
        saveRecord(player, true)
    end
    profiles[player] = nil
    sessions[player] = nil
end

function Data.Init(options)
    if initialized then
        return
    end
    initialized = true
    callbacks = options or {}
    if not studio then
        store = DataStoreService:GetDataStore(Config.DataStoreName)
    else
        print("[HTC] Studio session data enabled; published servers use persistent, session-locked saves.")
    end
    task.spawn(function()
        while not closing do
            task.wait(Config.SaveInterval)
            if closing then
                break
            end
            for _, player in ipairs(Players:GetPlayers()) do
                local session = sessions[player]
                if session and not session.Releasing then
                    task.spawn(Data.Save, player)
                end
            end
        end
    end)
end

function Data.Shutdown()
    closing = true
    for player, session in pairs(sessions) do
        if not session.Releasing then
            task.spawn(function()
                Data.Release(player)
            end)
        end
    end
    local deadline = os.clock() + 25
    while next(sessions) ~= nil and os.clock() < deadline do
        task.wait(.1)
    end
end

return Data
