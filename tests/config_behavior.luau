local checks = 0
local function check(condition, message)
    assert(condition, message)
    checks += 1
end
local keyboardSet = {Q=true, W=true, E=true, R=true, A=true, S=true, D=true, F=true}
check(#Config.QTE.Keys == 8, "QTE has exactly eight keyboard keys")
for _, key in ipairs(Config.QTE.Keys) do
    check(keyboardSet[key] == true, "QTE must use Q/W/E/R/A/S/D/F only: " .. key)
    keyboardSet[key] = nil
end
check(next(keyboardSet) == nil, "QTE covers all eight keys exactly once")
check(Config.GetFloorCount(0) == 1, "fresh player has one floor")
check(Config.GetFloorCount(1) == 2, "rebirth1 unlocks floor2")
check(Config.GetFloorCount(2) == 2, "rebirth2 cannot unlock quantum floor")
check(Config.GetFloorCount(3) == 3, "rebirth3 unlocks floor3")
check(Config.GetFloorCount(4) == 3, "rebirth4 cannot unlock orbital floor")
check(Config.GetFloorCount(5) == 4, "rebirth5 unlocks floor4")
check(Config.GetCapacity({Backpack=1}) == 64, "starter memory 64MB")
check(Config.Backpacks[#Config.Backpacks].Capacity == 100*1024*1024, "final bag 100TB")
check(Config.FormatData(1024):find("GB") ~= nil, "binary GB formatting")
check(Config.FormatData(1024*1024):find("TB") ~= nil, "binary TB formatting")
check(Config.GetRebirthCost(1) > Config.GetRebirthCost(0), "rebirth price grows")
check(Config.Worlds[2].RequiredRebirths == 2 and Config.Worlds[3].Multiplier == 25, "world gates and multiplier")
check(Config.PvP.StealFraction == .35 and Config.PvP.StunDuration == 2.5, "combat constants")
local neutral = {Internet=1,Gadget=1,Backpack=1,Rebirths=0,OwnedDrones={},EquippedDrones={}}
local empty = Config.GetDroneBonuses(neutral)
check(empty.Income == 1 and empty.Data == 1 and empty.Speed == 1, "neutral drone multipliers")
local first = Config.Drones[1]
neutral.OwnedDrones = {{Uid="a",Id=first.Id}}
neutral.EquippedDrones = {"a","a","missing"}
local bonus = Config.GetDroneBonuses(neutral)
check(math.abs(bonus.Income-(1+first.IncomeBonus)) < 1e-9, "duplicate or unowned drone UID does not multiply")
check(#Config.Drones >= 15, "15+ distinct drones")
local ids = {}
local floors = {0,0,0,0}
for _, entry in ipairs(Config.TycoonButtons) do
    check(not ids[entry.Id], "unique button ID " .. entry.Id)
    ids[entry.Id] = true
    floors[entry.Floor] += 1
end
for i=1,4 do check(floors[i] >= 8, "substantial floor " .. i) end
for _, entry in ipairs(Config.TycoonButtons) do
    check(not entry.Prerequisite or ids[entry.Prerequisite], "valid prerequisite " .. entry.Id)
end
print("PASS config behavior: " .. checks .. " assertions")
