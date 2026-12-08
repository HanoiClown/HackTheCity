local beforeChecks=checks
do
    local a,b=fixture()
    check(City.Attack(a,b.UserId),'telegraph accepts valid attack')
    check(#delayed==1 and delayed[1].Delay==Config.Expansion.Telegraph,'telegraph delay comes from config')
    check(profiles[a].Ram==0 and profiles[b].Ram==100 and not stuns[b],'no damage before telegraph resolves')
    check(not City.Attack(a,b.UserId),'duplicate pending attack rejected')
    now+=Config.Expansion.Telegraph
    delayed[1].Callback()
    check(profiles[a].Ram==35 and profiles[b].Ram==65,'telegraph resolves into actual production hit')
end
do
    local a,b=fixture()
    City.Attack(a,b.UserId)
    b.Character.Root.Position=Vector3.new(60,0,0)
    now+=Config.Expansion.Telegraph delayed[1].Callback()
    check(profiles[a].Ram==0 and profiles[b].Ram==100,'range rechecked at telegraph resolution')
end
do
    local a,b=fixture()
    City.Attack(a,b.UserId)
    safe[b]=true now+=Config.Expansion.Telegraph delayed[1].Callback()
    check(profiles[b].Ram==100,'safezone rechecked at resolution')
end
do
    local a,b=fixture()
    City.Attack(a,b.UserId)
    dodgeUntil[b]=now+1 now+=Config.Expansion.Telegraph delayed[1].Callback()
    check(profiles[b].Ram==100 and not stuns[b] and attackCooldowns[a]>now,'dodge prevents transfer and stun but spends attack cooldown')
end
do
    local a,b=fixture()
    profiles[b].InsuranceCharges=1
    check(City.Attack(a,b.UserId,true),'insured hit resolves')
    close(profiles[a].Ram,26.25,'insurance reduces requested loss by one quarter')
    close(profiles[a].Ram+profiles[b].Ram,100,'insurance preserves exact RAM conservation')
    check(profiles[b].InsuranceCharges==0,'insurance consumes one charge')
end
do
    local a,b=fixture()
    activities[b]={Mode='Arena'}
    check(not City.Attack(a,b.UserId),'city attacker cannot target arena participant')
end
print('PASS expanded combat timing: '..(checks-beforeChecks)..' assertions')
