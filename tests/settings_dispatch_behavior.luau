local checks = 0
local function check(value, message)
    assert(value, message)
    checks += 1
end
local player = {GetAttribute=function(_, name) return name == "StunnedUntil" and 200 or nil end}
local reply = dispatch(player, "UpdateSettings", {LowDetail=true})
check(reply.Ok == true, "settings action works before faction choice while dead and stunned")
check(reply.Result.Settings.LowDetail == true and reply.Result.SettingsRevision == 1, "settings response has exact Result contract")
check(reply.State.Settings.LowDetail == true and reply.State.SettingsRevision == 1, "settings response includes the authoritative snapshot")
check(settingsCalls == 1, "settings action reaches Data once")
reply = dispatch(player, "UpdateSettings", "true")
check(not reply.Ok and settingsCalls == 1, "non-table payload cannot reach Data")
profile.Faction = "Offensive"
reply = dispatch(player, "BuyTycoon", {})
check(not reply.Ok and string.find(reply.Message, "respawns", 1, true), "ordinary gameplay remains blocked while dead")
rateBuckets = {}
local accepted = 0
for _ = 1, 12 do
    if dispatch(player, "UpdateSettings", {LowDetail=false}).Ok then accepted += 1 end
end
check(accepted == rates.UpdateSettings.Burst and accepted <= 6, "settings bursts are rate limited independently")
rateBuckets = {}
started = false
check(not dispatch(player, "UpdateSettings", {}).Ok, "settings cannot bypass startup readiness")
started = true
shuttingDown = true
check(not dispatch(player, "UpdateSettings", {}).Ok, "settings cannot bypass shutdown guard")
shuttingDown = false
profile = nil
check(not dispatch(player, "UpdateSettings", {}).Ok, "settings cannot bypass profile readiness")
check(not dispatch(player, "UnknownSettingsAction", {}).Ok, "action remains whitelisted")
print("PASS settings dispatch: " .. checks .. " assertions")
