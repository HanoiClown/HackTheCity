-- Actual client keyboard input through the shipped QTE UI, never synthetic rewards.
-- Pre-create disabled KeyboardDriver from the embedded source when injecting.
--[====[KEYBOARD_LOCAL_SOURCE
assert(game:GetService("RunService"):IsStudio())
local player = game.Players.LocalPlayer
local remotes = game.ReplicatedStorage:WaitForChild("HTCRemotes")
local control = game.ReplicatedStorage:WaitForChild("HTCKeyboardDiagnostic"):WaitForChild("Control")
local virtual = game:GetService("UserInputService"):CreateVirtualInput()
local cas = game:GetService("ContextActionService")
local controls = require(player.PlayerScripts:WaitForChild("PlayerModule")):GetControls()
local testKey, active, startedAt
local connections = {}
connections[1] = remotes.QTE.OnClientEvent:Connect(function(packet)
    if not testKey then return end
    if packet.Type == "Start" or packet.Type == "Target" then
        active = packet.Session
        control:FireServer({Type="Target",Key=packet.Key,Step=packet.Step})
        local identity = packet.Session
        task.spawn(function()
            task.wait(.28)
            local ok, failure = xpcall(function()
                assert(packet.Key == testKey, "Server issued the forced test key")
                assert(player:GetAttribute("HTCQTEActive"), "QTE UI is active")
                local info = cas:GetBoundActionInfo("HTCQTEKeys")
                assert(next(info), "QTE owns its keyboard context")
                assert(controls.controlsEnabled == false, "Walking controls disabled during QTE")
                local root = player.Character.HumanoidRootPart
                local before = root.Position
                if packet.Type == "Start" then
                    local sent = pcall(function()
                        virtual:SendKey(true, Enum.KeyCode.One, false)
                        task.wait(.06)
                        virtual:SendKey(false, Enum.KeyCode.One, false)
                    end)
                    if sent then
                        task.wait(.08)
                        control:FireServer({Type="DigitIgnored", Key=testKey})
                    else
                        control:FireServer({Type="DigitUnsupported", Key=testKey})
                    end
                end
                if active ~= identity then return end
                virtual:SendKey(true, Enum.KeyCode[testKey], false)
                task.wait(.09)
                virtual:SendKey(false, Enum.KeyCode[testKey], false)
                local after = root.Position
                assert(Vector3.new(after.X-before.X,0,after.Z-before.Z).Magnitude < .5, "QTE key did not walk the avatar")
                control:FireServer({Type="Input", Key=testKey})
            end, debug.traceback)
            if not ok then control:FireServer({Type="Error", Message=tostring(failure)}) end
        end)
    elseif packet.Type == "End" then
        local key = testKey
        active = nil
        task.delay(.18, function()
            local ok, failure = pcall(function()
                assert(not player:GetAttribute("HTCQTEActive"), "QTE ended")
                assert(next(cas:GetBoundActionInfo("HTCQTEKeys")) == nil, "QTE key binding removed")
                assert(controls.controlsEnabled == true, "Movement controls restored")
            end)
            control:FireServer({Type=ok and "End" or "Error", Key=key, Success=packet.Success, Message=ok and packet.Message or tostring(failure)})
        end)
    end
end)
connections[2] = control.OnClientEvent:Connect(function(command)
    if command.Type == "Stop" then for _, connection in ipairs(connections) do connection:Disconnect() end return end
    if command.Type ~= "Start" then return end
    testKey = command.Key
    task.spawn(function()
        local ok, problem = xpcall(function()
            task.wait(.6)
            if player:GetAttribute("HTCMenuOpen") then
                local close
                for _, item in ipairs(player.PlayerGui.HackTheCityUI:GetDescendants()) do
                    if item:IsA("TextButton") and item.Text == "X" and item.Visible then close = item break end
                end
                assert(close, "Visible menu close button")
                local center = close.AbsolutePosition + close.AbsoluteSize / 2
                local inset = game:GetService("GuiService"):GetGuiInset()
                virtual:SendMousePosition(center + inset)
                virtual:SendMouseButton(center + inset, Enum.UserInputType.MouseButton1, true)
                task.wait(.08)
                virtual:SendMouseButton(center + inset, Enum.UserInputType.MouseButton1, false)
                task.wait(.3)
                if player:GetAttribute("HTCMenuOpen") then
                    virtual:SendMousePosition(center)
                    virtual:SendMouseButton(center, Enum.UserInputType.MouseButton1, true)
                    task.wait(.08)
                    virtual:SendMouseButton(center, Enum.UserInputType.MouseButton1, false)
                    task.wait(.3)
                end
                assert(not player:GetAttribute("HTCMenuOpen"), "Menu closed through the actual button")
            end
            local prompt = command.Prompt
            assert(prompt and prompt.Enabled, "Test prompt ready")
            assert(game:GetService("ProximityPromptService").Enabled, "World prompts enabled after menu closed")
            local root = player.Character.HumanoidRootPart
            assert((root.Position - prompt.Parent.Position).Magnitude < prompt.MaxActivationDistance, "Avatar within actual prompt range")
            prompt:InputHoldBegin()
            task.wait(prompt.HoldDuration+.15)
            prompt:InputHoldEnd()
            control:FireServer({Type="PromptHeld",Key=testKey})
        end, debug.traceback)
        if not ok then control:FireServer({Type="Error",Message=problem}) end
    end)
end)
control:FireServer({Type="Ready"})
KEYBOARD_LOCAL_SOURCE]====]

assert(game:GetService("RunService"):IsStudio() and game:GetService("RunService"):IsServer())
local D = require(game.ServerScriptService["4_DataAndFactionManager"])
local C = require(game.ServerScriptService["6_CityHackingAndPvP"])
local T = require(game.ServerScriptService["5_TycoonEngine"])
local cfg = require(game.ReplicatedStorage["1_GameConfig"])
local player = game.Players:GetPlayers()[1]
assert(player and D.Get(player) and player:GetAttribute("SaveStatus") == "Studio session only")
local keys = {"Q","W","E","R","A","S","D","F"}
local originalKeys = cfg.QTE.Keys
local originalCooldown = cfg.Objects.ATM.Cooldown
local ready, lastEnd, failure = false, nil, nil
local digits, unsupportedDigits, inputs, replyCount, digitCount, checks = 0, 0, 0, 0, 0, 0
local folder = Instance.new("Folder")
folder.Name = "HTCKeyboardDiagnostic"
local control = Instance.new("RemoteEvent")
control.Name = "Control"
control.Parent = folder
folder.Parent = game.ReplicatedStorage
local response = control.OnServerEvent:Connect(function(sender, packet)
    if sender ~= player then return end
    if packet.Type == "Ready" then ready = true
    elseif packet.Type == "Error" then failure = packet.Message
    elseif packet.Type == "End" then lastEnd = packet
    elseif packet.Type == "PromptHeld" then print("[HTC KEYBOARD] Prompt held",packet.Key)
    elseif packet.Type == "Target" then print("[HTC KEYBOARD] Target",packet.Key,packet.Step)
    elseif packet.Type == "DigitUnsupported" then unsupportedDigits += 1
    elseif packet.Type == "DigitIgnored" then digits += 1
    elseif packet.Type == "Input" then inputs += 1 end
end)
local rawReplies = game.ReplicatedStorage.HTCRemotes.QTEInput.OnServerEvent:Connect(function(sender, packet)
    if sender == player then
        replyCount += 1
        if packet.Key == "1" then digitCount += 1 end
    end
end)
local driver = assert(script:FindFirstChild("KeyboardDriver")):Clone()
driver.Parent = player.PlayerGui
driver.Enabled = true
local function check(value, message)
    checks += 1
    assert(value, message)
end
local function waitFor(predicate, seconds, message)
    local deadline = os.clock()+seconds
    repeat
        if failure then error(failure) end
        if predicate() then return end
        task.wait(.05)
    until os.clock() > deadline
    error(message)
end
local ok, problem = xpcall(function()
    waitFor(function() return ready end, 20, "Client keyboard driver ready")
    if D.Get(player).Faction ~= "Offensive" then check(D.SetFaction(player,"Offensive",D.Get(player).Faction~=nil), "Set faction") end
    local profile = D.Get(player)
    profile.Backpack = 5
    D.Touch(player)
    local targets = {}
    for _, model in ipairs(workspace.HackTheCity.Hackables:GetChildren()) do
        local kind = model:GetAttribute("ObjectType")
        if model:GetAttribute("WorldId")==1 and kind=="ATM" then table.insert(targets, model) end
    end
    check(#targets >= 1, "A street ATM target")
    -- Isolate input from target selection and the unrelated reboot timer.
    cfg.Objects.ATM.Cooldown = 0
    for index, key in ipairs(keys) do
        cfg.QTE.Keys = {key}
        profile.Ram = 0
        D.Touch(player)
        lastEnd = nil
        local model = targets[1]
        local root = model.PrimaryPart
        player.Character:PivotTo(root.CFrame * CFrame.new(0,2,-5))
        task.wait(.65)
        control:FireClient(player,{Type="Start",Key=key,Prompt=root:FindFirstChild("HackPrompt")})
        waitFor(function() return lastEnd ~= nil end, 15, "Keyboard capture ended for "..key)
        check(lastEnd.Success == true, "Capture success for "..key..": "..tostring(lastEnd.Message))
        check(profile.Ram > 0, "Server credited actual earned data for "..key)
        check(not player:GetAttribute("Hacking"), "Server session cleaned for "..key)
        print("[HTC KEYBOARD] PASS",key,"Ram",profile.Ram)
        task.wait(.25)
    end
    check(digits + unsupportedDigits == 8, "All eight digit attempts accounted for")
    print("[HTC KEYBOARD] digit input tests",digits,"API CoreGui exclusions",unsupportedDigits)
    check(digitCount == 0, "Number key never sent a QTE reply")
    check(inputs >= 8 and replyCount >= 8, "Real keyboard inputs reached server through client UI")
end, debug.traceback)
cfg.QTE.Keys = originalKeys
cfg.Objects.ATM.Cooldown = originalCooldown
C.Cleanup(player)
control:FireClient(player,{Type="Stop"})
task.wait(.1)
driver:Destroy()
response:Disconnect()
rawReplies:Disconnect()
folder:Destroy()
if not ok then error(problem) end
print("[HTC KEYBOARD] PASS",checks,"server assertions; eight actual keys, walking suppressed/restored and bindings cleaned")
