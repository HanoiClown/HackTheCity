-- Temporary Studio SERVER Script; requires two actual Players and their real clients.
-- Inject disabled LocalScript child CombatDriver from the embedded source before running.
-- Never include this diagnostic script, its client, or its control remote in the game build.
--[====[MULTIPLAYER_LOCAL_SOURCE
assert(game:GetService("RunService"):IsStudio(), "Studio combat diagnostics only")
assert(game:GetService("RunService"):IsClient(), "Actual client required")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local player = Players.LocalPlayer
local folder = ReplicatedStorage:WaitForChild(script:GetAttribute("ControlFolder"), 20)
assert(folder, "Multiplayer diagnostic control did not replicate")
local control = folder:WaitForChild("Control")
local remotes = ReplicatedStorage:WaitForChild("HTCRemotes")
local connections = {}
local controls
local lastState
local stateCount = 0
local effectCounts = {Attack=0, Stun=0, AttackTelegraph=0, Dodge=0}
local lastAttack
local lastStun
local lastTelegraph
local lastDodge
local stopping = false
pcall(function()
    controls = require(player.PlayerScripts:WaitForChild("PlayerModule", 10)):GetControls()
    controls:Disable()
end)
local function stop()
    stopping = true
    local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
    if humanoid then humanoid:Move(Vector3.zero, false) end
    if controls then controls:Enable() end
    for _, connection in ipairs(connections) do connection:Disconnect() end
end
connections[#connections + 1] = remotes.State.OnClientEvent:Connect(function(state)
    lastState = state
    stateCount += 1
end)
connections[#connections + 1] = remotes.VFX.OnClientEvent:Connect(function(kind, payload)
    if kind == "Attack" then
        effectCounts.Attack += 1
        lastAttack = payload
    elseif kind == "Stun" then
        effectCounts.Stun += 1
        lastStun = payload
    elseif kind == "AttackTelegraph" then
        effectCounts.AttackTelegraph += 1
        lastTelegraph = payload
    elseif kind == "Dodge" then
        effectCounts.Dodge += 1
        lastDodge = payload
    end
end)
local function snapshot()
    local characters = {}
    for _, other in ipairs(Players:GetPlayers()) do
        local character = other.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        characters[tostring(other.UserId)] = {
            UserId=other.UserId,
            Faction=other:GetAttribute("Faction"),
            Ram=other:GetAttribute("Ram"),
            Capacity=other:GetAttribute("Capacity"),
            StunnedUntil=other:GetAttribute("StunnedUntil"),
            StunImmuneUntil=other:GetAttribute("StunImmuneUntil"),
            AttackReadyAt=other:GetAttribute("AttackReadyAt"),
            WalkSpeed=humanoid and humanoid.WalkSpeed,
            Position=root and root.Position,
        }
    end
    return {
        Characters=characters,
        StateCount=stateCount,
        StateRam=lastState and lastState.Ram,
        StateCapacity=lastState and lastState.Capacity,
        AttackCount=effectCounts.Attack,
        StunCount=effectCounts.Stun,
        LastAttack=lastAttack,
        LastStun=lastStun,
        TelegraphCount=effectCounts.AttackTelegraph,
        DodgeCount=effectCounts.Dodge,
        LastTelegraph=lastTelegraph,
        LastDodge=lastDodge,
        ServerTime=workspace:GetServerTimeNow(),
    }
end
connections[#connections + 1] = control.OnClientEvent:Connect(function(command)
    if type(command) ~= "table" then return end
    if command.Type == "Stop" then stop() return end
    task.spawn(function()
        local ok, result = pcall(function()
            if command.Type == "Attack" then
                return remotes.Action:InvokeServer("Attack", {TargetUserId=command.TargetUserId})
            elseif command.Type == "Dodge" then
                return remotes.Action:InvokeServer("Expansion", {Op="Dodge"})
            elseif command.Type == "Snapshot" then
                return snapshot()
            elseif command.Type == "Move" then
                local character = player.Character
                local humanoid = character and character:FindFirstChildOfClass("Humanoid")
                local root = character and character:FindFirstChild("HumanoidRootPart")
                assert(root and humanoid, "Movement probe requires a live character")
                local before = root.Position
                local started = workspace:GetServerTimeNow()
                local deadline = os.clock() + math.clamp(command.Duration or 0.3, 0.1, 0.5)
                repeat
                    humanoid:Move(command.Direction, false)
                    RunService.Heartbeat:Wait()
                until stopping or os.clock() >= deadline
                humanoid:Move(Vector3.zero, false)
                return {Before=before, After=root.Position, WalkSpeed=humanoid.WalkSpeed, Started=started, Ended=workspace:GetServerTimeNow()}
            end
            error("Unknown diagnostic command")
        end)
        control:FireServer({Type="Result", RequestId=command.RequestId, Ok=ok, Result=ok and result or nil, Error=not ok and tostring(result) or nil})
    end)
end)
script.Destroying:Connect(stop)
control:FireServer({Type="Ready", UserId=player.UserId})
MULTIPLAYER_LOCAL_SOURCE]====]

local RunService = game:GetService("RunService")
assert(RunService:IsStudio() and RunService:IsServer(), "Temporary Studio SERVER diagnostics only")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local HttpService = game:GetService("HttpService")
local D = require(ServerScriptService["4_DataAndFactionManager"])
local T = require(ServerScriptService["5_TycoonEngine"])
local C = require(ServerScriptService["6_CityHackingAndPvP"])
local cfg = require(ReplicatedStorage["1_GameConfig"])
local world = workspace:WaitForChild("HackTheCity")
local checks = 0
local requests = {}
local ready = {}
local drivers = {}
local controlFolder
local control
local controlConnection
local fixtureFolder
local pair = {}
local attacker
local victim
local arena
local axis
local requestCounter = 0

local function log(message)
    print("[HTC MULTI TEST] " .. message)
end

local function check(value, message)
    checks += 1
    assert(value, "[HTC MULTI TEST] " .. tostring(message))
end

local function waitUntil(predicate, seconds, message)
    local deadline = os.clock() + seconds
    repeat
        if predicate() then return end
        task.wait(0.05)
    until os.clock() >= deadline
    check(false, message .. " (timeout " .. seconds .. "s)")
end

local function waitServerTime(timestamp)
    waitUntil(function() return workspace:GetServerTimeNow() >= timestamp end, math.max(1, timestamp - workspace:GetServerTimeNow() + 2), "Server timestamp reached")
end

local function characterParts(player)
    local character = player.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    check(character and root and humanoid and humanoid.Health > 0, "Actual live character for " .. player.Name)
    return character, root, humanoid
end

local function horizontalDistance(a, b)
    local difference = a - b
    return Vector3.new(difference.X, 0, difference.Z).Magnitude
end

local function setFreshFaction(player, faction)
    local profile = D.Get(player)
    if profile.Faction == faction then
        check(D.SetFaction(player, faction == "Offensive" and "Defensive" or "Offensive", true), "Prepare genuine faction reset")
    end
    local ok, message = D.SetFaction(player, faction, profile.Faction ~= nil)
    check(ok, message)
end

local function rpc(player, kind, values)
    requestCounter += 1
    local id = requestCounter
    local request = {Player=player, Done=false}
    requests[id] = request
    local command = values or {}
    command.Type = kind
    command.RequestId = id
    control:FireClient(player, command)
    waitUntil(function() return request.Done end, 12, "Real client " .. player.Name .. " answered " .. kind)
    requests[id] = nil
    check(request.Ok, request.Error or "Client request completed")
    return request.Result
end

local function attack(target)
    -- Keep diagnostic attempts under the production Action rate limiter.
    task.wait(0.42)
    local response = rpc(attacker, "Attack", {TargetUserId=target and target.UserId or victim.UserId})
    check(type(response) == "table" and type(response.Ok) == "boolean", "Production Action returned a structured combat response")
    return response
end

local function pivot(player, position, facing)
    local character, root = characterParts(player)
    root.AssemblyLinearVelocity = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero
    local target = Vector3.new(facing.X, position.Y, facing.Z)
    character:PivotTo(CFrame.lookAt(position, target))
end

local function positionPair(a, b)
    pivot(attacker, a, b)
    pivot(victim, b, a)
    task.wait(0.35)
end

local function raycastParameters()
    local exclusions = {}
    for _, player in ipairs(Players:GetPlayers()) do
        if player.Character then table.insert(exclusions, player.Character) end
    end
    local parameters = RaycastParams.new()
    parameters.FilterType = Enum.RaycastFilterType.Exclude
    parameters.FilterDescendantsInstances = exclusions
    parameters.IgnoreWater = true
    return parameters
end

local function findArena()
    local center = cfg.Worlds[1].Center
    local candidates = {
        {Vector3.new(0, 0, -95), Vector3.zAxis},
        {Vector3.new(0, 0, 95), Vector3.zAxis},
        {Vector3.new(95, 0, 0), Vector3.xAxis},
        {Vector3.new(-95, 0, 0), Vector3.xAxis},
        {Vector3.new(-155, 0, -80), Vector3.zAxis},
        {Vector3.new(155, 0, 80), Vector3.zAxis},
        {Vector3.new(80, 0, -155), Vector3.xAxis},
        {Vector3.new(-80, 0, 155), Vector3.xAxis},
    }
    local parameters = raycastParameters()
    for _, candidate in ipairs(candidates) do
        local point = center + candidate[1]
        local direction = candidate[2]
        local left = workspace:Raycast(point - direction * 6 + Vector3.new(0, 20, 0), Vector3.new(0, -30, 0), parameters)
        local right = workspace:Raycast(point + direction * 6 + Vector3.new(0, 20, 0), Vector3.new(0, -30, 0), parameters)
        if left and right and left.Normal.Y > 0.9 and right.Normal.Y > 0.9
            and left.Position.Y < center.Y + 2 and right.Position.Y < center.Y + 2 then
            local a = left.Position + Vector3.new(0, 3.5, 0)
            local b = right.Position + Vector3.new(0, 3.5, 0)
            local obstruction = workspace:Raycast(a + Vector3.new(0, 1, 0), b - a, parameters)
            if not obstruction and not T.IsSafe(a) and not T.IsSafe(b) then
                arena = (a + b) / 2
                axis = direction
                log("Clear real downtown road selected at " .. tostring(arena))
                return
            end
        end
    end
    error("No clear road arena found; do not alter production raycasts to force this test")
end

local function prepare(attackerRam, victimRam, backpack)
    for _, player in ipairs(pair) do
        C.Cleanup(player)
        local profile = D.Get(player)
        profile.World = 1
        profile.Backpack = player == attacker and (backpack or 3) or 3
        profile.Internet = 1
        profile.Gadget = 1
        profile.OwnedDrones = {}
        profile.EquippedDrones = {}
        profile.InsuranceCharges = 0
        profile.Ram = player == attacker and attackerRam or victimRam
        D.Touch(player)
    end
    positionPair(arena - axis * 6, arena + axis * 6)
    check(not T.IsSafe(attacker) and not T.IsSafe(victim), "Both real characters stand outside all bases")
end

local function assertRejected(response, word, aBefore, vBefore, context)
    check(response.Ok == false, context .. " was rejected")
    check(string.find(string.lower(response.Message or ""), string.lower(word), 1, true) ~= nil, context .. " reached its intended validation: " .. tostring(response.Message))
    check(D.Get(attacker).Ram == aBefore and D.Get(victim).Ram == vBefore, context .. " changed no RAM")
    log(context .. " rejected: " .. response.Message)
end

local function observeReplication(expectedAttackerRam, expectedVictimRam, expectStun)
    task.wait(0.22)
    for _, observer in ipairs(pair) do
        local snapshot = rpc(observer, "Snapshot")
        local seenA = snapshot.Characters[tostring(attacker.UserId)]
        local seenV = snapshot.Characters[tostring(victim.UserId)]
        check(seenA and seenV, observer.Name .. " replicated both actual player identities")
        check(seenA.Ram == expectedAttackerRam and seenV.Ram == expectedVictimRam, observer.Name .. " sees conserved RAM attributes")
        check(seenA.Faction == "Offensive" and seenV.Faction == "Defensive", observer.Name .. " sees opposing faction attributes")
        check(snapshot.StateCount > 0 and snapshot.StateRam == (observer == attacker and expectedAttackerRam or expectedVictimRam), observer.Name .. " received its own correct State remote")
        check(snapshot.AttackCount >= 1 and snapshot.StunCount >= 1, observer.Name .. " observed both Attack and Stun VFX packets")
        check(snapshot.LastAttack.Attacker == attacker.UserId and snapshot.LastAttack.Target == victim.UserId, observer.Name .. " received correct Attack VFX identities")
        check(snapshot.LastStun.UserId == victim.UserId and snapshot.LastStun.Duration == 2.5, observer.Name .. " received exact Stun VFX duration")
        check(snapshot.TelegraphCount >= 1 and snapshot.LastTelegraph.Attacker == attacker.UserId and snapshot.LastTelegraph.Target == victim.UserId, observer.Name .. " received the real attack warning identities")
        check(snapshot.LastTelegraph.Duration == cfg.Expansion.Telegraph, observer.Name .. " received the configured telegraph duration")
        if expectStun then
            check(seenV.StunnedUntil > snapshot.ServerTime and seenV.WalkSpeed == 0, observer.Name .. " sees an active immobilizing stun")
        end
    end
    log("Both clients observed correct RAM/faction attributes, State updates, Attack VFX and Stun VFX")
end

local function successfulTransfer(expectedTransfer)
    local beforeA = D.Get(attacker).Ram
    local beforeV = D.Get(victim).Ram
    local beforeCooldown = attacker:GetAttribute("AttackReadyAt") or 0
    local response = attack()
    check(response.Ok, response.Message)
    check(string.find(string.lower(response.Message or ""), "charging", 1, true) ~= nil, "Initial real remote acknowledges the telegraph, not an immediate hit")
    check(response.State and response.State.Ram == beforeA, "Charging response snapshot grants no early RAM")
    waitUntil(function()
        return (attacker:GetAttribute("AttackReadyAt") or 0) > beforeCooldown
            and (victim:GetAttribute("StunnedUntil") or 0) > workspace:GetServerTimeNow()
    end, cfg.Expansion.Telegraph + 3, "Scheduled city hit resolves and applies stun")
    check(D.Get(attacker).Ram == beforeA + expectedTransfer, "Attacker received the exact server-authorized amount")
    check(D.Get(victim).Ram == beforeV - expectedTransfer, "Victim lost only the accepted amount")
    check(D.Get(attacker).Ram + D.Get(victim).Ram == beforeA + beforeV, "Total unbanked RAM conserved")
    return response
end

local function makeBarrier()
    local barrier = Instance.new("Part")
    barrier.Name = "TemporaryLineOfSightBarrier"
    barrier.Size = Vector3.new(12, 12, 1)
    barrier.CFrame = CFrame.lookAt(arena + Vector3.new(0, 2, 0), arena + axis + Vector3.new(0, 2, 0))
    barrier.Anchored = true
    barrier.Color = Color3.fromRGB(255, 210, 80)
    barrier.Parent = fixtureFolder
    return barrier
end

local function runTelegraphCases()
    prepare(0, 1000, 3)
    local before = {}
    for _, observer in ipairs(pair) do before[observer] = rpc(observer, "Snapshot") end
    local response = attack()
    check(response.Ok and response.State.Ram == 0, "City dodge scenario starts with an unawarded telegraph")
    local dodged = rpc(victim, "Dodge")
    check(dodged.Ok, "Actual target client activates server dodge during telegraph: " .. tostring(dodged.Message))
    waitUntil(function() return (attacker:GetAttribute("AttackReadyAt") or 0) > workspace:GetServerTimeNow() end,
        cfg.Expansion.Telegraph + 3, "Dodged attack consumes its normal city cooldown")
    check(D.Get(attacker).Ram == 0 and D.Get(victim).Ram == 1000, "Real dodge conserves all RAM")
    check((victim:GetAttribute("StunnedUntil") or 0) == 0 and (victim:GetAttribute("StunImmuneUntil") or 0) == 0, "Dodge applies neither stun nor victim immunity")
    local repeatDodge = rpc(victim, "Dodge")
    check(not repeatDodge.Ok and string.find(string.lower(repeatDodge.Message or ""), "cooling", 1, true), "Dodge cannot be repeated during its six-second cooldown")
    task.wait(.22)
    for _, observer in ipairs(pair) do
        local seen = rpc(observer, "Snapshot")
        check(seen.TelegraphCount == before[observer].TelegraphCount + 1, observer.Name .. " sees one new telegraph")
        check(seen.DodgeCount == before[observer].DodgeCount + 1 and seen.LastDodge.UserId == victim.UserId, observer.Name .. " sees the target's dodge")
        check(seen.LastDodge.Duration == cfg.Expansion.DodgeWindow, observer.Name .. " sees the configured dodge window")
        check(seen.AttackCount == before[observer].AttackCount and seen.StunCount == before[observer].StunCount, observer.Name .. " sees no false hit/stun VFX on a dodge")
    end
    log("Actual victim client dodged the delayed city hit; no RAM/stun, both clients saw warning/dodge, both cooldowns enforced")

    prepare(0, 1000, 3)
    response = attack()
    check(response.Ok and (attacker:GetAttribute("AttackReadyAt") or 0) == 0, "Late cover intervention occurs before telegraph resolution")
    local barrier = makeBarrier()
    task.wait(cfg.Expansion.Telegraph + .3)
    check(D.Get(attacker).Ram == 0 and D.Get(victim).Ram == 1000 and (victim:GetAttribute("StunnedUntil") or 0) == 0, "Cover introduced during the warning prevents the delayed hit")
    check((attacker:GetAttribute("AttackReadyAt") or 0) == 0, "Rejected delayed cover check creates no successful-hit cooldown")
    barrier:Destroy()

    prepare(0, 1000, 3)
    response = attack()
    check(response.Ok and (attacker:GetAttribute("AttackReadyAt") or 0) == 0, "Late range intervention occurs before telegraph resolution")
    pivot(victim, arena + axis * (cfg.PvP.Range + 12), arena)
    task.wait(cfg.Expansion.Telegraph + .3)
    check(D.Get(attacker).Ram == 0 and D.Get(victim).Ram == 1000 and (victim:GetAttribute("StunnedUntil") or 0) == 0, "Leaving range during the warning prevents the delayed hit")

    prepare(0, 1000, 3)
    response = attack()
    check(response.Ok and (attacker:GetAttribute("AttackReadyAt") or 0) == 0, "Cleanup intervention occurs before telegraph resolution")
    C.Cleanup(attacker)
    task.wait(cfg.Expansion.Telegraph + .3)
    check(D.Get(attacker).Ram == 0 and D.Get(victim).Ram == 1000 and (victim:GetAttribute("StunnedUntil") or 0) == 0, "Lifecycle cleanup cancels the pending city hit")
    check((attacker:GetAttribute("AttackReadyAt") or 0) == 0, "Cancelled telegraph leaves no cooldown or orphaned hit")
    successfulTransfer(350)
    C.Cleanup(victim)
    local _, _, humanoid = characterParts(victim)
    check((victim:GetAttribute("StunnedUntil") or 0) == 0 and humanoid.WalkSpeed == cfg.GetWalkSpeed(D.Get(victim)), "Lifecycle cleanup immediately restores active stun movement")
    log("Real delayed attacks rechecked changed cover/range; cleanup cancelled pending damage and restored an active stun")
end

local function runCombatTiming()
    prepare(0, 1000, 3)
    local _, victimRoot, humanoid = characterParts(victim)
    local speed = humanoid.WalkSpeed
    local jumpPower = humanoid.JumpPower
    local jumpHeight = humanoid.JumpHeight
    local autoRotate = humanoid.AutoRotate
    successfulTransfer(350)
    local cooldownEnd = attacker:GetAttribute("AttackReadyAt")
    local immunityEnd = victim:GetAttribute("StunImmuneUntil")
    local stunEnd = victim:GetAttribute("StunnedUntil")
    local hitTime = cooldownEnd - 8
    check(math.abs(stunEnd - hitTime - 2.5) < 0.01, "Stun interval is exactly 2.5 seconds")
    check(math.abs(immunityEnd - hitTime - 8) < 0.01, "Repeat-stun immunity interval is exactly 8 seconds")
    check(humanoid.WalkSpeed == 0 and humanoid.JumpPower == 0 and humanoid.JumpHeight == 0, "Server immobilized walk and jump")
    observeReplication(350, 650, true)
    local beforePosition = victimRoot.Position
    rpc(victim, "Move", {Direction=axis, Duration=0.3})
    task.wait(0.12)
    check(workspace:GetServerTimeNow() < stunEnd, "Movement probe completed during the actual stun")
    check(horizontalDistance(beforePosition, victimRoot.Position) < 1.25, "Actual HRP stayed still despite client movement during stun")
    assertRejected(attack(), "cooling", 350, 650, "Immediate 8-second attacker cooldown")
    waitServerTime(stunEnd - 0.15)
    check(humanoid.WalkSpeed == 0, "Target remains immobilized until the 2.5-second boundary")
    waitUntil(function() return (victim:GetAttribute("StunnedUntil") or 0) == 0 end, 1, "Stun expired on the server")
    local restoredAt = workspace:GetServerTimeNow()
    check(restoredAt >= stunEnd and restoredAt <= stunEnd + 0.4, "Stun restoration occurred at 2.5 seconds within heartbeat tolerance")
    check(humanoid.WalkSpeed == speed and humanoid.JumpPower == jumpPower and humanoid.JumpHeight == jumpHeight and humanoid.AutoRotate == autoRotate, "Movement settings restored after stun")
    local restoredPosition = victimRoot.Position
    rpc(victim, "Move", {Direction=axis, Duration=0.3})
    task.wait(0.2)
    check(horizontalDistance(restoredPosition, victimRoot.Position) > 1, "Actual HRP moves again after stun restoration")
    positionPair(arena - axis * 6, arena + axis * 6)
    waitServerTime(cooldownEnd - 1.1)
    assertRejected(attack(), "cooling", 350, 650, "Attacker cooldown before 8-second expiry")
    waitServerTime(cooldownEnd + 0.1)
    successfulTransfer(math.floor(650 * 0.35))
    log(string.format("Actual hit: 350/650 MB conserved; stun restored after %.3fs; attacker could hit again after 8s", restoredAt - hitTime))
    local secondImmunityEnd = victim:GetAttribute("StunImmuneUntil")
    local currentA = D.Get(attacker).Ram
    local currentV = D.Get(victim).Ram
    -- Two-player isolation: existing lifecycle cleanup clears ONLY the attacker's cooldown.
    -- The victim keeps the real server-applied immunity from the preceding successful hit.
    C.Cleanup(attacker)
    assertRejected(attack(), "immune", currentA, currentV, "Independent victim stun immunity")
    waitServerTime(secondImmunityEnd - 1.1)
    assertRejected(attack(), "immune", currentA, currentV, "Victim immunity before 8-second expiry")
    waitServerTime(secondImmunityEnd + 0.1)
    successfulTransfer(math.floor(currentV * 0.35))
    log("Victim immunity rejected attacks independently, then accepted an attack after its real 8-second deadline")
end

local function runValidationCases()
    prepare(64, 1000, 1)
    successfulTransfer(0)
    check(D.Get(victim).Ram == 1000, "Full recipient backpack preserves all victim RAM")
    log("Full 64/64 MB attacker stole 0; victim retained 1000 MB")
    prepare(60, 1000, 1)
    successfulTransfer(4)
    log("Partial 60/64 MB attacker stole exactly 4; victim retained 996 MB")
    prepare(0, 1000, 3)
    positionPair(arena - axis * 6, arena + axis * 40)
    assertRejected(attack(), "closer", 0, 1000, "Out-of-range attack")
    prepare(0, 1000, 3)
    local barrier = makeBarrier()
    local _, aRoot = characterParts(attacker)
    local _, vRoot = characterParts(victim)
    local obstruction = workspace:Raycast(aRoot.Position + Vector3.new(0, 1, 0), vRoot.Position - aRoot.Position, raycastParameters())
    check(obstruction and obstruction.Instance == barrier, "Actual physics raycast hits the temporary LOS wall")
    assertRejected(attack(), "cover", 0, 1000, "Line-of-sight obstruction")
    barrier:Destroy()
    prepare(0, 1000, 3)
    assertRejected(attack(attacker), "opposing", 0, 1000, "Self attack")
    local changed, message = D.SetFaction(victim, "Offensive", true)
    check(changed, message)
    prepare(0, 1000, 3)
    assertRejected(attack(), "opposing", 0, 1000, "Same-faction attack")
    check(D.SetFaction(victim, "Defensive", true), "Restore opposing test faction")
    prepare(0, 1000, 3)
    local aOrigin = T.GetPlot(attacker):GetAttribute("Origin")
    positionPair(aOrigin:PointToWorldSpace(Vector3.new(0, 3.5, -38)), aOrigin:PointToWorldSpace(Vector3.new(0, 3.5, -54)))
    check(T.IsSafe(attacker) and not T.IsSafe(victim), "Attacker alone stands inside a real base safe zone")
    assertRejected(attack(), "safe", 0, 1000, "Attacking from a safe zone")
    prepare(0, 1000, 3)
    local vOrigin = T.GetPlot(victim):GetAttribute("Origin")
    positionPair(vOrigin:PointToWorldSpace(Vector3.new(0, 3.5, -54)), vOrigin:PointToWorldSpace(Vector3.new(0, 3.5, -38)))
    check(not T.IsSafe(attacker) and T.IsSafe(victim), "Victim alone stands inside a real base safe zone")
    assertRejected(attack(), "safe", 0, 1000, "Attacking a player in a safe zone")
    log("Capacity, range, real LOS wall, self, faction and both safe-zone directions validated through real client Action calls")
end

local function setup()
    waitUntil(function()
        local candidates = Players:GetPlayers()
        if #candidates < 2 then return false end
        table.sort(candidates, function(a, b) return a.Name < b.Name end)
        for index = 1, 2 do
            local player = candidates[index]
            if not D.Get(player) or not player.Character or not player.Character:FindFirstChild("HumanoidRootPart") then return false end
        end
        pair = {candidates[1], candidates[2]}
        return true
    end, 45, "Two actual loaded client Players joined Server & Clients")
    attacker, victim = pair[1], pair[2]
    for _, player in ipairs(pair) do
        check(player:GetAttribute("SaveStatus") == "Studio session only", "Refuse persistent profile mutation for " .. player.Name)
    end
    check(world:GetAttribute("Ready"), "Procedural world is ready")
    local template = script:FindFirstChild("CombatDriver")
    check(template and template:IsA("LocalScript"), "Injection includes embedded real-client CombatDriver")
    controlFolder = Instance.new("Folder")
    controlFolder.Name = "HTCStudioMultiplayer_" .. HttpService:GenerateGUID(false)
    controlFolder.Parent = ReplicatedStorage
    control = Instance.new("RemoteEvent")
    control.Name = "Control"
    control.Parent = controlFolder
    fixtureFolder = Instance.new("Folder")
    fixtureFolder.Name = "HTCStudioCombatFixtures"
    fixtureFolder.Parent = workspace
    controlConnection = control.OnServerEvent:Connect(function(sender, packet)
        if not table.find(pair, sender) or type(packet) ~= "table" then return end
        if packet.Type == "Ready" then ready[sender] = true return end
        if packet.Type ~= "Result" then return end
        local pending = requests[packet.RequestId]
        if pending and pending.Player == sender then
            pending.Ok = packet.Ok == true
            pending.Result = packet.Result
            pending.Error = packet.Error
            pending.Done = true
        end
    end)
    for _, player in ipairs(pair) do
        local client = template:Clone()
        client.Name = "HTCStudioCombatTest"
        client:SetAttribute("ControlFolder", controlFolder.Name)
        client.Disabled = true
        local container = player:WaitForChild("PlayerGui", 10)
        check(container ~= nil, "Bounded PlayerGui wait for client driver")
        client.Parent = container
        client.Disabled = false
        drivers[player] = client
    end
    waitUntil(function() return ready[attacker] and ready[victim] end, 25, "Both real client drivers connected")
    setFreshFaction(attacker, "Offensive")
    setFreshFaction(victim, "Defensive")
    findArena()
    log("Two real clients ready: attacker " .. attacker.Name .. " uid=" .. attacker.UserId .. "; victim " .. victim.Name .. " uid=" .. victim.UserId)
end

local function cleanup()
    if control and control.Parent then
        for _, player in ipairs(pair) do
            if player.Parent then control:FireClient(player, {Type="Stop"}) end
        end
        task.wait(0.2)
    end
    for _, client in pairs(drivers) do client:Destroy() end
    if controlConnection then controlConnection:Disconnect() end
    if controlFolder then controlFolder:Destroy() end
    if fixtureFolder then fixtureFolder:Destroy() end
    for index, player in ipairs(pair) do
        if player.Parent and D.Get(player) and player:GetAttribute("SaveStatus") == "Studio session only" then
            C.Cleanup(player)
            setFreshFaction(player, index == 1 and "Offensive" or "Defensive")
            local _, message = T.TeleportHome(player, true)
            local profile = D.Get(player)
            check(profile.Coins == cfg.StartingCoins and profile.Ram == 0 and profile.Rebirths == 0, "Restored fresh starter economy for " .. player.Name .. ": " .. tostring(message))
        end
    end
    log("Removed diagnostic client/control/wall instances and restored two fresh opposing starter profiles")
end

local ok, failure = xpcall(function()
    setup()
    runCombatTiming()
    runValidationCases()
    runTelegraphCases()
end, debug.traceback)
local cleaned, cleanupFailure = xpcall(cleanup, debug.traceback)
if not cleaned then error("[HTC MULTI TEST] CLEANUP FAILED: " .. tostring(cleanupFailure)) end
if not ok then error("[HTC MULTI TEST] FAILED after " .. checks .. " checks: " .. tostring(failure)) end
log("PASS " .. checks .. " assertions: two real clients, delayed city attacks/dodge, 35% conserved theft, 2.5s movement stun/restoration, 8s cooldown/immunity, replication/VFX, capacity, faction, safe zones, dynamic range/LOS and lifecycle cancellation")
