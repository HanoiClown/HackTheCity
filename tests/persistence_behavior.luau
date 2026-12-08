local checks=0
local function check(value,message) assert(value,message); checks+=1 end
local savedRecord=nil
local failStore=false
local writes=0
local beforeWrite=nil
local fakeStore={}
function fakeStore:UpdateAsync(_key,callback)
    if failStore then error("simulated service outage") end
    writes+=1
    if beforeWrite then
        local hook=beforeWrite
        beforeWrite=nil
        hook()
    end
    local nextRecord=callback(savedRecord)
    if nextRecord~=nil then savedRecord=nextRecord end
    return nextRecord
end
services.DataStoreService={GetDataStore=function() return fakeStore end}
services.RunService={IsStudio=function() return false end}
local live=loadDataModule()
live.Init({})
local player=makePlayer(201)
function player:Kick(message) self.KickReason=message end
savedRecord={Profile={Coins=500,Faction="Offensive",Version=1},Session={Id="other-server",ExpiresAt=os.time()+180}}
check(live.Load(player)==nil,"foreign lease blocks load")
check(savedRecord.Profile.Coins==500 and savedRecord.Session.Id=="other-server","locked record never overwritten")
check(type(player.KickReason)=="string","load failure gives actionable disconnect")
savedRecord={Profile={Coins=777,Faction="Defensive",Version=99}}
check(live.Load(player)==nil,"future version blocks load")
check(savedRecord.Profile.Version==99 and savedRecord.Profile.Coins==777,"future profile preserved")
savedRecord={Profile={Coins=950,Ram=40,Faction="Offensive",Version=1},Session={Id="dead-server",ExpiresAt=os.time()-1}}
player.KickReason=nil
check(live.Load(player).Coins==950,"expired lease can be reclaimed")
check(savedRecord.Session.Id=="local:test-session","live session owns acquired lease")
check(live.Get(player).Ram==0,"reconnect cannot bank unbanked data")
live.AddRam(player,30)
live.AddCoins(player,50)
check(live.Save(player),"save succeeds while owning lease")
check(savedRecord.Profile.Coins==1000,"save contains current progression")
check(savedRecord.Profile.Ram==0 and live.Get(player).Ram==30,"save omits unbanked data without clearing live RAM")
live.Release(player)
check(savedRecord.Session==nil,"normal leave releases lease")
check(savedRecord.Profile.Coins==1000,"leave preserves latest progress")
failStore=true
local outagePlayer=makePlayer(202)
function outagePlayer:Kick(message) self.KickReason=message end
check(live.Load(outagePlayer)==nil,"service outage does not create a writable default profile")
check(savedRecord.Profile.Coins==1000,"service outage preserves last good record")
failStore=false
local originalDelay, originalWait = task.delay, task.wait
local delayed={}
task.delay=function(seconds,callback)
    table.insert(delayed,{Seconds=seconds,Callback=callback})
end
local function runDelayed()
    local entry=table.remove(delayed,1)
    assert(entry,"scheduled callback exists")
    entry.Callback()
    return entry.Seconds
end
local prefs=loadDataModule()
prefs.Init({})
local settingsPlayer=makePlayer(203)
function settingsPlayer:Kick(message) self.KickReason=message end
savedRecord={Profile={Coins=431,Faction="Offensive",Settings={LowDetail=false,ReducedMotion=false},SettingsRevision=5}}
check(prefs.Load(settingsPlayer).SettingsRevision==5,"saved settings revision loads")
local settingsWrites=writes
check(prefs.UpdateSettings(settingsPlayer,{LowDetail=true}),"first preference change accepted")
check(prefs.UpdateSettings(settingsPlayer,{ReducedMotion=true}),"second preference change accepted")
check(#delayed==1 and writes==settingsWrites,"rapid settings updates coalesce without synchronous datastore writes")
check(runDelayed()==2 and writes==settingsWrites+1,"one two-second flush writes both changes")
check(savedRecord.Profile.Settings.LowDetail and savedRecord.Profile.Settings.ReducedMotion and savedRecord.Profile.SettingsRevision==7,"coalesced record contains latest settings revision")
check(prefs.UpdateSettings(settingsPlayer,{LowDetail=true}) and #delayed==0,"repeating saved value queues no new save")
beforeWrite=function()
    check(prefs.UpdateSettings(settingsPlayer,{ReducedMotion=false}),"new setting can arrive during an in-flight save")
end
check(prefs.Save(settingsPlayer),"older in-flight snapshot saves successfully")
check(savedRecord.Profile.Settings.ReducedMotion==true and prefs.Get(settingsPlayer).Settings.ReducedMotion==false,"in-flight snapshot cannot overwrite newer live preference")
runDelayed()
check(savedRecord.Profile.Settings.ReducedMotion==false and savedRecord.Profile.SettingsRevision==8,"queued settings flush persists change made during save")
-- An older generic save retry may still be queued. It is harmless and must not
-- be confused with the single pending settings flush in the next scenario.
while #delayed>0 do runDelayed() end
check(prefs.UpdateSettings(settingsPlayer,{LowDetail=false}),"false preference updates before release")
check(#delayed==1,"one pending flush before release")
prefs.Release(settingsPlayer)
check(savedRecord.Session==nil and savedRecord.Profile.Settings.LowDetail==false and savedRecord.Profile.Settings.ReducedMotion==false
    and savedRecord.Profile.SettingsRevision==9,"release flushes latest false preferences before timer fires")
check(not prefs.UpdateSettings(settingsPlayer,{LowDetail=true}),"settings mutation rejected after release")
check(prefs.Load(settingsPlayer).Settings.LowDetail==false and prefs.Get(settingsPlayer).SettingsRevision==9,"reloading same player restores latest false preference")
local afterReloadWrites=writes
runDelayed()
check(writes==afterReloadWrites,"obsolete session timer cannot write a reloaded session")
-- Suspend an actual save inside UpdateAsync, begin Release, then let both
-- complete in order. Mutation must stop as soon as Release begins.
beforeWrite=function() coroutine.yield("store paused") end
local saveThread=coroutine.create(function() prefs.Save(settingsPlayer) end)
local resumed, pause=coroutine.resume(saveThread)
check(resumed and pause=="store paused","save suspended inside datastore call")
check(prefs.UpdateSettings(settingsPlayer,{ReducedMotion=true}),"latest preference accepted before release begins")
task.wait=function() coroutine.yield("release waiting") end
local releaseThread=coroutine.create(function() prefs.Release(settingsPlayer) end)
resumed,pause=coroutine.resume(releaseThread)
check(resumed and pause=="release waiting","release waits for active save")
check(not prefs.UpdateSettings(settingsPlayer,{LowDetail=true}),"releasing session rejects further settings changes")
check(coroutine.resume(saveThread) and coroutine.status(saveThread)=="dead","in-flight save finishes")
check(coroutine.resume(releaseThread) and coroutine.status(releaseThread)=="dead","release finishes after active save")
task.wait=originalWait
check(savedRecord.Session==nil and savedRecord.Profile.Settings.ReducedMotion==true and savedRecord.Profile.SettingsRevision==10,"release writes newer preferences after the older snapshot completes")
local releasedWrites=writes
while #delayed>0 do runDelayed() end
check(writes==releasedWrites,"no delayed settings writes survive release")
check(prefs.Load(settingsPlayer).SettingsRevision==10,"release/rejoin preserves monotonic settings revision")
check(prefs.UpdateSettings(settingsPlayer,{LowDetail=true}),"pending preference before lease loss")
savedRecord.Session={Id="replacement-owner",ExpiresAt=os.time()+180}
runDelayed()
check(settingsPlayer.KickReason~=nil,"lost lease reports session expiration")
check(not prefs.UpdateSettings(settingsPlayer,{ReducedMotion=false}),"expired session cannot accept preference mutations")
check(#delayed==0 and savedRecord.Session.Id=="replacement-owner" and savedRecord.Profile.Settings.LowDetail==false,"lost-lease settings flush neither overwrites replacement owner nor retries forever")
prefs.Release(settingsPlayer)
task.delay=originalDelay
print("PASS persistence behavior: "..checks.." assertions")
