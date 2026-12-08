-- Read-only Studio geometry assertions after production world construction.
assert(game:GetService("RunService"):IsStudio(), "Studio diagnostic only")
local world = workspace:FindFirstChild("HackTheCity")
assert(world and world:GetAttribute("Ready"), "World must be ready")
local activities = world:FindFirstChild("Activities")
assert(activities, "Activities folder exists")
local checks = 0
local function check(value, message) assert(value, message) checks += 1 end
local expected = {
    SpawnA = Vector3.new(665, 3, 180), SpawnB = Vector3.new(735, 3, 180),
    Entry = Vector3.new(1170, 3, -180), Vault = Vector3.new(1225, 3, -130), Extract = Vector3.new(1170, 3, -125),
    EscortStart = Vector3.new(-112, 2, -155), EscortEnd = Vector3.new(112, 2, -155),
}
for name, position in pairs(expected) do
    local anchor = activities:FindFirstChild(name, true)
    check(anchor and anchor:IsA("BasePart"), name .. " is an actual BasePart")
    check((anchor.Position - position).Magnitude < 0.01, name .. " position preserves server contract")
    check(anchor:GetAttribute("WorldId") == 1, name .. " belongs to Downtown activities")
    check(anchor.Anchored and not anchor.CanCollide and anchor.Transparency == 1, name .. " is a safe interaction marker")
end
local bounds = activities.Arena.Bounds
check(bounds.Size == Vector3.new(120, 24, 90), "arena bounds enclose the intended play area")
for _, name in ipairs({"SpawnA", "SpawnB"}) do
    local position = bounds.CFrame:PointToObjectSpace(activities.Arena[name].Position)
    check(math.abs(position.X) < bounds.Size.X / 2 and math.abs(position.Z) < bounds.Size.Z / 2, "arena spawn stays inside bounds")
end
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
params.FilterDescendantsInstances = {activities.Arena, activities.Heist}
local overlap = OverlapParams.new()
overlap.FilterType = Enum.RaycastFilterType.Include
overlap.FilterDescendantsInstances = params.FilterDescendantsInstances
for _, name in ipairs({"SpawnA", "SpawnB", "Entry", "Vault", "Extract"}) do
    local anchor = activities:FindFirstChild(name, true)
    -- Console cabinets stand behind markers; direct teleport positions and
    -- their forward approach both need room for the character.
    for _, item in ipairs(workspace:GetPartBoundsInBox(CFrame.new(anchor.Position), Vector3.new(2.2, 4.8, 2.2), overlap)) do
        check(not item.CanCollide, name .. " teleport does not intersect a solid cabinet or cover")
    end
    local approach = anchor.Position + ((name == "SpawnA" or name == "SpawnB") and Vector3.zero or Vector3.new(0, 0, -4))
    local hit = workspace:Raycast(approach + Vector3.new(0, 5, 0), Vector3.new(0, -12, 0), params)
    check(hit ~= nil and hit.Instance.CanCollide, name .. " approach has a solid supporting deck")
end
for _, model in ipairs(activities:GetChildren()) do
    check(model:IsA("Model") and model.ModelStreamingMode == Enum.ModelStreamingMode.Atomic, "each activity streams as a complete model")
    check(model:GetAttribute("WorldId") == 1, "every activity exposes its world")
end
check(activities.TrainingTerminal.PrimaryPart:FindFirstChild("PracticePrompt") ~= nil, "training exposes the local practice prompt")
for _, model in ipairs(world.Hackables:GetChildren()) do
    check(model.ModelStreamingMode == Enum.ModelStreamingMode.Atomic, "hackable cannot stream without its interaction part")
end
for worldId = 1, 3 do
    local point = workspace:GetAttribute("HTCWorldReturnPosition" .. worldId)
    local target = worldId == 1 and world.WorldSpawn1 or world.Portals:FindFirstChild("World" .. worldId .. "To1")
    local position = target:IsA("Model") and target.PrimaryPart.Position or target.Position
    check(typeof(point) == "Vector3" and (point - position).Magnitude < 0.01,
        "return navigation position survives world " .. worldId .. " streaming")
end
check(world:GetAttribute("GroundSurfaceAuditPassed") and world:GetAttribute("AuditedGroundSurfaces") == 500, "new activity platforms preserve the existing road partition")
print("[HTC ACTIVITY GEOMETRY] PASS", checks, "assertions")
