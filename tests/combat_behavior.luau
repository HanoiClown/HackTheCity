-- Deterministic boundary fixtures; the runner inserts actual production functions.
-- Scope: policy and state transitions. Roblox physics, replication and geometric
-- raycasts are boundaries supplied by fixtures, not simulated engine behavior.
local Vector3 = {}
local vectorMeta = {}
function Vector3.new(x, y, z)
    return setmetatable({X=x, Y=y, Z=z}, vectorMeta)
end
vectorMeta.__add = function(a,b) return Vector3.new(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
vectorMeta.__sub = function(a,b) return Vector3.new(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
vectorMeta.__mul = function(a,b) return Vector3.new(a.X*b,a.Y*b,a.Z*b) end
vectorMeta.__index = function(v,key)
    if key == "Magnitude" then return math.sqrt(v.X*v.X+v.Y*v.Y+v.Z*v.Z) end
end
Vector3.zero = Vector3.new(0,0,0)
local Color3 = {fromRGB=function(r,g,b) return {R=r/255,G=g/255,B=b/255} end}
local Enum = {RaycastFilterType={Exclude="Exclude"}}
local RaycastParams = {new=function() return {} end}
local now, rayHit, lastRay = 100, nil, nil
local workspace = {}
function workspace:GetServerTimeNow() return now end
function workspace:Raycast(origin,direction,parameters)
    lastRay = {Origin=origin,Direction=direction,Parameters=parameters}
    return rayHit
end
local Players, byId, profiles, safe = {}, {}, {}, {}
function Players:GetPlayerByUserId(id) return byId[id] end
local City, Data, Tycoon = {}, {}, {}
Data.Get = function(player) return profiles[player] end
Data.Touch = function(player) player.Touches = (player.Touches or 0) + 1 end
Data.RecordEvent = function() end
Tycoon.IsSafe = function(player) return safe[player] == true end
local events = {}
local function remote(name)
    return {
        FireAllClients=function(_,kind,payload)
            table.insert(events,{Remote=name,Kind=kind,Payload=payload})
        end,
        FireClient=function(_,player,kind,payload)
            table.insert(events,{Remote=name,Player=player,Kind=kind,Payload=payload})
        end,
    }
end
local Remotes = {Notify=remote("Notify"),VFX=remote("VFX"),QTE=remote("QTE")}
local sessions, stuns, attackCooldowns, attackAttempts, stunImmunity = {}, {}, {}, {}, {}
local activities,pendingAttacks,dodgeUntil={},{},{}
local delayed={}
local task={delay=function(seconds,callback) table.insert(delayed,{Delay=seconds,Callback=callback}) end}
local refreshed = {}
local function refreshPoint(point,time) refreshed[point] = time end

-- INSERT_PRODUCTION_SOURCE_HERE

local checks, scenarios = 0, 0
local function check(value,message)
    assert(value,message)
    checks += 1
end
local function close(actual,expected,message)
    check(math.abs(actual-expected) < 1e-8,message)
end
local function object(attributes)
    local item = {Parent=true,Attributes=attributes or {}}
    function item:GetAttribute(key) return self.Attributes[key] end
    function item:SetAttribute(key,value) self.Attributes[key] = value end
    return item
end
local function character(x)
    local char = object()
    char.Root = {Position=Vector3.new(x,0,0),CFrame={LookVector=Vector3.new(1,0,0)},
        AssemblyLinearVelocity=Vector3.new(3,2,1)}
    char.Humanoid = {Parent=char,Health=100,WalkSpeed=22,JumpPower=57,JumpHeight=8.5,
        AutoRotate=true,Jump=true}
    function char:FindFirstChild(name) return name == "HumanoidRootPart" and self.Root or nil end
    function char:FindFirstChildOfClass(name) return name == "Humanoid" and self.Humanoid or nil end
    return char
end
local function makePlayer(id,faction,x,ram,backpack)
    local player = object()
    player.UserId,player.Parent,player.Character = id,Players,character(x)
    byId[id] = player
    profiles[player] = {Faction=faction,World=1,Ram=ram or 0,Backpack=backpack or 2}
    return player
end
local function connect(player)
    local point = {Model=object({LockedByUserId=player.UserId}),LockedBy=player}
    local session = {Token="qte-"..player.UserId,Point=point}
    sessions[player] = session
    player:SetAttribute("Hacking",true)
    return point,session
end
local function fixture()
    scenarios += 1
    now,rayHit,lastRay = 100,nil,nil
    byId,profiles,safe,events,refreshed = {},{},{},{},{}
    sessions,stuns,attackCooldowns,attackAttempts,stunImmunity = {},{},{},{},{}
    activities,pendingAttacks,dodgeUntil,delayed={},{},{},{}
    local attacker = makePlayer(1,"Offensive",0,0,2)
    local victim = makePlayer(2,"Defensive",12,100,2)
    return attacker,victim
end
local function blocked(label,setup,reason)
    local a,b = fixture()
    local pointA,sessionA = connect(a)
    local pointB,sessionB = connect(b)
    setup(a,b)
    local aRam,bRam = profiles[a].Ram,profiles[b].Ram
    local ok,message = City.Attack(a,b.UserId)
    check(not ok,label..": rejected")
    check(string.find(message,reason,1,true) ~= nil,label..": correct rejection")
    close(profiles[a].Ram,aRam,label..": attacker RAM unchanged")
    close(profiles[b].Ram,bRam,label..": victim RAM unchanged")
    check(stuns[b] == nil and attackCooldowns[a] == nil,label..": no successful-hit state")
    check(sessions[a] == sessionA and sessions[b] == sessionB,label..": QTEs survive rejected shot")
    check(pointA.LockedBy == a and pointB.LockedBy == b,label..": point locks survive rejected shot")
    check(#events == 0,label..": no success effects or notifications")
end
blocked("attacker safe",function(a) safe[a]=true end,"Safe zones")
blocked("victim safe",function(_,b) safe[b]=true end,"Safe zones")
blocked("same faction",function(_,b) profiles[b].Faction="Offensive" end,"opposing faction")
blocked("different world",function(_,b) profiles[b].World=2 end,"unavailable")
blocked("out of range",function(_,b) b.Character.Root.Position=Vector3.new(24.01,0,0) end,"Move closer")
blocked("cover",function() rayHit={Instance={IsDescendantOf=function() return false end}} end,"behind cover")
blocked("dead victim",function(_,b) b.Character.Humanoid.Health=0 end,"unavailable")
blocked("dead attacker",function(a) a.Character.Humanoid.Health=0 end,"respawn")
blocked("stunned attacker",function(a) a:SetAttribute("StunnedUntil",102) end,"while stunned")

-- Real attack, real RAM transactions, actual QTE cleanup, with a victim ray hit.
do
    local a,b = fixture()
    local pa = connect(a)
    local pb = connect(b)
    b.Character.Root.Position=Vector3.new(24,0,0)
    rayHit={Instance={IsDescendantOf=function(_,candidate) return candidate == b.Character end}}
    local before = profiles[a].Ram+profiles[b].Ram
    check(City.Attack(a,b.UserId),"inclusive 24-stud range and target ray hit accepted")
    close(profiles[a].Ram,35,"steals exactly 35 percent")
    close(profiles[b].Ram,65,"victim loses exactly accepted RAM")
    close(profiles[a].Ram+profiles[b].Ram,before,"RAM conserved")
    check(lastRay.Parameters.FilterDescendantsInstances[1] == a.Character,"LOS excludes attacker character")
    check(lastRay.Parameters.FilterType == Enum.RaycastFilterType.Exclude,"LOS exclusion mode")
    check(sessions[a] == nil and sessions[b] == nil,"hit cancels both QTE sessions")
    check(pa.LockedBy == nil and pb.LockedBy == nil,"hit releases both point locks")
    check(pa.Model:GetAttribute("LockedByUserId") == nil and pb.Model:GetAttribute("LockedByUserId") == nil,"replicated locks removed")
    check(a:GetAttribute("Hacking") == false and b:GetAttribute("Hacking") == false,"both hacking flags cleared")
    check(refreshed[pa] == now and refreshed[pb] == now,"both point prompt states refreshed")
    local ended,attackEffects,stunEffects = 0,0,0
    for _,event in ipairs(events) do
        if event.Remote == "QTE" and event.Kind.Type == "End" then ended += 1 end
        if event.Remote == "VFX" and event.Kind == "Attack" then attackEffects += 1 end
        if event.Remote == "VFX" and event.Kind == "Stun" then stunEffects += 1 end
    end
    check(ended == 2 and attackEffects == 1 and stunEffects == 1,"one hit dispatches both QTE ends and single effects")
    close(a:GetAttribute("AttackReadyAt"),108,"attacker cooldown is 8 seconds")
    close(b:GetAttribute("StunImmuneUntil"),108,"victim repeat immunity is 8 seconds")
    close(a:GetAttribute("CombatUntil"),108,"attacker travel lock")
    close(b:GetAttribute("CombatUntil"),108,"victim travel lock")
    close(b:GetAttribute("StunnedUntil"),102.5,"stun lasts 2.5 seconds")
    local h=b.Character.Humanoid
    check(h.WalkSpeed == 0 and h.JumpPower == 0 and h.JumpHeight == 0 and not h.AutoRotate and not h.Jump,"stun disables movement")
    close(b.Character.Root.AssemblyLinearVelocity.Magnitude,0,"stun clears existing velocity")
    now=102.499
    h.WalkSpeed,h.JumpPower,h.JumpHeight = 88,99,77
    stepStuns(now)
    check(stuns[b] ~= nil and h.WalkSpeed == 0 and h.JumpPower == 0 and h.JumpHeight == 0,"stun maintained immediately before expiry")
    now=102.5
    stepStuns(now)
    check(stuns[b] == nil and b:GetAttribute("StunnedUntil") == 0,"stun clears exactly at expiry")
    check(h.WalkSpeed == 22 and h.JumpPower == 57 and h.JumpHeight == 8.5 and h.AutoRotate,"original movement restored")
end

for _,case in ipairs({
    {Name="capacity limited",Attacker=60,Victim=100,Backpack=1,Expected=4},
    {Name="full backpack",Attacker=64,Victim=100,Backpack=1,Expected=0},
    {Name="fraction floors",Attacker=0,Victim=99,Backpack=2,Expected=34},
    {Name="empty victim",Attacker=0,Victim=0,Backpack=2,Expected=0},
}) do
    local a,b=fixture()
    profiles[a].Ram,profiles[a].Backpack,profiles[b].Ram=case.Attacker,case.Backpack,case.Victim
    local before=profiles[a].Ram+profiles[b].Ram
    check(City.Attack(a,b.UserId),case.Name..": still stuns")
    close(profiles[a].Ram,case.Attacker+case.Expected,case.Name..": accepted amount")
    close(profiles[b].Ram,case.Victim-case.Expected,case.Name..": deducted amount")
    close(profiles[a].Ram+profiles[b].Ram,before,case.Name..": conservation")
    check(stuns[b] ~= nil,case.Name..": stun active")
end

-- Distinct targets isolate attacker cooldown from victim immunity.
do
    local a,b=fixture()
    local c=makePlayer(3,"Defensive",10,100,2)
    check(City.Attack(a,b.UserId),"initial cooldown hit")
    now=107.5
    local ok,message=City.Attack(a,c.UserId)
    check(not ok and string.find(message,"cooling down",1,true) ~= nil,"cannot change targets to bypass cooldown")
    close(profiles[c].Ram,100,"cooldown rejection transfers nothing")
    now=108
    stepStuns(now)
    check(City.Attack(a,c.UserId),"weapon usable exactly 8 seconds later")
end
-- Distinct attackers isolate victim immunity from attacker cooldown.
do
    local a,b=fixture()
    local c=makePlayer(3,"Offensive",10,0,2)
    check(City.Attack(a,b.UserId),"initial immunity hit")
    now=107.5
    stepStuns(now)
    local ok,message=City.Attack(c,b.UserId)
    check(not ok and string.find(message,"immune",1,true) ~= nil,"other attacker cannot bypass repeat immunity")
    close(profiles[b].Ram,65,"immune target RAM unchanged")
    now=108
    check(City.Attack(c,b.UserId),"victim hittable exactly 8 seconds later")
end
-- Old stun restoration must not overwrite a newly spawned character.
do
    local a,b=fixture()
    check(City.Attack(a,b.UserId),"respawn guard initial hit")
    local oldHumanoid=b.Character.Humanoid
    b.Character=character(12)
    b.Character.Humanoid.WalkSpeed=29
    now=101
    stepStuns(now)
    check(stuns[b] == nil,"character replacement clears stun record")
    close(b.Character.Humanoid.WalkSpeed,29,"new character movement untouched")
    close(oldHumanoid.WalkSpeed,0,"old character is not restored after replacement")
end
-- Invalid remote identifiers cannot affect gameplay state.
for _,invalid in ipairs({0/0,math.huge,1.5,1,"2"}) do
    local a,b=fixture()
    check(not City.Attack(a,invalid),"invalid/self target rejected")
    close(profiles[b].Ram,100,"invalid request leaves target unchanged")
end
print("PASS combat behavior: "..checks.." assertions across "..scenarios.." deterministic scenarios")
