local checks = 0
local function check(condition, message)
    assert(condition, message)
    checks += 1
end
local raw = {
    Coins=0/0,Ram=math.huge,Internet=999,Gadget=-5,Backpack=2,Rebirths=2,
    Faction="Defensive",World=3,TotalHacks=-4,
    Purchases={belt=true,dropper1=true,rack21=true,quantum31=true,unknown=true},
    OwnedDrones={{Uid="a",Id="bit_bee"},{Uid="a",Id="zero_day"},{Uid="b",Id="invalid"}},
    EquippedDrones={"a","a","b","missing"},
}
local normalized = Data.NormalizeProfile(raw)
check(type(normalized.Settings)=="table" and normalized.Settings.LowDetail==false and normalized.Settings.ReducedMotion==false,"legacy profile receives strict false settings defaults")
check(normalized.SettingsRevision==0,"legacy settings revision defaults to zero")
local malformedSettings=Data.NormalizeProfile({Settings={LowDetail=1,ReducedMotion="true",Unexpected=true},SettingsRevision=0/0})
check(malformedSettings.Settings.LowDetail==false and malformedSettings.Settings.ReducedMotion==false and malformedSettings.Settings.Unexpected==nil,"malformed settings never coerce truthiness or keep unknown keys")
check(malformedSettings.SettingsRevision==0,"NaN revision defaults to zero")
local savedSettings=Data.NormalizeProfile({Settings={LowDetail=true,ReducedMotion=false},SettingsRevision=7.9})
check(savedSettings.Settings.LowDetail==true and savedSettings.Settings.ReducedMotion==false and savedSettings.SettingsRevision==7,"valid true and false persist with integer revision")
check(Data.NormalizeProfile({Settings=false,SettingsRevision=-2}).SettingsRevision==0,"malformed settings container and negative revision normalize")
for _, malformed in ipairs({"true",1,true,{}}) do
    local clean=Data.NormalizeProfile({Settings=malformed,SettingsRevision=math.huge})
    check(clean.Settings.LowDetail==false and clean.Settings.ReducedMotion==false and clean.SettingsRevision==0,"malformed settings containers and infinite revisions use safe defaults")
end
check(normalized.Coins==Config.StartingCoins,"NaN currency replaced")
check(normalized.Ram==0,"infinite memory rejected")
check(normalized.Internet==#Config.Internet and normalized.Gadget==1,"tier bounds enforced")
check(normalized.World==1,"locked saved world returns downtown")
check(normalized.Purchases.rack21 and not normalized.Purchases.quantum31,"saved floors obey rebirth gates")
check(not normalized.Purchases.unknown,"unknown purchases ignored")
check(#normalized.OwnedDrones==1 and #normalized.EquippedDrones==1,"duplicate/invalid inventory sanitized")
local p=makePlayer(101)
Data.Init({})
Data.Load(p)
check(Data.Get(p).Faction==nil,"new player needs a faction")
local settingsOk, _, settingsResult=Data.UpdateSettings(p,{LowDetail=true,ReducedMotion=true})
check(settingsOk and settingsResult.Settings.LowDetail and settingsResult.Settings.ReducedMotion and settingsResult.SettingsRevision==1,"settings update works before faction choice")
settingsResult.Settings.LowDetail=false
check(Data.Get(p).Settings.LowDetail==true,"settings response does not alias the live profile")
local beforeSettings=Data.Snapshot(p)
for _, bad in ipairs({false,"invalid",{LowDetail="false"},{ReducedMotion=0},{LowDetail=false,Coins=100000},{SettingsRevision=500},{[1]=true}}) do
    check(not Data.UpdateSettings(p,bad),"invalid settings patch rejected")
    local after=Data.Get(p)
    check(after.Settings.LowDetail==true and after.Settings.ReducedMotion==true and after.SettingsRevision==1
        and after.Coins==beforeSettings.Coins and after.Ram==beforeSettings.Ram and after.SessionRevision==beforeSettings.SessionRevision,"invalid patch is atomic and cannot alter progress")
end
check(Data.UpdateSettings(p,{LowDetail=true}) and Data.Get(p).SettingsRevision==1,"same value is an idempotent no-op")
check(Data.UpdateSettings(p,{}) and Data.Get(p).SettingsRevision==1,"empty patch is an idempotent no-op")
check(Data.UpdateSettings(p,{LowDetail=false}) and Data.Get(p).Settings.LowDetail==false
    and Data.Get(p).Settings.ReducedMotion==true and Data.Get(p).SettingsRevision==2,"explicit false applies without replacing the other preference")
check(not Data.UpdateSettings(makePlayer(199),{LowDetail=true}),"unloaded player cannot update settings")
check(not Data.SpendCoins(p,-10),"negative spend denied")
check(not Data.SpendCoins(p,0/0),"NaN spend denied")
check(Data.AddCoins(p,math.huge)==0,"infinite award denied")
check(Data.AddRam(p,1000)==64 and Data.Get(p).Ram==64,"memory reward capped")
check(Data.RemoveRam(p,1000)==64 and Data.Get(p).Ram==0,"memory removal capped")
check(Data.SetFaction(p,"Offensive",false),"initial faction choice")
check(Data.Get(p).Settings.LowDetail==false and Data.Get(p).Settings.ReducedMotion==true and Data.Get(p).SettingsRevision==2,"initial faction selection retains settings and revision")
local profile=Data.Get(p)
profile.Coins=90000
profile.Rebirths=5
profile.Internet=6
profile.Gadget=6
profile.Backpack=8
profile.Ram=99999
profile.Purchases={belt=true}
profile.OwnedDrones={{Uid="saved",Id="zero_day"}}
profile.EquippedDrones={"saved"}
profile.World=3
profile.LifetimeEarned=900000
profile.TotalHacks=400
local revision=profile.SessionRevision
check(not Data.SetFaction(p,"Defensive",false),"unconfirmed destructive switch denied")
check(Data.Get(p).Coins==90000,"denied reset preserves currency")
check(Data.SetFaction(p,"Defensive",true),"confirmed faction reset succeeds")
profile=Data.Get(p)
check(profile.Settings.LowDetail==false and profile.Settings.ReducedMotion==true and profile.SettingsRevision==2,"hard faction reset retains both settings and revision")
check(profile.Coins==150 and profile.Ram==0 and profile.Rebirths==0,"reset clears money memory rebirths")
check(profile.Internet==1 and profile.Gadget==1 and profile.Backpack==1,"reset clears every upgrade")
check(next(profile.Purchases)==nil and #profile.OwnedDrones==0 and #profile.EquippedDrones==0,"reset clears base and inventory")
check(profile.World==1 and profile.TotalHacks==0 and profile.LifetimeEarned==0,"reset clears world and lifetime counters")
check(profile.SessionRevision>revision,"reset invalidates old gameplay sessions")
profile.Coins=Config.GetRebirthCost(0)
profile.Internet=2
profile.OwnedDrones={{Uid="kept",Id="bit_bee"}}
profile.EquippedDrones={"kept"}
profile.Purchases={belt=true,dropper1=true}
check(Data.Rebirth(p),"rebirth at exact threshold succeeds")
check(profile.Rebirths==1 and profile.Coins==150 and next(profile.Purchases)==nil,"rebirth resets only economy and buildings")
check(profile.Internet==2 and #profile.OwnedDrones==1,"rebirth retains permanent upgrades and drones")
check(profile.Settings.LowDetail==false and profile.Settings.ReducedMotion==true and profile.SettingsRevision==2,"rebirth retains settings revision")
local copy=Data.Snapshot(p)
copy.OwnedDrones[1].Id="zero_day"
copy.Settings.ReducedMotion=false
check(profile.OwnedDrones[1].Id=="bit_bee","snapshot never aliases live inventory")
check(profile.Settings.ReducedMotion==true,"snapshot never aliases live settings")
profile.SettingsRevision=9007199254740991
check(Data.UpdateSettings(p,{LowDetail=false}) and profile.SettingsRevision==9007199254740991,"same value remains valid at maximum exact revision")
check(not Data.UpdateSettings(p,{LowDetail=true}) and profile.Settings.LowDetail==false
    and profile.SettingsRevision==9007199254740991,"revision exhaustion cannot silently lose monotonicity or mutate settings")
Data.Release(p)
check(not Data.UpdateSettings(p,{ReducedMotion=false}),"released player cannot mutate settings")
print("PASS data behavior: " .. checks .. " assertions")
