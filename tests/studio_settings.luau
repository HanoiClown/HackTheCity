-- Actual client/server integration. Separate temporary Studio diagnostic only.
--[====[SETTINGS_LOCAL_SOURCE
assert(game:GetService("RunService"):IsStudio())
local player=game.Players.LocalPlayer
local remotes=game.ReplicatedStorage:WaitForChild("HTCRemotes")
local control=game.ReplicatedStorage:WaitForChild("HTCSettingsDiagnostic").Control
local virtual=game:GetService("UserInputService"):CreateVirtualInput()
local checks=0
local function check(value,message) assert(value,message); checks+=1 end
local function waitFor(predicate,message)
    local deadline=os.clock()+12
    repeat if predicate() then return end task.wait(.1) until os.clock()>deadline
    error(message)
end
local function click(button,predicate)
    check(button and button:IsA("TextButton"),"Production button exists")
    local center=button.AbsolutePosition+button.AbsoluteSize/2
    local inset=game:GetService("GuiService"):GetGuiInset()
    for _,position in ipairs({center+inset,center}) do
        virtual:SendMousePosition(position)
        virtual:SendMouseButton(position,Enum.UserInputType.MouseButton1,true)
        task.wait(.08)
        virtual:SendMouseButton(position,Enum.UserInputType.MouseButton1,false)
        local deadline=os.clock()+2
        repeat if predicate() then return end task.wait(.1) until os.clock()>deadline
    end
    error("Production button did not reach expected state: "..button.Name)
end
local ok,problem=xpcall(function()
    waitFor(function() return player:GetAttribute("HTCSettingsReady") end,"Initial settings ready")
    check(player:GetAttribute("HTCVisualQuality")=="Full" and player:GetAttribute("HTCReducedMotion")==false,"Legacy defaults apply")
    local first=remotes.Action:InvokeServer("UpdateSettings",{LowDetail=true,ReducedMotion=false})
    check(first.Ok and first.Result.Settings.LowDetail and first.Result.Settings.ReducedMotion==false,"Pre-faction update accepted")
    local revision=first.Result.SettingsRevision
    waitFor(function() return player:GetAttribute("HTCVisualQuality")=="Lite" end,"Authoritative state applies Lite")
    local invalid=remotes.Action:InvokeServer("UpdateSettings",{LowDetail="bad",Coins=999999})
    check(not invalid.Ok,"Malformed setting payload rejected")
    local state=remotes.Action:InvokeServer("GetState").State
    check(state.SettingsRevision==revision and state.Settings.LowDetail and state.Coins==150,"Invalid patch leaves settings and progress intact")
    local chosen=remotes.Action:InvokeServer("ChooseFaction",{Faction="Offensive"})
    check(chosen.Ok,"Faction selected")
    task.wait(.6)
    local gui=player.PlayerGui.HackTheCityUI
    if player:GetAttribute("HTCMenuOpen") then
        local close
        for _,item in ipairs(gui:GetDescendants()) do if item:IsA("TextButton") and item.Text=="X" then close=item break end end
        click(close,function() return not player:GetAttribute("HTCMenuOpen") end)
    end
    click(gui:FindFirstChild("NextObjective",true),function() return player:GetAttribute("HTCMenuOpen") end)
    local settings
    for _,item in ipairs(gui:GetDescendants()) do if item:IsA("TextButton") and item.Text=="SETTINGS" then settings=item break end end
    click(settings,function() return gui:FindFirstChild("LowDetailToggle",true)~=nil end)
    local low=gui:FindFirstChild("LowDetailToggle",true)
    click(low,function() return player:GetAttribute("HTCVisualQuality")=="Full" end)
    task.wait(.3)
    local motion=gui:FindFirstChild("ReducedMotionToggle",true)
    local body=gui:FindFirstChild("MenuContent",true)
    body.CanvasPosition=Vector2.new(0, math.max(0,motion.AbsolutePosition.Y-body.AbsolutePosition.Y+body.CanvasPosition.Y-body.AbsoluteSize.Y/2))
    task.wait(.2)
    click(motion,function() return player:GetAttribute("HTCReducedMotion")==true end)
    task.wait(.5)
    state=remotes.Action:InvokeServer("GetState").State
    check(state.Settings.LowDetail==false and state.Settings.ReducedMotion==true,"Real UI changes reach server profile")
    check(state.SettingsRevision==revision+2,"Each real toggle advances one revision")
    check(not gui:FindFirstChild("LowDetailSuggestion",true).Visible,"Explicit full choice suppresses recommendation")
    print("[HTC SETTINGS CLIENT] PASS",checks,"checks; real settings buttons and authoritative attributes")
end,debug.traceback)
control:FireServer({Success=ok,Error=problem,Checks=checks})
SETTINGS_LOCAL_SOURCE]====]

assert(game:GetService("RunService"):IsStudio())
local Data=require(game.ServerScriptService["4_DataAndFactionManager"])
local Tycoon=require(game.ServerScriptService["5_TycoonEngine"])
local player=game.Players:GetPlayers()[1]
assert(Data.Get(player).Faction==nil,"Fresh Studio profile required")
local folder=Instance.new("Folder")
folder.Name="HTCSettingsDiagnostic"
folder.Parent=game.ReplicatedStorage
local control=Instance.new("RemoteEvent")
control.Name="Control"
control.Parent=folder
local result
local connection=control.OnServerEvent:Connect(function(sender,packet) if sender==player then result=packet end end)
local driver=script.SettingsDriver:Clone()
driver.Parent=player.PlayerGui
driver.Enabled=true
local deadline=os.clock()+75
repeat task.wait(.1) until result or os.clock()>deadline
assert(result and result.Success,tostring(result and result.Error or "Client settings deadline"))
local profile=Data.Get(player)
assert(profile.Settings.LowDetail==false and profile.Settings.ReducedMotion==true)
assert(player:GetAttribute("HTCVisualQuality")==nil and player:GetAttribute("HTCReducedMotion")==nil,"Visual attributes stay local")
assert(Data.SetFaction(player,"Defensive",true))
profile=Data.Get(player)
assert(profile.Settings.LowDetail==false and profile.Settings.ReducedMotion==true,"Hard faction reset retains settings")
profile.Rebirths=3
Data.Touch(player)
Tycoon.Rebuild(player)
task.wait(.5)
connection:Disconnect()
driver:Destroy()
folder:Destroy()
print("[HTC SETTINGS] PASS",result.Checks,"client checks, server isolation, faction reset retention")
