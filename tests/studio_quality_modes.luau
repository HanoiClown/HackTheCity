-- Temporary Studio-only server/client fixture. No profile or production source edits.
-- Pre-create a disabled LocalScript child QualityDriver from the embedded block.
--[====[QUALITY_LOCAL_SOURCE
local RunService = game:GetService("RunService")
assert(RunService:IsStudio() and RunService:IsClient(), "Studio client only")
local player = game:GetService("Players").LocalPlayer
local Lighting = game:GetService("Lighting")
local world = workspace:WaitForChild("HackTheCity", 30)
local folder = game:GetService("ReplicatedStorage"):WaitForChild(script:GetAttribute("ControlFolder"), 20)
assert(world and folder, "Quality diagnostic world/control ready")
local control = folder:WaitForChild("Control", 10)
local checks, started, finished, aborted = 0, false, false, false
local saved, probePacket, probesRemoved, commandConnection
local function check(condition, message)
    checks += 1
    assert(condition, "[HTC QUALITY] " .. message)
end
local function waitFor(predicate, seconds, message)
    local deadline = os.clock() + seconds
    repeat
        assert(not aborted, "Quality diagnostic aborted")
        if predicate() then return end
        task.wait(0.1)
    until os.clock() >= deadline
    error("[HTC QUALITY] Timeout: " .. message)
end
local function restore(waitForUpdate)
    if not saved then return end
    player:SetAttribute("HTCVisualQuality", saved.Quality)
    local camera = saved.Camera
    if camera and camera.Parent then
        camera.CFrame = saved.CFrame
        camera.Focus = saved.Focus
        camera.CameraSubject = saved.Subject
        camera.CameraType = saved.Type
    end
    if waitForUpdate then
        task.wait(0.9)
        check(player:GetAttribute("HTCVisualQuality") == saved.Quality, "original quality preference restored")
        check(camera.CameraType == saved.Type, "original camera mode restored")
        check(Lighting.GlobalShadows == saved.GlobalShadows, "original shadow preference restored")
        for effect, enabled in pairs(saved.Effects) do
            if effect.Parent then check(effect.Enabled == enabled, "original post-effect preference restored: " .. effect.Name) end
        end
    end
end
script.Destroying:Connect(function() pcall(restore, false) end)

local function run(command)
    waitFor(function()
        return workspace.CurrentCamera and player:GetAttribute("HTCQualityReady") == true
            and type(player:GetAttribute("HTCDetailTotal")) == "number"
    end, 25, "client quality manager ready")
    local camera = workspace.CurrentCamera
    local styleOK, style = pcall(function() return Lighting.LightingStyle end)
    local priorityOK, priority = pcall(function() return Lighting.PrioritizeLightingQuality end)
    control:FireServer({Type="Lighting", Style=styleOK and tostring(style) or "unavailable",
        Prioritize=priorityOK and tostring(priority) or "unavailable"})
    saved = {
        Quality = player:GetAttribute("HTCVisualQuality"), Camera = camera,
        CFrame = camera.CFrame, Focus = camera.Focus, Subject = camera.CameraSubject,
        Type = camera.CameraType, GlobalShadows = Lighting.GlobalShadows, Effects = {},
    }
    for _, effect in ipairs(Lighting:GetChildren()) do
        if (effect.Name == "HTCBloom" or effect.Name == "HTCSun") and effect:IsA("PostEffect") then saved.Effects[effect] = effect.Enabled end
    end
    local bloom = Lighting:FindFirstChild("HTCBloom")
    check(bloom and bloom:IsA("BloomEffect"), "actual game BloomEffect exists")
    local parts, details, byLevel = {}, {}, {[2]={}, [3]={}}
    for _, item in ipairs(world:GetDescendants()) do
        if item:IsA("BasePart") and item.Anchored then
            local level = item:GetAttribute("HTCDetailLevel")
            local entry = {Part=item, CanCollide=item.CanCollide, CanQuery=item.CanQuery, CanTouch=item.CanTouch,
                Group=item.CollisionGroup, Transparency=item.Transparency, CastShadow=item.CastShadow,
                Modifier=item.LocalTransparencyModifier, Level=level}
            table.insert(parts, entry)
            if level == 2 or level == 3 then
                check(not item.CanCollide and not item.CanQuery and not item.CanTouch, "tagged geometry is cosmetic: " .. item:GetFullName())
                table.insert(details, entry)
                if item.Transparency < 0.95 then table.insert(byLevel[level], entry) end
            end
        end
    end
    check(#details > 1000, "actual client registry covers more than 1,000 world details")
    check(#details == command.TaggedCount, "client received the complete server-tagged scene")
    check(player:GetAttribute("HTCDetailTotal") == #details, "registered count matches actual eligible instances")
    check(#byLevel[2] > 0 and #byLevel[3] > 0, "both detail tiers exist in the actual city")
    local lights = command.Lights
    check(type(lights) == "table" and #lights > 16, "scene contains more lights than either budget")
    local function lightPosition(light)
        local parent = light.Parent
        if parent and parent:IsA("Attachment") then return parent.WorldPosition end
        if parent and parent:IsA("BasePart") then return parent.Position end
        return nil
    end
    -- Choose a real lit detail cluster, then drive only the camera. Character,
    -- collision, progression, and server world positions are not changed.
    local anchor = byLevel[3][1].Part
    local bestDistance = math.huge
    for _, entry in ipairs(byLevel[3]) do
        local distance = (entry.Part.Position - saved.CFrame.Position).Magnitude
        if distance < bestDistance then bestDistance, anchor = distance, entry.Part end
    end
    local nearPosition = anchor.Position + Vector3.new(0, 5, 12)
    camera.CameraType = Enum.CameraType.Scriptable
    local function setView(position, target)
        camera.CFrame = CFrame.lookAt(position, target)
        camera.Focus = CFrame.new(target)
    end
    local function settle(mode)
        player:SetAttribute("HTCVisualQuality", mode)
        task.wait(0.9)
        waitFor(function() return player:GetAttribute("HTCQualityReady") == true end, 10, "quality update settled")
    end
    local function verifyPhysics()
        for _, entry in ipairs(parts) do
            local part = entry.Part
            if part.Parent then
                check(part.CanCollide == entry.CanCollide and part.CanQuery == entry.CanQuery
                    and part.CanTouch == entry.CanTouch and part.CollisionGroup == entry.Group,
                    "quality preserved physics: " .. part:GetFullName())
                check(part.Transparency == entry.Transparency and part.CastShadow == entry.CastShadow,
                    "quality preserved original world material visibility/shadow flags: " .. part:GetFullName())
                -- StatusLight has a separate intentional blink animation; it
                -- still participates in every physical-property assertion.
                if (entry.CanCollide or entry.CanQuery) and entry.Transparency < 1 and part.Name ~= "StatusLight" then
                    check(part.LocalTransparencyModifier == entry.Modifier, "structural geometry is never culled: " .. part:GetFullName())
                end
            end
        end
    end
    local function verifyLights(mode)
        local budget, reach = mode == "Lite" and 6 or 16, mode == "Lite" and 75 or 160
        local eligible, active, byLight = {}, 0, {}
        for _, entry in ipairs(lights) do
            local light = entry.Light
            check(typeof(light) == "Instance" and light:IsA("Light") and light.Parent, "server light replicated")
            local position = lightPosition(light)
            if entry.Enabled and position then
                local distance = (position - camera.CFrame.Position).Magnitude
                if distance <= reach + light.Range then
                    local item = {Light=light, Distance=distance}
                    table.insert(eligible, item)
                    byLight[light] = item
                end
            end
            if light.Enabled then active += 1 end
            check(light.Shadows == (entry.Shadows and mode ~= "Lite"), "light shadow mode restored or disabled")
        end
        table.sort(eligible, function(a,b) return a.Distance < b.Distance end)
        local expected = math.min(budget, #eligible)
        check(active == expected and player:GetAttribute("HTCActiveLights") == active, "actual enabled lights match budget and telemetry")
        local cutoff = expected > 0 and eligible[expected].Distance or -1
        for _, entry in ipairs(lights) do
            local candidate = byLight[entry.Light]
            if entry.Light.Enabled then
                check(candidate and candidate.Distance <= cutoff + 0.025, "only nearest eligible lights are enabled")
            elseif candidate and candidate.Distance < cutoff - 0.025 then
                check(false, "closer eligible light was skipped")
            end
        end
        return active
    end
    local function verifyPhase(name, mode)
        verifyPhysics()
        local hidden = 0
        for _, entry in ipairs(details) do
            if entry.Part.LocalTransparencyModifier >= 0.999 then hidden += 1 end
        end
        check(player:GetAttribute("HTCDetailHidden") == hidden, "hidden count reflects actual rendered detail modifiers")
        if mode == "Lite" then check(hidden == #details, "Lite hides every eligible tagged part") end
        check(Lighting.GlobalShadows == (command.GlobalShadows and mode ~= "Lite"), "global structural shadows follow mode")
        for _, entry in ipairs(command.Effects) do
            local effect = Lighting:FindFirstChild(entry.Name)
            check(effect and effect.Enabled == (entry.Enabled and mode ~= "Lite"), "actual post effect follows mode: " .. entry.Name)
        end
        local active = verifyLights(mode)
        control:FireServer({Type="Phase", Name=name, Mode=mode, Hidden=hidden, Total=#details, Active=active, Checks=checks})
    end
    setView(nearPosition, anchor.Position)
    settle("Full")
    verifyPhase("Full near", "Full")
    local nearby = {}
    for _, entry in ipairs(details) do
        if (entry.Part.Position - nearPosition).Magnitude < 70 and entry.Transparency < 0.95 then
            check(entry.Part.LocalTransparencyModifier < 0.95, "nearby Full detail is visible")
            table.insert(nearby, entry.Part)
        end
    end
    check(#nearby > 0, "Full visibility checks exercise actual nearby details")
    settle("Lite")
    verifyPhase("Lite", "Lite")
    settle("Full")
    verifyPhase("Full restored", "Full")
    for _, part in ipairs(nearby) do check(part.LocalTransparencyModifier < 0.95, "Full restores nearby details hidden by Lite") end
    for _, level in ipairs({3, 2}) do
        local target = byLevel[level][1].Part
        local middleDistance = level == 3 and 127.5 or 220
        setView(target.Position + Vector3.new(middleDistance, 0, 0), target.Position)
        settle("Full")
        check(target.LocalTransparencyModifier > 0.20 and target.LocalTransparencyModifier < 0.80, "distance fade has an intermediate state for tier " .. level)
        verifyPhase("Full tier " .. level .. " fade", "Full")
    end
    setView(anchor.Position + Vector3.new(0, 1000, 0), anchor.Position)
    settle("Full")
    check(anchor.LocalTransparencyModifier >= 0.999, "distant Full detail is culled")
    verifyPhase("Full distant", "Full")
    setView(nearPosition, anchor.Position)
    settle("Full")
    check(anchor.LocalTransparencyModifier < 0.95, "returning camera restores the same detail")
    verifyPhase("Full return", "Full")
    settle("Lite")
    control:FireServer({Type="NeedProbes"})
    waitFor(function()
        if not probePacket then return false end
        probePacket.Safe = probePacket.Safe or world:FindFirstChild("HTCQualitySafeProbe")
        probePacket.Unsafe = probePacket.Unsafe or world:FindFirstChild("HTCQualityUnsafeProbe")
        return probePacket.Safe and probePacket.Unsafe
            and probePacket.Safe:IsDescendantOf(world) and probePacket.Unsafe:IsDescendantOf(world)
    end, 12, "server probes replicated")
    waitFor(function() return player:GetAttribute("HTCDetailTotal") == #details + 1 and probePacket.Safe.LocalTransparencyModifier >= 0.999 end, 12, "new safe decoration registered in Lite")
    check(probePacket.Unsafe.LocalTransparencyModifier == 0 and probePacket.Unsafe.CanCollide and probePacket.Unsafe.CanQuery,
        "mistagged physical geometry is excluded from culling")
    check(not probePacket.Safe.CanCollide and not probePacket.Safe.CanQuery and not probePacket.Safe.CanTouch,
        "safe probe retains nonphysical flags")
    check(player:GetAttribute("HTCDetailHidden") == #details + 1, "dynamic hidden count includes only the safe probe")
    control:FireServer({Type="RemoveProbes"})
    waitFor(function() return probesRemoved and player:GetAttribute("HTCDetailTotal") == #details end, 12, "removed decoration leaves the registry")
    check(player:GetAttribute("HTCDetailHidden") == #details, "removed probe leaves no hidden-count leak")
    verifyPhase("Lite after registry removal", "Lite")
    settle("Full")
    for _, part in ipairs(nearby) do check(part.LocalTransparencyModifier < 0.95, "second Full transition restores nearby details") end
    verifyPhase("Final Full", "Full")
end

commandConnection = control.OnClientEvent:Connect(function(command)
    if type(command) ~= "table" then return end
    if command.Type == "Abort" then aborted = true return end
    if command.Type == "ProbeAdded" then probePacket = command return end
    if command.Type == "ProbesRemoved" then probesRemoved = true return end
    if command.Type ~= "Start" or started then return end
    started = true
    task.spawn(function()
        local ok, problem = xpcall(function() run(command) end, debug.traceback)
        local restored, restoreProblem = xpcall(function() restore(true) end, debug.traceback)
        finished = true
        control:FireServer({Type="Done", Success=ok and restored, Restored=restored, Checks=checks,
            Message=not ok and tostring(problem) or not restored and tostring(restoreProblem) or nil})
        commandConnection:Disconnect()
    end)
end)
task.delay(100, function()
    if not finished then
        aborted = true
        pcall(restore, false)
    end
end)
control:FireServer({Type="Ready"})
QUALITY_LOCAL_SOURCE]====]

local RunService = game:GetService("RunService")
assert(RunService:IsStudio() and RunService:IsServer(), "Studio server only")
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local player = Players:GetPlayers()[1]
assert(player and player:FindFirstChild("PlayerGui"), "A real Studio client must be present")
local world = workspace:WaitForChild("HackTheCity", 30)
assert(world and world:GetAttribute("Ready"), "Actual generated city must be ready")
local styleOK, style = pcall(function() return Lighting.LightingStyle end)
local priorityOK, priority = pcall(function() return Lighting.PrioritizeLightingQuality end)
print("[HTC QUALITY] SERVER LIGHTING", "LightingStyle", styleOK and tostring(style) or "unavailable",
    "PrioritizeLightingQuality", priorityOK and tostring(priority) or "unavailable")
local sourceDriver = assert(script:FindFirstChild("QualityDriver"), "Pre-create disabled QualityDriver from QUALITY_LOCAL_SOURCE")
local checks, tagged, ready, done, failure = 0, 0, false, nil, nil
local parts, lights, effects, probes = {}, {}, {}, {}
local serverGlobalShadows = Lighting.GlobalShadows
local function check(condition, message)
    checks += 1
    assert(condition, "[HTC QUALITY] " .. message)
end
for _, item in ipairs(world:GetDescendants()) do
    if item:IsA("BasePart") and item.Anchored then
        local level = item:GetAttribute("HTCDetailLevel")
        table.insert(parts, {Part=item, CanCollide=item.CanCollide, CanQuery=item.CanQuery, CanTouch=item.CanTouch,
            Group=item.CollisionGroup, Transparency=item.Transparency, CastShadow=item.CastShadow})
        if level == 2 or level == 3 then
            tagged += 1
            check(not item.CanCollide and not item.CanQuery and not item.CanTouch, "server only tags nonphysical decoration: " .. item:GetFullName())
        end
    elseif item:IsA("Light") then
        table.insert(lights, {Light=item, Enabled=item.Enabled, Shadows=item.Shadows})
    end
end
check(tagged > 1000, "server has more than 1,000 real cosmetic details")
for _, effect in ipairs(Lighting:GetChildren()) do
    if (effect.Name == "HTCBloom" or effect.Name == "HTCSun") and effect:IsA("PostEffect") then
        table.insert(effects, {Name=effect.Name, Enabled=effect.Enabled})
    end
end
local folder = Instance.new("Folder")
folder.Name = "HTCQualityDiagnostic_" .. game:GetService("HttpService"):GenerateGUID(false)
local control = Instance.new("RemoteEvent")
control.Name = "Control"
control.Parent = folder
folder.Parent = game:GetService("ReplicatedStorage")
local phaseCount = 0
local function removeProbes()
    for _, part in ipairs(probes) do part:Destroy() end
    table.clear(probes)
end
local response = control.OnServerEvent:Connect(function(sender, packet)
    if sender ~= player or type(packet) ~= "table" then return end
    local ok, problem = xpcall(function()
        if packet.Type == "Ready" then ready = true
        elseif packet.Type == "Lighting" then
            print("[HTC QUALITY] CLIENT LIGHTING", "LightingStyle", packet.Style, "PrioritizeLightingQuality", packet.Prioritize)
        elseif packet.Type == "Done" then done = packet
        elseif packet.Type == "Phase" then
            phaseCount += 1
            check(packet.Total == tagged and packet.Active <= (packet.Mode == "Lite" and 6 or 16), "client phase has consistent registry/light bounds")
            if packet.Mode == "Lite" then check(packet.Hidden == tagged, "all client decoration hidden in Lite") end
            for _, entry in ipairs(parts) do
                local part = entry.Part
                if part.Parent then
                    check(part.CanCollide == entry.CanCollide and part.CanQuery == entry.CanQuery and part.CanTouch == entry.CanTouch
                        and part.CollisionGroup == entry.Group and part.Transparency == entry.Transparency and part.CastShadow == entry.CastShadow,
                        "client quality never changes server geometry: " .. part:GetFullName())
                end
            end
            check(Lighting.GlobalShadows == serverGlobalShadows, "quality shadows are local to the tested client")
            for _, entry in ipairs(lights) do
                check(entry.Light.Enabled == entry.Enabled and entry.Light.Shadows == entry.Shadows, "client light budget never changes server light state")
            end
            for _, entry in ipairs(effects) do
                check(Lighting[entry.Name].Enabled == entry.Enabled, "client post-effect setting never changes server state")
            end
            print("[HTC QUALITY] PHASE", packet.Name, "hidden", packet.Hidden, "/", packet.Total, "lights", packet.Active, "client checks", packet.Checks)
        elseif packet.Type == "NeedProbes" then
            check(#probes == 0, "probe insertion happens once")
            for _, safe in ipairs({true, false}) do
                local part = Instance.new("Part")
                part.Name = safe and "HTCQualitySafeProbe" or "HTCQualityUnsafeProbe"
                part.Anchored = true
                part.CastShadow = false
                part.Size = Vector3.new(2, 2, 2)
                part.CFrame = CFrame.new(safe and 0 or 5, 900, 0)
                part.CanCollide, part.CanQuery, part.CanTouch = not safe, not safe, not safe
                part:SetAttribute("HTCDetailLevel", 3)
                part.Parent = world
                table.insert(probes, part)
            end
            control:FireClient(player, {Type="ProbeAdded", Safe=probes[1], Unsafe=probes[2]})
        elseif packet.Type == "RemoveProbes" then
            check(#probes == 2, "both lifecycle probes exist before removal")
            removeProbes()
            control:FireClient(player, {Type="ProbesRemoved"})
        end
    end, debug.traceback)
    if not ok then failure = problem end
end)
local driver = sourceDriver:Clone()
driver:SetAttribute("ControlFolder", folder.Name)
driver.Parent = player.PlayerGui
driver.Enabled = true
local function waitFor(predicate, seconds, message)
    local deadline = os.clock() + seconds
    repeat
        if failure then error(failure) end
        if predicate() then return end
        task.wait(0.1)
    until os.clock() >= deadline
    error("[HTC QUALITY] Timeout: " .. message)
end
local ok, problem = xpcall(function()
    waitFor(function() return ready end, 25, "actual client driver ready")
    print("[HTC QUALITY] BEGIN", "UserId", player.UserId, "tagged", tagged, "world lights", #lights)
    control:FireClient(player, {Type="Start", TaggedCount=tagged, Lights=lights, Effects=effects, GlobalShadows=Lighting.GlobalShadows})
    waitFor(function() return done ~= nil end, 100, "client quality assertions and preference restoration")
    check(done.Success == true, "client assertions: " .. tostring(done.Message))
    check(done.Restored == true, "client preference/camera restoration acknowledged")
    check(phaseCount == 9, "all nine real quality/distance/lifecycle phases completed")
    check(#probes == 0, "no diagnostic geometry remains")
end, debug.traceback)
if not done then
    control:FireClient(player, {Type="Abort"})
    local deadline = os.clock() + 8
    repeat task.wait(0.1) until done or os.clock() >= deadline
end
removeProbes()
driver:Destroy()
response:Disconnect()
folder:Destroy()
if not ok then error(problem) end
print("[HTC QUALITY] PASS", checks, "server assertions;", done.Checks, "client assertions; Full/Lite, nearest lights, fade, physics, registry lifecycle, preferences restored")
