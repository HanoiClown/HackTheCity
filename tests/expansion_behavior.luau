local checks=0
local function check(value,message) checks+=1 assert(value,message) end
Data.Init({OnEvent=function(...) City.RecordEvent(...) end})
local a,b,c,d,e=makePlayer(1),makePlayer(2),makePlayer(3),makePlayer(4),makePlayer(5)
for _,p in ipairs(players) do Data.Load(p) Data.SetFaction(p,'Offensive') end
local pa=Data.Get(a)
check(Config.Version==3 and Config.BuildId=='full-release-v3.0-20261208','schema and build marker')
local migrated=Data.NormalizeProfile({Coins=123,Settings={LowDetail=true,TextScale=99,HUDSide='bad',AmbientVolume=-5},Materials=math.huge,DroneFavorites={fake=true},Contracts={Story=999,Choice='bad'}})
check(migrated.Coins==123 and migrated.Settings.LowDetail and migrated.Settings.TextScale==1.3,'legacy migration and numeric clamp')
check(migrated.Settings.HUDSide=='Right' and migrated.Settings.AmbientVolume==0 and migrated.Materials==0,'malformed optional data normalized')
check(next(migrated.DroneFavorites)==nil and migrated.Contracts.Story==#Config.StoryContracts+1,'unknown inventory references discarded')
check(Data.UpdateSettings(a,{TextScale=1.2,HUDSide='Left',ColorPalette='Protanopia',AmbientVolume=.2}),'new settings accepted')
check(not Data.UpdateSettings(a,{TextScale=2}) and not Data.UpdateSettings(a,{AmbientVolume=0/0}),'invalid settings reject atomically')
local before=pa.Coins
check(not Data.Transact(a,'yield',function(p) p.Coins=9999 coroutine.yield() return true end) and pa.Coins==before,'yielded draft never commits')
check(not Data.Transact(a,'failure',function(p) p.Coins=9999 error('fail') end) and pa.Coins==before,'failed draft never commits')
check(Data.Transact(a,'test',function(p) p.Coins=10000 p.Rebirths=1 return true end) and pa==Data.Get(a),'transaction preserves live profile identity')
check(City.ExpansionAction(a,{Op='Specialize',Id='Production'}),'specialization unlocked')
check(Config.GetIncomeMultiplier(pa)==(1+Config.Rebirth.IncomeBonus)*1.2,'specialization affects effective income')
check(not City.ExpansionAction(b,{Op='Specialize',Id='Production'}),'specialization rebirth guard')
check(City.ExpansionAction(a,{Op='BuyInsurance'}) and pa.InsuranceCharges==1,'insurance charge purchased')
local insuredCoins=pa.Coins
check(not City.ExpansionAction(a,{Op='BuyInsurance'}) and pa.Coins==insuredCoins,'insurance cannot stack or double charge')
pa.OwnedDrones={{Uid='first',Id='bit_bee'},{Uid='second',Id='bit_bee'},{Uid='unique',Id='packet_pup'}}
pa.EquippedDrones={'first'} pa.DroneLoadouts={{'second'},{},{}}
check(City.ExpansionAction(a,{Op='Favorite',Uid='second'}),'favorite toggles on')
check(not City.ExpansionAction(a,{Op='Salvage',Uid='second'}),'favorite blocks salvage')
check(not City.ExpansionAction(a,{Op='Salvage',Uid='first'}),'equipped drone blocks salvage')
check(not City.ExpansionAction(a,{Op='Salvage',Uid='unique'}),'last copy blocks salvage')
City.ExpansionAction(a,{Op='Favorite',Uid='second'})
check(City.ExpansionAction(a,{Op='Salvage',Uid='second'}) and pa.Materials==3,'duplicate becomes exact materials')
check(#pa.OwnedDrones==2 and #pa.DroneLoadouts[1]==0,'salvage removes stale loadout UID')
check(not City.ExpansionAction(a,{Op='Salvage',Uid='second'}),'replayed salvage cannot duplicate materials')
pa.Materials=100
local bonus=Config.GetDroneBonuses(pa).Income
check(City.ExpansionAction(a,{Op='UpgradeDrone',Uid='first'}) and pa.Materials==90,'upgrade exact material cost')
check(Config.GetDroneBonuses(pa).Income>bonus,'upgrade changes effective bonus')
check(City.ExpansionAction(a,{Op='SaveLoadout',Slot=2}),'save loadout') pa.EquippedDrones={}
check(City.ExpansionAction(a,{Op='EquipLoadout',Slot=2}) and pa.EquippedDrones[1]=='first','restore validated loadout')
check(not City.ExpansionAction(a,{Op='EquipLoadout',Slot=99}),'invalid loadout index rejected')
local storyReward=Config.StoryContracts[1].Reward
check(not City.ExpansionAction(a,{Op='ClaimStory'}),'unfinished contract cannot claim')
Data.RecordEvent(a,'Hack',3,'test') local cash=pa.Coins
check(City.ExpansionAction(a,{Op='ClaimStory'}) and pa.Coins==cash+storyReward,'real domain events complete story')
check(not City.ExpansionAction(a,{Op='ClaimStory'}) and pa.Coins==cash+storyReward,'story reward cannot replay')
City.ExpansionAction(a,{Op='ChooseContract',Id='Upload'}) Data.RecordEvent(a,'Upload',300,'test') cash=pa.Coins
check(City.ExpansionAction(a,{Op='ClaimChoice'}) and pa.Coins==cash+450,'choice contract exact reward')
check(not City.ExpansionAction(a,{Op='ClaimChoice'}),'choice reward cannot replay')
for i=1,100 do Data.RecordEvent(a,'Income',1,'base') end
check(#pa.EconomyHistory<=40,'bounded economy history')
local income=0 for _,entry in ipairs(pa.EconomyHistory) do if entry.Kind=='Income' then income+=1 check(entry.Amount==100,'income aggregated') end end
check(income==1,'income not per frame history')
Data.RecordEvent(a,'Spend',12,'purchase') Data.RecordEvent(a,'Spend',3,'purchase') Data.RecordEvent(a,'Loss',7,'combat')
local spending,loss
for _,entry in ipairs(pa.EconomyHistory) do if entry.Kind=='Spend' and entry.Detail=='purchase' then spending=entry.Amount elseif entry.Kind=='Loss' then loss=entry.Amount end end
check(spending==-15 and loss==-7,'expense and RAM loss history retain negative signs while aggregating')
pa.CapsulePity['1']=Config.Expansion.PityThreshold-1 pa.Coins=100000 pa.World=1
check(City.RollCapsule(a,1),'pity roll succeeds')
check(Config.GetDrone(pa.OwnedDrones[#pa.OwnedDrones].Id).Rarity=='Epic' and pa.CapsulePity['1']==0,'pity threshold guaranteed and reset atomically')
now+=2 pa.CapsulePity['1']=Config.Expansion.PityThreshold-1
random.NextNumber=function(_,lo,hi) return hi-.00001 end
check(City.RollCapsule(a,1),'natural high roll at pity boundary')
check(Config.GetDrone(pa.OwnedDrones[#pa.OwnedDrones].Id).Rarity=='Mythic','pity does not downgrade natural higher rarity')
random.NextNumber=function() return 0 end
now+=2 pa.Coins=0 pa.CapsulePity['1']=5 local count=#pa.OwnedDrones
check(not City.RollCapsule(a,1) and pa.CapsulePity['1']==5 and #pa.OwnedDrones==count,'failed roll changes no pity inventory or money')
pa.Coins=10000
for _,p in ipairs({a,b,c,d}) do check(City.ExpansionAction(p,{Op='JoinHeist'}),'crew join') end
check(not City.ExpansionAction(e,{Op='JoinHeist'}),'crew capacity four')
check(not City.ExpansionAction(a,{Op='StartHeist'}),'all must ready')
for _,p in ipairs({a,b,c,d}) do City.ExpansionAction(p,{Op='ReadyHeist'}) end
check(City.ExpansionAction(a,{Op='StartHeist'}),'four player heist starts')
check(not City.CanPerform(a,'Upload') and not City.CanPerform(a,'Attack') and City.CanPerform(a,'GetState'),'activity guards city paths')
check(not City.ExpansionAction(a,{Op='Favorite',Uid='first'}),'activity guards inventory operation')
check(a:GetAttribute('HTCActivityMode')=='Heist','mode replicated as presentation attribute')
local heistCash=pa.Coins
for _,p in ipairs({a,b,c,d}) do p.Character:PivotTo(CFrame.new(locations.Vault)) end
for i=1,12 do now+=2 City.ExpansionAction(({a,b,c,d})[(i-1)%4+1],{Op='HeistInteract'}) end
check(heist.Stage=='Extract','crew vault work advances server stage')
for _,p in ipairs({a,b,c,d}) do p.Character:PivotTo(CFrame.new(locations.Extract)) end
for i=1,12 do now+=2 City.ExpansionAction(({a,b,c,d})[(i-1)%4+1],{Op='HeistInteract'}) end
local expectedHeistPay=math.floor(1200*Config.Heist.CarrierLoot)
check(heist.Phase=='Idle' and pa.Coins==heistCash+expectedHeistPay and pa.Stats.Heists==1,'heist pays once with carrier loot bonus and exits modes')
check(not City.ExpansionAction(a,{Op='HeistInteract'}) and pa.Coins==heistCash+expectedHeistPay,'completed heist cannot replay reward')
for _,p in ipairs({a,b}) do City.ExpansionAction(p,{Op='JoinHeist'}) City.ExpansionAction(p,{Op='ReadyHeist'}) end
City.ExpansionAction(a,{Op='StartHeist'}) City.CleanupExpansion(b)
check(heist.Phase=='Idle' and a:GetAttribute('HTCActivityMode')=='City','departure cancels whole heist safely')
local oldReturns=deferred deferred={}
for _,p in ipairs({a,b}) do City.ExpansionAction(p,{Op='JoinHeist'}) City.ExpansionAction(p,{Op='ReadyHeist'}) end
City.ExpansionAction(a,{Op='StartHeist'})
for _,callback in ipairs(oldReturns) do callback() end
check(a:GetAttribute('HTCActivityMode')=='Heist' and b:GetAttribute('HTCActivityMode')=='Heist','old deferred returns never erase a new crew activity')
City.CleanupExpansion(b) deferred={}
check(City.ExpansionAction(a,{Op='QueueArena'}) and not arenaMatch,'one arena participant waits')
check(City.ExpansionAction(b,{Op='QueueArena'}) and arenaMatch,'second participant starts match')
check(a.Character.Children.Humanoid.WalkSpeed==18 and b.Character.Children.Humanoid.WalkSpeed==18,'arena movement equal despite profile upgrades')
check(not City.CanPerform(a,'Home') and not City.CanPerform(a,'RollCapsule'),'arena blocks city economy routes')
local arenaCash=pa.Coins local arenaRam=pa.Ram
for i=1,5 do
    now+=3 a.Character:PivotTo(CFrame.new(locations.SpawnA)) b.Character:PivotTo(CFrame.new(locations.SpawnB))
    check(City.ArenaAttack(a,b.UserId,false),'arena attack starts telegraph')
    local callback=delayed[#delayed].Fn now+=.5 callback()
end
check(arenaMatch==nil and pa.Coins==arenaCash+350 and pa.Stats.ArenaWins==1,'arena awards exact winner once')
check(pa.Ram==arenaRam and Data.Get(b).Ram==0,'arena never transfers ordinary RAM')
check(a:GetAttribute('HTCActivityMode')=='City','arena restores activity mode')
check(City.ExpansionAction(a,{Op='Dodge'}),'dodge activates')
check(not City.ExpansionAction(a,{Op='LeaveArena'}) and not City.ExpansionAction(a,{Op='LeaveHeist'}),'unjoined leave operations reject')
check(not City.ExpansionAction(a,{Op='Dodge'}),'dodge cooldown enforced')
City.ExpansionAction(a,{Op='JoinHeist'}) City.ExpansionAction(a,{Op='LeaveHeist'})
check(not City.ExpansionAction(a,{Op='Dodge'}),'joining and leaving a lobby cannot reset dodge cooldown')
now+=7 check(City.ExpansionAction(a,{Op='Dodge'}),'dodge cooldown expires')
a.Character:PivotTo(CFrame.new(locations.EscortStart))
check(City.ExpansionAction(a,{Op='JoinEscort'}),'courier starts at physical station')
for i=1,145 do now+=.25 if escort then a.Character:PivotTo(CFrame.new(escort.Model.Position)) end stepExpansion(.25,now) end
check(escort==nil and pa.Stats.Escorts==1,'escort requires proximity and completes route')
cityEvent={Kind='SignalRush',EndsAt=now+60,Progress=0,Target=3,Contributions={}}
Data.RecordEvent(a,'Hack',3,'event') cash=pa.Coins now+=1 stepExpansion(1,now)
check(pa.Coins==cash+250 and cityEvent.Kind=='Quiet','city event pays once for actual contribution')
now+=1 stepExpansion(1,now) check(pa.Coins==cash+250,'event reward cannot replay')
factionTotals={Offensive=10,Defensive=7} factionContributors={Offensive={[1]=true,[2]=true},Defensive={[3]=true}}
check(factionScores().Owner=='Defensive','faction contest normalizes contributor count')
cityEvent={Kind='Blackout',EndsAt=now+60,Progress=0,Target=6,Contributions={}}
City.RecordEvent(a,'Hack',1,'ATM')
check(cityEvent.Progress==0,'blackout excludes unrelated targets')
City.RecordEvent(a,'Hack',1,'PowerBox') City.RecordEvent(a,'Hack',1,'Tower')
check(cityEvent.Progress==2,'blackout progresses on power infrastructure')
cityEvent.Kind='FirewallSiege' cityEvent.Progress=0
City.RecordEvent(a,'Hack',1,'PowerBox') City.RecordEvent(a,'Hack',1,'Camera')
check(cityEvent.Progress==1,'siege uses its real target category')
cityEvent.Kind='NetworkRecovery' cityEvent.Progress=0
City.RecordEvent(a,'Upload',3,'terminal')
check(cityEvent.Progress==3,'network recovery uses actual upload amount')
local snapshot=City.ExpansionSnapshot(a) snapshot.Contracts.Progress=999 snapshot.DroneFavorites.fake=true
check(pa.Contracts.Progress~=999 and not pa.DroneFavorites.fake,'snapshot tables isolated from live profile')
local prefs=pa.Settings.TextScale Data.SetFaction(a,'Defensive',true)
check(Data.Get(a).Materials==0 and Data.Get(a).Stats.Heists==0 and Data.Get(a).Settings.TextScale==prefs,'hard reset erases expansion progress but retains preferences')
-- Actual production lease/save/load path against an in-memory DataStore boundary.
local record
services.RunService.IsStudio=function() return false end
services.DataStoreService.GetDataStore=function(_,name)
    check(name=="HackTheCity_Codex_v1",'expansion preserves production datastore namespace')
    return {UpdateAsync=function(_,key,transform) local changed=transform(record) if changed then record=changed end return changed end}
end
local persistent=loadDataModule() persistent.Init()
local account=makePlayer(99) persistent.Load(account)
check(persistent.Transact(account,'stage persistence',function(p)
    p.Rebirths=2 p.Specialization='Support' p.Materials=88 p.InsuranceCharges=1
    p.OwnedDrones={{Uid='persist-drone',Id='bit_bee'}} p.EquippedDrones={'persist-drone'}
    p.DroneFavorites={['persist-drone']=true} p.DroneLevels={['persist-drone']=3}
    p.DroneLoadouts={{'persist-drone'},{},{}} p.CapsulePity['1']=14
    p.Contracts={Story=3,Progress=1,Choice='Upload',ChoiceProgress=111,ChoiceCycle=4}
    p.Settings.LowDetail=false p.Settings.ReducedMotion=true p.Settings.TextScale=1.3
    p.Settings.HUDSide='Left' p.Settings.ColorPalette='Tritanopia' p.Settings.AmbientVolume=.1
    p.Decor.Owned.mint=true p.Decor.Selected.Theme='mint' p.Stats.Heists=3
    return true
end),'persistent progression transaction succeeds')
persistent.Release(account)
check(record and record.Session==nil and record.Profile.Version==3,'release stores schema3 and releases original lease')
local loaded=persistent.Load(account)
check(loaded.Specialization=='Support' and loaded.Materials==88 and loaded.InsuranceCharges==1,'specialist materials insurance survive real save/load code')
check(loaded.DroneLevels['persist-drone']==3 and loaded.DroneFavorites['persist-drone'] and loaded.DroneLoadouts[1][1]=='persist-drone','inventory metadata roundtrip')
check(loaded.CapsulePity['1']==14 and loaded.Contracts.Story==3 and loaded.Contracts.ChoiceCycle==4,'pity and claim progression survive reconnect')
check(loaded.Settings.LowDetail==false and loaded.Settings.ReducedMotion and loaded.Settings.TextScale==1.3 and loaded.Settings.HUDSide=='Left' and loaded.Settings.ColorPalette=='Tritanopia' and loaded.Settings.AmbientVolume==.1,'all accessibility preferences roundtrip with explicit false')
check(loaded.Decor.Selected.Theme=='mint' and loaded.Stats.Heists==3,'decor and activity stats roundtrip')
persistent.Release(account)
print('PASS expansion behavior: '..checks..' assertions')
