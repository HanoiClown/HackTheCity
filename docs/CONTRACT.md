# Hack the City — implementation contract

User specification is authoritative. All files and tools stay inside C:/Users/Hanoi_Clown/Desktop/HackTheCity_Codex. Never touch HackTheCity_Project. Nine source files only, 300–800+ substantive lines each, no TODOs or placeholder mechanics. Autonomous execution explicitly requested. English game UI, saturated cartoony city, entirely procedural parts, no uploaded assets.

## Placement and loading
ReplicatedStorage/1_GameConfig (ModuleScript), 2_ProceduralModels (ModuleScript).
ServerScriptService/3_WorldBuilder (Script), 4_DataAndFactionManager (ModuleScript), 5_TycoonEngine (ModuleScript), 6_CityHackingAndPvP (ModuleScript), 7_GameServer (Script).
StarterPlayer/StarterPlayerScripts/8_ClientUIAndQTE and 9_ClientVFXAndAnimations (LocalScripts).
Use require(service:WaitForChild("1_GameConfig")), matching names exactly. Modules expose dot-call functions (not colon). WorldBuilder runs independently and sets workspace.HackTheCity:SetAttribute("Ready",true) after generation. GameServer waits before initialization. It creates ReplicatedStorage/HTCRemotes before waiting. Client modules don't create gameplay objects on server.

## Config contract (root implements file 1)
Config.Version = 1; Config.StartingCoins = 150; Config.MaxEquippedDrones = 3; Config.SaveInterval = 60; Config.DataStoreName = "HackTheCity_Codex_v1".
Config.Factions.Offensive / Defensive = {Name,Color,Accent,Weapon,Description}.
Config.Floors = array of {Id,Name,RequiredRebirths,Multiplier}, thresholds 0,1,3,5 and multipliers 1,2,5,15.
Config.Internet = array {Id,Name,Cost,UploadRate,StepReduction,SpeedBonus} (Id numeric index 1..6).
Config.Gadgets = array {Id,Name,Cost,Multiplier,Kind,Color}.
Config.Backpacks = array {Id,Name,Cost,Capacity,Color}; Capacity in MB, base 64; last 100*1024*1024 MB.
Config.Drones = array {Id:string,Name,Rarity,Weight,IncomeBonus,DataBonus,SpeedBonus,Color,Kind}; 20 drones, five rarities.
Config.Rarities = map of rarity names -> {Color,Order}.
Config.Capsules = array {Id:number,Name,Cost,RequiredRebirths,WorldId,Weights:map rarity->weight}. All rolls use capsule rarity weights then uniform matching drones.
Config.Worlds = array {Id,Name,RequiredRebirths,Multiplier,Center:Vector3,Color,Accent,Size:number}.
Config.Objects = map {ATM,Camera,TrafficLight,PowerBox,Billboard,Shop,Cafe,Telecom,Tower,Bank} -> {Name,Reward,Steps,Cooldown,Color}; Reward MB before multipliers.
Config.TycoonButtons = array {Id:string,Name,Floor,Cost,Income,Kind,Prerequisite:string?,Position:Vector3}. Position local to floor; root supplies layout. Kinds Conveyor,Dropper,Upgrader,Server,Cooling,AICluster,QuantumCore,Satellite,OrbitalLaser,Supercomputer. Entries can have DropValue,Interval,UpgradeMultiplier. Each floor 10 entries.
Config.PvP = {StunDuration=2.5,Cooldown=8,Immunity=8,StealFraction=.35,Range=24}.
Config.QTE = {Keys={"E","Q","R","F","1","2","3","4"},TargetTime=1.65,MinHitTime=.12,MissPenalty=.15,MaxSessionTime=65,Range=20}.
Config.Rebirth = {BaseCost=15000,CostGrowth=3,IncomeBonus=.35}.
Config.FormatNumber(number), Config.FormatData(MB), Config.GetDrone(id), Config.GetTycoonButton(id), Config.GetWorld(id), Config.GetRebirthCost(rebirths), Config.GetDroneBonuses(profile) -> {Income,Data,Speed} (multipliers start at 1), Config.GetCapacity(profile), Config.GetFloorCount(rebirths), Config.GetQTESteps(profile,objectType), Config.GetUploadRate(profile), Config.GetDataMultiplier(profile).

## Profile/Data contract (root implements file 4)
Profile contains Version, Coins, Ram, Rebirths, Internet, Gadget, Backpack, Faction (nil initially), World (1), Purchases (map string->true), OwnedDrones (array {Uid,Id}), EquippedDrones (array Uid), LifetimeEarned, TotalHacks, SessionRevision. Numeric tiers start 1.
Data.Init({OnChanged=function(player),OnReset=function(player,oldFaction)}) stores callbacks.
Data.Load(player) yields with retries, returns profile or nil. In Studio unpublished mode use explicit session-only data without DataStore errors; report status. Live failure must not overwrite existing data. Session locking through UpdateAsync.
Data.Get(player) -> profile?; Data.Snapshot(player) -> deep copy?; Data.Touch(player) -> sync leaderstats/attributes and notify OnChanged. Call after direct profile edits.
Data.AddCoins(player,amount), Data.SpendCoins(player,cost)->bool; Data.AddRam(player,amount)->accepted number, Data.RemoveRam(player,amount)->removed number. Clamp finite numbers. Safe no-yield transaction helpers.
Data.SetFaction(player,faction,hardReset)->ok,message; initial free choice only if nil. Existing different faction requires hardReset=true; wipe ALL profile progress (start coins/tiers), callback OnReset. Old same faction returns no-op.
Data.Rebirth(player)->ok,message: spend required threshold by resetting Coins to StartingCoins, Ram/Purchases to zero, increment Rebirths; retain tiers/drones/faction; OnReset rebuild base. Floors unlock 0/1/3/5. This reset policy must be shown in UI.
Data.Save(player), Data.Release(player), Data.Shutdown(). SessionRevision invalidates active QTE upon reset.

## Models/world contract (agent world implements files 2,3)
Models.Create(kind:string,cf:CFrame,options:table?)->Model, with PrimaryPart, local origin aligned to cf. options include Color,Accent,Name,Text,Faction,Scale,Tier,Income,Kind. All parts anchored unless explicit cosmetic attachment. Support all Objects keys and Tycoon kind names, Capsule,Portal,Backpack,Gadget,Drone,Tree,Streetlight,UploadTerminal. Distinct 15–50+ part models per important object. Expose Models.CreateBackpack(tier,faction), Models.CreateGadget(tier,faction), Models.CreateDrone(droneId) returning unparented models at origin for client welding. They read Config as needed. Parts massless/no collision for wearable variants. SetDisplay(model,text,color) updates named Display TextLabels where found.
WorldBuilder creates workspace.HackTheCity containing Islands,Plots,Hackables,Portals,Capsules folders. Six plots ONLY in world 1 around downtown perimeter. Every plot Model named Plot1..Plot6 has Id:number, Origin:CFrame attributes and BasePoint (anchored part at ground center), Spawn (anchored noncolliding invisible part near entrance); optional decorations outside footprint. Plot free footprint 90x90, floor height 24, origin ground+0. No bases prebuilt (Tycoon owns base construction).
Hackables are Models with ObjectId unique string,ObjectType matching Config.Objects,WorldId:number,State="NEUTRAL",RequiredRebirths:number attrs. Model pivot/PrimaryPart suitable prompt access (NOT roof); no prompts required, City adds them. World includes many each type with traversable roads and sidewalks, spawn/plaza.
Portals Models attrs Destination:number,RequiredRebirths:number,WorldId:number; PrimaryPart accessible. Capsules Models attrs CapsuleId:number,WorldId:number. Server City binds prompts.
World spawn markers named WorldSpawn1..WorldSpawn3 directly under HackTheCity, anchored invisible parts. Workspace real SpawnLocation at downtown plaza for new characters; leave neutral and enabled.

## Tycoon contract (agent gameplay implements file 5)
Tycoon.Init(data,remotes), Tycoon.AssignPlot(player)->plot?; Tycoon.GetPlot(player)->Model?; Tycoon.Rebuild(player), Tycoon.Release(player).
Tycoon.Purchase(player,id)->ok,message checks ownership/prereq/floor/cost server-side, no yields during spend.
Tycoon.IsSafe(playerOrVector3)->bool checks ANY plot volume regardless owner to prevent attacks in bases; safe area height covers 4 floors.
Tycoon.Upload(player)->ok,message starts timed rate based deposit only within 14 studs upload platform. Cancel on distance/stun/reset/death. Public world2 rapid upload should use same safe validated method (optional Tycoon.UploadAt(player,part,multiplier)).
Tycoon.GetIncome(player)->number and Tycoon.TeleportHome(player)->ok,message. Physical conveyor uses finite lifetime anchored=false data cubes moved along belt by AssemblyLinearVelocity, server handles collector and one-shot upgrades, limit cubes, no client rewards. Passive income dt accrual per second, billboard, floors actual accessible stairs/ramps or owner lift prompts. Laser doors owner allowed only; safe zone forcefield visual. Upload terminal part named UploadTerminal under plot with accessible prompt.
Tycoon.Init starts loops and prompt handlers. State attributes on player: PlotId, InSafeZone (optional updater). Plot attributes OwnerUserId. Protect against reset mid-upload and cash generation leakage after Release.

## City contract (agent gameplay implements file 6)
City.Init(data,tycoon,remotes), City.Cleanup(player), City.BuyUpgrade(player,category,tier)->ok,message (category Internet/Gadget/Backpack; sequential next only), City.RollCapsule(player,capsuleId)->ok,message,result?, City.EquipBest(player), City.EquipDrone(player,uid), City.UnequipDrone(player,uid), City.Teleport(player,worldId), City.Attack(player,targetUserId)->ok,message, City.HandleQTE(player,payload).
Roll checks local capsule range <=18, faction, world lock, inventory <=200, charges coins, server random rarity. Add Uid via HttpService.GenerateGUID(false), result {Uid,Id,Name,Rarity}. Remotes.VFX FireAllClients("Capsule",{UserId,DroneId,CapsuleId}).
Begin QTE via ProximityPrompt. Server chooses session token/key/target position. It sends remotes.QTE:FireClient(player,{Type="Start",Session,Step,Key,X,Y,Duration,Progress,ObjectName}) then Type="Target" same fields, Type="Progress" fields Progress/Missed, Type="End" Success/Message. X/Y normalized .18.. .82, Progress 0..1. Server stores key, step, issued time; validates time, range, life, faction, revision, no safe zone requirement for hacking. Handles wrong key/miss -.15 progress and fires VFX "Miss". Sends next target after each result. Server timer handles misses, ignore duplicate/stale step. payload {Session,Step,Key}; timeout handled server, clients don't invent success. Completion rewards multiplied data+world, interception x1.5 only if opposite faction; point state HACKED/PROTECTED; cooldown. Cooldown global point lock, cancel/reset/leave release locks. Hacker state player attr Hacking (boolean).
Attack opponents only, distance, raycast LOS, alive, faction, both outside safe zones, attacker cooldown 8, target stun 2.5 and repeat immunity8. Steal min(floor(victim.Ram*.35),attacker free capacity); remove only amount actually transferred. Attr StunnedUntil via workspace:GetServerTimeNow(), server preserves movement and restores on expiry with respawn guards. VFX:FireAllClients("Attack",{Attacker=uid,Target=uid}); "Stun" {UserId,Duration}; "Hack" {UserId,Object=instance}; "HackEnd" {UserId}; "Capture" {UserId,Object=instance,Amount}; "Miss" {UserId}.

## Remotes/orchestrator (root implements file 7)
HTCRemotes folder contains Action RemoteFunction; State,QTE,QTEInput,VFX,Notify RemoteEvents. Notify FireClient(player,message,kind) with kind info/success/error.
Action OnServerInvoke(player,action,payload) return {Ok:boolean,Message:string,State:table?,Result:any?}. Whitelist and rate limit actions; don't let clients send amounts/rewards. Args:
GetState {} -> State; ChooseFaction {Faction}; SwitchFaction {Faction,Confirm="RESET"}; BuyUpgrade {Category,Tier}; BuyTycoon {Id}; Rebirth {}; EquipBest {}; EquipDrone {Uid}; UnequipDrone {Uid}; RollCapsule {Id}; Teleport {WorldId}; Home {}; Upload {}; Attack {TargetUserId}.
State snapshot profile plus Capacity,Income,PlotId,FloorCount,RebirthCost,SaveStatus,DataMultiplier,UploadRate,DroneBonuses,ServerTime. Replicated attributes Faction,Rebirths,Ram,Capacity,Internet,Gadget,Backpack,World,EquippedDroneIds (comma-separated IDs),DataReady. Broadcast complete State(playerState) on Data.Touch throttled ~.1s. Server sets init snapshot after load and handles join race for clients GetState. Character spawn wait for HRP, faction outfit and base teleport on configured existing plot; no permanent SpawnLocation team binding.

## Client/UI (agent client implements files 8,9)
English game content; premium bold cartoon HUD dark navy with cyan/lime, faction color, crisp shapes, rounded cards, strokes, gradients, responsive UIScale/safe inset and modal scrolling mobile portrait. Original atmospheric title/faction selection, HUD cash/rebirth/world/RAM, visible Home/Upload/Attack and menu tabs. Shops Internet/Gadgets/Backpacks next-tier affordability; inventory render IDs/rarities and equip toggles; gacha menu rolls only near pad; world portals locks; rebirth explanation; SwitchFaction warning confirmation typed RESET or explicit second danger confirm with payload Confirm="RESET". Handle nil loading state; errors Notify; requests pcall/debounce. Don't poll state per frame.
QTE updates keyed Session+Step; pressing listed Keyboard keys sends QTEInput with active Key or wrong key; touch target Activated sends correct key. Display shrinking timer ring/arc progress, keyboard hint vs touch, progress; hide on End/death. Attack button and MouseButton1 outside processed input picks nearest opposing visible player under mouse/range or nearest; client only selects TargetUserId, server validates.
VFX cosmetics on every character read attributes and IDs. Motor6D transforms for R6/R15 discovered names robustly, restore original C0/Transform on end, don't overwrite root physics. Backpack and Gadget parts welded relative to HRP/hand for local cosmetic models (anchor false, collisions false), update tier and respawn. Drones fly behind shoulders via per-frame pivot only visible within distance; models cached/rebuilt on attr changes, up to3. Hacking hologram keyboard, shoulders typing, Beam attack arc, stun stars/kneel/jitter, capture particles/beam. Navigation Beam from local player attachment to own plot UploadTerminal when full, clean on state change/death. No external asset dependencies. No server animations or rewards in client.

## Verification plan
Root builds deterministic XML via Python stdlib ElementTree, stable service hierarchy, escaped Luau, Lighting effects, Workspace settings, no Source truncation. Validate nine files and XML roundtrip, compile each using official Luau CLI if obtainable. Runtime exercise Roblox Studio F5, inspect Output/log and visual screen, fix runtime issues then rebuild/reopen. Meaningful tests: Config floor thresholds/MB formatting/bonus composition; saved profile sanitization/reset; QTE stale step/time/range; PvP safe/capacity; purchase floor/prereq checks. Studio diagnostics may be an optional separate test place or injected via Studio command, never game admin backdoor. Unpublished Studio saves explicitly session-only, production requires published experience DataStore service. Keep diagnostics evidence and reproducible build command.

## Full Release v3.0 contract additions
- `Config.Version = 3`, `Config.BuildId = "full-release-v3.0-20261208"`, `Config.LegacyDataStoreNames = {"HackTheCity_Codex_PrivateTest_20261016_B"}`.
- 24 drones (including 4 fusion-only `Apex` drones with `Weight = 0`), `Config.Skills`, `Config.DroneTraits`, `Config.Overclock`, `Config.GetMarket`, `Config.GetUploadPayout`, `Config.Territory`, `Config.DailyQuestPool`, `Config.LoginRewards`, `Config.Achievements`, `Config.VendorDeals`, `Config.GetBounty`, and Heist 2.0 roles/difficulties.
- `ReplicatedStorage.HTCMapRegistry` replicates unstreamed map entries across all 3 worlds plus dynamic courier and event records.
- Per-district faction control sets `ContestOwner_1`, `ContestOwner_2`, and `ContestOwner_3` on `workspace.HackTheCity` and grants `+15%` data/upload rewards to the controlling faction in that district.
- `HTCRemotes.Action` adds `Skill {Slot}` and extends `Expansion` with `Fuse`, `ClaimDaily`, `ClaimStreak`, `SelectTitle`, `VendorBuy`, `Overclock`, `ReorderSkills`, `HeistDifficulty`, and `HeistConsole`.
- `Data.MigrateProfile` performs idempotent forward migration from v1/v2 to v3 without losing currency, rebirths, drones, settings, or monetization entitlements.

