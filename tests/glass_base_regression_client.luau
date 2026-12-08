-- Temporary client diagnostic, never shipped. Uses the actual current base,
-- income screen and upload screen; it does not move or clone those screens.
-- Call workspace.HTCGlassRegression.Show:Invoke(sceneNumber) in Client context.
-- Scene names and optical conditions are printed for screenshot evidence.
local RunService = game:GetService("RunService")
assert(RunService:IsStudio() and RunService:IsClient(), "Run as a Studio LocalScript")
local Players = game:GetService("Players")
local player = Players.LocalPlayer
local world = workspace:WaitForChild("HackTheCity")
local plot
for _, candidate in ipairs(world.Plots:GetChildren()) do
    if candidate:GetAttribute("OwnerUserId") == player.UserId then plot = candidate break end
end
assert(plot and plot:FindFirstChild("Tycoon"), "Choose a faction and load the actual base first")
local structure, origin = plot.Tycoon, plot:GetAttribute("Origin")
local income = structure:FindFirstChild("IncomePanel")
local upload = structure.UploadStation:FindFirstChild("UploadScreen", true)
assert(income and upload, "Both production screens must exist")
local glazing = structure:FindFirstChild("FrontGlass", true)
assert(glazing and glazing.Material == Enum.Material.SmoothPlastic and glazing:GetAttribute("HTCLabelTransparent"), "STALE ARTIFACT: base has not received the glazing fix")
assert(not income.IncomeCounter.AlwaysOnTop and not upload.Screen.AlwaysOnTop, "Screens must use normal depth occlusion")
local folder = Instance.new("Folder")
folder.Name = "HTCGlassRegression"
folder.Parent = workspace
local secondPane = glazing:Clone()
secondPane.Name = "SecondActualPane"
secondPane.Size = Vector3.new(40, 14, 1.5)
secondPane.CFrame = origin * CFrame.new(22, 8, -50)
secondPane.CanCollide = false
secondPane.Parent = folder
local wall = Instance.new("Part")
wall.Name = "OpaqueControl"
wall.Size = Vector3.new(38, 12, 1)
wall.CFrame = origin * CFrame.new(22, 7, -46)
wall.Anchored, wall.CanCollide = true, false
wall.Color = Color3.fromRGB(40, 50, 66)
wall.Parent = folder
local camera = workspace.CurrentCamera
local oldType, oldFrame, oldFocus, oldFov = camera.CameraType, camera.CFrame, camera.Focus, camera.FieldOfView
local oldQuality = player:GetAttribute("HTCVisualQuality")
local hud = player.PlayerGui:FindFirstChild("HackTheCityUI")
local oldHud = hud and hud.Enabled
if hud then hud.Enabled = false end
local scenes = {
    {"FULL / FRONT / ONE PANE", "Full", false, false, Vector3.new(22, 7, -66)},
    {"FULL / OBLIQUE / ONE PANE", "Full", false, false, Vector3.new(7, 8, -64)},
    {"FULL / FRONT / TWO PANES", "Full", true, false, Vector3.new(22, 7, -66)},
    {"FULL / OBLIQUE / TWO PANES", "Full", true, false, Vector3.new(7, 8, -64)},
    {"LITE / FRONT / ONE PANE", "Lite", false, false, Vector3.new(22, 7, -66)},
    {"LITE / OBLIQUE / TWO PANES", "Lite", true, false, Vector3.new(7, 8, -64)},
    {"OPAQUE WALL / TEXT MUST BE HIDDEN", "Full", false, true, Vector3.new(22, 7, -66)},
    {"BACK FACES / TEXT MUST BE HIDDEN", "Full", false, false, Vector3.new(22, 7, -17)},
    {"UPPER FLOOR / SOLID SLAB OCCLUSION", "Full", false, false, Vector3.new(22, 32, -31)},
}
local show = Instance.new("BindableFunction")
show.Name = "Show"
show.Parent = folder
show.OnInvoke = function(index)
    local scene = scenes[index]
    assert(scene, "Scene index must be 1–9")
    secondPane.Transparency = scene[3] and glazing.Transparency or 1
    wall.Transparency = scene[4] and 0 or 1
    player:SetAttribute("HTCVisualQuality", scene[2])
    local position = origin:PointToWorldSpace(scene[5])
    local focus = origin:PointToWorldSpace(Vector3.new(22, 4.8, -31))
    camera.CameraType = Enum.CameraType.Scriptable
    camera.FieldOfView = 52
    camera.CFrame = CFrame.lookAt(position, focus)
    camera.Focus = CFrame.new(focus)
    folder:SetAttribute("Scene", scene[1])
    print("[HTC GLASS BASE]", index, scene[1], "incomeText", income.IncomeCounter.Display.Text, "uploadText", upload.Screen.Display.Text)
    return scene[1]
end
local cleaned = false
local function cleanup()
    if cleaned then return end
    cleaned = true
    camera.CameraType, camera.CFrame, camera.Focus, camera.FieldOfView = oldType, oldFrame, oldFocus, oldFov
    player:SetAttribute("HTCVisualQuality", oldQuality)
    if hud then hud.Enabled = oldHud end
    if folder.Parent then folder:Destroy() end
end
script.Destroying:Connect(cleanup)
local clean = Instance.new("BindableEvent")
clean.Name = "Cleanup"
clean.Event:Connect(cleanup)
clean.Parent = folder
show:Invoke(1)
print("[HTC GLASS BASE] READY: 9 scenes, actual production panels; invoke Show or Cleanup")
