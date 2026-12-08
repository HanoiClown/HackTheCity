-- Temporary Studio client diagnostic. No preloading: observe sounds created by
-- the production VFX script, so the probe cannot conceal a failed asset load.
local RunService = game:GetService("RunService")
assert(RunService:IsStudio() and RunService:IsClient(), "Run as a Studio LocalScript")
local Players = game:GetService("Players")
local player = Players.LocalPlayer
local effects = workspace:WaitForChild("HTCClientEffects", 10)
assert(effects, "Production client effects were not created")
local environment = effects:WaitForChild("CityAtmosphere", 10)
assert(environment, "Production atmosphere was not created")
local rain = environment:WaitForChild("RainAudio", 5):WaitForChild("Rainfall", 5)
assert(rain and rain:IsA("Sound"), "Production rainfall Sound missing")
local oldQuality = player:GetAttribute("HTCVisualQuality")
local oldCalm = player:GetAttribute("HTCReducedMotion")
local checks = 0
local function check(condition, message)
    checks += 1
    assert(condition, message)
end
local function snapshot(name, maximumDrops, maximumPuddles, maximumCitizens, maximumCars)
    local counts = {RainStreak = 0, WetPavement = 0, Citizen = 0, CityTaxi = 0, Parts = 0}
    for _, item in ipairs(environment:GetDescendants()) do
        if item:IsA("BasePart") then counts.Parts += 1 end
        if item.Name == "RainStreak" or item.Name == "WetPavement" then counts[item.Name] += 1 end
        if item:IsA("Model") and item.Name:match("^Citizen%d+$") then counts.Citizen += 1 end
        if item:IsA("Model") and item.Name:match("^CityTaxi%d+$") then counts.CityTaxi += 1 end
        if item:IsA("BasePart") then
            check(not item.CanCollide and not item.CanTouch and not item.CanQuery,
                "Atmosphere part must not alter gameplay: " .. item:GetFullName())
        end
    end
    check(counts.RainStreak <= maximumDrops, name .. " rain budget exceeded")
    check(counts.WetPavement <= maximumPuddles, name .. " puddle budget exceeded")
    check(counts.Citizen <= maximumCitizens, name .. " citizen budget exceeded")
    check(counts.CityTaxi <= maximumCars, name .. " traffic budget exceeded")
    check((player:GetAttribute("HTCEffectPoolSize") or 0) <= 128, "Transient pool exceeded 128")
    print("[HTC AMBIENCE]", name, "rain", counts.RainStreak, "puddles", counts.WetPavement,
        "citizens", counts.Citizen, "cars", counts.CityTaxi, "parts", counts.Parts,
        "weather", player:GetAttribute("HTCWeather"), "hour", player:GetAttribute("HTCCityHour"))
end
local ok, failure = xpcall(function()
    player:SetAttribute("HTCVisualQuality", "Full")
    player:SetAttribute("HTCReducedMotion", false)
    task.wait(0.8)
    local observed = {}
    for _, item in ipairs(workspace:GetDescendants()) do
        if item:IsA("Sound") and (item.Name == "Rainfall" or item.Name == "ElectricMotor" or item.Name == "ServerVentilation") then
            table.insert(observed, item)
        end
    end
    local deadline = os.clock() + 8
    repeat
        local pending = false
        for _, sound in ipairs(observed) do
            if sound.Parent and not sound.IsLoaded then pending = true break end
        end
        if not pending then break end
        task.wait(0.1)
    until os.clock() >= deadline
    check(rain.IsLoaded and rain.TimeLength > 0, "Rainfall asset failed to load in the actual client: " .. rain.SoundId)
    local loaded, removed = 0, 0
    for _, sound in ipairs(observed) do
        if sound.Parent then
            print("[HTC SOUND]", sound.Name, sound.SoundId, "loaded", sound.IsLoaded,
                "length", sound.TimeLength, "playing", sound.IsPlaying, "volume", sound.Volume)
            check(sound.IsLoaded and sound.TimeLength > 0, "Ambient asset failed: " .. sound.SoundId)
            loaded += 1
        else removed += 1 end
    end
    print("[HTC SOUND] loaded", loaded, "streamed/culled before observation", removed)
    snapshot("Full", 72, 10, 8, 4)
    player:SetAttribute("HTCVisualQuality", "Lite")
    task.wait(0.8)
    snapshot("Lite", 0, 0, 2, 1)
    player:SetAttribute("HTCVisualQuality", "Full")
    player:SetAttribute("HTCReducedMotion", true)
    task.wait(0.8)
    snapshot("Reduced motion", 0, 10, 2, 1)
end, debug.traceback)
player:SetAttribute("HTCVisualQuality", oldQuality)
player:SetAttribute("HTCReducedMotion", oldCalm)
if not ok then error(failure) end
print("[HTC AMBIENCE] PASS", checks, "actual-client assertions; preferences restored")
