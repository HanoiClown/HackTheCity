"""Automated unit and regression tests for Hack the City v3.0 features."""
from __future__ import annotations

from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
CONFIG_SRC = (ROOT / "src" / "1_GameConfig.lua").read_text(encoding="utf-8-sig")
DATA_SRC = (ROOT / "src" / "4_DataAndFactionManager.lua").read_text(encoding="utf-8-sig")


def extract_data_fn(name: str, public: bool = False) -> str:
    prefix = "function Data\\." if public else "local function "
    match = re.search(r"(?ms)^" + prefix + re.escape(name) + r"\(.*?^end", DATA_SRC)
    assert match, f"Missing Data function: {name}"
    return match.group(0)


DATA_HELPERS = "\n".join([
    extract_data_fn("finite"),
    extract_data_fn("integer"),
    extract_data_fn("amount"),
    extract_data_fn("deepCopy"),
    extract_data_fn("defaultSkillLoadout"),
    extract_data_fn("NewProfile", True),
    extract_data_fn("MigrateProfile", True),
    extract_data_fn("NormalizeProfile", True),
])

SCRIPT = r'''
local Color3 = {fromRGB = function(r, g, b) return {R = r / 255, G = g / 255, B = b / 255} end}
local Vector3 = {new = function(x, y, z) return {X = x, Y = y, Z = z} end}
local Config = (function()
''' + CONFIG_SRC + r'''
end)()

local checks = 0
local function check(cond, msg)
    checks += 1
    assert(cond, "FAIL: " .. tostring(msg))
end
local function near(a, b, eps)
    return math.abs(a - b) <= (eps or 1e-6)
end

-- 1. Config basics & validation
check(Config.Version == 3, "Config.Version is 3")
check(Config.BuildId == "full-release-v3.0-20261208", "Config.BuildId updated")
check(Config.DataStoreName == "HackTheCity_Codex_v1", "primary DataStoreName preserved")
check(Config.Validate() == true, "Config.Validate passes")

-- 2. Per-district contest scoring & sticky territory buff math
check(near(Config.NormalizedScore(10, 2), 5), "normalized score divides by contributors")
check(Config.NormalizedScore(10, 0) == 0, "zero contributors gives 0 score")
check(Config.ResolveDistrictOwner("Neutral", 5, 3) == "Offensive", "higher offensive takes district")
check(Config.ResolveDistrictOwner("Offensive", 4, 4) == "Offensive", "tie preserves previous owner (sticky)")
check(Config.ResolveDistrictOwner("Defensive", 0, 0) == "Defensive", "zero scores preserve previous owner")
check(Config.ResolveDistrictOwner("Offensive", 2, 7) == "Defensive", "higher defensive flips district")
check(Config.ResolveDistrictOwner("Neutral", 0, 0) == "Neutral", "neutral stays neutral on 0/0")
check(near(Config.TerritoryMultiplier("Offensive", "Offensive"), 1.15), "matching faction gets +15% buff")
check(near(Config.TerritoryMultiplier("Offensive", "Defensive"), 1.0), "opposing faction gets 1.0x")
check(near(Config.TerritoryMultiplier("Neutral", "Offensive"), 1.0), "neutral district gives 1.0x")

-- 3. Drone fusion rules & traits
check(Config.FusionNextRarity("Common") == "Uncommon", "Common -> Uncommon")
check(Config.FusionNextRarity("Mythic") == "Apex", "Mythic -> Apex")
check(Config.FusionNextRarity("Apex") == nil, "Apex is fusion cap")
local fusionProfile = {
    OwnedDrones = {
        {Uid = "d_eq", Id = "bit_bee"},
        {Uid = "d_fav", Id = "bit_bee"},
        {Uid = "d_hi", Id = "bit_bee"},
        {Uid = "d_b", Id = "packet_pup"},
        {Uid = "d_a", Id = "cache_cube"},
        {Uid = "d_c", Id = "tiny_guard"},
        {Uid = "d_apex1", Id = "apex_falcon"},
        {Uid = "d_apex2", Id = "apex_hydra"},
        {Uid = "d_apex3", Id = "apex_bastion"},
    },
    EquippedDrones = {"d_eq"},
    DroneFavorites = {d_fav = true},
    DroneLevels = {d_hi = 4, d_b = 1, d_a = 0, d_c = 1},
}
local picked, pickErr = Config.SelectFusionCandidates(fusionProfile, "Common")
check(picked ~= nil and pickErr == nil and #picked == 3, "selects 3 eligible Common drones")
check(picked[1] == "d_a" and picked[2] == "d_b" and picked[3] == "d_c", "selects lowest level first with deterministic UID tie-break, skipping equipped/favorite")
local apexPicked, apexErr = Config.SelectFusionCandidates(fusionProfile, "Apex")
check(apexPicked == nil and type(apexErr) == "string", "cannot fuse Apex beyond cap")
local noUncommon, noUncommonErr = Config.SelectFusionCandidates(fusionProfile, "Uncommon")
check(noUncommon == nil and type(noUncommonErr) == "string", "rejects when fewer than 3 eligible")
-- Upgrade cost sum: L=1 -> 10, L=2 -> 30, L=4 -> 100. Sum = 140 -> 50% refund = 70
check(Config.FusionRefund({1, 2, 4}) == 70, "fusion refunds 50% of invested upgrade materials")
check(Config.FusionRefund({0, 0, 0}) == 0, "level 0 drones refund 0")
-- Traits check
local traitProfile = {
    Rebirths = 0,
    OwnedDrones = {
        {Uid = "u1", Id = "apex_falcon"},
        {Uid = "u2", Id = "apex_hydra"},
        {Uid = "u3", Id = "apex_bastion"},
    },
    EquippedDrones = {"u1", "u2", "u3"},
}
local traits = Config.GetDroneTraits(traitProfile)
check(near(traits.Reach, 1.25), "Apex Scout gives +25% reach")
check(near(traits.AttackCooldown, 0.80), "Apex Attack gives -20% attack cooldown")
check(near(traits.StealResist, 0.15), "Apex Shield gives 15% steal resistance")
check(near(traits.Mining, 1.0), "no Mining drone gives 1.0x mining")
local miningProfile = {
    Rebirths = 0,
    OwnedDrones = {{Uid = "m1", Id = "apex_singularity"}},
    EquippedDrones = {"m1"},
}
check(near(Config.GetDroneTraits(miningProfile).Mining, 1.15), "Apex Orb gives +15% mining")
check(Config.GetIncomeMultiplier(miningProfile) > Config.GetDroneBonuses(miningProfile).Income, "mining trait folded into GetIncomeMultiplier")
local ocProfile = {Rebirths = 0, OwnedDrones = {}, EquippedDrones = {}, OverclockUntil = os.time() + 30}
check(near(Config.GetIncomeMultiplier(ocProfile), 2.0), "Overclock doubles income multiplier")

-- 4. Cyber-skills cooldown, Arena/Heist isolation, safe zone & EMP Dome
local ok, msg
ok, msg = Config.CanUseSkill("Offensive", 1, "City", false, 100, 0)
check(ok == true, "DDoS usable in City outside safe zone off cooldown")
ok, msg = Config.CanUseSkill("Offensive", 1, "City", true, 100, 0)
check(ok == false, "DDoS blocked inside safe zone")
ok, msg = Config.CanUseSkill("Offensive", 3, "City", true, 100, 0)
check(ok == false, "Packet Dash blocked inside safe zone")
ok, msg = Config.CanUseSkill("Offensive", 2, "City", true, 100, 0)
check(ok == true, "Ghost Cloak allowed in safe zone")
ok, msg = Config.CanUseSkill("Offensive", 1, "Arena", false, 100, 0)
check(ok == false and string.find(msg, "Arena", 1, true) ~= nil, "skills blocked in Fair Arena")
ok, msg = Config.CanUseSkill("Defensive", 1, "Heist", false, 100, 0)
check(ok == false, "skills blocked during Heist")
ok, msg = Config.CanUseSkill("Defensive", 1, "City", false, 100, 112)
check(ok == false and string.find(msg, "12s", 1, true) ~= nil, "cooldown enforced")
check(near(Config.ApplyDome(200, true), 100), "EMP Dome blocks 50% RAM steal")
check(near(Config.ApplyDome(200, false), 200), "unprotected steal unmodified")

-- 5. Market ticker determinism, bounds over 2000 slots, spike, upload payout
local spikes = 0
for slot = 0, 1999 do
    local t = slot * Config.Market.Interval + 10
    local m1 = Config.GetMarket(t)
    local m2 = Config.GetMarket(t)
    check(m1.Slot == slot and m2.Slot == slot, "slot deterministic")
    if m1.SpikeWorld > 0 then
        spikes += 1
        check(m1.Worlds[m1.SpikeWorld].Multiplier == 2.0 and m1.Worlds[m1.SpikeWorld].Label == "ZERO-DAY SPIKE", "spike world is 2.0x")
        local afterSpike = Config.GetMarket(slot * Config.Market.Interval + Config.Market.SpikeDuration + 1)
        check(afterSpike.SpikeWorld == 0, "spike expires after 60s")
    end
    for w = 1, 3 do
        local mult = m1.Worlds[w].Multiplier
        check(mult >= Config.Market.Min and mult <= Config.Market.Spike, "market multiplier within [0.7, 2.0]")
        check(mult == m2.Worlds[w].Multiplier, "market deterministic per world")
    end
end
check(spikes > 100 and spikes < 350, "zero-day spike occurs at roughly 10% rate (" .. spikes .. "/2000)")
check(Config.GetUploadPayout(1000, 1.45, 1.15) == 1667, "upload payout multiplies RAM * market * territory")
check(Config.GetUploadPayout(-50, 2, 1.15) == 0, "negative RAM clamps to 0")

-- 6. Daily UTC rollover, login streak, achievements idempotency
check(Config.GetDayKey(86400 * 10 + 123) == 10, "UTC day key math")
local q10a = Config.GetDailyQuests(10)
local q10b = Config.GetDailyQuests(10)
check(#q10a == 3 and q10a[1].Id ~= q10a[2].Id and q10a[2].Id ~= q10a[3].Id and q10a[1].Id ~= q10a[3].Id, "3 distinct daily quests")
check(q10a[1].Id == q10b[1].Id and q10a[2].Id == q10b[2].Id and q10a[3].Id == q10b[3].Id, "daily quests deterministic")
local rolled = Config.RollDaily({Day = 9, Progress = {5, 1, 2}, Claimed = {true, false, false}}, 10)
check(rolled.Day == 10 and rolled.Progress[1] == 0 and rolled.Claimed[1] == false, "UTC rollover resets daily progress")
local kept = Config.RollDaily({Day = 10, Progress = {5, 1, 2}, Claimed = {true, false, false}}, 10)
check(kept.Day == 10 and kept.Progress[1] == 5 and kept.Claimed[1] == true, "same day preserves daily progress")
local ns, dup
ns, dup = Config.NextLoginStreak(-1, 0, 100)
check(ns == 1 and dup == false, "first login starts streak at 1")
ns, dup = Config.NextLoginStreak(100, 1, 100)
check(ns == 1 and dup == true, "same-day login rejected as duplicate")
ns, dup = Config.NextLoginStreak(100, 1, 101)
check(ns == 2 and dup == false, "consecutive day increments streak")
ns, dup = Config.NextLoginStreak(100, 5, 103)
check(ns == 1 and dup == false, "missed day resets streak to 1")
ns, dup = Config.NextLoginStreak(106, 7, 107)
check(ns == 1 and dup == false, "day 7 wraps to day 1 on next consecutive day")

local achProfile = {
    Rebirths = 1,
    TotalHacks = 160,
    LifetimeEarned = 1500000,
    Stats = {Steals = 12, Heists = 5, HighSecHeists = 1, ArenaWins = 5, Escorts = 5, Fusions = 3, BountiesClaimed = 5, SkillsUsed = 100},
    Login = {Best = 7},
    Purchases = {},
    OwnedDrones = {{Uid = "x", Id = "apex_falcon"}},
    Achievements = {},
}
local newly = Config.EvaluateAchievements(achProfile)
check(#newly == 13, "evaluates all 13 met achievements (" .. #newly .. ")")
for _, id in ipairs(newly) do achProfile.Achievements[id] = 1000 end
local secondPass = Config.EvaluateAchievements(achProfile)
check(#secondPass == 0, "achievement evaluation is idempotent")
achProfile.Rebirths = 5
for i = 1, 20 do achProfile.Purchases["b" .. i] = true end
local finalTwo = Config.EvaluateAchievements(achProfile)
check(#finalTwo == 2, "remaining 2 achievements unlock when Rebirths=5 and 20 purchases reached")

-- 7. Bounty & vendor
check(Config.GetBounty(100, 1024, 1) == 0, "low RAM has no bounty")
check(Config.GetBounty(500, 1024, 1) == 0, "below 60% capacity has no bounty")
check(Config.GetBounty(800, 1024, 5) == 105, "high RAM >=60% capacity produces scaled bounty")
check(Config.GetBounty(1e7, 1e7, 25) == 5000, "bounty caps at 5000")
local deals1 = Config.GetVendorDeals(1, 50)
local deals2 = Config.GetVendorDeals(1, 50)
check(#deals1 == 3 and deals1[1].CoinsCost == deals2[1].CoinsCost and deals1[1].MaterialsCost == deals2[1].MaterialsCost, "vendor deals deterministic per slot")
for _, d in ipairs(deals1) do
    check((d.CoinsCost > 0) ~= (d.MaterialsCost > 0), "vendor deal priced in BitCash or Materials, never free or paid Robux")
end

-- 8. DataStore v2 -> v3 migration, normalization, idempotency & legacy fallback
local Data = {}
local MAX_SETTINGS_REVISION = 9007199254740991
''' + DATA_HELPERS + r'''
local v2Profile = {
    Version = 2,
    Coins = 123456,
    Ram = 500,
    Rebirths = 3,
    Internet = 4,
    Gadget = 3,
    Backpack = 4,
    Faction = "Offensive",
    World = 2,
    Purchases = {belt = true, dropper1 = true, server1 = true},
    OwnedDrones = {
        {Uid = "u1", Id = "bit_bee"},
        {Uid = "u2", Id = "zero_day"},
    },
    EquippedDrones = {"u2"},
    DroneLevels = {u2 = 4},
    DroneFavorites = {u2 = true},
    LifetimeEarned = 1500000,
    TotalHacks = 200,
    Materials = 88,
    Stats = {Heists = 5, ArenaWins = 2, Escorts = 1},
    Monetization = {
        Owned = {CyanTrail = true},
        Selected = {Trail = "CyanTrail", Title = "", Decor = ""},
        Boosts = {IncomeUntil = 0, UploadUntil = 0},
        Tips = 15,
        Receipts = {["r-1"] = {ProductId = 3718936602, GrantedAt = 1000, SKU = "CyanTrail"}},
    },
    Achievements = {bogus_achievement = 999},
}
local migrated = Data.NormalizeProfile(v2Profile)
check(migrated.Version == 3, "migrated profile bumped to Version 3")
check(migrated.Coins == 123456 and migrated.Rebirths == 3 and migrated.Internet == 4 and migrated.Gadget == 3 and migrated.Backpack == 4, "preserves coins, rebirths, tiers")
check(migrated.Faction == "Offensive" and migrated.World == 2 and migrated.Materials == 88, "preserves faction, world, materials")
check(#migrated.OwnedDrones == 2 and migrated.DroneLevels.u2 == 4 and migrated.DroneFavorites.u2 == true, "preserves drones, levels, favorites")
check(migrated.Purchases.belt and migrated.Purchases.dropper1 and migrated.Purchases.server1, "preserves valid purchases")
check(migrated.Monetization.Owned.CyanTrail and migrated.Monetization.Receipts["r-1"] ~= nil and migrated.Monetization.Tips == 15, "preserves entitlements and receipts")
check(migrated.Achievements.bogus_achievement == nil, "drops unknown achievement IDs")
check(migrated.Achievements.grid_guardian ~= nil and migrated.Achievements.heist_mastermind ~= nil and migrated.Achievements.reborn ~= nil and migrated.Achievements.data_baron ~= nil, "retroactively grants met achievements on v2->v3 migration")
check(migrated.Titles.grid_guardian == true and migrated.Titles.heist_mastermind == true, "retroactive achievements unlock their titles")
check(migrated.Coins == 123456, "retroactive migration does not alter coins")
check(migrated.Daily.Day == 0 and #migrated.Daily.Progress == 3, "v3 Daily defaults populated")
check(migrated.Login.Streak == 0 and migrated.Login.LastDay == -1, "v3 Login defaults populated")
check(migrated.StealthChips == 0 and migrated.OverclockUntil == 0 and migrated.Stats.Fusions == 0 and migrated.Stats.Steals == 0, "v3 stats and fields populated")
check(#migrated.SkillLoadout == 3 and migrated.SkillLoadout[1] == "DDoS", "v3 SkillLoadout initialized for faction")
local migrated2 = Data.NormalizeProfile(migrated)
check(migrated2.Version == 3 and migrated2.Coins == migrated.Coins and migrated2.Achievements.grid_guardian == migrated.Achievements.grid_guardian and migrated2.Stats.Heists == 5, "v2->v3 migration and normalization are idempotent")
migrated2.SelectedTitle = "grid_guardian"
check(Data.NormalizeProfile(migrated2).SelectedTitle == "grid_guardian", "owned title selection preserved")
migrated2.SelectedTitle = "vault_breaker"
check(Data.NormalizeProfile(migrated2).SelectedTitle == "", "unowned title selection rejected")

-- Full Data module load with legacy DataStore read-only fallback
do
    local primaryRecords, legacyRecords = {}, {}
    local legacyWrites = 0
    local legacyOutage = false
    legacyRecords["Player_701"] = {
        Profile = {
            Version = 2,
            Coins = 42000,
            Rebirths = 2,
            Faction = "Defensive",
            OwnedDrones = {{Uid = "leg1", Id = "root_seraph"}},
            EquippedDrones = {"leg1"},
        },
        Session = {Id = "old", ExpiresAt = os.time() + 1000},
    }
    local function makeStore(tbl, isLegacy)
        return {
            GetAsync = function(_, key)
                if isLegacy and legacyOutage then error("legacy outage") end
                return tbl[key]
            end,
            UpdateAsync = function(_, key, cb)
                if isLegacy then legacyWrites += 1 error("must never write legacy store") end
                local res = cb(tbl[key])
                if res ~= nil then tbl[key] = res end
                return res
            end,
        }
    end
    local primaryStore = makeStore(primaryRecords, false)
    local legacyStore = makeStore(legacyRecords, true)
    local attrs = {}
    local function fakeInst(cls)
        local obj = {ClassName = cls, Name = cls, Parent = nil, Value = 0, _ch = {}, _a = {}}
        function obj:FindFirstChild(n) return self._ch[n] end
        function obj:SetAttribute(k, v) self._a[k] = v end
        function obj:GetAttribute(k) return self._a[k] end
        return setmetatable(obj, {
            __newindex = function(s, k, v)
                if k == "Parent" and v and v._ch then v._ch[s.Name] = s end
                rawset(s, k, v)
            end,
        })
    end
    local services = {
        Players = {GetPlayers = function() return {} end},
        DataStoreService = {
            GetDataStore = function(_, name)
                if name == Config.DataStoreName then return primaryStore end
                return legacyStore
            end,
        },
        RunService = {IsStudio = function() return false end},
        HttpService = {GenerateGUID = function() return "guid-v3" end},
        ReplicatedStorage = {WaitForChild = function() return "1_GameConfig" end},
    }
    local game = {JobId = "srv", GetService = function(_, n) return services[n] end}
    local Instance = {new = fakeInst}
    local task = {spawn = function() end, defer = function() end, delay = function() end, wait = function() end}
    local require = function() return Config end
    local env = setmetatable({game = game, Instance = Instance, task = task, require = require}, {__index = _G})
    local fn = assert(loadstring(''' + repr(DATA_SRC) + '''))
    setfenv(fn, env)
    local LiveData = fn()
    LiveData.Init({})
    local p1 = fakeInst("Player")
    p1.UserId = 701
    p1.Parent = services.Players
    function p1:Kick(r) self.Kicked = r end
    local loaded = LiveData.Load(p1)
    check(loaded ~= nil and loaded.Coins == 42000 and loaded.Rebirths == 2 and loaded.Faction == "Defensive", "legacy store-B profile migrated on first v1 load")
    check(#loaded.OwnedDrones == 1 and loaded.OwnedDrones[1].Id == "root_seraph", "legacy drones preserved")
    check(legacyWrites == 0, "legacy store is strictly read-only")
    check(primaryRecords["Player_701"] ~= nil and primaryRecords["Player_701"].Profile.Version == 3, "migrated profile written to primary store as v3")
    LiveData.Release(p1)
    -- Verify fail-closed when legacy read errors on empty primary
    legacyOutage = true
    local p2 = fakeInst("Player")
    p2.UserId = 702
    p2.Parent = services.Players
    function p2:Kick(r) self.Kicked = r end
    local failed = LiveData.Load(p2)
    check(failed == nil and p2.Kicked ~= nil and primaryRecords["Player_702"] == nil, "legacy DataStore read outage fails closed without overwriting")
end

print("[HTC V3 FEATURES] PASS " .. checks .. " assertions")
'''

target = ROOT / "tests" / "generated_v3_features.luau"
target.write_text(SCRIPT, encoding="utf-8")
res = subprocess.run([str(ROOT / "tools" / "luau" / "luau.exe"), str(target)], capture_output=True, text=True)
print(res.stdout, end="")
print(res.stderr, end="", file=sys.stderr)
raise SystemExit(res.returncode)
