-- Procedural cosmetics and character poses; this script never awards progress.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local Lighting = game:GetService("Lighting")
local player = Players.LocalPlayer
local Config = require(ReplicatedStorage:WaitForChild("1_GameConfig"))
local Models = require(ReplicatedStorage:WaitForChild("2_ProceduralModels"))
local remotes = ReplicatedStorage:WaitForChild("HTCRemotes")
local vfxRemote = remotes:WaitForChild("VFX")
local CYAN = Color3.fromRGB(75, 233, 255)
local LIME = Color3.fromRGB(187, 255, 91)
local GOLD = Color3.fromRGB(255, 217, 83)
local RED = Color3.fromRGB(255, 91, 115)
local WHITE = Color3.fromRGB(246, 253, 255)
local INK = Color3.fromRGB(17, 29, 49)
local function refreshEffectPalette()
	local key=player:GetAttribute("HTCColorPalette")
	local choices={
		Default={{75,233,255},{187,255,91},{255,217,83},{255,91,115}},
		Deuteranopia={{92,197,255},{255,221,112},{245,188,98},{255,153,191}},
		Protanopia={{106,203,255},{242,218,102},{222,191,255},{255,163,214}},
		Tritanopia={{107,242,214},{246,185,203},{221,219,253},{255,144,138}},
	}
	local values=choices[key] or choices.Default
	CYAN=Color3.fromRGB(table.unpack(values[1]));LIME=Color3.fromRGB(table.unpack(values[2]))
	GOLD=Color3.fromRGB(table.unpack(values[3]));RED=Color3.fromRGB(table.unpack(values[4]))
end
refreshEffectPalette()
local records = {}
local playerConnections = {}
local globalConnections = {}
local navigation = nil
local loosePartCount = 0
local timelines = {}
local MAX_TRANSIENT_PARTS = 240
local MAX_TIMELINES = 36
local EFFECT_DISTANCE = 230
local tau = math.pi * 2
local random = Random.new()
local alive = true
local reducedMotion = player:GetAttribute("HTCReducedMotion") == true
local liteVisuals = player:GetAttribute("HTCVisualQuality") == "Lite"
local function refreshVisualPreferences()
	reducedMotion = player:GetAttribute("HTCReducedMotion") == true
	liteVisuals = player:GetAttribute("HTCVisualQuality") == "Lite"
end
table.insert(globalConnections, player:GetAttributeChangedSignal("HTCReducedMotion"):Connect(refreshVisualPreferences))
table.insert(globalConnections, player:GetAttributeChangedSignal("HTCVisualQuality"):Connect(refreshVisualPreferences))
local oldEffects = workspace:FindFirstChild("HTCClientEffects")
if oldEffects then oldEffects:Destroy() end
local effects = Instance.new("Folder")
effects.Name = "HTCClientEffects"
effects.Parent = workspace

-- Only explicitly marked, non-physical decoration can be culled. Registries are
-- maintained on insertion/removal; no scene traversal runs in the render loop.
local detailParts, detailIndices = {}, {}
local worldLights, lightIndices = {}, {}
local qualityEffects = {}
local qualityElapsed = 0
local originalGlobalShadows = Lighting.GlobalShadows
local function belongsToCity(instance)
	local city = workspace:FindFirstChild("HackTheCity")
	return city and instance:IsDescendantOf(city)
end
local function cacheQualityObject(instance)
	if not belongsToCity(instance) then return end
	if instance:IsA("BasePart") then
		local level = instance:GetAttribute("HTCDetailLevel")
		if (level == 2 or level == 3) and not detailIndices[instance]
			and not instance.CanCollide and not instance.CanQuery and not instance.CanTouch then
			table.insert(detailParts, {Part = instance, Level = level, Original = instance.LocalTransparencyModifier})
			detailIndices[instance] = #detailParts
		end
	elseif instance:IsA("Light") and not lightIndices[instance] then
		table.insert(worldLights, {Light = instance, Enabled = instance.Enabled, Shadows = instance.Shadows, Brightness=instance.Brightness})
		lightIndices[instance] = #worldLights
	end
end
local function removeQualityObject(instance)
	local index = detailIndices[instance]
	if index then
		local entry, last = detailParts[index], detailParts[#detailParts]
		if instance.Parent then instance.LocalTransparencyModifier = entry.Original end
		detailParts[index] = last
		detailParts[#detailParts] = nil
		detailIndices[instance] = nil
		if last ~= entry then detailIndices[last.Part] = index end
	end
	index = lightIndices[instance]
	if index then
		local entry, last = worldLights[index], worldLights[#worldLights]
		if instance.Parent then instance.Enabled, instance.Shadows, instance.Brightness = entry.Enabled, entry.Shadows, entry.Brightness end
		worldLights[index] = last
		worldLights[#worldLights] = nil
		lightIndices[instance] = nil
		if last ~= entry then lightIndices[last.Light] = index end
	end
end
local function cacheQualityEffect(effect)
	if effect.Name == "HTCBloom" or effect.Name == "HTCSun" then
		if effect:IsA("PostEffect") and qualityEffects[effect] == nil then qualityEffects[effect] = effect.Enabled end
	end
end
for _, effect in ipairs(Lighting:GetChildren()) do cacheQualityEffect(effect) end
table.insert(globalConnections, Lighting.ChildAdded:Connect(cacheQualityEffect))
table.insert(globalConnections, Lighting.ChildRemoved:Connect(function(effect) qualityEffects[effect] = nil end))
local function updateWorldQuality(dt)
	qualityElapsed += dt
	if qualityElapsed < 0.35 then return end
	qualityElapsed %= 0.35
	local camera = workspace.CurrentCamera
	if not camera then return end
	local position, hidden = camera.CFrame.Position, 0
	for _, entry in ipairs(detailParts) do
		local item = entry.Part
		if item.Parent then
			local modifier = 1
			if not liteVisuals then
				local distance = (item.Position - position).Magnitude
				local near, far = entry.Level == 3 and 100 or 180, entry.Level == 3 and 155 or 260
				-- Quantized distance fade avoids tiny property writes every frame.
				modifier = math.floor(math.clamp((distance - near) / (far - near), 0, 1) * 8 + 0.5) / 8
			end
			modifier = math.max(entry.Original, modifier)
			if item.LocalTransparencyModifier ~= modifier then item.LocalTransparencyModifier = modifier end
			if modifier >= 1 then hidden += 1 end
		end
	end
	local candidates = {}
	for _, entry in ipairs(worldLights) do
		local light = entry.Light
		local parent = light.Parent
		local origin = parent and (parent:IsA("Attachment") and parent.WorldPosition or parent:IsA("BasePart") and parent.Position)
		if origin and entry.Enabled then
			local distance = (origin - position).Magnitude
			if distance <= (liteVisuals and 75 or 160) + light.Range then
				table.insert(candidates, {Entry = entry, Distance = distance})
			end
		end
	end
	table.sort(candidates, function(a, b) return a.Distance < b.Distance end)
	local selected = {}
	local active = math.min(#candidates, liteVisuals and 6 or 16)
	for index = 1, active do selected[candidates[index].Entry] = true end
	for _, entry in ipairs(worldLights) do
		if entry.Light.Parent then
			local isBaseButton = entry.Light.Name == "AffordabilityLight" and entry.Light.Parent:IsA("BasePart") and (entry.Light.Parent.Position - position).Magnitude <= 95
			entry.Light.Enabled = selected[entry] == true or isBaseButton
			entry.Light.Shadows = entry.Shadows and not liteVisuals
			entry.Light.Brightness=entry.Brightness*(workspace:GetAttribute("HTCEventKind")=="Blackout" and .35 or 1)
		end
	end
	Lighting.GlobalShadows = originalGlobalShadows and not liteVisuals
	for effect, enabled in pairs(qualityEffects) do
		if effect.Parent then effect.Enabled = enabled and not liteVisuals end
	end
	player:SetAttribute("HTCDetailHidden", hidden)
	player:SetAttribute("HTCDetailTotal", #detailParts)
	player:SetAttribute("HTCActiveLights", active)
	local city = workspace:FindFirstChild("HackTheCity")
	player:SetAttribute("HTCQualityReady", city ~= nil and city:GetAttribute("Ready") == true)
end

local statusLights = {}
local statusIndices = {}
local statusCursor = 1
local statusElapsed = 0
local STATUS_INTERVAL = 0.18
local STATUS_CHECK_BUDGET = 192
local function cacheStatusLight(instance)
	if instance.Name ~= "StatusLight" or not instance:IsA("BasePart") or statusIndices[instance] then return end
	local city = workspace:FindFirstChild("HackTheCity")
	if not city or not instance:IsDescendantOf(city) then return end
	local entry = {
		Part = instance, OriginalModifier = instance.LocalTransparencyModifier,
		Phase = random:NextNumber(0, math.pi * 2), Frequency = random:NextNumber(5, 9),
	}
	table.insert(statusLights, entry)
	statusIndices[instance] = #statusLights
end
local function removeStatusLight(instance)
	local index = statusIndices[instance]
	if not index then return end
	local entry = statusLights[index]
	if instance.Parent then instance.LocalTransparencyModifier = entry.OriginalModifier end
	local last = statusLights[#statusLights]
	statusLights[index] = last
	statusLights[#statusLights] = nil
	statusIndices[instance] = nil
	if last ~= entry then statusIndices[last.Part] = index end
	statusCursor = math.clamp(statusCursor, 1, math.max(1, #statusLights))
end
local function updateStatusLights(dt)
	statusElapsed += dt
	if statusElapsed < STATUS_INTERVAL then return end
	statusElapsed %= STATUS_INTERVAL
	local camera = workspace.CurrentCamera
	if not camera or #statusLights == 0 then return end
	local position = camera.CFrame.Position
	local time = os.clock()
	for _ = 1, math.min(STATUS_CHECK_BUDGET, #statusLights) do
		if statusCursor > #statusLights then statusCursor = 1 end
		local entry = statusLights[statusCursor]
		local bulb = entry.Part
		local modifier = entry.OriginalModifier
		if bulb.Parent and (bulb.Position - position).Magnitude <= 180 then
            local dim = reducedMotion and 0.16 or 0.12 + (math.sin(time * entry.Frequency * 0.55 + entry.Phase) + 1) * 0.16
			modifier = math.max(modifier, dim)
		end
		if bulb.Parent and bulb.LocalTransparencyModifier ~= modifier then bulb.LocalTransparencyModifier = modifier end
		statusCursor += 1
	end
end

local function make(className, properties, parent)
	local instance = Instance.new(className)
	for key, value in pairs(properties or {}) do instance[key] = value end
	instance.Parent = parent
	return instance
end
local function part(parent, name, size, cf, color, material, transparency)
	return make("Part", {
		Name = name, Size = size, CFrame = cf, Color = color or CYAN,
		Material = material or Enum.Material.Neon, Transparency = transparency or 0,
		Anchored = true, CanCollide = false, CanTouch = false, CanQuery = false,
		CastShadow = false, Massless = true, TopSurface = Enum.SurfaceType.Smooth,
		BottomSurface = Enum.SurfaceType.Smooth,
	}, parent)
end

-- World labels compete for actual screen space, rather than piling up over signs.
local worldLabels = {}
local labelIndices = {}
local labelElapsed = 0
local labelSerial = 0
local shownPrompts = {}
local labelRayParams = RaycastParams.new()
labelRayParams.FilterType = Enum.RaycastFilterType.Exclude
labelRayParams.IgnoreWater = true
-- BEGIN LABEL SIGHT HELPER
local function hasLabelLineOfSight(origin, position, baseExclusions)
	local exclusions = table.clone(baseExclusions)
	-- Only our explicitly marked clear panes are transparent to label visibility.
	-- Recast the full segment so a wall behind the pane still blocks the card.
	for _ = 1, 8 do
		labelRayParams.FilterDescendantsInstances = exclusions
		local hit = workspace:Raycast(origin, position - origin, labelRayParams)
		if not hit then return true end
		local obstacle = hit.Instance
		if not obstacle:IsA("BasePart") or obstacle:GetAttribute("HTCLabelTransparent") ~= true
			or obstacle.Transparency < 0.5 then return false end
		table.insert(exclusions, obstacle)
	end
	return false
end
-- END LABEL SIGHT HELPER
local originalPromptEnabled = ProximityPromptService.Enabled
local originalPromptLimit = ProximityPromptService.MaxPromptsVisible
ProximityPromptService.MaxPromptsVisible = 1
local focusHighlight = make("Highlight", {
	Name = "HTCInteractionFocus", Enabled = false, DepthMode = Enum.HighlightDepthMode.Occluded,
	FillTransparency = 0.96, OutlineTransparency = 0.18, FillColor = CYAN, OutlineColor = CYAN,
}, effects)
local function registerWorldLabel(gui)
	if not gui:IsA("BillboardGui") or not gui:GetAttribute("HTCManagedLabel") or labelIndices[gui] then return end
	labelSerial += 1
	local entry = {Gui = gui, OriginalEnabled = gui.Enabled, Serial = labelSerial, Visible = false}
	table.insert(worldLabels, entry)
	labelIndices[gui] = #worldLabels
	gui.Enabled = false
end
local function removeWorldLabel(gui)
	local index = labelIndices[gui]
	if not index then return end
	local entry = worldLabels[index]
	if gui.Parent then gui.Enabled = entry.OriginalEnabled end
	local last = worldLabels[#worldLabels]
	worldLabels[index] = last
	worldLabels[#worldLabels] = nil
	labelIndices[gui] = nil
	if last ~= entry then labelIndices[last.Gui] = index end
end
local function labelPosition(gui, camera)
	local target = gui.Adornee or gui.Parent
	local position
	if target:IsA("Attachment") then position = target.WorldPosition
	elseif target:IsA("BasePart") then position = target.Position
	else return nil end
	local offset = gui.StudsOffset
	return position + gui.StudsOffsetWorldSpace + camera.CFrame.RightVector * offset.X
		+ camera.CFrame.UpVector * offset.Y - camera.CFrame.LookVector * offset.Z
end
local function rectanglesOverlap(a, b)
	return a.Left < b.Right + 8 and a.Right + 8 > b.Left
		and a.Top < b.Bottom + 6 and a.Bottom + 6 > b.Top
end
local function updateWorldLabels(dt)
	labelElapsed += dt
	if labelElapsed < 0.14 then return end
	labelElapsed = 0
	local camera = workspace.CurrentCamera
	if not camera then return end
	local hidden = player:GetAttribute("HTCMenuOpen") == true or player:GetAttribute("HTCQTEActive") == true or player:GetAttribute("HTCPhotoMode") == true
	ProximityPromptService.Enabled = originalPromptEnabled and not hidden
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local origin = root and root.Position or camera.CFrame.Position
	local viewport = camera.ViewportSize
	local candidates = {}
	local focusedModels = {}
	for prompt in pairs(shownPrompts) do
		if prompt.Parent and prompt.Enabled then
			local model = prompt:FindFirstAncestorOfClass("Model")
			if model then focusedModels[model] = true end
		end
	end
	local rayExclusions = {effects}
	if player.Character then table.insert(rayExclusions, player.Character) end
	for _, entry in ipairs(worldLabels) do
		local gui = entry.Gui
		local position = gui.Parent and labelPosition(gui, camera)
		local eligible = entry.OriginalEnabled and not hidden and position and gui:GetAttribute("HTCLabelAllowed") ~= false
		local cityLabel = gui:GetAttribute("HTCLabelGroup") == "City"
		if cityLabel and focusedModels[gui:FindFirstAncestorOfClass("Model")] then eligible = false end
		if eligible then
			local distance = (position - origin).Magnitude
			local range = gui:GetAttribute("HTCLodRange") or 64
			local point, onScreen = camera:WorldToViewportPoint(position)
			local edgeX = camera:WorldToViewportPoint(position + camera.CFrame.RightVector * gui.Size.X.Scale / 2)
			local edgeY = camera:WorldToViewportPoint(position + camera.CFrame.UpVector * gui.Size.Y.Scale / 2)
			local halfWidth = math.abs(edgeX.X - point.X) + gui.Size.X.Offset / 2
			local halfHeight = math.abs(edgeY.Y - point.Y) + gui.Size.Y.Offset / 2
			local rect = {Left = point.X - halfWidth, Right = point.X + halfWidth, Top = point.Y - halfHeight, Bottom = point.Y + halfHeight}
			if onScreen and distance < range and point.Z > 0 and rect.Left > 8 and rect.Right < viewport.X - 8
				and rect.Top > (viewport.Y < 450 and 58 or 105) and rect.Bottom < viewport.Y - (viewport.X < 700 and 128 or 76) then
				if cityLabel then
					if not hasLabelLineOfSight(camera.CFrame.Position, position, rayExclusions) then continue end
				end
				table.insert(candidates, {Entry = entry, Rect = rect, Group = gui:GetAttribute("HTCLabelGroup"),
					Score = (gui:GetAttribute("HTCLabelPriority") or 1) * 10 - distance + (entry.Visible and 4 or 0)})
			end
		end
	end
	table.sort(candidates, function(a, b)
		if a.Score == b.Score then return a.Entry.Serial < b.Entry.Serial end
		return a.Score > b.Score
	end)
	local chosen, rectangles, cityCount = {}, {}, 0
	local limit = viewport.X < 700 and 3 or 6
	for _, candidate in ipairs(candidates) do
		local overlaps = false
		for _, rect in ipairs(rectangles) do
			if rectanglesOverlap(candidate.Rect, rect) then overlaps = true break end
		end
		if not overlaps and #rectangles < limit and (candidate.Group ~= "City" or cityCount < 3) then
			chosen[candidate.Entry] = true
			table.insert(rectangles, candidate.Rect)
			if candidate.Group == "City" then cityCount += 1 end
		end
	end
	for _, entry in ipairs(worldLabels) do
		entry.Visible = chosen[entry] == true
		if entry.Gui.Parent then entry.Gui.Enabled = entry.Visible end
	end
	local focus, bestDistance = nil, math.huge
	if not hidden then
		for prompt in pairs(shownPrompts) do
			if not prompt.Parent then shownPrompts[prompt] = nil continue end
			local target = prompt.Parent
			if target:IsA("Attachment") then target = target.Parent end
			if target:IsA("BasePart") and prompt.Enabled then
				local distance = (target.Position - origin).Magnitude
				if distance < bestDistance then focus, bestDistance = target, distance end
			end
		end
	end
	-- A single soft outline confirms which object E will interact with.
	local model = focus and focus:FindFirstAncestorOfClass("Model")
	local outlineModel = model and (model:GetAttribute("ObjectId") or model:GetAttribute("CapsuleId") or model.Name == "UploadTerminal")
	focusHighlight.Adornee = outlineModel and model or focus
	focusHighlight.Enabled = focus ~= nil
	if model then
		local status = model:GetAttribute("State")
		local color = status == "HACKED" and RED or status == "PROTECTED" and CYAN or GOLD
		focusHighlight.OutlineColor, focusHighlight.FillColor = color, color
	end
end
table.insert(globalConnections, ProximityPromptService.PromptShown:Connect(function(prompt)
	if prompt:IsDescendantOf(workspace:FindFirstChild("HackTheCity") or effects) then shownPrompts[prompt] = true end
end))
table.insert(globalConnections, ProximityPromptService.PromptHidden:Connect(function(prompt) shownPrompts[prompt] = nil end))
local function factionColor(subject)
	if (player:GetAttribute("HTCColorPalette") or "Default")~="Default" then
		return subject:GetAttribute("Faction")=="Offensive" and RED or CYAN
	end
	local config = Config.Factions[subject:GetAttribute("Faction")]
	return config and config.Color or CYAN
end
local function getPart(character, names)
	for _, name in ipairs(names) do
		local found = character:FindFirstChild(name)
		if found and found:IsA("BasePart") then return found end
	end
	return character:FindFirstChild("HumanoidRootPart")
end
local function getObjectPosition(object)
	if tostring(typeof(object)) ~= "Instance" or not object.Parent then return nil end
	if object:IsA("Model") then return object.PrimaryPart and object.PrimaryPart.Position or object:GetPivot().Position end
	if object:IsA("BasePart") then return object.Position end
	return nil
end
local function attachment(parent, position, name)
	return make("Attachment", {Name = name or "HTCEffectAttachment", Position = position or Vector3.zero}, parent)
end
local function beam(parent, a, b, color, width)
	return make("Beam", {
		Name = "DataArc", Attachment0 = a, Attachment1 = b, FaceCamera = true,
		Color = ColorSequence.new(color or CYAN), Width0 = width or 0.13,
		Width1 = (width or 0.13) * 0.55, Segments = 10, LightEmission = 1,
		LightInfluence = 0, Transparency = NumberSequence.new(0.08),
	}, parent)
end
local transientPool, transientRegistry = {}, {}
local function recyclePart(item)
	if transientRegistry[item] ~= true then return end
	transientRegistry[item] = false
	loosePartCount = math.max(0, loosePartCount - 1)
	item:ClearAllChildren()
	item.Parent = nil
	if alive and #transientPool < 128 then
		item.Transparency = 1
		table.insert(transientPool, item)
	else
		transientRegistry[item] = nil
		item:Destroy()
	end
end
local function destroy(instance)
	if not instance then return end
	for _, child in ipairs(instance:GetDescendants()) do
		if transientRegistry[child] == true then recyclePart(child) end
	end
	if transientRegistry[instance] == true then recyclePart(instance) else instance:Destroy() end
end
local function closeEnough(position, distance)
	local camera = workspace.CurrentCamera
	return camera and (camera.CFrame.Position - position).Magnitude <= (distance or (liteVisuals and 140 or EFFECT_DISTANCE))
end
local function ease(value, style, direction)
	return TweenService:GetValue(math.clamp(value, 0, 1), style or Enum.EasingStyle.Quart, direction or Enum.EasingDirection.Out)
end
local function damp(current, target, speed, dt)
	return current + (target - current) * (1 - math.exp(-speed * dt))
end
local function transientPart(parent, name, size, cf, color, transparency)
	if not alive or loosePartCount >= (liteVisuals and 96 or MAX_TRANSIENT_PARTS) then return nil end
	local item = table.remove(transientPool)
	if not item then
		item = part(nil, name, size, cf, color, Enum.Material.Neon, transparency)
		item.Destroying:Once(function()
			if transientRegistry[item] == true then loosePartCount = math.max(0, loosePartCount - 1) end
			transientRegistry[item] = nil
		end)
	end
	item.Name, item.Size, item.CFrame, item.Color = name, size, cf, color or CYAN
	item.Transparency, item.LocalTransparencyModifier = transparency or 0, 0
	item.Shape, item.Material = Enum.PartType.Block, Enum.Material.Neon
	transientRegistry[item] = true
	item.Parent = parent
	loosePartCount += 1
	return item
end
local function adoptTransientModel(model)
	local parts = {}
	for _, item in ipairs(model:GetDescendants()) do
		if item:IsA("BasePart") then table.insert(parts, item) end
	end
	if loosePartCount + #parts > (liteVisuals and 96 or MAX_TRANSIENT_PARTS) then return false end
	for _, item in ipairs(parts) do
		loosePartCount += 1
		item.Destroying:Once(function() loosePartCount = math.max(0, loosePartCount - 1) end)
	end
	return true
end
local function finishTimeline(index)
	local timeline = table.remove(timelines, index)
	if not timeline then return end
	if timeline.Cleanup then timeline.Cleanup() end
	destroy(timeline.Folder)
end
local function timeline(folder, duration, update, owner, cleanup)
	if #timelines >= (liteVisuals and 12 or MAX_TIMELINES) then
		if cleanup then cleanup() end
		destroy(folder)
		return
	end
	table.insert(timelines, {Folder = folder, Started = os.clock(), Duration = duration, Update = update, Owner = owner, Cleanup = cleanup})
end
local function updateTimelines(time, dt)
	for index = #timelines, 1, -1 do
		local item = timelines[index]
		local owner = item.Owner
		local expired = not item.Folder.Parent or time - item.Started >= item.Duration
		local invalidOwner = owner and (records[owner.player] ~= owner or not owner.root.Parent or owner.humanoid.Health <= 0)
		if expired or invalidOwner then
			finishTimeline(index)
		elseif item.Update(time - item.Started, dt) == false then
			finishTimeline(index)
		end
	end
end
local function bezier(a, b, c, d, t)
	local inverse = 1 - t
	return a * inverse ^ 3 + b * 3 * inverse ^ 2 * t + c * 3 * inverse * t ^ 2 + d * t ^ 3
end
local function setVisible(model, visible)
	if not model then return end
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart") then
			descendant.LocalTransparencyModifier = visible and 0 or 1
		elseif descendant:IsA("SurfaceGui") or descendant:IsA("BillboardGui") then
			descendant.Enabled = visible
		elseif descendant:IsA("PointLight") or descendant:IsA("SpotLight") then
			descendant.Enabled = visible
		end
	end
end
local function prepareCosmetic(model, anchored)
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart") then
			descendant.Anchored = anchored
			descendant.Massless = true
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = false
			descendant.CastShadow = false
		elseif descendant:IsA("ProximityPrompt") then
			descendant:Destroy()
		end
	end
end
local function weldCosmetic(model, anchor, offset)
	model:PivotTo(anchor.CFrame * offset)
	prepareCosmetic(model, false)
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart") then
			make("WeldConstraint", {Name = "HTCCosmeticWeld", Part0 = anchor, Part1 = descendant}, descendant)
		end
	end
end
local function modelFactory(factory, ...)
	local ok, result = pcall(factory, ...)
	if ok and tostring(typeof(result)) == "Instance" and result:IsA("Model") then return result end
	warn("[HackTheCity] Cosmetic model creation failed: " .. tostring(result))
	return nil
end

local function burst(position, color, count, radius, duration)
	if reducedMotion or not closeEnough(position) then return end
	if liteVisuals then count = math.max(3, math.floor(count * 0.4)) end
	local container = make("Folder", {Name = "PacketBurst"}, effects)
	local particles = {}
	for index = 1, count do
		local scale = random:NextNumber(0.08, 0.19)
		local cube = transientPart(container, "DataSpark", Vector3.new(scale, scale, scale), CFrame.new(position), index % 4 == 0 and WHITE or color)
		if not cube then break end
		local angle = index * 2.399963
		local velocity = Vector3.new(math.cos(angle), random:NextNumber(0.3, 1.2), math.sin(angle)) * random:NextNumber(radius * 0.7, radius * 1.5)
		table.insert(particles, {Part = cube, Velocity = velocity, Spin = Vector3.new(random:NextNumber(-4, 4), random:NextNumber(-4, 4), random:NextNumber(-4, 4)), Scale = scale})
	end
	timeline(container, duration, function(age)
		local progress = age / duration
		for _, item in ipairs(particles) do
			local travel = item.Velocity * ease(progress, Enum.EasingStyle.Cubic) + Vector3.new(0, -radius * progress * progress * 0.32, 0)
			item.Part.CFrame = CFrame.new(position + travel) * CFrame.Angles(item.Spin.X * age, item.Spin.Y * age, item.Spin.Z * age)
			item.Part.Transparency = math.clamp((progress - 0.25) / 0.75, 0, 1)
			item.Part.Size = Vector3.one * math.max(0.035, item.Scale * (1 - progress * 0.7))
		end
	end)
end
local function ripple(position, color, radius, duration)
	if reducedMotion or liteVisuals or not closeEnough(position) then return end
	local ring = make("Model", {Name = "PulseRing"}, effects)
	local segments = {}
	for index = 1, 18 do
		local segment = transientPart(ring, "Arc", Vector3.new(0.2, 0.06, 0.08), CFrame.new(position), color)
		if not segment then break end
		table.insert(segments, segment)
	end
	timeline(ring, duration, function(age)
		local progress = age / duration
		local expansion = 0.35 + radius * ease(progress, Enum.EasingStyle.Cubic)
		for index, segment in ipairs(segments) do
			local angle = index / 18 * tau
			segment.CFrame = CFrame.new(position) * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, expansion)
			segment.Size = Vector3.new(expansion * 0.33, 0.045, 0.08 + (1 - progress) * 0.04)
			segment.Transparency = ease(progress, Enum.EasingStyle.Sine, Enum.EasingDirection.In)
		end
	end)
end
local function floatingText(position, text, color)
	if not closeEnough(position, 170) then return end
	local anchor = transientPart(effects, "RewardAnchor", Vector3.new(0.1, 0.1, 0.1), CFrame.new(position), WHITE, 1)
	if not anchor then return end
	local billboard = make("BillboardGui", {Size = UDim2.fromOffset(240, 60), AlwaysOnTop = true, LightInfluence = 0, MaxDistance = 140, Adornee = anchor}, anchor)
	local textLabel = make("TextLabel", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Font = Enum.Font.GothamBlack, TextSize = 26, Text = text, TextColor3 = color, TextStrokeColor3 = INK, TextStrokeTransparency = 0.1}, billboard)
	timeline(anchor, 1.5, function(age)
		anchor.Position = position + Vector3.new(0, reducedMotion and 0 or 2.8 * ease(age / 1.5, Enum.EasingStyle.Cubic), 0)
		local fade = math.clamp((age - 0.85) / 0.65, 0, 1)
		textLabel.TextTransparency = fade
		textLabel.TextStrokeTransparency = 0.15 + fade * 0.85
		billboard.Size = UDim2.fromOffset(reducedMotion and 240 or 240 * (0.88 + 0.12 * ease(age / 0.24, Enum.EasingStyle.Back)), 60)
	end)
end

local flashGui = make("ScreenGui", {Name = "HTCEffectOverlay", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 19}, player:WaitForChild("PlayerGui"))
local flashFrame = make("Frame", {BackgroundColor3 = RED, BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1)}, flashGui)
local flashTween
local function localFlash(color, strength)
	if reducedMotion then return end
	if liteVisuals then strength *= 0.5 end
	if flashTween then flashTween:Cancel() end
	flashFrame.BackgroundColor3 = color
	flashFrame.BackgroundTransparency = 1 - strength
	flashTween = TweenService:Create(flashFrame, TweenInfo.new(0.32), {BackgroundTransparency = 1})
	flashTween:Play()
end

local function createHologram(record)
	if record.hologram then return end
	local model = make("Model", {Name = "HolographicWorkbench"}, record.effectFolder)
	local color = factionColor(record.player)
	local base = part(model, "KeyboardPlane", Vector3.new(2.15, 0.07, 1.05), CFrame.new(), INK, Enum.Material.Glass, 0.28)
	model.PrimaryPart = base
	part(model, "FrontRail", Vector3.new(2.24, 0.05, 0.04), CFrame.new(0, 0.06, 0.55), color)
	part(model, "BackRail", Vector3.new(2.24, 0.05, 0.04), CFrame.new(0, 0.06, -0.55), color)
	part(model, "LeftRail", Vector3.new(0.04, 0.05, 1.1), CFrame.new(-1.1, 0.06, 0), color)
	part(model, "RightRail", Vector3.new(0.04, 0.05, 1.1), CFrame.new(1.1, 0.06, 0), color)
	local keys = {}
	local keyOffsets = {}
	for line = 1, 4 do
		for column = 1, 9 do
			local key = part(model, "Key" .. line .. "_" .. column, Vector3.new(0.17, 0.035, 0.15), CFrame.new(-0.9 + (column - 1) * 0.225, 0.07, -0.35 + (line - 1) * 0.22), color, Enum.Material.Neon, 0.35)
			table.insert(keys, key)
			table.insert(keyOffsets, key.CFrame)
		end
	end
	part(model, "SpaceKey", Vector3.new(0.8, 0.035, 0.12), CFrame.new(0, 0.07, 0.42), WHITE, Enum.Material.Neon, 0.2)
	local screen = part(model, "CodeScreen", Vector3.new(2.1, 1.12, 0.03), CFrame.new(0, 0.78, -0.64) * CFrame.Angles(math.rad(-12), 0, 0), INK, Enum.Material.Glass, 0.2)
	part(model, "ScreenTop", Vector3.new(2.18, 0.045, 0.055), CFrame.new(0, 1.33, -0.75), color)
	local surface = make("SurfaceGui", {Name = "LiveCode", Face = Enum.NormalId.Front, CanvasSize = Vector2.new(600, 320), LightInfluence = 0, AlwaysOnTop = false}, screen)
	local title = make("TextLabel", {BackgroundColor3 = color, BackgroundTransparency = 0.15, Size = UDim2.new(1, 0, 0, 48), Text = "CITY_LINK :: CONNECTED", TextColor3 = INK, Font = Enum.Font.Code, TextSize = 28}, surface)
	local code = make("TextLabel", {BackgroundTransparency = 1, Position = UDim2.fromOffset(20, 60), Size = UDim2.new(1, -40, 1, -70), Font = Enum.Font.Code, TextSize = 25, TextColor3 = color, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = "route.scan()\nhandshake -> secure\nbuffer.write(data)\nstatus: decoding..."}, surface)
	local ambient = make("PointLight", {Color = color, Brightness = 0.65, Range = 5, Shadows = false}, base)
	local scanline = part(model, "HoloScanline", Vector3.new(2, 0.025, 0.035), CFrame.new(0, 0.4, -0.7), WHITE, Enum.Material.Neon, 0.2)
	local statusBars = {}
	for index = 1, 5 do
		local item = part(model, "SignalColumn", Vector3.new(0.07, 0.12 + index * 0.06, 0.035), CFrame.new(1.25 + index * 0.12, 0.5, -0.7), color)
		table.insert(statusBars, item)
	end
	local pixel = part(model, "CursorPixel", Vector3.new(0.06, 0.06, 0.06), CFrame.new(-1.2, 0.7, -0.65), LIME)
	local fadeParts = {}
	for _, item in ipairs(model:GetDescendants()) do
		if item:IsA("BasePart") then table.insert(fadeParts, {Part = item, Transparency = item.Transparency}) end
	end
	model:PivotTo(record.root.CFrame * CFrame.new(0, 0.1, -1.7))
	record.hologram = model
	record.holoKeys = keys
	record.holoKeyOffsets = keyOffsets
	record.holoParts = fadeParts
	record.holoScanline = scanline
	record.holoCursor = pixel
	record.holoBars = statusBars
	record.holoPose = model:GetPivot()
	record.holoCode = code
	record.holoTitle = title
	record.holoLight = ambient
	record.nextKeyTime = 0
end
local function clearHologram(record)
	destroy(record.hackDestination)
	record.hackDestination = nil
	record.hackLink = nil
	record.hackSource = nil
	destroy(record.hologram)
	record.hologram, record.holoKeys, record.holoCode, record.holoParts = nil, nil, nil, nil
	record.holoBlend = 0
end
local function createStar(parent, color)
	local model = make("Model", {Name = "StunStar"}, parent)
	local core = part(model, "Core", Vector3.new(0.19, 0.19, 0.09), CFrame.new(), color)
	model.PrimaryPart = core
	for index = 1, 5 do
		local angle = index * math.pi * 2 / 5
		make("WedgePart", {
			Name = "StarPoint", Size = Vector3.new(0.12, 0.23, 0.08),
			CFrame = CFrame.new(math.sin(angle) * 0.16, math.cos(angle) * 0.16, 0) * CFrame.Angles(0, 0, -angle),
			Color = color, Material = Enum.Material.Neon, Anchored = true,
			CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false,
		}, model)
	end
	return model
end
local function createStars(record)
	if record.stars then return end
	record.stars = {}
	for index = 1, 5 do table.insert(record.stars, createStar(record.effectFolder, index % 2 == 0 and WHITE or GOLD)) end
	local halo = make("Model", {Name = "StunOrbit"}, record.effectFolder)
	local orbitParts = {}
	for index = 1, 12 do
		local angle = index * tau / 12
		local segment = part(halo, "HaloSegment", Vector3.new(0.58, 0.035, 0.045), CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, 1.12), GOLD, Enum.Material.Neon, 0.42)
		table.insert(orbitParts, segment)
	end
	record.stunHalo = halo
	record.stunOrbitParts = orbitParts
end
local function clearStars(record)
	for _, star in ipairs(record.stars or {}) do star:Destroy() end
	record.stars = nil
	destroy(record.stunHalo)
	record.stunHalo = nil
	record.stunOrbitParts = nil
end

local jointNames = {
	RightShoulder = {"RightShoulder", "Right Shoulder"},
	LeftShoulder = {"LeftShoulder", "Left Shoulder"},
	Neck = {"Neck"}, Root = {"RootJoint", "Root"}, Waist = {"Waist"},
	RightHip = {"RightHip", "Right Hip"}, LeftHip = {"LeftHip", "Left Hip"},
	RightKnee = {"RightKnee"}, LeftKnee = {"LeftKnee"},
	RightElbow = {"RightElbow"}, LeftElbow = {"LeftElbow"},
	RightWrist = {"RightWrist"}, LeftWrist = {"LeftWrist"},
}
local function discoverJoints(character)
	local joints = {}
	local motors = {}
	for _, descendant in ipairs(character:GetDescendants()) do
		if descendant:IsA("Motor6D") then motors[descendant.Name] = descendant end
	end
	for key, names in pairs(jointNames) do
		for _, name in ipairs(names) do
			local motor = motors[name]
			if motor then
				joints[key] = {Motor = motor, Base = motor.C0, Transform = motor.Transform, Offset = CFrame.new()}
				break
			end
		end
	end
	return joints
end
local function pose(record, name, offset, alpha)
	local joint = record.joints[name]
	if joint and joint.Motor.Parent then
		joint.Offset = joint.Offset:Lerp(offset, alpha)
		joint.Motor.C0 = joint.Base * joint.Offset
	end
end
local function restoreJoints(record)
	for _, joint in pairs(record.joints or {}) do
		if joint.Motor.Parent then
			joint.Motor.C0 = joint.Base
			joint.Motor.Transform = joint.Transform
		end
		joint.Offset = CFrame.new()
	end
end
local function animate(record, time, dt)
	local stunned = (tonumber(record.player:GetAttribute("StunnedUntil")) or 0) > workspace:GetServerTimeNow()
	local hacking = record.player:GetAttribute("Hacking") == true and not stunned
	local attacking = record.attackUntil > time and not stunned
	if record.weaponVisible ~= attacking then
		record.weaponVisible = attacking
		setVisible(record.weapon, attacking and not record.firstPerson and record.visible)
		setVisible(record.gadget, not attacking and not record.firstPerson and record.visible)
	end
	local alpha = 1 - math.exp(-dt * (stunned and 14 or attacking and 22 or 11))
	local velocity = record.root.CFrame:VectorToObjectSpace(record.root.AssemblyLinearVelocity)
	local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	record.movement = damp(record.movement or 0, math.clamp(speed / 18, 0, 1), 7, dt)
	local moving = record.movement
	local breathing = reducedMotion and 0 or math.sin(time * 2.2 + record.player.UserId % 7)
	local strafe = math.clamp(velocity.X / 24, -1, 1)
	local forward = math.clamp(-velocity.Z / 24, -1, 1)
	local offsets = {
		Root = CFrame.Angles(math.rad(-2.2) * forward, 0, math.rad(-2.5) * strafe),
		Waist = CFrame.Angles(math.rad(0.65) * breathing * (1 - moving), math.rad(-1.8) * strafe, 0),
		Neck = CFrame.Angles(math.rad(-0.6) * breathing, math.rad(2) * strafe, 0),
		RightShoulder = CFrame.Angles(math.rad(0.7) * breathing * (1 - moving), 0, math.rad(0.45) * breathing),
		LeftShoulder = CFrame.Angles(math.rad(-0.7) * breathing * (1 - moving), 0, math.rad(-0.45) * breathing),
	}
	if stunned then
		local shake = reducedMotion and 0 or math.sin(time * 28) * 0.018
		offsets.Root = CFrame.new(shake, record.r15 and -0.22 or -0.5, 0) * CFrame.Angles(math.rad(19), 0, reducedMotion and 0 or math.sin(time * 19) * 0.018)
		offsets.Waist = CFrame.Angles(math.rad(12), 0, math.rad(-3))
		offsets.Neck = CFrame.Angles(math.rad(16), reducedMotion and 0 or math.sin(time * 18) * 0.035, 0)
		offsets.RightShoulder = CFrame.Angles(math.rad(-35), 0, math.rad(15))
		offsets.LeftShoulder = CFrame.Angles(math.rad(-20), 0, math.rad(-25))
		offsets.RightElbow = CFrame.Angles(math.rad(-28), 0, 0)
		offsets.LeftElbow = CFrame.Angles(math.rad(-46), 0, 0)
		offsets.RightHip = CFrame.Angles(math.rad(-48), 0, 0)
		offsets.LeftHip = CFrame.Angles(math.rad(-22), 0, 0)
		offsets.RightKnee = CFrame.Angles(math.rad(82), 0, 0)
		offsets.LeftKnee = CFrame.Angles(math.rad(28), 0, 0)
		createStars(record)
	elseif hacking then
		local tap = reducedMotion and 0 or math.sin(time * 16) * 0.7 + math.sin(time * 25) * 0.3
		local leftTap = reducedMotion and 0 or math.sin(time * 12 + 1.4)
		offsets.RightShoulder = CFrame.Angles(math.rad(-54 + tap * 3.5), math.rad(-12 + math.sin(time * 2.5) * 3), math.rad(13))
		offsets.LeftShoulder = CFrame.Angles(math.rad(-61 + leftTap * 1.5), math.rad(12), math.rad(-13))
		offsets.RightElbow = CFrame.Angles(math.rad(-24 + tap * 5), 0, 0)
		offsets.LeftElbow = CFrame.Angles(math.rad(-30), 0, 0)
		offsets.RightWrist = CFrame.Angles(math.rad(10 + tap * 7), math.rad(math.sin(time * 4) * 5), 0)
		offsets.LeftWrist = CFrame.Angles(math.rad(8 + leftTap * 2), 0, 0)
		offsets.Neck = CFrame.Angles(math.rad(9 + breathing), math.sin(time * 1.7) * 0.025, 0)
		offsets.Root = CFrame.Angles(math.rad(-2), 0, math.rad(-1) * strafe)
		offsets.Waist = CFrame.Angles(math.rad(-2), math.rad(2) * math.sin(time * 1.3), 0)
		createHologram(record)
	elseif attacking then
		local progress = math.clamp((time - (record.attackStart or time)) / 0.64, 0, 1)
		local raise = ease(progress / 0.17, Enum.EasingStyle.Cubic)
		local recoil = math.exp(-math.max(0, progress - 0.18) * 7) * math.sin(math.max(0, progress - 0.18) * math.pi * 3)
		local release = 1 - ease((progress - 0.58) / 0.42, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		local strength = raise * release
		offsets.RightShoulder = CFrame.Angles(math.rad(-84 + recoil * 14) * strength, math.rad(-9) * strength, math.rad(9) * strength)
		offsets.LeftShoulder = CFrame.Angles(math.rad(-36) * strength, 0, math.rad(-12) * strength)
		offsets.RightElbow = CFrame.Angles(math.rad(-12 - recoil * 10) * strength, 0, 0)
		offsets.LeftElbow = CFrame.Angles(math.rad(-28) * strength, 0, 0)
		offsets.RightWrist = CFrame.Angles(math.rad(recoil * 8), 0, 0)
		offsets.Root = CFrame.Angles(math.rad(recoil * 3), math.rad(-7) * strength, math.rad(-2.5) * recoil)
		offsets.Waist = CFrame.Angles(0, math.rad(-5) * strength, 0)
		offsets.Neck = CFrame.Angles(0, math.rad(8) * strength, 0)
	end
	for name in pairs(record.joints) do pose(record, name, offsets[name] or CFrame.new(), alpha) end
	record.holoBlend = damp(record.holoBlend or 0, hacking and 1 or 0, hacking and 10 or 12, dt)
	if not hacking and record.hologram and record.holoBlend < 0.015 then clearHologram(record) end
	if not stunned and record.stars then clearStars(record) end
	record.restored = false
	return hacking, stunned
end

local function buildWeapon(record, hand)
	local defensive = record.player:GetAttribute("Faction") == "Defensive"
	local color = factionColor(record.player)
	local model = make("Model", {Name = defensive and "EMPTaser" or "GlitchBlaster"}, record.character)
	local body = part(model, "WeaponHousing", Vector3.new(0.48, 0.5, 1.1), CFrame.new(), INK, Enum.Material.SmoothPlastic)
	model.PrimaryPart = body
	part(model, "UpperShell", Vector3.new(0.53, 0.12, 1.08), CFrame.new(0, 0.3, 0), color, Enum.Material.SmoothPlastic)
	part(model, "HandGrip", Vector3.new(0.32, 0.6, 0.3), CFrame.new(0, -0.45, 0.28) * CFrame.Angles(math.rad(-12), 0, 0), INK, Enum.Material.SmoothPlastic)
	part(model, "GripBand", Vector3.new(0.35, 0.09, 0.33), CFrame.new(0, -0.56, 0.25), color)
	part(model, "TriggerGuard", Vector3.new(0.12, 0.26, 0.5), CFrame.new(0, -0.33, -0.05), color, Enum.Material.SmoothPlastic)
	part(model, "EnergyCell", Vector3.new(0.3, 0.3, 0.4), CFrame.new(0, 0, 0.65), defensive and GOLD or LIME, Enum.Material.Neon)
	part(model, "RearCellCap", Vector3.new(0.39, 0.39, 0.07), CFrame.new(0, 0, 0.89), color, Enum.Material.Metal)
	part(model, "TopSight", Vector3.new(0.12, 0.12, 0.2), CFrame.new(0, 0.43, -0.2), WHITE, Enum.Material.Neon)
	for side = -1, 1, 2 do
		part(model, "SidePlate", Vector3.new(0.04, 0.35, 0.8), CFrame.new(side * 0.27, 0, 0), color, Enum.Material.SmoothPlastic)
		for index = 1, 4 do
			part(model, "PowerVent", Vector3.new(0.05, 0.2, 0.06), CFrame.new(side * 0.3, 0, -0.3 + index * 0.15), defensive and GOLD or LIME)
		end
	end
	if defensive then
		for side = -1, 1, 2 do
			part(model, "TaserProng", Vector3.new(0.12, 0.12, 0.6), CFrame.new(side * 0.18, 0, -0.8), WHITE, Enum.Material.Metal)
			part(model, "ProngTip", Vector3.new(0.16, 0.16, 0.12), CFrame.new(side * 0.18, 0, -1.14), CYAN)
		end
	else
		for index = 1, 3 do
			part(model, "AccelerationCoil", Vector3.new(0.52 - index * 0.05, 0.52 - index * 0.05, 0.1), CFrame.new(0, 0, -0.58 - index * 0.14), index % 2 == 0 and LIME or color)
		end
	end
	weldCosmetic(model, hand, CFrame.new(0, record.r15 and -0.05 or -0.8, -0.25))
	setVisible(model, false)
	record.weapon = model
	record.weaponVisible = false
end

local function refreshWearables(record)
	if not record.character.Parent or not record.root.Parent then return end
	destroy(record.backpack)
	destroy(record.gadget)
	destroy(record.weapon)
	record.backpack, record.gadget = nil, nil
	record.weapon, record.weaponVisible = nil, false
	local faction = record.player:GetAttribute("Faction")
	if not faction then return end
	local backpack = modelFactory(Models.CreateBackpack, tonumber(record.player:GetAttribute("Backpack")) or 1, faction)
	if backpack then
		backpack.Name = "HTCBackpack"
		backpack.Parent = record.character
		local torso = getPart(record.character, {"UpperTorso", "Torso"})
		weldCosmetic(backpack, torso, CFrame.new(0, -0.12, 0.83) * CFrame.Angles(0, math.pi, 0))
		record.backpack = backpack
	end
	local gadget = modelFactory(Models.CreateGadget, tonumber(record.player:GetAttribute("Gadget")) or 1, faction)
	if gadget then
		gadget.Name = "HTCGadget"
		gadget.Parent = record.character
		local hand = getPart(record.character, {"RightHand", "Right Arm"})
		weldCosmetic(gadget, hand, CFrame.new(0, record.r15 and -0.12 or -0.85, -0.25) * CFrame.Angles(math.rad(-85), 0, 0))
		record.gadget = gadget
	end
	buildWeapon(record, getPart(record.character, {"RightHand", "Right Arm"}))
	record.fillLights = {}
	record.gearDisplays = {}
	if record.backpack then
		for _, item in ipairs(record.backpack:GetDescendants()) do
			if item:IsA("BasePart") and item.Name == "FillLight" then
				table.insert(record.fillLights, {Part = item, Color = item.Color})
			elseif item:IsA("TextLabel") and item.Parent and item.Parent.Parent and item.Parent.Parent.Name == "PackDisplay" then
				table.insert(record.gearDisplays, item)
			end
		end
	end
	record.nextGearUpdate = 0
end
local function updateGear(record, time)
	if time < (record.nextGearUpdate or 0) then return end
	record.nextGearUpdate = time + 0.15
	local capacity = math.max(1, tonumber(record.player:GetAttribute("Capacity")) or 64)
	local fraction = math.clamp((tonumber(record.player:GetAttribute("Ram")) or 0) / capacity, 0, 1)
	local pulse = record.capturePulse and math.clamp((record.capturePulse - time) * 2, 0, 1) or 0
	for index, item in ipairs(record.fillLights or {}) do
		if item.Part.Parent then
			local lit = fraction >= (index - 0.5) / math.max(1, #record.fillLights)
			item.Part.Color = lit and (fraction >= 1 and GOLD or item.Color):Lerp(WHITE, pulse * 0.65) or INK
			item.Part.Material = lit and Enum.Material.Neon or Enum.Material.SmoothPlastic
		end
	end
	for _, label in ipairs(record.gearDisplays or {}) do
		if label.Parent then
			label.Text = fraction >= 1 and "FULL\nUPLOAD" or "RAM\n" .. math.floor(fraction * 100) .. "%"
			label.TextColor3 = fraction >= 1 and GOLD or CYAN
		end
	end
end

local function decorateDrone(model, color)
	local rotors = {}
	for _, x in ipairs({-1.05, 1.05}) do
		local cf = CFrame.new(x, 0.6, 0.3)
		local rotor = part(model, "FlightRotor", Vector3.new(1.05, 0.035, 0.08), model:GetPivot() * cf, WHITE, Enum.Material.SmoothPlastic, 0.3)
		table.insert(rotors, {Part = rotor, Offset = cf})
	end
	local trails = {}
	for _, x in ipairs({-0.9, 0.9}) do
		local a = attachment(model.PrimaryPart, Vector3.new(x - 0.08, -0.7, 0.75), "DroneTrailLeft")
		local b = attachment(model.PrimaryPart, Vector3.new(x + 0.08, -0.7, 0.75), "DroneTrailRight")
		local trail = make("Trail", {
			Name = "IonWake", Attachment0 = a, Attachment1 = b, Color = ColorSequence.new(color),
			Lifetime = 0.2, MinLength = 0.05, FaceCamera = true, LightEmission = 0.8,
			Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1)}),
			WidthScale = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.65), NumberSequenceKeypoint.new(1, 0)}),
			Enabled = false,
		}, model)
		table.insert(trails, trail)
	end
	return rotors, trails
end
local function refreshDrones(record)
	for _, drone in ipairs(record.drones or {}) do destroy(drone.Model) end
	record.drones = {}
	local ids = record.player:GetAttribute("EquippedDroneIds")
	if type(ids) ~= "string" then return end
	for id in string.gmatch(ids :: string, "[^,]+") do
		if #record.drones >= Config.MaxEquippedDrones then break end
		local definition = Config.GetDrone(id)
		if definition then
			local model = modelFactory(Models.CreateDrone, id)
			if model then
				prepareCosmetic(model, true)
				model.Parent = record.effectFolder
				model:PivotTo(record.root.CFrame * CFrame.new(0, 2, 3))
				local rotors, trails = decorateDrone(model, definition.Color)
				table.insert(record.drones, {Model = model, Phase = #record.drones * 2.1, Position = model:GetPivot(), Velocity = Vector3.zero, Color = definition.Color, Rotors = rotors, Trails = trails})
			end
		end
	end
	record.visible = nil
end

local function updateDrones(record, time, dt, distance)
	local velocity = record.root.AssemblyLinearVelocity
	local localVelocity = record.root.CFrame:VectorToObjectSpace(velocity)
	for index, drone in ipairs(record.drones) do
		local side = index == 1 and -2.7 or index == 2 and 2.7 or 0
		local rear = index == 3 and 4.25 or 2.85
		local bob = reducedMotion and 0 or math.sin(time * 2.2 + drone.Phase) * 0.3 + math.sin(time * 0.83 + drone.Phase) * 0.08
		local sway = reducedMotion and 0 or math.cos(time * 1.5 + drone.Phase) * 0.17
		local target = (record.root.CFrame * CFrame.new(side + sway, 1.55 + bob + (index == 3 and 0.8 or 0), rear)).Position + velocity * 0.08
		local current = drone.Position.Position
		if (target - current).Magnitude > 45 then current, drone.Velocity = target, Vector3.zero end
		local omega = 7.5
		local displacement = current - target
		local decay = math.exp(-omega * dt)
		local step = (drone.Velocity + displacement * omega) * dt
		local position = target + (displacement + step) * decay
		drone.Velocity = (drone.Velocity - step * omega) * decay
		local bank = reducedMotion and 0 or math.clamp(-localVelocity.X * 0.008, -0.2, 0.2) + math.sin(time * 1.7 + drone.Phase) * 0.025
		local pitch = math.clamp(-localVelocity.Z * 0.006, -0.15, 0.15)
		local look = record.root.CFrame.LookVector
		local desired = CFrame.lookAt(position, position + look) * CFrame.Angles(reducedMotion and 0 or pitch, reducedMotion and 0 or math.sin(time * 0.9 + drone.Phase) * 0.08, bank)
		local rotation = drone.Position.Rotation:Lerp(desired.Rotation, 1 - math.exp(-dt * 6))
		drone.Position = CFrame.new(position) * rotation
		drone.Model:PivotTo(drone.Position)
		for _, rotor in ipairs(drone.Rotors) do
			rotor.Part.CFrame = drone.Position * rotor.Offset * CFrame.Angles(0, reducedMotion and 0 or time * 35 + drone.Phase, 0)
		end
		if not reducedMotion then
			local tierRing = drone.Model:FindFirstChild("TierRing")
			if tierRing and tierRing:IsA("Model") and tierRing.PrimaryPart then
				tierRing:PivotTo(drone.Position * CFrame.Angles(0.22, time * 2.4 + drone.Phase, 0))
			end
			local apexRing = drone.Model:FindFirstChild("ApexRing")
			if apexRing and apexRing:IsA("Model") and apexRing.PrimaryPart then
				apexRing:PivotTo(drone.Position * CFrame.Angles(-0.28, -time * 3.1 + drone.Phase, 0.18))
			end
		end
		for _, trail in ipairs(drone.Trails) do trail.Enabled = not liteVisuals and not reducedMotion and velocity.Magnitude > 4 and distance < 120 end
	end
end

local function clearNavigation()
	if navigation then
		destroy(navigation.Source)
		destroy(navigation.Destination)
		destroy(navigation.Container)
		navigation = nil
	end
end
local function findUploadTerminal()
	local city = workspace:FindFirstChild("HackTheCity")
	local plots = city and city:FindFirstChild("Plots")
	if not plots then return nil end
	for _, plot in ipairs(plots:GetChildren()) do
		if plot:GetAttribute("OwnerUserId") == player.UserId then
			local terminal = plot:FindFirstChild("UploadTerminal", true)
			if terminal then
				if terminal:IsA("BasePart") then return terminal end
				if terminal:IsA("Model") then return terminal.PrimaryPart or terminal:FindFirstChildWhichIsA("BasePart", true) end
			end
		end
	end
	return nil
end
local function findNavigationTarget()
	local worldId = tonumber(player:GetAttribute("World")) or 1
	if worldId == 1 then return findUploadTerminal(), "Upload" end
	local city = workspace:FindFirstChild("HackTheCity")
	local portals = city and city:FindFirstChild("Portals")
	if portals then
		for _, portal in ipairs(portals:GetChildren()) do
			if portal:IsA("Model") and portal:GetAttribute("WorldId") == worldId and portal:GetAttribute("Destination") == 1 then
				return portal.PrimaryPart, "Portal"
			end
		end
	end
	return nil, "Portal"
end
local function refreshNavigation()
	local ram = tonumber(player:GetAttribute("Ram")) or 0
	local capacity = tonumber(player:GetAttribute("Capacity")) or 64
	local record = records[player]
	local chosen=player:GetAttribute("HTCNavTarget")
	local custom=tostring(typeof(chosen))=="Vector3"
	if (not custom and (ram < capacity or capacity <= 0)) or not record or record.humanoid.Health <= 0 then clearNavigation() return end
	local target, route
	if custom then route="Waypoint" else target,route=findNavigationTarget() end
	local fallback
	if not custom and not target then
		local worldId=tonumber(player:GetAttribute("World")) or 1
		fallback=worldId==1 and player:GetAttribute("HTCUploadPosition") or workspace:GetAttribute("HTCWorldReturnPosition"..worldId)
		if tostring(typeof(fallback))~="Vector3" then clearNavigation() return end
	end
	if navigation and navigation.Source.Parent == record.root and ((custom and navigation.CustomPosition==chosen)
		or (not custom and not navigation.CustomPosition and ((fallback and navigation.FallbackPosition==fallback) or navigation.Target==target))) then return end
	clearNavigation()
	local container = make("Folder", {Name = "HomeNavigation"}, effects)
	if custom then target=part(container,"MapWaypoint",Vector3.one,CFrame.new(chosen),CYAN,Enum.Material.SmoothPlastic,1) end
	if fallback then target=part(container,"StreamedRouteTarget",Vector3.one,CFrame.new(fallback),GOLD,Enum.Material.SmoothPlastic,1) end
	local sourceAttachment = attachment(record.root, Vector3.new(0, 1.3, 0), "HTCHomeSource")
	local destinationAttachment = attachment(target, Vector3.new(0, 4, 0), "HTCHomeDestination")
	local path = beam(container, sourceAttachment, destinationAttachment, GOLD, 0.16)
	path.Name = "FullRAMHomeNavigation"
	path.Width1 = 0.36
	path.CurveSize0 = 4
	path.CurveSize1 = -4
	path.Segments = 24
	path.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(0.5, 0.3), NumberSequenceKeypoint.new(1, 0.1)})
	local softPath = beam(container, sourceAttachment, destinationAttachment, GOLD, 0.65)
	softPath.Width1 = 1
	softPath.CurveSize0, softPath.CurveSize1 = 4, -4
	softPath.Transparency = NumberSequence.new(0.86)
	softPath.Segments = 24
	local marker = make("BillboardGui", {Name = "HomeMarker", Adornee = target, AlwaysOnTop = true, Size = UDim2.fromOffset(184, 56), StudsOffsetWorldSpace = Vector3.new(0, 6, 0), MaxDistance = 5000}, container)
	local label = make("TextLabel", {BackgroundColor3 = INK, BackgroundTransparency = 0.12, Size = UDim2.fromScale(1, 1), Text = route == "Portal" and "DOWNTOWN PORTAL\nCARRY YOUR DATA BACK" or "UPLOAD AT YOUR BASE\nCARRY YOUR DATA HOME", TextColor3 = GOLD, TextSize = 16, Font = Enum.Font.GothamBlack}, marker)
	make("UICorner", {CornerRadius = UDim.new(0, 12)}, label)
	make("UIStroke", {Color = GOLD, Thickness = 1.5, Transparency = 0.2}, label)
	local packets = {}
	for index = 1, 5 do
		table.insert(packets, part(container, "NavigationPacket", Vector3.new(0.23, 0.23, 0.23), record.root.CFrame, GOLD))
	end
	navigation = {Source = sourceAttachment, Destination = destinationAttachment, Beam = path, SoftBeam = softPath, Marker = marker, Label = label, Target = target, Route = route, Container = container, Packets = packets,
		CustomPosition=custom and chosen or nil, FallbackPosition=fallback, NextPath=0, PathBusy=false}
end

local function updateNavigation(time)
	if not navigation then return end
	if not navigation.Source.Parent or not navigation.Destination.Parent or not navigation.Target.Parent then clearNavigation() return end
	local startPoint, endPoint = navigation.Source.WorldPosition, navigation.Destination.WorldPosition
	local distance = (startPoint - endPoint).Magnitude
	local visible=player:GetAttribute("HTCMenuOpen") ~= true and player:GetAttribute("HTCQTEActive") ~= true and player:GetAttribute("HTCPhotoMode") ~= true
	navigation.Marker.Enabled = visible
	navigation.Beam.Enabled=visible and not navigation.PathFolder
	navigation.Beam.Width0 = reducedMotion and 0.16 or 0.16 + math.sin(time * 2.6) * 0.025
	navigation.SoftBeam.Enabled = visible and not liteVisuals and not navigation.PathFolder
	local title=navigation.Route=="Waypoint" and tostring(player:GetAttribute("HTCNavLabel") or "MAP TARGET") or navigation.Route=="Portal" and "DOWNTOWN PORTAL" or "UPLOAD AT YOUR BASE"
	navigation.Label.Text=title.."\n"..(navigation.PathFolder and "ROUTE • " or "DIRECTION • ")..math.floor(distance).." STUDS"
	if navigation.PathFolder then for _,item in ipairs(navigation.PathFolder:GetDescendants()) do if item:IsA("Beam") then item.Enabled=visible end end end
	if time>navigation.NextPath and not navigation.PathBusy then
		navigation.NextPath=time+5
		navigation.PathBusy=true
		local active=navigation
		task.spawn(function()
			local path=game:GetService("PathfindingService"):CreatePath({AgentRadius=2,AgentHeight=5,AgentCanJump=true,WaypointSpacing=12})
			local ok=pcall(function() path:ComputeAsync(startPoint-Vector3.new(0,1.3,0),active.Target.Position) end)
			if navigation~=active then return end
			active.PathBusy=false
			if active.PathFolder then active.PathFolder:Destroy();active.PathFolder=nil end
			if not ok or path.Status~=Enum.PathStatus.Success then return end
			local points=path:GetWaypoints()
			if #points<2 or #points>24 then return end
			local folder=make("Folder",{Name="StreetRoute"},active.Container)
			local previous=active.Source
			for index=2,#points do
				local anchor=part(folder,"RouteNode",Vector3.one,CFrame.new(points[index].Position+Vector3.new(0,.2,0)),GOLD,Enum.Material.SmoothPlastic,1)
				local nextAttachment=attachment(anchor,Vector3.zero,"Route")
				local segment=beam(folder,previous,nextAttachment,GOLD,.12);segment.Segments=1
				previous=nextAttachment
			end
			beam(folder,previous,active.Destination,GOLD,.12).Segments=1
			active.PathFolder=folder
		end)
	end
	local c1, c2 = startPoint + Vector3.new(0, 4, 0), endPoint + Vector3.new(0, 4, 0)
	for index, packet in ipairs(navigation.Packets) do
		local progress = (time * 0.32 + index / #navigation.Packets) % 1
		local position = bezier(startPoint, c1, c2, endPoint, progress)
		packet.CFrame = CFrame.new(position) * CFrame.Angles(time, time * 1.2, 0)
		packet.Transparency = visible and not navigation.PathFolder and not liteVisuals and not reducedMotion and distance < 250 and 0.25 or 1
	end
end

local function refreshPaidCosmetics(record)
	destroy(record.paidFolder);destroy(record.paidTrailA);destroy(record.paidTrailB)
	record.paidFolder=make("Folder",{Name="OwnedCosmetics"},record.effectFolder)
	record.paidTrail=nil;record.paidTitle=nil
	local selected=record.player:GetAttribute("HTCTrailCosmetic")
	local colors={
		CyanTrail=ColorSequence.new(Color3.fromRGB(83,242,255),Color3.fromRGB(81,139,255)),
		SunsetTrail=ColorSequence.new(Color3.fromRGB(255,190,83),Color3.fromRGB(255,95,155)),
		AuroraTrail=ColorSequence.new({ColorSequenceKeypoint.new(0,Color3.fromRGB(98,255,195)),ColorSequenceKeypoint.new(.5,Color3.fromRGB(135,156,255)),ColorSequenceKeypoint.new(1,Color3.fromRGB(229,139,255))}),
	}
	if colors[selected] then
		record.paidTrailA=attachment(record.root,Vector3.new(-.4,-1,.5),"HTCOwnedTrailA")
		record.paidTrailB=attachment(record.root,Vector3.new(.4,-1,.5),"HTCOwnedTrailB")
		record.paidTrail=make("Trail",{Name="SignalTrail",Attachment0=record.paidTrailA,Attachment1=record.paidTrailB,
			Color=colors[selected],Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,.35),NumberSequenceKeypoint.new(1,1)}),
			WidthScale=NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(1,0)}),
			Lifetime=.45,MinLength=.08,LightEmission=.55,FaceCamera=true,Enabled=false},record.paidFolder)
	end
	if record.player:GetAttribute("HTCTitleCosmetic")=="GoldTitle" then
		record.paidTitle=make("BillboardGui",{Name="SupporterTitle",Adornee=record.root,Size=UDim2.fromOffset(160,24),StudsOffsetWorldSpace=Vector3.new(0,3.5,0),
			AlwaysOnTop=false,LightInfluence=0,MaxDistance=85},record.paidFolder)
		make("TextLabel",{BackgroundColor3=INK,BackgroundTransparency=.2,Size=UDim2.fromScale(1,1),Text="★ CITY SUPPORTER",TextSize=12,
			TextColor3=Color3.fromRGB(255,217,83),Font=Enum.Font.GothamBold,BorderSizePixel=0},record.paidTitle)
	end
end

local function clearRecord(subject)
	local record = records[subject]
	if not record then return end
	if subject == player then clearNavigation() end
	for _, connection in ipairs(record.connections) do connection:Disconnect() end
	for index = #timelines, 1, -1 do
		if timelines[index].Owner == record then finishTimeline(index) end
	end
	clearHologram(record)
	clearStars(record)
	restoreJoints(record)
	destroy(record.backpack)
	destroy(record.gadget)
	destroy(record.weapon)
	destroy(record.effectFolder)
	destroy(record.paidTrailA);destroy(record.paidTrailB)
	records[subject] = nil
end
local function attachCharacter(subject, character)
	clearRecord(subject)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not alive or subject.Character ~= character or not root or not humanoid or not character.Parent then return end
	local record = {
		player = subject, character = character, root = root, humanoid = humanoid,
		r15 = humanoid.RigType == Enum.HumanoidRigType.R15,
		joints = discoverJoints(character), drones = {}, connections = {},
		attackUntil = 0, attackStart = 0, nextKeyTime = 0, nextVisibility = 0, visible = true,
		holoBlend = 0, poseElapsed = 0, movement = 0, nextGearUpdate = 0,
		effectFolder = make("Folder", {Name = "Player_" .. tostring(subject.UserId)}, effects),
	}
	records[subject] = record
	refreshWearables(record)
	refreshDrones(record)
	refreshPaidCosmetics(record)
	for _,attribute in ipairs({"HTCTrailCosmetic","HTCTitleCosmetic"}) do
		table.insert(record.connections,subject:GetAttributeChangedSignal(attribute):Connect(function()
			if records[subject]==record then refreshPaidCosmetics(record) end
		end))
	end
	for _, attributeName in ipairs({"Gadget", "Backpack", "Faction"}) do
		table.insert(record.connections, subject:GetAttributeChangedSignal(attributeName):Connect(function()
			if records[subject] == record then refreshWearables(record) end
		end))
	end
	table.insert(record.connections, subject:GetAttributeChangedSignal("EquippedDroneIds"):Connect(function()
		if records[subject] == record then refreshDrones(record) end
	end))
	table.insert(record.connections, humanoid.Died:Connect(function()
		if records[subject] == record then clearRecord(subject) end
	end))
	if subject == player then refreshNavigation() end
end
local function trackPlayer(subject)
	if playerConnections[subject] then return end
	playerConnections[subject] = {
		subject.CharacterAdded:Connect(function(character) task.spawn(attachCharacter, subject, character) end),
		subject.CharacterRemoving:Connect(function() clearRecord(subject) end),
	}
	if subject.Character then task.spawn(attachCharacter, subject, subject.Character) end
end
local function untrackPlayer(subject)
	clearRecord(subject)
	for _, connection in ipairs(playerConnections[subject] or {}) do connection:Disconnect() end
	playerConnections[subject] = nil
end

local function drawShock(attacker, target)
	local originRecord, targetRecord = records[attacker], records[target]
	if not originRecord or not targetRecord then return end
	originRecord.attackStart = os.clock()
	originRecord.attackUntil = originRecord.attackStart + 0.64
	if not closeEnough(targetRecord.root.Position) and not closeEnough(originRecord.root.Position) then return end
	local originPart = getPart(originRecord.character, {"RightHand", "Right Arm"})
	local targetPart = targetRecord.root
	local effectFolder = make("Folder", {Name = "ShockDischarge"}, effects)
	local color = factionColor(attacker)
	local startAttachment = attachment(originPart, Vector3.new(0, -0.2, -0.4), "HTCShockMuzzle")
	local endAttachment = attachment(targetPart, Vector3.new(0, 0.35, 0), "HTCShockContact")
	local primary = beam(effectFolder, startAttachment, endAttachment, WHITE, 0.055)
	local halo = beam(effectFolder, startAttachment, endAttachment, color, 0.42)
	halo.Transparency = NumberSequence.new(0.78)
	local nodes, arcs = {}, {primary, halo}
	local previousAttachment = startAttachment
	for index = 1, 5 do
		local node = transientPart(effectFolder, "ArcNode", Vector3.one * 0.05, CFrame.new(startAttachment.WorldPosition), color, 1)
		if not node then break end
		local nextAttachment = attachment(node)
		table.insert(arcs, beam(effectFolder, previousAttachment, nextAttachment, color, 0.15))
		table.insert(nodes, node)
		previousAttachment = nextAttachment
	end
	table.insert(arcs, beam(effectFolder, previousAttachment, endAttachment, color, 0.15))
	local light = make("PointLight", {Color = color, Brightness = 0, Range = 8, Shadows = false}, originPart)
	local impact = false
	timeline(effectFolder, 0.38, function(age)
		if not targetPart.Parent or targetRecord.humanoid.Health <= 0 then return false end
		local active = age >= 0.065
		local fade = math.clamp((age - 0.19) / 0.19, 0, 1)
		for _, arc in ipairs(arcs) do arc.Enabled = active end
		if not active then return nil end
		local originPosition, targetPosition = startAttachment.WorldPosition, endAttachment.WorldPosition
		for index, node in ipairs(nodes) do
			local t = index / (#nodes + 1)
			local amplitude = math.sin(t * math.pi) * 0.52
			local offset = Vector3.new(math.sin(age * 91 + index * 4), math.cos(age * 77 + index * 3), math.sin(age * 83 + index)) * amplitude
			node.Position = originPosition:Lerp(targetPosition, t) + offset
		end
		primary.Width0, primary.Width1 = 0.065 * (1 - fade), 0.045 * (1 - fade)
		halo.Width0, halo.Width1 = 0.4 * (1 - fade), 0.2 * (1 - fade)
		light.Brightness = 1.5 * (1 - fade)
		if not impact then
			impact = true
			burst(targetPosition, color, 13, 2.5, 0.52)
			ripple(targetPart.Position - Vector3.new(0, 2.6, 0), color, 3.2, 0.5)
			if target == player then localFlash(color, 0.08) end
		end
		return nil
	end, originRecord, function()
		destroy(startAttachment)
		destroy(endAttachment)
		destroy(light)
	end)
end
local function captureData(subject, object, amount)
	local record = records[subject]
	local position = getObjectPosition(object)
	if not record or not position or not closeEnough(position) then return end
	local color = factionColor(subject)
	floatingText(position + Vector3.new(0, 4, 0), "+" .. Config.FormatData(tonumber(amount) or 0), LIME)
	if reducedMotion then record.capturePulse = os.clock() + 0.4 return end
	local container = make("Folder", {Name = "CaptureStream"}, effects)
	local packets = {}
	for index = 1, liteVisuals and 6 or 16 do
		local cube = transientPart(container, "CapturedPacket", Vector3.one * 0.22, CFrame.new(position), index % 4 == 0 and LIME or color, 1)
		if not cube then break end
		local angle = index * 2.399963
		table.insert(packets, {Part = cube, Delay = index * 0.022, Offset = Vector3.new(math.cos(angle), (index % 3) * 0.4, math.sin(angle)) * 1.1, Arrived = false})
	end
	timeline(container, 1.35, function(age)
		local target = (record.root.CFrame * CFrame.new(0, 0.6, 0.85)).Position
		for _, packet in ipairs(packets) do
			local progress = (age - packet.Delay) / 0.83
			if progress < 0 or progress >= 1 then
				packet.Part.Transparency = 1
				if progress >= 1 and not packet.Arrived then
					packet.Arrived = true
					record.capturePulse = os.clock() + 0.4
				end
			else
				local t = ease(progress, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
				local start = position + packet.Offset
				local c1 = start + Vector3.new(0, 3, 0) + packet.Offset
				local c2 = target + Vector3.new(0, 2.2, 0) - packet.Offset * 0.3
				packet.Part.CFrame = CFrame.new(bezier(start, c1, c2, target, t)) * CFrame.Angles(age * 5, age * 7, progress * 4)
				packet.Part.Size = Vector3.one * (0.12 + 0.14 * math.sin(progress * math.pi))
				packet.Part.Transparency = math.clamp((progress - 0.88) / 0.12, 0, 1)
			end
		end
	end, record)
	ripple(position - Vector3.new(0, 1, 0), color, 4.2, 0.75)
	if subject == player then localFlash(LIME, 0.045) end
end
local function capsuleReveal(subject, droneId, capsuleId)
	local record = records[subject]
	local definition = Config.GetDrone(droneId)
	if not record or not definition or not closeEnough(record.root.Position) then return end
	local center = record.root.Position + record.root.CFrame.LookVector * 4 + Vector3.new(0, 2.3, 0)
	local city = workspace:FindFirstChild("HackTheCity")
	local capsuleFolder = city and city:FindFirstChild("Capsules")
	if capsuleFolder then
		for _, capsule in ipairs(capsuleFolder:GetChildren()) do
			if capsule:GetAttribute("CapsuleId") == capsuleId and capsule:IsA("Model") then
				local machine = capsule:GetPivot().Position
				local toward = Vector3.new(record.root.Position.X - machine.X, 0, record.root.Position.Z - machine.Z)
				center = machine + Vector3.new(0, 5.1, 0) + (toward.Magnitude > 0.1 and toward.Unit or Vector3.new(0, 0, -1)) * 4.8
				break
			end
		end
	end
	local display = modelFactory(Models.CreateDrone, droneId)
	if not display then return end
	if record.capsuleVisual then destroy(record.capsuleVisual) end
	if not adoptTransientModel(display) then display:Destroy() return end
	prepareCosmetic(display, true)
	display.Name = "CapsuleReveal"
	local container = make("Folder", {Name = "CapsuleOpening"}, effects)
	record.capsuleVisual = container
	display.Parent = container
	display:PivotTo(CFrame.new(center))
	local rarity = Config.Rarities[definition.Rarity]
	local shards, displayParts = {}, {}
	for index = 1, (reducedMotion or liteVisuals) and 0 or 10 do
		local item = transientPart(container, "CapsuleFacet", Vector3.new(0.16, 1.1, 0.55), CFrame.new(center), rarity.Color, 0.15)
		if not item then break end
		table.insert(shards, item)
	end
	for _, item in ipairs(display:GetDescendants()) do
		if item:IsA("BasePart") then table.insert(displayParts, {Part = item, Transparency = item.Transparency}) end
	end
	setVisible(display, false)
	display:ScaleTo(0.2)
	local opened = false
	local nextScale = 0
	timeline(container, 3.2, function(age)
		local charge = math.clamp(age / 0.65, 0, 1)
		local opening = ease((age - 0.65) / 0.4, Enum.EasingStyle.Cubic)
		local fade = math.clamp((age - 2.55) / 0.65, 0, 1)
		for index, shard in ipairs(shards) do
			local angle = index * tau / #shards + age * (5 - charge * 2)
			local radius = 2.2 - charge * 0.9 + opening * 2.8
			local offset = Vector3.new(math.cos(angle) * radius, math.sin(angle * 2 + age * 3) * 0.4 + opening * (index % 2 == 0 and 1.4 or -1.1), math.sin(angle) * radius)
			shard.CFrame = CFrame.new(center + offset) * CFrame.Angles(0, -angle, opening * 1.1)
			shard.Transparency = 0.1 + opening * 0.9
		end
		if age >= 0.72 then
			if not opened then
				opened = true
				setVisible(display, true)
				burst(center, rarity.Color, rarity.Order >= 4 and 24 or 16, 3.5, 0.8)
				ripple(center - Vector3.new(0, 2.2, 0), rarity.Color, 4.5, 0.9)
				floatingText(center + Vector3.new(0, 2.4, 0), string.upper(definition.Rarity) .. "\n" .. definition.Name, rarity.Color)
			end
			local reveal = reducedMotion and 1 or ease((age - 0.72) / 0.55, Enum.EasingStyle.Back)
			if age >= nextScale then
				nextScale = age + 1 / 30
				display:ScaleTo(math.max(0.2, 0.2 + reveal * 0.85))
			end
			local rotation = reducedMotion and 0 or ease((age - 0.72) / 1.2, Enum.EasingStyle.Cubic) * tau + (age - 0.72) * 0.32
			display:PivotTo(CFrame.new(center + Vector3.new(0, reducedMotion and 0 or math.sin(age * 2.4) * 0.18 + fade * 0.55, 0)) * CFrame.Angles(0, rotation, 0))
			for _, item in ipairs(displayParts) do item.Part.Transparency = item.Transparency + (1 - item.Transparency) * fade end
		end
	end, record)
end

local V3: any = {
	Rotors = {},
	Beams = {},
	OverclockSounds = {},
	TurretCones = {},
	ShakeUntil = 0,
	ShakeAmp = 0,
	HitstopUntil = 0,
	WorldElapsed = 0,
}

function V3.TriggerImpact(amp: number)
	if reducedMotion then return end
	local t = os.clock()
	V3.ShakeUntil = math.max(V3.ShakeUntil, t + 0.22)
	V3.ShakeAmp = math.max(V3.ShakeAmp, amp or 0.45)
	V3.HitstopUntil = t + 0.06
end

function V3.PlaySkill(payload: any)
	local skill = payload.Skill
	local pos = payload.Position
	if tostring(typeof(pos)) ~= "Vector3" or not closeEnough(pos) then return end
	if skill == "DDoS" then
		local r = math.clamp(tonumber(payload.Radius) or 22, 6, 32)
		ripple(pos - Vector3.new(0, 2.2, 0), RED, r, 0.65)
		burst(pos + Vector3.new(0, 1, 0), RED, 14, 4, 0.55)
	elseif skill == "Cloak" or skill == "StealthChip" then
		burst(pos + Vector3.new(0, 1, 0), CYAN, 10, 2.5, 0.45)
	elseif skill == "Dash" then
		local fromPos, toPos = payload.From, payload.To
		if tostring(typeof(fromPos)) == "Vector3" and tostring(typeof(toPos)) == "Vector3" then
			local container = make("Folder", {Name = "DashTrail"}, effects)
			local segs = (liteVisuals or reducedMotion) and 3 or 7
			local trailParts = {}
			for i = 1, segs do
				local f = i / (segs + 1)
				local p = fromPos:Lerp(toPos, f)
				local box = transientPart(container, "GlitchBox", Vector3.new(1.1, 2.4, 1.1), CFrame.new(p), CYAN, 0.35)
				if box then table.insert(trailParts, box) end
			end
			timeline(container, 0.38, function(age)
				local fade = math.clamp(age / 0.38, 0, 1)
				for _, b in ipairs(trailParts) do b.Transparency = 0.35 + fade * 0.65 end
			end)
			burst(toPos, LIME, 8, 2, 0.35)
		end
	elseif skill == "EMPDome" then
		local dur = math.clamp(tonumber(payload.Duration) or 4, 1, 10)
		local rad = math.clamp(tonumber(payload.Radius) or 14, 4, 24)
		local container = make("Folder", {Name = "EMPDomeVFX"}, effects)
		local sphere = transientPart(container, "DomeSphere", Vector3.new(rad * 2, rad * 2, rad * 2), CFrame.new(pos), CYAN, 0.62)
		if sphere then
			sphere.Shape = Enum.PartType.Ball
			sphere.Material = Enum.Material.ForceField
			timeline(container, dur, function(age)
				local fade = math.clamp((age - (dur - 0.5)) / 0.5, 0, 1)
				sphere.Transparency = 0.62 + fade * 0.38
			end)
		end
		ripple(pos - Vector3.new(0, 2, 0), CYAN, rad, 0.6)
	elseif skill == "Aegis" then
		ripple(pos - Vector3.new(0, 2, 0), GOLD, 8, 0.55)
		burst(pos + Vector3.new(0, 1.5, 0), LIME, 12, 3, 0.45)
	elseif skill == "TracePing" then
		ripple(pos - Vector3.new(0, 2, 0), CYAN, 42, 0.9)
	end
end

function V3.PlayFusion(subject: any, payload: any)
	local record = records[subject]
	local resultId = payload.ResultId
	local definition = type(resultId) == "string" and Config.GetDrone(resultId) or nil
	if not record or not definition or not closeEnough(record.root.Position) then return end
	local center = record.root.Position + record.root.CFrame.LookVector * 5 + Vector3.new(0, 2.8, 0)
	local display = modelFactory(Models.CreateDrone, resultId)
	if not display then return end
	if not adoptTransientModel(display) then display:Destroy() return end
	prepareCosmetic(display, true)
	local container = make("Folder", {Name = "DroneFusionVFX"}, effects)
	display.Parent = container
	display:PivotTo(CFrame.new(center))
	setVisible(display, false)
	local rarity = Config.Rarities[definition.Rarity] or {Color = GOLD, Order = 5}
	local orbs = {}
	for i = 1, 3 do
		local orb = transientPart(container, "FusionOrb", Vector3.new(1.4, 1.4, 1.4), CFrame.new(center), rarity.Color, 0.1)
		if orb then orb.Shape = Enum.PartType.Ball table.insert(orbs, orb) end
	end
	local revealed = false
	timeline(container, 3.0, function(age)
		if age < 0.85 then
			local progress = age / 0.85
			local rad = 3.2 * (1 - progress)
			for i, orb in ipairs(orbs) do
				local a = (i - 1) * (tau / 3) + age * 7.5
				orb.CFrame = CFrame.new(center + Vector3.new(math.cos(a) * rad, math.sin(age * 4 + i) * 0.4, math.sin(a) * rad))
			end
		else
			if not revealed then
				revealed = true
				for _, orb in ipairs(orbs) do orb.Transparency = 1 end
				setVisible(display, true)
				burst(center, rarity.Color, 20, 4.2, 0.85)
				ripple(center - Vector3.new(0, 2.2, 0), rarity.Color, 5.2, 0.9)
				floatingText(center + Vector3.new(0, 2.6, 0), "FUSED " .. string.upper(definition.Rarity) .. "\n" .. definition.Name, rarity.Color)
				if subject == player then localFlash(rarity.Color, 0.12) end
			end
			local spin = reducedMotion and 0 or (age - 0.85) * 2.2
			display:PivotTo(CFrame.new(center + Vector3.new(0, reducedMotion and 0 or math.sin(age * 3) * 0.2, 0)) * CFrame.Angles(0, spin, 0))
		end
	end, record)
end

function V3.IndexWorld(inst: any)
	if not belongsToCity(inst) then return end
	if inst:IsA("Model") and inst.Name == "DishRotor" and inst.PrimaryPart then
		V3.Rotors[inst] = inst:GetPivot()
	elseif inst:IsA("BasePart") and inst.Name == "OrbitalBeam" then
		V3.Beams[inst] = inst.Transparency
	end
end

function V3.RemoveWorld(inst: any)
	V3.Rotors[inst] = nil
	V3.Beams[inst] = nil
end

function V3.UpdatePlayerExtras(subject: any, record: any, now: number, visible: boolean, distance: number)
	local bounty = tonumber(subject:GetAttribute("HTCBounty")) or 0
	if bounty > 0 and visible and distance < 140 then
		if not record.bountyGui then
			record.bountyGui = make("BillboardGui", {Name = "BountyTag", Adornee = record.root, Size = UDim2.fromOffset(175, 28), StudsOffsetWorldSpace = Vector3.new(0, 4.8, 0), AlwaysOnTop = true, LightInfluence = 0, MaxDistance = 140}, record.effectFolder)
			record.bountyLabel = make("TextLabel", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK, BackgroundTransparency = 0.15, TextColor3 = GOLD, Font = Enum.Font.GothamBlack, TextScaled = true, BorderSizePixel = 0}, record.bountyGui)
			make("UICorner", {CornerRadius = UDim.new(0, 6)}, record.bountyLabel)
		end
		record.bountyLabel.Text = "HIGH-VALUE +$" .. Config.FormatNumber(bounty)
		record.bountyGui.Enabled = true
	elseif record.bountyGui then
		record.bountyGui.Enabled = false
	end

	local titleStr = subject:GetAttribute("HTCAchievementTitle")
	if type(titleStr) == "string" and titleStr ~= "" and visible and distance < 85 and not (subject == player and distance < 1.3) then
		if not record.achTitleGui then
			record.achTitleGui = make("BillboardGui", {Name = "AchievementTitleTag", Adornee = record.root, Size = UDim2.fromOffset(165, 22), StudsOffsetWorldSpace = Vector3.new(0, 4.15, 0), AlwaysOnTop = false, LightInfluence = 0, MaxDistance = 85}, record.effectFolder)
			record.achTitleLabel = make("TextLabel", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK, BackgroundTransparency = 0.25, TextColor3 = CYAN, Font = Enum.Font.GothamBold, TextScaled = true, BorderSizePixel = 0}, record.achTitleGui)
			make("UICorner", {CornerRadius = UDim.new(0, 6)}, record.achTitleLabel)
		end
		record.achTitleLabel.Text = "[" .. titleStr .. "]"
		record.achTitleGui.Enabled = true
	elseif record.achTitleGui then
		record.achTitleGui.Enabled = false
	end

	if subject == player then
		local cloaked = (tonumber(player:GetAttribute("HTCCloakedUntil")) or 0) > now
		if record.localCloak ~= cloaked then
			record.localCloak = cloaked
			for _, desc in ipairs(record.character:GetDescendants()) do
				if desc:IsA("BasePart") and desc ~= record.root then
					desc.LocalTransparencyModifier = cloaked and 0.5 or 0
				end
			end
		end
	else
		local localDefensive = player:GetAttribute("Faction") == "Defensive"
		local revealed = localDefensive and subject:GetAttribute("Faction") == "Offensive" and (tonumber(subject:GetAttribute("HTCRevealedUntil")) or 0) > now
		if revealed then
			if not record.traceHighlight then
				record.traceHighlight = make("Highlight", {Name = "TraceWireframe", Adornee = record.character, FillTransparency = 1, OutlineColor = Config.Factions.Defensive.Color, OutlineTransparency = 0, DepthMode = Enum.HighlightDepthMode.AlwaysOnTop}, record.effectFolder)
			end
			record.traceHighlight.Enabled = true
		elseif record.traceHighlight then
			record.traceHighlight.Enabled = false
		end
	end
end

function V3.StepWorld(dt: number, timeNow: number, camPos: any)
	local serverNow = workspace:GetServerTimeNow()
	if not reducedMotion then
		local cam = workspace.CurrentCamera
		if cam and timeNow < V3.ShakeUntil then
			local amp = V3.ShakeAmp * ((V3.ShakeUntil - timeNow) / 0.22)
			cam.CFrame = cam.CFrame * CFrame.new((math.sin(timeNow * 85) * 0.5) * amp, (math.cos(timeNow * 73) * 0.5) * amp, 0)
		end
	end
	V3.WorldElapsed += dt
	if V3.WorldElapsed < 0.08 then return end
	V3.WorldElapsed = 0
	if not reducedMotion then
		for rotor, baseCf in pairs(V3.Rotors) do
			if not rotor.Parent or not rotor.PrimaryPart then
				V3.Rotors[rotor] = nil
			elseif (baseCf.Position - camPos).Magnitude < 260 then
				rotor:PivotTo(baseCf * CFrame.Angles(0, timeNow * 0.85, 0))
			end
		end
		for beamPart, baseTr in pairs(V3.Beams) do
			if not beamPart.Parent then
				V3.Beams[beamPart] = nil
			elseif (beamPart.Position - camPos).Magnitude < 280 then
				beamPart.Transparency = math.clamp(baseTr + math.sin(timeNow * 3.5) * 0.16, 0.2, 0.9)
			end
		end
	end
	local city = workspace:FindFirstChild("HackTheCity")
	local plotsFolder = city and city:FindFirstChild("Plots")
	if plotsFolder then
		local ambientVol = math.clamp(tonumber(player:GetAttribute("HTCAmbientVolume")) or 0.5, 0, 1)
		for _, plot in ipairs(plotsFolder:GetChildren()) do
			local ocUntil = tonumber(plot:GetAttribute("OverclockUntil")) or 0
			local active = ocUntil > serverNow
			local anchor = plot:FindFirstChild("BasePoint")
			local near = anchor and anchor:IsA("BasePart") and (anchor.Position - camPos).Magnitude < 85
			local snd = V3.OverclockSounds[plot]
			if active and near then
				if not snd then
					snd = make("Sound", {Name = "OverclockHum", SoundId = "rbxasset://sounds/action_falling.ogg", Looped = true, PlaybackSpeed = 0.28, Volume = ambientVol * 0.03, RollOffMaxDistance = 75}, anchor)
					snd:Play()
					V3.OverclockSounds[plot] = snd
				else
					snd.Volume = ambientVol * 0.03
				end
			elseif snd then
				snd:Destroy()
				V3.OverclockSounds[plot] = nil
			end
		end
	end
	local inHeist = player:GetAttribute("HTCActivityMode") == "Heist"
	local heistModel = inHeist and city and city:FindFirstChild("Activities") and city.Activities:FindFirstChild("Heist")
	local hazards = heistModel and heistModel:FindFirstChild("Hazards")
	if hazards then
		for _, haz in ipairs(hazards:GetChildren()) do
			if haz:GetAttribute("HazardKind") == "Turret" then
				local head = haz:FindFirstChild("Head")
				local disabled = (tonumber(haz:GetAttribute("DisabledUntil")) or 0) > serverNow
				local cone = V3.TurretCones[haz]
				if head and head:IsA("BasePart") and not disabled then
					if not cone then
						cone = part(effects, "TurretFOVCone", Vector3.new(10, 0.25, 28), head.CFrame, RED, Enum.Material.Neon, 0.78)
						V3.TurretCones[haz] = cone
					end
					cone.CFrame = head.CFrame * CFrame.new(0, -1.6, -15)
					cone.Transparency = 0.78
				elseif cone then
					cone.Transparency = 1
				end
			end
		end
	else
		for k, cone in pairs(V3.TurretCones) do
			if cone.Parent then cone:Destroy() end
			V3.TurretCones[k] = nil
		end
	end
end

table.insert(globalConnections, vfxRemote.OnClientEvent:Connect(function(kind, payload)
	if type(kind) ~= "string" or type(payload) ~= "table" then return end
	local subject = Players:GetPlayerByUserId(tonumber(payload.UserId) or 0)
	if kind == "Attack" then
		local attacker = Players:GetPlayerByUserId(tonumber(payload.Attacker) or 0)
		local target = Players:GetPlayerByUserId(tonumber(payload.Target) or 0)
		if attacker and target then
			drawShock(attacker, target)
			if attacker == player or target == player then V3.TriggerImpact(0.5) end
		end
	elseif kind == "Skill" then
		V3.PlaySkill(payload)
	elseif kind == "Fusion" and subject then
		V3.PlayFusion(subject, payload)
	elseif kind == "TrafficWave" and tostring(typeof(payload.Position)) == "Vector3" then
		if closeEnough(payload.Position) then ripple(payload.Position, LIME, 18, 0.85) end
	elseif kind == "Alarm" then
		localFlash(RED, 0.16)
		V3.TriggerImpact(0.65)
	elseif kind == "Streak" and subject == player then
		localFlash(GOLD, 0.1)
	elseif kind == "AttackTelegraph" then
		local target = Players:GetPlayerByUserId(tonumber(payload.Target) or 0)
		local record = target and records[target]
		if record and closeEnough(record.root.Position) then
			local folder = make("Folder", {Name="AttackWarning"}, effects)
			make("Highlight", {Adornee=record.character, FillColor=GOLD, FillTransparency=.78,
				OutlineColor=GOLD, OutlineTransparency=0, DepthMode=Enum.HighlightDepthMode.Occluded}, folder)
			local gui = make("BillboardGui", {Adornee=record.root, AlwaysOnTop=false,
				Size=UDim2.fromOffset(160,36), StudsOffsetWorldSpace=Vector3.new(0,4,0)}, folder)
			make("TextLabel", {Size=UDim2.fromScale(1,1), BackgroundColor3=INK, BackgroundTransparency=.1,
				Text=target==player and "DODGE NOW" or "ATTACK INCOMING", TextColor3=GOLD,
				TextSize=17, Font=Enum.Font.GothamBlack}, gui)
			timeline(folder, math.clamp(tonumber(payload.Duration) or .45,.1,2), function() end, record)
		end
	elseif kind == "Dodge" and subject then
		local record=records[subject]
		if record then floatingText(record.root.Position+Vector3.new(0,2,0),"DODGE",CYAN) end
	elseif kind == "Stun" and subject then
		local record = records[subject]
		if record and closeEnough(record.root.Position) then createStars(record) burst(record.root.Position + Vector3.new(0, 2.5, 0), GOLD, 9, 1.8, 0.5) end
	elseif kind == "Hack" and subject then
		local record = records[subject]
		if record then
			record.hackObject = payload.Object
			if closeEnough(record.root.Position) then createHologram(record) end
		end
	elseif kind == "HackEnd" and subject then
		local record = records[subject]
		if record then record.hackObject = nil end
	elseif kind == "Capture" and subject then
		captureData(subject, payload.Object, payload.Amount)
	elseif kind == "Miss" and subject then
		local record = records[subject]
		if record then burst((record.root.CFrame * CFrame.new(0, 0.5, -1.3)).Position, RED, 7, 1.4, 0.38) end
		if subject == player then localFlash(RED, 0.07) end
	elseif kind == "Capsule" and subject and type(payload.DroneId) == "string" then
		capsuleReveal(subject, payload.DroneId, payload.CapsuleId)
	end
end))

local codeLines = {
	"route.scan(city_net)\nhandshake -> verified\npackets: decrypting\nbuffer.write(stream)",
	"firewall.inspect()\nauth.token -> valid\ncity.node -> linked\nstream.transfer(RAM)",
	"socket.open(443)\nchecksum -> correct\ntraffic: rerouting\ncity_link: ONLINE",
	"packet.decode()\ncipher -> resolved\ndata: transmitting\nram.buffer += data",
}
local function updateHologram(record: any, time: number, dt: number, hacking: boolean)
	if not record.hologram then return end
	if reducedMotion then time = 0 end
	local weight = record.holoBlend
	local entrance = 0.16 * (1 - weight)
	local desired = record.root.CFrame * CFrame.new(0, 0.2 + math.sin(time * 2) * 0.035 - entrance, -1.7 + entrance) * CFrame.Angles(math.rad(-8 - (1 - weight) * 12), 0, 0)
	record.holoPose = record.holoPose:Lerp(desired, 1 - math.exp(-dt * 18))
	record.hologram:PivotTo(record.holoPose)
	for _, item in ipairs(record.holoParts) do
		item.Part.Transparency = item.Transparency + (1 - item.Transparency) * (1 - weight)
	end
	for index, key in ipairs(record.holoKeys) do
		local press = math.max(0, math.sin(time * 16 + index * 2.7)) ^ 12
		key.CFrame = record.holoPose * record.holoKeyOffsets[index] * CFrame.new(0, -press * 0.035, 0)
		key.Transparency = 1 - weight * (0.4 + press * 0.6)
	end
	record.holoScanline.CFrame = record.holoPose * CFrame.new(0, 0.26 + (time * 0.5 % 1) * 0.95, -0.68)
	record.holoCursor.CFrame = record.holoPose * CFrame.new(-1.22, 0.62 + math.sin(time * 1.6) * 0.15, -0.65)
	for index, bar in ipairs(record.holoBars) do
		bar.Size = Vector3.new(0.07, 0.12 + (math.sin(time * 3 + index) + 1) * 0.16, 0.035)
	end
	record.holoLight.Brightness = 0.35 * weight
	record.holoTitle.TextTransparency = 1 - weight
	record.holoCode.TextTransparency = 1 - weight
	if time >= record.nextKeyTime then
		record.nextKeyTime = time + 0.4
		record.holoCode.Text = codeLines[math.floor(time * 1.5) % #codeLines + 1]
	end
	local object = record.hackObject
	local target = tostring(typeof(object)) == "Instance" and object.Parent and (object:IsA("Model") and object.PrimaryPart or object:IsA("BasePart") and object) or nil
	if target and hacking and (target.Position - record.root.Position).Magnitude < 55 then
		if not record.hackDestination or record.hackDestination.Parent ~= target then
			destroy(record.hackDestination)
			destroy(record.hackLink)
			destroy(record.hackSource)
			record.hackSource = attachment(record.hologram.PrimaryPart, Vector3.new(0, 1, -0.6), "HoloDataSource")
			record.hackDestination = attachment(target, Vector3.new(0, 0.4, 0), "CityDataDestination")
			record.hackLink = beam(record.hologram, record.hackSource, record.hackDestination, factionColor(record.player), 0.065)
			record.hackLink.CurveSize0, record.hackLink.CurveSize1 = 1.3, -1.3
			record.hackLink.Transparency = NumberSequence.new(0.45)
		end
		record.hackLink.Enabled = true
		record.hackLink.Width0 = 0.055 + (math.sin(time * 3) + 1) * 0.012
	elseif record.hackLink then
		record.hackLink.Enabled = false
	end
end

-- BEGIN CITY VISUAL POLICY
local function cityVisualPolicy(time, lite, calm)
	local phase = time % 600
	local rain = math.clamp(math.min((phase-240)/40, (440-phase)/40),0,1)
	return {
		Hour=(14+time*24/1200)%24, Rain=rain,
		RainDrops=(lite or calm) and 0 or math.floor(72*rain),
		Puddles=lite and 0 or 10,
		Pedestrians=(lite or calm) and 2 or 8,
		Traffic=(lite or calm) and 1 or 4,
	}
end
-- END CITY VISUAL POLICY

local cityAtmosphere = {}
do
	local Input = game:GetService("UserInputService")
	local Actions = game:GetService("ContextActionService")
	local environment = make("Folder", {Name="CityAtmosphere"}, effects)
	local drops, puddles, citizens, vehicles = {}, {}, {}, {}
	local environmentWorld, accumulator, weatherElapsed = 0,0,0
	local policy = cityVisualPolicy(0,liteVisuals,reducedMotion)
	local lampSounds, signalModels = {}, {}
	local audioElapsed=0
	local oldClock,oldBrightness,oldAmbient,oldOutdoor=Lighting.ClockTime,Lighting.Brightness,Lighting.Ambient,Lighting.OutdoorAmbient
	local originalAtmosphere=Lighting:FindFirstChildOfClass("Atmosphere")
	local oldDensity=originalAtmosphere and originalAtmosphere.Density
	local oldHaze=originalAtmosphere and originalAtmosphere.Haze
	local photo = {Active=false, Keys={}, Yaw=0, Pitch=0, Look=Vector2.zero, Move=Vector2.zero}
	local photoGui = make("ScreenGui", {Name="HTCPhotoCameraControls",ResetOnSpawn=false,DisplayOrder=60,Enabled=false},player:WaitForChild("PlayerGui"))
	local photoHint = make("TextLabel", {Position=UDim2.fromOffset(16,64),
		Size=UDim2.new(1,-160,0,54),BackgroundColor3=INK,BackgroundTransparency=.12,TextColor3=WHITE,TextWrapped=true,
		TextSize=13,Font=Enum.Font.GothamMedium,Text="PHOTO • WASD / sticks move • drag / right stick look • P exit"},photoGui)
	make("UICorner",{CornerRadius=UDim.new(0,10)},photoHint)
	local photoExit=make("TextButton",{AnchorPoint=Vector2.new(1,0),Position=UDim2.new(1,-16,0,70),Size=UDim2.fromOffset(112,44),
		Text="EXIT PHOTO",TextColor3=INK,BackgroundColor3=CYAN,TextSize=14,Font=Enum.Font.GothamBold},photoGui)
	make("UICorner",{CornerRadius=UDim.new(0,10)},photoExit)
	photoExit.Activated:Connect(function() player:SetAttribute("HTCPhotoMode",false) end)
	for index,key in ipairs({"W","S","Q","E"}) do
		local button=make("TextButton",{Name=key,Visible=Input.TouchEnabled,Position=UDim2.new(0,16+(index-1)*66,1,-132),
			Size=UDim2.fromOffset(58,48),Text=({W="FORWARD",S="BACK",Q="DOWN",E="UP"})[key],TextColor3=WHITE,
			BackgroundColor3=INK,TextSize=11,Font=Enum.Font.GothamBold},photoGui)
		make("UICorner",{CornerRadius=UDim.new(0,10)},button)
		button.InputBegan:Connect(function(input) if input.UserInputType==Enum.UserInputType.Touch then photo.Keys[key]=true end end)
		button.InputEnded:Connect(function(input) if input.UserInputType==Enum.UserInputType.Touch then photo.Keys[key]=nil end end)
	end
	local function sound(parent,name,id,volume,speed,range)
		local result=make("Sound",{Name=name,SoundId="rbxasset://sounds/"..id,Looped=true,Volume=0,PlaybackSpeed=speed,
			RollOffMinDistance=5,RollOffMaxDistance=range,RollOffMode=Enum.RollOffMode.InverseTapered},parent)
		result:SetAttribute("HTCVolume",volume)
		result:Play()
		return result
	end
	local rainAnchor=part(environment,"RainAudio",Vector3.one,CFrame.new(),WHITE,Enum.Material.SmoothPlastic,1)
	local rainSound=sound(rainAnchor,"Rainfall","action_swim.mp3",.09,.7,65)
	local function modelPart(model,name,size,offset,color,material)
		return part(model,name,size,CFrame.new(offset),color,material or Enum.Material.SmoothPlastic)
	end
	local function citizen(index)
		local model=make("Model",{Name="Citizen"..index},environment)
		local tone=({Color3.fromRGB(255,210,165),Color3.fromRGB(152,106,80),Color3.fromRGB(213,168,126)})[(index-1)%3+1]
		local color=({CYAN,Color3.fromRGB(198,130,220),GOLD,Color3.fromRGB(94,197,145)})[(index-1)%4+1]
		local body=modelPart(model,"Coat",Vector3.new(1.4,1.7,.7),Vector3.new(0,2.25,0),color)
		model.PrimaryPart=body
		modelPart(model,"Head",Vector3.new(.9,.9,.85),Vector3.new(0,3.6,0),tone)
		modelPart(model,"Hair",Vector3.new(.95,.25,.9),Vector3.new(0,4.06,0),INK)
		modelPart(model,"Visor",Vector3.new(.7,.2,.08),Vector3.new(0,3.65,-.46),INK)
		modelPart(model,"Bag",Vector3.new(1.1,1.3,.4),Vector3.new(0,2.3,.53),INK)
		local limbs={}
		for _,side in ipairs({-1,1}) do
			table.insert(limbs,{Part=modelPart(model,"Leg",Vector3.new(.48,1.35,.55),Vector3.new(side*.4,.8,0),INK),Offset=Vector3.new(side*.4,.8,0),Side=side})
			table.insert(limbs,{Part=modelPart(model,"Arm",Vector3.new(.4,1.45,.48),Vector3.new(side*.92,2.3,0),color),Offset=Vector3.new(side*.92,2.3,0),Side=-side})
		end
		local offsets={}
		for _,p in ipairs(model:GetChildren()) do if p:IsA("BasePart") then offsets[p]=p.CFrame end end
		return {Model=model,Parts=offsets,Limbs=limbs,Phase=index*1.1,Distance=index*43,Position=nil}
	end
	local function vehicle(index)
		local model=make("Model",{Name="CityTaxi"..index},environment)
		local color=({GOLD,CYAN,Color3.fromRGB(225,112,137),WHITE})[index]
		local body=modelPart(model,"Chassis",Vector3.new(4.3,1.25,7.2),Vector3.new(0,1.25,0),color)
		model.PrimaryPart=body
		modelPart(model,"Cabin",Vector3.new(3.5,1.3,3.7),Vector3.new(0,2.5,.2),INK)
		modelPart(model,"Windscreen",Vector3.new(3.25,.9,.08),Vector3.new(0,2.65,-1.7),Color3.fromRGB(113,195,214))
		modelPart(model,"RoofSign",Vector3.new(1.5,.35,.7),Vector3.new(0,3.35,.2),WHITE,Enum.Material.Neon)
		for _,side in ipairs({-1,1}) do
			for _,z in ipairs({-2.3,2.3}) do modelPart(model,"Wheel",Vector3.new(.48,1.2,1.2),Vector3.new(side*2.1,.7,z),INK) end
			modelPart(model,"Headlight",Vector3.new(.8,.3,.1),Vector3.new(side*1.25,1.45,-3.65),WHITE,Enum.Material.Neon)
			modelPart(model,"TailLight",Vector3.new(.8,.22,.1),Vector3.new(side*1.25,1.45,3.65),RED,Enum.Material.Neon)
		end
		local offsets={}
		for _,p in ipairs(model:GetChildren()) do if p:IsA("BasePart") then offsets[p]=p.CFrame end end
		return {Model=model,Parts=offsets,Distance=(index-1)*245,Sound=sound(body,"ElectricMotor","action_falling.ogg",.025,.32+index*.025,45)}
	end
	local function placeActor(actor,cf)
		for p,offset in pairs(actor.Parts) do p.CFrame=cf*offset end
	end
	local function trimActors(list,count,create)
		while #list>count do local old=table.remove(list);old.Model:Destroy() end
		while #list<count do table.insert(list,create(#list+1)) end
	end
	local function rebuildEnvironment(worldId)
		for _,actor in ipairs(citizens) do actor.Model:Destroy() end
		for _,actor in ipairs(vehicles) do actor.Model:Destroy() end
		table.clear(citizens);table.clear(vehicles)
		for _,p in ipairs(puddles) do p:Destroy() end
		table.clear(puddles)
		environmentWorld=worldId
	end
	local rayParams=RaycastParams.new()
	rayParams.FilterType=Enum.RaycastFilterType.Exclude
	rayParams.IgnoreWater=true
	local function surfaceBelow(position)
		local excluded={effects}
		if player.Character then table.insert(excluded,player.Character) end
		rayParams.FilterDescendantsInstances=excluded
		return workspace:Raycast(position+Vector3.new(0,18,0),Vector3.new(0,-80,0),rayParams)
	end
	local function rainUpdate(camera,dt)
		while #drops>policy.RainDrops do table.remove(drops):Destroy() end
		while #drops<policy.RainDrops do
			local drop=part(environment,"RainStreak",Vector3.new(.025,1.7,.025),CFrame.new(camera.CFrame.Position+Vector3.new(random:NextNumber(-35,35),random:NextNumber(4,30),random:NextNumber(-35,35))),Color3.fromRGB(160,210,230),Enum.Material.SmoothPlastic,.65)
			local hit=surfaceBelow(drop.Position-Vector3.new(0,18,0))
			drop:SetAttribute("Floor",hit and hit.Position.Y or -100)
			table.insert(drops,drop)
		end
		for _,drop in ipairs(drops) do
			local p=drop.Position+Vector3.new(-3,-65,0)*dt
			if p.Y<camera.CFrame.Position.Y-9 or (p-camera.CFrame.Position).Magnitude>65 then
				p=camera.CFrame.Position+Vector3.new(random:NextNumber(-32,32),random:NextNumber(18,30),random:NextNumber(-32,32))
				local hit=surfaceBelow(p-Vector3.new(0,18,0))
				drop:SetAttribute("Floor",hit and hit.Position.Y or -100)
			end
			drop.Position=p
			drop.Transparency=p.Y<(drop:GetAttribute("Floor") or -100)+.2 and 1 or .65
		end
	end
	local function environmentTick(dt)
		local camera=workspace.CurrentCamera
		if not camera then return end
		weatherElapsed+=dt
		if weatherElapsed>=.25 then
			weatherElapsed=0
			policy=cityVisualPolicy(workspace:GetServerTimeNow(),liteVisuals,reducedMotion)
			Lighting.ClockTime=policy.Hour
			local sun=math.clamp(math.sin((policy.Hour-6)*math.pi/12),0,1)
			Lighting.Brightness=math.max(1.2, 1.7+sun*.7-policy.Rain*.15)
			Lighting.Ambient=Color3.fromRGB(85,104,142):Lerp(Color3.fromRGB(116,131,163),sun)
			Lighting.OutdoorAmbient=Color3.fromRGB(93,115,153):Lerp(Color3.fromRGB(147,164,186),sun)
			local bloom=Lighting:FindFirstChildOfClass("BloomEffect")
			if bloom and not liteVisuals then
				bloom.Intensity=math.min(0.6, 0.32 + (1 - sun) * 0.18)
				bloom.Threshold=math.max(1.4, 1.55 - sun * 0.12)
			end
			local atmosphere=Lighting:FindFirstChildOfClass("Atmosphere")
			if atmosphere then atmosphere.Density=.26+policy.Rain*.07;atmosphere.Haze=1.1+policy.Rain*.6 end
			player:SetAttribute("HTCWeather",policy.Rain>.15 and "Rain" or "Clear")
			player:SetAttribute("HTCCityHour",math.floor(policy.Hour*10)/10)
		end
		local worldId=math.clamp(tonumber(player:GetAttribute("World")) or 1,1,#Config.Worlds)
		if environmentWorld~=worldId then rebuildEnvironment(worldId) end
		local center=Config.Worlds[worldId].Center
		local localCamera=camera.CFrame.Position-center
		local inCity=math.abs(localCamera.X)<350 and math.abs(localCamera.Z)<350 and localCamera.Y<70
		trimActors(citizens,inCity and policy.Pedestrians or 0,citizen)
		trimActors(vehicles,inCity and policy.Traffic or 0,vehicle)
		rainAnchor.Position=camera.CFrame.Position+Vector3.new(0,5,0)
		rainUpdate(camera,dt)
		accumulator+=dt
		if accumulator<.05 then return end
		local step=math.min(accumulator,.15);accumulator=0
		local now=workspace:GetServerTimeNow()
		local event=workspace:GetAttribute("HTCEventKind")
		local alert=event=="Blackout" or event=="FirewallSiege" or policy.Rain>.5
		for index,actor in ipairs(citizens) do
			-- Pavement loop follows the north/south commercial promenade, away from cars.
			actor.Distance=(actor.Distance+(alert and 8 or 4)*step)%370
			local travel=actor.Distance
			local x,z,yaw
			if travel<150 then x,z,yaw=-75+travel,-194,-math.pi/2
			elseif travel<185 then x,z,yaw=75,-194-(travel-150),0
			elseif travel<335 then x,z,yaw=75-(travel-185),-229,math.pi/2
			else x,z,yaw=-75,-229+(travel-335),math.pi end
			local y=0.5
			local cf=CFrame.new(center+Vector3.new(x,y,z))*CFrame.Angles(0,yaw,0)
			placeActor(actor,cf)
			if not reducedMotion then
				for _,limb in ipairs(actor.Limbs) do limb.Part.CFrame=cf*CFrame.new(limb.Offset)*CFrame.Angles(math.sin(now*(alert and 10 or 6)+actor.Phase)*.3*limb.Side,0,0) end
			end
		end
		for _,car in ipairs(vehicles) do
			local d=car.Distance%1168
			local edge=math.floor(d/292)
			local n=d%292-146
			local position,yaw
			if edge==0 then position,yaw=Vector3.new(n,.15,-149),-math.pi/2
			elseif edge==1 then position,yaw=Vector3.new(149,.15,n),math.pi
			elseif edge==2 then position,yaw=Vector3.new(-n,.15,149),math.pi/2
			else position,yaw=Vector3.new(-149,.15,-n),0 end
			local speed=20
			for signal in pairs(signalModels) do
				if signal.Parent and signal:GetAttribute("WorldId")==worldId and signal.PrimaryPart then
					local delta=signal.PrimaryPart.Position-(center+position)
					if delta.Magnitude<38 then
						local waveUntil = tonumber(signal:GetAttribute("WaveUntil")) or 0
						local state=signal:GetAttribute("State")
						if waveUntil > now then speed=28
						elseif state=="HACKED" then speed=9
						elseif state=="PROTECTED" then speed=16
						elseif math.floor(now/5)%2==0 then speed=0 end
					end
				end
			end
			car.Distance+=speed*step
			placeActor(car,CFrame.new(center+position)*CFrame.Angles(0,yaw,0))
			car.Sound.PlaybackSpeed=.24+speed*.006
		end
		audioElapsed+=step
		if audioElapsed>=.5 then
			audioElapsed=0
			local volume=math.clamp(tonumber(player:GetAttribute("HTCAmbientVolume")) or .7,0,1)
			rainSound.Volume=volume*.09*policy.Rain
			for _,car in ipairs(vehicles) do car.Sound.Volume=volume*.025 end
			local candidates={}
			for anchor,entry in pairs(lampSounds) do
				if anchor.Parent then table.insert(candidates,{Anchor=anchor,Entry=entry,Distance=(anchor.Position-camera.CFrame.Position).Magnitude}) end
			end
			table.sort(candidates,function(a,b) return a.Distance<b.Distance end)
			for index,item in ipairs(candidates) do
				local enabled=index<=(liteVisuals and 2 or 5) and item.Distance<70
				if enabled and not item.Entry.Sound then item.Entry.Sound=sound(item.Anchor,"ServerVentilation","action_falling.ogg",.012,.18,60) end
				if item.Entry.Sound then
					if enabled then item.Entry.Sound.Volume=volume*(worldId==3 and .016 or .012);item.Entry.Sound.PlaybackSpeed=({.18,.23,.13})[worldId]
					else item.Entry.Sound:Destroy();item.Entry.Sound=nil end
				end
			end
			while #puddles>policy.Puddles do table.remove(puddles):Destroy() end
			while #puddles<policy.Puddles do
				local i=#puddles+1
				local hit=surfaceBelow(center+Vector3.new(-120+i*24,1,-205+(i%3)*8))
				local p=part(environment,"WetPavement",Vector3.new(4+i%3,.025,1.5+i%2),CFrame.new(hit and hit.Position+Vector3.new(0,.035,0) or center+Vector3.new(0,-100,0)),Color3.fromRGB(100,155,177),Enum.Material.SmoothPlastic,1)
				p.Reflectance=.15
				table.insert(puddles,p)
			end
			for i,p in ipairs(puddles) do
				if p.Position.Y<-50 then
					local hit=surfaceBelow(center+Vector3.new(-120+i*24,1,-205+(i%3)*8))
					if hit then p.Position=hit.Position+Vector3.new(0,.035,0) end
				end
				p.Transparency=1-policy.Rain*.23
			end
			player:SetAttribute("HTCAtmosphereParts",#drops+#puddles+#citizens*9+#vehicles*12)
			player:SetAttribute("HTCEffectPoolSize",#transientPool)
		end
	end
	local function indexInstance(instance)
		if not belongsToCity(instance) then return end
		if instance:IsA("Model") and instance:GetAttribute("ObjectType")=="TrafficLight" then signalModels[instance]=true end
		if instance:IsA("BasePart") and (instance.Name=="ServerCore" or instance.Name=="RackBody" or instance.Name=="FanHousing") then lampSounds[instance]={} end
	end
	local city=workspace:FindFirstChild("HackTheCity")
	if city then for _,object in ipairs(city:GetDescendants()) do indexInstance(object) end end
	table.insert(globalConnections,workspace.DescendantAdded:Connect(indexInstance))
	table.insert(globalConnections,workspace.DescendantRemoving:Connect(function(object)
		signalModels[object]=nil
		local entry=lampSounds[object]
		if entry and entry.Sound then entry.Sound:Destroy() end
		lampSounds[object]=nil
	end))
	local function exitPhoto()
		if not photo.Active then return end
		photo.Active=false
		local camera=workspace.CurrentCamera
		local humanoid=player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if camera then camera.CameraType=Enum.CameraType.Custom;camera.CameraSubject=humanoid;camera.FieldOfView=photo.Fov or 70;if photo.Focus then camera.Focus=photo.Focus end end
		if photo.Controls then photo.Controls:Enable() end
		Input.MouseBehavior=photo.MouseBehavior or Enum.MouseBehavior.Default
		Actions:UnbindAction("HTCPhotoInput")
		photoGui.Enabled=false;photo.Keys={};photo.Move=Vector2.zero;photo.Look=Vector2.zero
		player:SetAttribute("HTCPhotoMode",false)
	end
	local function togglePhoto()
		if player:GetAttribute("HTCPhotoMode")~=true then exitPhoto();return end
		local camera=workspace.CurrentCamera
		local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not camera or not root or not player:GetAttribute("InSafeZone") or player:GetAttribute("HTCQTEActive")
			or (player:GetAttribute("HTCActivityMode") or "City")~="City" then player:SetAttribute("HTCPhotoMode",false);return end
		if photo.Active then return end
		photo.Active=true;photo.Position=camera.CFrame.Position;photo.Origin=root.Position
		local look=camera.CFrame.LookVector;photo.Pitch=math.asin(look.Y);photo.Yaw=math.atan2(-look.X,-look.Z)
		photo.Fov=camera.FieldOfView;photo.Focus=camera.Focus;photo.MouseBehavior=Input.MouseBehavior
		local pm=player.PlayerScripts:FindFirstChild("PlayerModule")
		if pm then local ok,controls=pcall(function() return require(pm):GetControls() end);if ok then photo.Controls=controls;controls:Disable() end end
		camera.CameraType=Enum.CameraType.Scriptable;photoGui.Enabled=true
		photoHint.Text=Input.TouchEnabled and "PHOTO • drag to look\nButtons move • Exit to return" or "PHOTO • WASD / sticks move • drag / right stick look • P exit"
		Actions:BindActionAtPriority("HTCPhotoInput",function(_,state,input)
			local key=input.KeyCode.Name
			if key=="P" or key=="ButtonB" or key=="ButtonSelect" then if state==Enum.UserInputState.Begin then exitPhoto() end
			else photo.Keys[key]=state~=Enum.UserInputState.End and state~=Enum.UserInputState.Cancel or nil end
			return Enum.ContextActionResult.Sink
		end,false,4000,Enum.KeyCode.W,Enum.KeyCode.A,Enum.KeyCode.S,Enum.KeyCode.D,Enum.KeyCode.Q,Enum.KeyCode.E,Enum.KeyCode.P,Enum.KeyCode.ButtonB,Enum.KeyCode.ButtonSelect)
	end
	table.insert(globalConnections,player:GetAttributeChangedSignal("HTCPhotoMode"):Connect(togglePhoto))
	table.insert(globalConnections,Input.WindowFocusReleased:Connect(exitPhoto))
	table.insert(globalConnections,Input.GamepadDisconnected:Connect(function() photo.Move=Vector2.zero;photo.Look=Vector2.zero end))
	table.insert(globalConnections,Input.InputChanged:Connect(function(input,processed)
		if not photo.Active then return end
		if input.KeyCode==Enum.KeyCode.Thumbstick1 then photo.Move=Vector2.new(input.Position.X,input.Position.Y)
		elseif input.KeyCode==Enum.KeyCode.Thumbstick2 then photo.Look=Vector2.new(input.Position.X,input.Position.Y)
		elseif (input.UserInputType==Enum.UserInputType.MouseMovement and Input:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)) or (input.UserInputType==Enum.UserInputType.Touch and not processed) then
			photo.Yaw-=input.Delta.X*.004;photo.Pitch=math.clamp(photo.Pitch-input.Delta.Y*.004,-1.35,1.35)
		elseif input.UserInputType==Enum.UserInputType.MouseWheel then
			local camera=workspace.CurrentCamera;if camera then camera.FieldOfView=math.clamp(camera.FieldOfView-input.Position.Z*3,25,85) end
		end
	end))
	function cityAtmosphere.Render(dt)
		if not photo.Active then return end
		local humanoid=player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health<=0 or not player:GetAttribute("InSafeZone") or player:GetAttribute("HTCQTEActive")
			or (player:GetAttribute("HTCActivityMode") or "City")~="City" then exitPhoto();return end
		local camera=workspace.CurrentCamera;if not camera then exitPhoto();return end
		photo.Yaw-=photo.Look.X*dt*1.6;photo.Pitch=math.clamp(photo.Pitch+photo.Look.Y*dt*1.6,-1.35,1.35)
		local k=photo.Keys
		local rotation=CFrame.fromOrientation(photo.Pitch,photo.Yaw,0)
		local move=Vector3.new((k.D and 1 or 0)-(k.A and 1 or 0)+photo.Move.X,(k.E and 1 or 0)-(k.Q and 1 or 0),(k.S and 1 or 0)-(k.W and 1 or 0)-photo.Move.Y)
		if move.Magnitude>1 then move=move.Unit end
		photo.Position+=rotation:VectorToWorldSpace(move)*dt*22
		local offset=photo.Position-photo.Origin;if offset.Magnitude>70 then photo.Position=photo.Origin+offset.Unit*70 end
		photo.Position=Vector3.new(photo.Position.X,math.max(photo.Position.Y,1.5),photo.Position.Z)
		camera.CFrame=CFrame.new(photo.Position)*rotation
		camera.Focus=camera.CFrame*CFrame.new(0,0,-20)
	end
	function cityAtmosphere.Step(dt) environmentTick(math.min(dt,.15)) end
	function cityAtmosphere.Cleanup()
		exitPhoto();photoGui:Destroy();environment:Destroy()
		Lighting.ClockTime,Lighting.Brightness,Lighting.Ambient,Lighting.OutdoorAmbient=oldClock,oldBrightness,oldAmbient,oldOutdoor
		if originalAtmosphere and originalAtmosphere.Parent then originalAtmosphere.Density=oldDensity;originalAtmosphere.Haze=oldHaze end
		for _,entry in pairs(lampSounds) do if entry.Sound then entry.Sound:Destroy() end end
	end
end

local renderConnection = RunService.RenderStepped:Connect(function(dt)
	local time = os.clock()
	dt = math.min(dt, 0.1)
	updateTimelines(time, dt)
	local camera = workspace.CurrentCamera
	local cameraPosition = camera and camera.CFrame.Position or Vector3.zero
	for subject, record in pairs(records) do
		if record.root.Parent and record.humanoid.Health > 0 then
			local distance = (record.root.Position - cameraPosition).Magnitude
			local visible = distance < 220
			local cosmeticVisible=distance<85 and (subject:GetAttribute("HTCActivityMode") or "City")=="City" and player:GetAttribute("HTCPhotoMode")~=true
			if record.paidTrail then record.paidTrail.Enabled=cosmeticVisible and not liteVisuals and not reducedMotion and record.root.AssemblyLinearVelocity.Magnitude>3 end
			if record.paidTitle then record.paidTitle.Enabled=cosmeticVisible and not (subject==player and distance<1.3) end
			if time >= record.nextVisibility then
				record.nextVisibility = time + 0.3
				if record.visible ~= visible then
					record.visible = visible
					for _, drone in ipairs(record.drones) do setVisible(drone.Model, visible) end
				end
				local firstPerson = subject == player and distance < 1.3
				record.firstPerson = firstPerson
				setVisible(record.backpack, visible and not firstPerson)
				setVisible(record.gadget, visible and not firstPerson and not record.weaponVisible)
				setVisible(record.weapon, visible and not firstPerson and record.weaponVisible == true)
			end
			if visible then
				record.poseElapsed += dt
				local poseInterval = (subject == player or distance < 85) and 0 or 1 / 30
				if record.poseElapsed < poseInterval then continue end
				local step = record.poseElapsed
				record.poseElapsed = 0
				local hacking, stunned = animate(record, time, step)
				updateDrones(record, time, step, distance)
				updateHologram(record, time, step, hacking)
				updateGear(record, time)
				V3.UpdatePlayerExtras(subject, record, workspace:GetServerTimeNow(), visible, distance)
				if stunned and record.stars then
					for index, star in ipairs(record.stars) do
						local motionTime = reducedMotion and 0 or time
						local angle = motionTime * 3 + index * math.pi * 2 / #record.stars
						local center = record.root.Position + Vector3.new(math.cos(angle) * 1.2, 3.2 + math.sin(motionTime * 4 + index) * 0.15, math.sin(angle) * 1.2)
						star:PivotTo(CFrame.new(center) * CFrame.Angles(0, -angle + math.pi / 2, math.sin(motionTime * 3) * 0.12))
					end
					for index, segment in ipairs(record.stunOrbitParts or {}) do
						local angle = index * tau / 12 + (reducedMotion and 0 or time * 0.7)
						segment.CFrame = CFrame.new(record.root.Position + Vector3.new(0, 2.95, 0)) * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, 1.12)
					end
				end
			else
				clearHologram(record)
				clearStars(record)
				for _, drone in ipairs(record.drones) do
					for _, trail in ipairs(drone.Trails) do trail.Enabled = false end
				end
				if not record.restored then restoreJoints(record) record.restored = true end
			end
		end
	end
	updateNavigation(time)
	cityAtmosphere.Render(dt)
	V3.StepWorld(dt, time, cameraPosition)
end)
table.insert(globalConnections, renderConnection)
for _, subject in ipairs(Players:GetPlayers()) do trackPlayer(subject) end
table.insert(globalConnections, Players.PlayerAdded:Connect(trackPlayer))
table.insert(globalConnections, Players.PlayerRemoving:Connect(untrackPlayer))
table.insert(globalConnections, RunService.Heartbeat:Connect(function(dt)
	updateStatusLights(dt)
	updateWorldLabels(dt)
	updateWorldQuality(dt)
	cityAtmosphere.Step(dt)
end))
local existingCity = workspace:FindFirstChild("HackTheCity")
if existingCity then
	for _, descendant in ipairs(existingCity:GetDescendants()) do
		cacheStatusLight(descendant)
		registerWorldLabel(descendant)
		cacheQualityObject(descendant)
		V3.IndexWorld(descendant)
	end
end
for _, attributeName in ipairs({"Ram", "Capacity", "PlotId", "Faction", "World", "HTCNavTarget", "HTCNavLabel", "HTCUploadPosition"}) do
	table.insert(globalConnections, player:GetAttributeChangedSignal(attributeName):Connect(refreshNavigation))
end
for worldId=1,#Config.Worlds do
	table.insert(globalConnections,workspace:GetAttributeChangedSignal("HTCWorldReturnPosition"..worldId):Connect(refreshNavigation))
end
table.insert(globalConnections,player:GetAttributeChangedSignal("HTCColorPalette"):Connect(function()
	refreshEffectPalette()
	clearNavigation();refreshNavigation()
	for _,record in pairs(records) do refreshWearables(record);clearHologram(record);clearStars(record) end
end))
local navigationDebounce = false
table.insert(globalConnections, workspace.DescendantAdded:Connect(function(descendant)
	cacheStatusLight(descendant)
	registerWorldLabel(descendant)
	cacheQualityObject(descendant)
	V3.IndexWorld(descendant)
	if (descendant.Name ~= "UploadTerminal" and descendant.Name ~= "Interaction") or navigationDebounce then return end
	navigationDebounce = true
	task.delay(0.25, function()
		navigationDebounce = false
		if alive then refreshNavigation() end
	end)
end))
table.insert(globalConnections, workspace.DescendantRemoving:Connect(function(descendant)
	removeStatusLight(descendant)
	removeWorldLabel(descendant)
	removeQualityObject(descendant)
	V3.RemoveWorld(descendant)
	if navigation and navigation.Destination.Parent == descendant then
		clearNavigation()
		task.defer(function() if alive then refreshNavigation() end end)
	end
end))
script.Destroying:Connect(function()
	alive = false
	cityAtmosphere.Cleanup()
	for _, snd in pairs(V3.OverclockSounds) do if snd.Parent then snd:Destroy() end end
	table.clear(V3.OverclockSounds)
	for _, cone in pairs(V3.TurretCones) do if cone.Parent then cone:Destroy() end end
	table.clear(V3.TurretCones)
	ProximityPromptService.Enabled = originalPromptEnabled
	ProximityPromptService.MaxPromptsVisible = originalPromptLimit
	Lighting.GlobalShadows = originalGlobalShadows
	for effect, enabled in pairs(qualityEffects) do if effect.Parent then effect.Enabled = enabled end end
	for _, entry in ipairs(detailParts) do
		if entry.Part.Parent then entry.Part.LocalTransparencyModifier = entry.Original end
	end
	for _, entry in ipairs(worldLights) do
		if entry.Light.Parent then entry.Light.Enabled, entry.Light.Shadows, entry.Light.Brightness = entry.Enabled, entry.Shadows, entry.Brightness end
	end
	table.clear(detailParts)
	table.clear(detailIndices)
	table.clear(worldLights)
	table.clear(lightIndices)
	table.clear(qualityEffects)
	player:SetAttribute("HTCQualityReady", false)
	for _, entry in ipairs(worldLabels) do
		if entry.Gui.Parent then entry.Gui.Enabled = entry.OriginalEnabled end
	end
	table.clear(worldLabels)
	table.clear(labelIndices)
	table.clear(shownPrompts)
	for _, connection in ipairs(globalConnections) do connection:Disconnect() end
	for index = #timelines, 1, -1 do finishTimeline(index) end
	if flashTween then flashTween:Cancel() end
	for _, entry in ipairs(statusLights) do
		if entry.Part.Parent then entry.Part.LocalTransparencyModifier = entry.OriginalModifier end
	end
	table.clear(statusLights)
	table.clear(statusIndices)
	local subjects = {}
	for subject in pairs(playerConnections) do table.insert(subjects, subject) end
	for _, subject in ipairs(subjects) do untrackPlayer(subject) end
	clearNavigation()
	destroy(flashGui)
	destroy(effects)
	for _,item in ipairs(transientPool) do item:Destroy() end
	table.clear(transientPool)
	table.clear(transientRegistry)
end)
