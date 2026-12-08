-- Run with Studio CLI --task RunScript against the freshly rebuilt place.
-- The builder must be loaded here because normal server Scripts do not run in Edit.
print("[HTC VISUAL] begin world geometry audit")
local builder = game.ServerScriptService:FindFirstChild("3_WorldBuilder")
assert(builder, "WorldBuilder exists in the tested place")
local construct, compileError = loadstring(builder.Source, "HTCVisualWorldAudit")
assert(construct, compileError)
construct()
local world = workspace:WaitForChild("HackTheCity")
assert(world:GetAttribute("Ready") == true, "World finishes construction")
assert(world:GetAttribute("GroundSurfaceAuditPassed") == true, "World ground invariant passes")
assert(world:GetAttribute("AuditedGroundSurfaces") == 500, "Expected complete ground partition")

local function topOf(item)
	local frame, size = item.CFrame, item.Size
	return frame.Position.Y + math.abs(frame.RightVector.Y) * size.X / 2
		+ math.abs(frame.UpVector.Y) * size.Y / 2 + math.abs(frame.LookVector.Y) * size.Z / 2
end

local function close(a, b)
	return math.abs(a - b) < 0.025
end

local function rectangle(item)
	local position = item.Position
	return {
		Vector2.new(position.X - item.Size.X / 2, position.Z - item.Size.Z / 2),
		Vector2.new(position.X + item.Size.X / 2, position.Z - item.Size.Z / 2),
		Vector2.new(position.X + item.Size.X / 2, position.Z + item.Size.Z / 2),
		Vector2.new(position.X - item.Size.X / 2, position.Z + item.Size.Z / 2),
	}
end

local function overlap(a, b)
	for _, polygon in ipairs({a, b}) do
		for index, point in ipairs(polygon) do
			local nextPoint = polygon[index % #polygon + 1]
			local edge = nextPoint - point
			local axis = Vector2.new(-edge.Y, edge.X).Unit
			local minA, maxA, minB, maxB = math.huge, -math.huge, math.huge, -math.huge
			for _, vertex in ipairs(a) do
				local projection = vertex:Dot(axis)
				minA, maxA = math.min(minA, projection), math.max(maxA, projection)
			end
			for _, vertex in ipairs(b) do
				local projection = vertex:Dot(axis)
				minB, maxB = math.min(minB, projection), math.max(maxB, projection)
			end
			if maxA <= minB + 0.025 or maxB <= minA + 0.025 then return false end
		end
	end
	return true
end

local islandCount, roadCount, paintedRoads, surfaceCount = 0, 0, 0, 0
local downtownSurfaces = {}
for _, island in ipairs(world.Islands:GetChildren()) do
	islandCount += 1
	local ground = island:FindFirstChild("IslandSurface")
	local earth = island:FindFirstChild("IslandEarth")
	local bedrock = island:FindFirstChild("IslandBedrock")
	assert(ground and earth and bedrock, "All structural island layers exist")
	assert(close(topOf(ground), 0), "Walkable ground remains Y=0")
	assert(close(topOf(earth), -2), "Earth terminates below the visible ground layer")
	assert(close(topOf(bedrock), -14), "Bedrock terminates below the earth layer")
	local structural = {}
	local junctionCount = 0
	for _, item in ipairs(island:GetDescendants()) do
		if item:IsA("BasePart") then
			assert(item.Anchored, "Static island geometry remains anchored")
			local level = item:GetAttribute("SurfaceTop")
			if type(level) == "number" then
				assert(close(topOf(item), level), "Actual part elevation matches declared structural level")
				table.insert(structural, item)
				surfaceCount += 1
				if island:GetAttribute("WorldId") == 1 then table.insert(downtownSurfaces, item) end
			end
			if item.Name == "RoadSegment" then
				roadCount += 1
				local paint = item:FindFirstChild("RoadPaint")
				assert(item.Material == Enum.Material.Asphalt, "Roads use native asphalt")
				assert(paint and paint:IsA("SurfaceGui") and paint.Face == Enum.NormalId.Top, "Road markings are painted onto their own pavement")
				assert(paint.AlwaysOnTop == false, "Road paint respects scene depth")
				paintedRoads += 1
			elseif item.Name == "JunctionCenter" then
				junctionCount += 1
			elseif item.Name == "LaneDash" or item.Name == "RoadEdge" or item.Name == "CrosswalkStripe" then
				error("Old floating or intersecting road-marking parts remain")
			end
		end
	end
	assert(junctionCount == 8, "Eight junctions plus one dedicated pedestrian hub per world")
	for index, a in ipairs(structural) do
		for other = index + 1, #structural do
			local b = structural[other]
			if close(topOf(a), topOf(b)) then
				assert(not overlap(rectangle(a), rectangle(b)), "Coplanar surface intersection: " .. a:GetFullName() .. " / " .. b.Name)
			end
		end
	end
	print("[HTC VISUAL] island", island.Name, "layers 0/-2/-14; surfaces", #structural, "junctions", junctionCount, "PASS")
end
assert(islandCount == 3 and surfaceCount == 500, "All three worlds were audited")
assert(roadCount == 64 and paintedRoads == roadCount, "All road segments carry surface paint")

local plotCount = 0
for _, plot in ipairs(world.Plots:GetChildren()) do
	plotCount += 1
	local origin = plot:GetAttribute("Origin")
	assert(typeof(origin) == "CFrame" and close(origin.Position.Y, 0), "Plot origin contract is preserved")
	assert(plot:FindFirstChild("Spawn") and plot:FindFirstChild("BasePoint"), "Plot spawn and anchor exist")
	local corners = {}
	for _, corner in ipairs({Vector3.new(-45, 0, -45), Vector3.new(45, 0, -45), Vector3.new(45, 0, 45), Vector3.new(-45, 0, 45)}) do
		local position = origin:PointToWorldSpace(corner)
		assert(Vector2.new(position.X, position.Z).Magnitude < 380, "Plot fits on the island")
		table.insert(corners, Vector2.new(position.X, position.Z))
	end
	for _, surface in ipairs(downtownSurfaces) do
		assert(not overlap(corners, rectangle(surface)), "City paving must not occupy a reserved plot")
	end
end
assert(plotCount == 6, "Exactly six free plots remain")

local points, anchors, signs = 0, 0, 0
for _, model in ipairs(world.Hackables:GetChildren()) do
	points += 1
	assert(model.PrimaryPart, "Every hackable has an accessible prompt part")
	local anchor = model:FindFirstChild("StatusAnchor", true)
	assert(anchor and anchor:IsA("Attachment"), "Every hackable provides an explicit status anchor")
	anchors += 1
	local kind = model:GetAttribute("ObjectType")
	if kind == "Shop" or kind == "Cafe" or kind == "Telecom" or kind == "Bank" or kind == "Tower" then
		local localPosition = model:GetPivot():PointToObjectSpace(anchor.WorldPosition)
		assert(close(localPosition.Y, 4.5) and localPosition.X < -4, "Building status mount remains beside the entry below facade signs")
	end
	for _, item in ipairs(model:GetDescendants()) do
		if item:IsA("SurfaceGui") then
			assert(item.AlwaysOnTop == false and item.MaxDistance <= 180, "Facade signs obey depth and bounded reading distance")
			signs += 1
		end
	end
end
assert(points == 122 and anchors == points, "Hacking content and status mount count are preserved")
assert(#world.Portals:GetChildren() == 6 and #world.Capsules:GetChildren() == 3, "Travel and capsules remain available")
local bloom = game.Lighting:FindFirstChild("HTCBloom")
assert(bloom and bloom.Intensity <= 0.1 and bloom.Threshold >= 2, "Bloom leaves bright geometry readable")

local totalParts = 0
for _, item in ipairs(world:GetDescendants()) do
	if item:IsA("BasePart") then totalParts += 1 end
end
assert(totalParts < 14000, "Static world remains within the procedural geometry budget")
assert(world:GetAttribute("DetailSafetyAuditPassed") == true, "Detail safety audit completed")
print("[HTC VISUAL] detail levels",world:GetAttribute("DetailLevel2Count"),world:GetAttribute("DetailLevel3Count"),"shadowless parts",world:GetAttribute("ShadowlessPartCount"))
print("[HTC VISUAL] PASS", islandCount, "islands", surfaceCount, "surfaces", roadCount, "painted roads", plotCount, "clear plots", anchors, "status anchors", signs, "physical signs", totalParts, "parts")
