print("[HTC CLI] begin", game.PlaceId)
local builder = game.ServerScriptService:FindFirstChild("3_WorldBuilder")
assert(builder, "WorldBuilder exists")
local fn, err = loadstring(builder.Source, "HTCWorldProbe")
assert(fn, err)
fn()
local world = workspace:WaitForChild("HackTheCity")
assert(world:GetAttribute("Ready"), "World ready")
local checks, coplanar = 0, 0
for _, island in ipairs(world.Islands:GetChildren()) do
    local top = island:FindFirstChild("IslandSurface")
    for _, name in ipairs({"IslandEarth", "IslandBedrock"}) do
        local layer = island:FindFirstChild(name)
        local surfaceY = top.Position.Y + top.Size.X / 2
        local layerY = layer.Position.Y + layer.Size.X / 2
        checks += 1
        if math.abs(layerY-surfaceY) < 0.025 then coplanar += 1 end
        print("[HTC GEOMETRY]", island.Name, name, "top", layerY, "surface", surfaceY)
    end
end
print("[HTC GEOMETRY] layer pairs", checks, "coplanar", coplanar)
assert(coplanar == 0, "Island structural layers must not share visible surface plane")
print("[HTC CLI] PASS")
