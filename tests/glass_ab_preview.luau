-- Temporary Studio-only visual reproduction; never included in the release.
assert(game:GetService("RunService"):IsStudio())
local player = game.Players.LocalPlayer
local remotes = game.ReplicatedStorage:WaitForChild("HTCRemotes")
repeat task.wait(.25) until player:GetAttribute("DataReady")
if player:GetAttribute("Faction") == "" then
    remotes.Action:InvokeServer("ChooseFaction", {Faction="Offensive"})
end
local panel
local deadline = os.clock()+30
repeat
    for _, item in ipairs(workspace.HackTheCity.Plots:GetDescendants()) do
        if item.Name == "IncomePanel" and item:IsA("BasePart") then panel=item break end
    end
    if not panel then task.wait(.25) end
until panel or os.clock()>deadline
assert(panel,"Production IncomePanel unavailable")
local ui=player.PlayerGui:WaitForChild("HackTheCityUI")
ui.Enabled=false
local folder=Instance.new("Folder")
folder.Name="HTCGlassAB"
folder.Parent=workspace
for index, material in ipairs({Enum.Material.Glass,Enum.Material.SmoothPlastic}) do
    local x=index==1 and -6 or 6
    local copy=panel:Clone()
    copy.Name=index==1 and "OriginalGlassPanel" or "CorrectedPanePanel"
    copy.CFrame=CFrame.new(x,206,0)
    copy.IncomeCounter.Display.Text="PASSIVE INCOME\n+0 BitCash / sec"
    copy.Parent=folder
    local pane=Instance.new("Part")
    pane.Name=index==1 and "OriginalGlass" or "CorrectedPane"
    pane.Anchored=true
    pane.Size=Vector3.new(11,8,1.5)
    pane.CFrame=CFrame.new(x,206,-5)
    pane.Color=Color3.fromRGB(67,213,239)
    pane.Material=material
    pane.Transparency=.72
    pane.Reflectance=index==1 and 0 or .025
    pane.Parent=folder
end
local camera=workspace.CurrentCamera
camera.CameraType=Enum.CameraType.Scriptable
camera.CFrame=CFrame.lookAt(Vector3.new(0,207,-27),Vector3.new(0,206,0))
camera.Focus=CFrame.new(0,206,0)
camera.FieldOfView=55
local info=Instance.new("ScreenGui")
info.Name="HTCGlassABCaption"
info.Parent=player.PlayerGui
local label=Instance.new("TextLabel")
label.Size=UDim2.new(.8,0,0,58)
label.Position=UDim2.new(.1,0,0,90)
label.BackgroundColor3=Color3.fromRGB(12,22,38)
label.TextColor3=Color3.new(1,1,1)
label.TextSize=20
label.Text="LEFT: clear pane fix       |       RIGHT: original Glass\nSame production sign, tint and 72% transparency"
label.Parent=info
print("[HTC GLASS AB] READY: actual production IncomePanel, corrected pane left / original Glass right")
