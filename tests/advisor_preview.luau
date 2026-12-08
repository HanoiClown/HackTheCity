-- Bounded Studio-only slow-frame reproduction. Never ship or publish this file.
local run=game:GetService("RunService")
assert(run:IsStudio() and run:IsClient())
local player=game.Players.LocalPlayer
local remotes=game.ReplicatedStorage:WaitForChild("HTCRemotes")
local virtual=game:GetService("UserInputService"):CreateVirtualInput()
repeat task.wait(.2) until player:GetAttribute("HTCSettingsReady")
if player:GetAttribute("Faction")=="" then remotes.Action:InvokeServer("ChooseFaction",{Faction="Offensive"}) end
task.wait(1)
local gui=player.PlayerGui.HackTheCityUI
local close
for _,item in ipairs(gui:GetDescendants()) do if item:IsA("TextButton") and item.Text=="X" then close=item break end end
if player:GetAttribute("HTCMenuOpen") then
    local center=close.AbsolutePosition+close.AbsoluteSize/2
    for _,point in ipairs({center+game:GetService("GuiService"):GetGuiInset(),center}) do
        virtual:SendMousePosition(point)
        virtual:SendMouseButton(point,Enum.UserInputType.MouseButton1,true)
        task.wait(.08)
        virtual:SendMouseButton(point,Enum.UserInputType.MouseButton1,false)
        task.wait(.5)
        if not player:GetAttribute("HTCMenuOpen") then break end
    end
end
assert(not player:GetAttribute("HTCMenuOpen"),"Close the faction menu before measuring")
local name="HTCAdvisorTemporarySlowFrames"
local deadline=os.clock()+75
local active=true
local function stop()
    if active then active=false; run:UnbindFromRenderStep(name) end
end
run:BindToRenderStep(name,Enum.RenderPriority.First.Value,function()
    local finish=os.clock()+.055
    repeat until os.clock()>=finish
end)
script.Destroying:Connect(stop)
task.delay(75,stop)
print("[HTC ADVISOR VISUAL] BEGIN bounded slow frames; focus this Studio window")
repeat task.wait(.1) until gui.Root.LowDetailSuggestion.Visible or os.clock()>deadline
stop()
assert(gui.Root.LowDetailSuggestion.Visible,"No recommendation before diagnostic deadline; ensure Studio stays focused")
print("[HTC ADVISOR VISUAL] PASS real sustained slow frames produced optional suggestion; load removed")
