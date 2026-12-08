-- Studio-only inspection of actual generated tycoons. Run after choosing a
-- faction in the production visual-session fixture. No profile/world mutation.
assert(game:GetService("RunService"):IsStudio(), "Glass-label check is Studio-only")
local world = workspace:FindFirstChild("HackTheCity")
assert(world and world:GetAttribute("Ready"), "Build the production world first")
local assertions, testedPlots, checkedPanes, checkedScreens = 0, 0, 0, 0
local function check(condition, message)
    assert(condition, "[HTC GLASS LABEL] " .. message)
    assertions += 1
end
local function close(a, b)
    return math.abs(a - b) < 0.001
end
local paneNames = {SideGlass = true, RearGlass = true, FrontGlass = true, OwnerLaserDoor = true}
local screenFaces = {
    FloorLabel = Enum.NormalId.Front, DoorLabel = Enum.NormalId.Front,
    IncomeCounter = Enum.NormalId.Front, EntryMark = Enum.NormalId.Top,
    LiftLabel = Enum.NormalId.Left, GroundMark = Enum.NormalId.Left,
    CollectorLabel = Enum.NormalId.Front,
}

-- An include filter isolates this tycoon from adjacent city props. The ray
-- inspects real Roblox collision geometry; only authored see-through panes
-- may be removed from the query. Solid slabs/supports always remain blockers.
local function trace(structure, startPoint, endPoint)
    local candidates = {}
    for _, item in ipairs(structure:GetDescendants()) do
        if item:IsA("BasePart") and item.CanQuery then
            table.insert(candidates, item)
        end
    end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Include
    params.IgnoreWater = true
    local panes = 0
    for _ = 1, 12 do
        params.FilterDescendantsInstances = candidates
        local hit = workspace:Raycast(startPoint, endPoint - startPoint, params)
        if not hit then return nil, panes end
        local item = hit.Instance
        if item:GetAttribute("HTCLabelTransparent") ~= true or item.Transparency < 0.5 then
            return item, panes
        end
        check(item.Material == Enum.Material.SmoothPlastic and paneNames[item.Name], "only non-refractive authored panes permit label rays")
        panes += 1
        local index = table.find(candidates, item)
        check(index ~= nil, "ray skip removes only its actual hit")
        table.remove(candidates, index)
    end
    error("[HTC GLASS LABEL] Unexpected transparent layer count")
end

for _, plot in ipairs(world.Plots:GetChildren()) do
    local structure = plot:FindFirstChild("Tycoon")
    local panel = structure and structure:FindFirstChild("IncomePanel")
    if structure and panel then
        testedPlots += 1
        local origin = plot:GetAttribute("Origin")
        local floorCount = plot:GetAttribute("FloorCount")
        local paneCount = 0
        check(typeof(origin) == "CFrame" and type(floorCount) == "number", "plot origin and floor count are available")
        for _, item in ipairs(structure:GetDescendants()) do
            if item:IsA("BasePart") then
                local isPane = paneNames[item.Name] == true
                if isPane then
                    paneCount += 1
                    checkedPanes += 1
                    check(item.Material == Enum.Material.SmoothPlastic, "base glazing does not use the refractive Glass pass")
                    check(close(item.Reflectance, 0.025), "base glazing retains a restrained surface highlight")
                    check(item:GetAttribute("HTCLabelTransparent") == true, "base glazing explicitly opts into label-ray transparency")
                    check(item.CanCollide and item.CanQuery, "visible glazing preserves physical walls and query geometry")
                    local expected = item.Name == "OwnerLaserDoor" and 0.9 or 0.72
                    if item.Name == "FrontGlass" then
                        expected = item.Parent.Name == "Floor1" and 0.68 or 0.74
                    end
                    check(close(item.Transparency, expected), "authored glass transparency is preserved")
                else
                    check(item:GetAttribute("HTCLabelTransparent") == nil, "solid geometry and decorative volumes cannot opt out of label occlusion")
                end
            elseif item:IsA("SurfaceGui") and screenFaces[item.Name] then
                checkedScreens += 1
                check(not item.AlwaysOnTop, "physical panel text remains depth tested")
                check(item.Face == screenFaces[item.Name], "physical panel uses the authored front/left/top face")
                check(item.MaxDistance > 0 and item.MaxDistance <= 85, "physical screens have bounded reading distance")
                check(item.Parent:IsA("BasePart") and item.Parent.Transparency == 0, "critical panel has an opaque physical carrier")
                check(item:GetAttribute("HTCGlassReadable") == nil, "material fix requires no screen overlay")
            elseif item:IsA("BillboardGui") then
                check(not item.AlwaysOnTop and item.MaxDistance <= 42, "nearby labels preserve ordinary solid-wall occlusion")
                check(item:GetAttribute("HTCManagedLabel") == true, "nearby labels remain in clutter arbitration")
            end
        end
        check(paneCount == floorCount * 4 + 2, "all windows and exactly one owner door use readable glazing")
        local door = structure.OwnerLaserDoor
        check(door.CollisionGroup == "HTC_Door" .. plot:GetAttribute("Id"), "owner-only door collision group is preserved")
        check(door:GetAttribute("OwnerUserId") == plot:GetAttribute("OwnerUserId"), "owner door identity is preserved")
        check(panel.IncomeCounter.Display.Text:find("PASSIVE INCOME", 1, true) ~= nil, "the reported income panel contains its live text")

        local face = panel.CFrame:PointToWorldSpace(Vector3.new(0, 0, -panel.Size.Z / 2))
        local frontCamera = origin:PointToWorldSpace(Vector3.new(29, 4.8, -60))
        local sideCamera = origin:PointToWorldSpace(Vector3.new(60, 4.8, -32))
        local frontBlocker, frontPanes = trace(structure, frontCamera, face)
        local sideBlocker, sidePanes = trace(structure, sideCamera, face)
        check(not frontBlocker and frontPanes >= 1, "outside front view reaches the income screen through glazing")
        check(not sideBlocker and sidePanes >= 1, "outside side view reaches the income screen through glazing")
        check((frontCamera - face):Dot(panel.CFrame.LookVector) > 0, "outside front camera views the actual screen face")
        local behind = panel.CFrame:PointToWorldSpace(Vector3.new(0, 0, 10))
        check((behind - face):Dot(panel.CFrame.LookVector) < 0, "opposite camera is behind the physical face")

        local above = origin:PointToWorldSpace(Vector3.new(29, 30, -32))
        local floorBlocker = trace(structure, above, face)
        check(floorBlocker and (floorBlocker.Name == "FloorSlab" or floorBlocker.Name == "Roof"), "upper-level view is blocked by a solid floor or roof")
        print("[HTC GLASS LABEL] plot", plot.Name, "floors", floorCount, "panes", paneCount, "front/side/floor rays PASS")
    end
end
check(testedPlots > 0, "choose a faction to create a real tycoon before running this test")
check(checkedScreens >= 4, "critical physical panels were inspected")
print("[HTC GLASS LABEL] PASS", testedPlots, "plots", checkedPanes, "panes", checkedScreens, "screens", assertions, "assertions")
