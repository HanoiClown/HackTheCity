-- Temporary Studio visual fixture. prepare_visual_cli.py embeds the current
-- production-panel and ambience probes into the marked client source below.
-- Never save or publish this fixture; it only accepts session-only profiles.
--[====[VISUAL_LOCAL_SOURCE
assert(game:GetService("RunService"):IsStudio() and game:GetService("RunService"):IsClient())
local player = game:GetService("Players").LocalPlayer
local controlFolder = game.ReplicatedStorage:WaitForChild("HTCVisualExpansion", 60)
local control = controlFolder:WaitForChild("Control", 10)
local function waitFor(predicate, seconds, message)
    local deadline = os.clock() + seconds
    repeat local value = predicate() if value then return value end task.wait(.1) until os.clock() >= deadline
    error(message)
end
local function reportFailure(stage, failure)
    warn("[HTC VISUAL EXPANSION]", stage, failure)
    control:FireServer("Error", stage .. ": " .. tostring(failure))
end
local ok, failure = xpcall(function()
    local world = workspace:WaitForChild("HackTheCity", 60)
    local plot = waitFor(function()
        local plots = world:FindFirstChild("Plots")
        if not plots then return nil end
        for _, candidate in ipairs(plots:GetChildren()) do
            if candidate:GetAttribute("OwnerUserId") == player.UserId and candidate:FindFirstChild("Tycoon")
                and candidate.Tycoon:FindFirstChild("IncomePanel") and candidate.Tycoon:FindFirstChild("UploadScreen", true) then return candidate end
        end
    end, 60, "Actual Atomic base did not finish streaming to the client")
    local hud = player.PlayerGui:WaitForChild("HackTheCityUI", 30)
    assert(hud, "Production UI not ready")
    waitFor(function() return player:GetAttribute("HTCQualityReady") end, 30, "Production VFX quality registry not ready")
    task.wait(1)
    local ambienceOk, ambienceFailure = xpcall(function()
        -- INSERT_AMBIENCE_PROBE
    end, debug.traceback)
    if ambienceOk then control:FireServer("AmbiencePass") else reportFailure("Ambience", ambienceFailure) end
    do
        -- INSERT_GLASS_PROBE
    end
    local glass = workspace:WaitForChild("HTCGlassRegression", 5)
    local show, cleanup = glass:WaitForChild("Show"), glass:WaitForChild("Cleanup")
    local gui = Instance.new("ScreenGui")
    gui.Name = "HTCVisualExpansionControls"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 1000
    gui.Parent = player.PlayerGui
    local bar = Instance.new("Frame")
    bar.Size = UDim2.new(1, -20, 0, 44)
    bar.Position = UDim2.fromOffset(10, 4)
    bar.BackgroundTransparency = 1
    bar.Parent = gui
    local status = Instance.new("TextLabel")
    status.Position = UDim2.fromOffset(10, 51)
    status.Size = UDim2.new(1, -20, 0, 27)
    status.BackgroundColor3 = Color3.fromRGB(15, 23, 37)
    status.BackgroundTransparency = .12
    status.TextColor3 = Color3.fromRGB(240, 250, 255)
    status.Font = Enum.Font.GothamBold
    status.TextSize = 14
    status.Text = glass:GetAttribute("Scene")
    status.Parent = gui
    local names = {"1 FULL", "2 ANGLE", "3 2PANES", "4 ANGLE2", "5 LITE", "6 LITE2", "7 WALL", "8 BACK", "9 FLOOR", "CLEANUP"}
    for index, name in ipairs(names) do
        local button = Instance.new("TextButton")
        button.Size = UDim2.new(.1, -4, 1, 0)
        button.Position = UDim2.new((index - 1) / 10, 0, 0, 0)
        button.BackgroundColor3 = index == 10 and Color3.fromRGB(226, 122, 111) or Color3.fromRGB(56, 209, 230)
        button.TextColor3 = Color3.fromRGB(13, 22, 37)
        button.Text, button.TextSize, button.Font = name, 12, Enum.Font.GothamBold
        button.TextWrapped = true
        button.Parent = bar
        button.Activated:Connect(function()
            if index == 10 then
                cleanup:Fire()
                gui:Destroy()
                control:FireServer("Cleanup")
            else
                status.Text = show:Invoke(index)
                control:FireServer("Scene", index)
            end
        end)
    end
    control.OnClientEvent:Connect(function(command)
        if command == "Cleanup" then
            if cleanup.Parent then cleanup:Fire() end
            gui:Destroy()
            control:FireServer("CleanupDone")
        elseif type(command) == "number" then status.Text = show:Invoke(command) end
    end)
    control:FireServer("Ready", plot.Name)
    print("[HTC VISUAL EXPANSION] READY / nine scenes / session kept open for 600 seconds")
end, debug.traceback)
if not ok then reportFailure("Client setup", failure) end
VISUAL_LOCAL_SOURCE
]====]
assert(game:GetService("RunService"):IsStudio() and game:GetService("RunService"):IsServer())
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local started = os.clock()
local ready, ambiencePassed, errorText = false, false, nil
local original, player, Data, Tycoon, City, driver, folder, connection
local restored = false
local function copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, child in pairs(value) do result[key] = copy(child) end
    return result
end
local function restore()
    if restored then return end
    restored = true
    if driver then driver:Destroy() end
    if player and original and Data and Data.Get(player) then
        if City then City.Cleanup(player) end
        if Tycoon then Tycoon.Release(player) end
        local profile = Data.Get(player)
        table.clear(profile)
        for key, value in pairs(original) do profile[key] = value end
        Data.Touch(player)
        if Tycoon and profile.Faction then Tycoon.AssignPlot(player) Tycoon.Rebuild(player) end
    end
end
-- Never finish early: both success and setup errors remain inspectable.
task.delay(600, function()
    if folder then folder.Control:FireClient(player, "Cleanup") end
    task.wait(.3)
    restore()
    game:GetService("StudioTestService"):EndTest({Success = ready and ambiencePassed and errorText == nil, Error = errorText})
end)
local function waitFor(predicate, seconds, message)
    local deadline = os.clock() + seconds
    repeat local value = predicate() if value then return value end task.wait(.1) until os.clock() >= deadline
    error(message)
end
local ok, failure = xpcall(function()
    waitFor(function() return workspace:GetAttribute("HTCServerReady") end, 90, "Production server readiness timeout")
    Data = require(game.ServerScriptService["4_DataAndFactionManager"])
    Tycoon = require(game.ServerScriptService["5_TycoonEngine"])
    City = require(game.ServerScriptService["6_CityHackingAndPvP"])
    local Config = require(ReplicatedStorage["1_GameConfig"])
    player = waitFor(function()
        for _, candidate in ipairs(Players:GetPlayers()) do
            if Data.Get(candidate) and candidate:GetAttribute("SaveStatus") == "Studio session only"
                and candidate.Character and candidate.Character:FindFirstChild("HumanoidRootPart") then return candidate end
        end
    end, 90, "A session-only Studio profile is required; persistent profiles are never modified")
    original = copy(Data.Get(player))
    City.Cleanup(player)
    local changed, message = Data.SetFaction(player, "Offensive", true)
    assert(changed, message)
    assert(Data.Transact(player, "Visual fixture", function(profile)
        profile.Coins, profile.Ram, profile.Rebirths, profile.World = 250000, 0, 3, 1
        profile.Purchases = {}
        for index = 1, 8 do profile.Purchases[Config.TycoonButtons[index].Id] = true end
        return true
    end))
    assert(Tycoon.AssignPlot(player), "No base available")
    Tycoon.Rebuild(player)
    task.wait(2)
    assert(Tycoon.TeleportHome(player, true), "Could not move avatar near the real base")
    folder = Instance.new("Folder")
    folder.Name = "HTCVisualExpansion"
    folder:SetAttribute("TemporaryStudioFixture", true)
    folder:SetAttribute("BuildId", Config.BuildId)
    folder.Parent = ReplicatedStorage
    local control = Instance.new("RemoteEvent")
    control.Name = "Control"
    control.Parent = folder
    connection = control.OnServerEvent:Connect(function(sender, command, detail)
        if sender ~= player then return end
        if command == "Ready" then
            ready = true folder:SetAttribute("Ready", true)
            print("[HTC VISUAL EXPANSION] READY", Config.BuildId, detail, "elapsed", os.clock() - started)
        elseif command == "AmbiencePass" then ambiencePassed = true folder:SetAttribute("AmbiencePassed", true)
        elseif command == "Error" then errorText = tostring(detail) folder:SetAttribute("Error", errorText) warn(errorText)
        elseif command == "Scene" then folder:SetAttribute("Scene", detail)
        elseif command == "Cleanup" then restore() end
    end)
    driver = script:WaitForChild("VisualDriver"):Clone()
    driver.Parent = player:WaitForChild("PlayerGui")
    driver.Disabled = false
end, debug.traceback)
if not ok then errorText = tostring(failure) warn("[HTC VISUAL EXPANSION] SETUP ERROR", errorText) end
script.Destroying:Connect(function()
    restore()
    if connection then connection:Disconnect() end
    if folder then folder:Destroy() end
end)
