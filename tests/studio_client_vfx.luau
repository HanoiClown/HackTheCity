-- Temporary Studio session fixture. Staged entitlements are never receipts or purchases.
--[====[CLIENT_VFX_LOCAL_SOURCE
assert(game:GetService("RunService"):IsStudio() and game:GetService("RunService"):IsClient())
local player=game.Players.LocalPlayer
local diagnostic=game.ReplicatedStorage:WaitForChild("HTCClientVFXDiagnostic",40)
local control,resultRemote=diagnostic.Control,diagnostic.Result
local action=game.ReplicatedStorage.HTCRemotes.Action
local input=game:GetService("UserInputService")
local virtual=input:CreateVirtualInput()
local cas=game:GetService("ContextActionService")
local run=game:GetService("RunService")
local checks,errors=0,{}
local currentPhase="startup"
local function phase(name)
    currentPhase=name
    print("[HTC CLIENT VFX PHASE]",name)
end
local errorConnection
pcall(function()
    errorConnection=game:GetService("ScriptContext").Error:Connect(function(message,stack,source)
        if source and (source.Name=="9_ClientVFXAndAnimations" or source.Name=="8_ClientUIAndQTE") then table.insert(errors,tostring(message).." / "..tostring(stack)) end
    end)
end)
local function check(value,message) assert(value,message) checks+=1 end
local function waitFor(predicate,message,seconds)
    local deadline=os.clock()+(seconds or 8)
    repeat local value=predicate() if value then return value end task.wait(.05) until os.clock()>deadline
    error(message)
end
local function rpc(name,payload)
    local response=action:InvokeServer(name,payload or {})
    check(response and response.Ok,response and response.Message or "No action reply")
    return response
end
local function preference(patch)
    rpc("UpdateSettings",patch)
    waitFor(function()
        return (patch.LowDetail==nil or player:GetAttribute("HTCVisualQuality")== (patch.LowDetail and "Lite" or "Full"))
            and (patch.ReducedMotion==nil or player:GetAttribute("HTCReducedMotion")==patch.ReducedMotion)
            and (patch.ColorPalette==nil or player:GetAttribute("HTCColorPalette")==patch.ColorPalette)
    end,"Confirmed setting attributes")
    task.wait(.35)
end
local function selectCosmetic(category,id)
    rpc("Expansion",{Op="SelectCosmetic",Category=category,Id=id})
    waitFor(function() return player:GetAttribute(category=="Trail" and "HTCTrailCosmetic" or "HTCTitleCosmetic")==id end,"Server selection attribute")
    task.wait(.2)
end
local function rootPart() return player.Character and player.Character:FindFirstChild("HumanoidRootPart") end
local function playerEffects()
    local effects=workspace:FindFirstChild("HTCClientEffects")
    return effects and effects:FindFirstChild("Player_"..player.UserId)
end
local function cosmetic(name) local folder=playerEffects() return folder and folder:FindFirstChild(name,true) end
local function nav() local effects=workspace:FindFirstChild("HTCClientEffects") return effects and effects:FindFirstChild("HomeNavigation") end
local function visible(object)
    local current=object
    while current and current~=player.PlayerGui do
        if current:IsA("GuiObject") and not current.Visible then return false end
        if current:IsA("ScreenGui") and not current.Enabled then return false end
        current=current.Parent
    end
    return current==player.PlayerGui
end
local function guiButton(name)
    for _,object in ipairs(player.PlayerGui:GetDescendants()) do if object:IsA("TextButton") and object.Name==name and visible(object) then return object end end
end
local function click(button,predicate)
    check(button and button:IsA("TextButton"),"Actual button exists")
    check(visible(button) and button:GetAttribute("Enabled")~=false,"Actual button is visible and enabled: "..button.Text)
    task.wait(.12)
    local center=button.AbsolutePosition+button.AbsoluteSize/2
    local inset=game:GetService("GuiService"):GetGuiInset()
    print("[HTC CLIENT VFX CLICK]",button:GetFullName(),button.Text,center,button.AbsoluteSize)
    for _,point in ipairs({center+inset,center}) do
        virtual:SendMousePosition(point)
        virtual:SendMouseButton(point,Enum.UserInputType.MouseButton1,true)
        task.wait(.07)
        virtual:SendMouseButton(point,Enum.UserInputType.MouseButton1,false)
        local deadline=os.clock()+2
        repeat if predicate() then task.wait(.22) return end task.wait(.08) until os.clock()>deadline
    end
    error("Actual button did not activate: "..button.Name.." / "..button.Text.." / visible="..tostring(visible(button)))
end
local function closeMenu()
    if not player:GetAttribute("HTCMenuOpen") then return end
    local candidate=waitFor(function()
        if not player:GetAttribute("HTCMenuOpen") then return true end
        for _,item in ipairs(player.PlayerGui.HackTheCityUI:GetDescendants()) do
            if item:IsA("TextButton") and item.Text=="X" and visible(item) and item:GetAttribute("Enabled")~=false then return item end
        end
    end,"Current production modal must expose its visible close button",10)
    if candidate==true then return end
    click(candidate,function() return not player:GetAttribute("HTCMenuOpen") end)
end
local function aimCamera()
    local root=rootPart()
    workspace.CurrentCamera.CameraType=Enum.CameraType.Scriptable
    workspace.CurrentCamera.CFrame=CFrame.lookAt(root.Position+Vector3.new(0,7,18),root.Position+Vector3.new(0,2,0))
end
local function sampleTrail(expectEnabled)
    aimCamera()
    local function trace(tag)
        local root,trail=rootPart(),cosmetic("SignalTrail")
        local velocity=root and root.AssemblyLinearVelocity or Vector3.zero
        local distance=root and (workspace.CurrentCamera.CFrame.Position-root.Position).Magnitude or math.huge
        local text=string.format("%s expected=%s enabled=%s quality=%s reduced=%s mode=%s photo=%s distance=%.2f velocity=(%.2f,%.2f,%.2f) horizontal=%.2f",tag,tostring(expectEnabled),tostring(trail and trail.Enabled),tostring(player:GetAttribute("HTCVisualQuality")),tostring(player:GetAttribute("HTCReducedMotion")),tostring(player:GetAttribute("HTCActivityMode")),tostring(player:GetAttribute("HTCPhotoMode")),distance,velocity.X,velocity.Y,velocity.Z,Vector3.new(velocity.X,0,velocity.Z).Magnitude)
        print("[HTC CLIENT VFX TRAIL]",text)
        return text
    end
    trace("before input")
    -- The production property is written during RenderStepped. Camera changes and
    -- physics velocity can happen between those writes, so neither is evidence of
    -- an effect fault until its predicates have stayed valid across render passes.
    run.RenderStepped:Wait()
    run.RenderStepped:Wait()
    virtual:SendKey(true,Enum.KeyCode.D,false)
    local started=os.clock()
    local stableFrames,verifiedFrames=0,0
    local deadline=started+1.5
    repeat
        run.RenderStepped:Wait()
        run.Heartbeat:Wait()
        local trail=cosmetic("SignalTrail")
        local root=rootPart()
        local velocity=root.AssemblyLinearVelocity
        local moving=Vector3.new(velocity.X,0,velocity.Z).Magnitude>4
        local visible=(workspace.CurrentCamera.CFrame.Position-root.Position).Magnitude<80
            and (player:GetAttribute("HTCActivityMode") or "City")=="City" and player:GetAttribute("HTCPhotoMode")~=true
        stableFrames=trail and moving and visible and (os.clock()-started>=.2) and stableFrames+1 or 0
        if stableFrames>=3 then
            if verifiedFrames==0 then trace("first stable sample") end
            if trail.Enabled~=expectEnabled then
                local details=trace("stable mismatch")
                virtual:SendKey(false,Enum.KeyCode.D,false)
                check(false,"Paid trail respects sustained motion and selected quality: "..details)
            end
            check(trail.Enabled==expectEnabled,"Paid trail respects sustained motion and selected quality")
            verifiedFrames+=1
        end
    until verifiedFrames>=6 or os.clock()>deadline
    virtual:SendKey(false,Enum.KeyCode.D,false)
    trace("after sustained sampling")
    check(verifiedFrames>=6,"Actual keyboard movement must provide six stable render samples above the horizontal speed threshold")
end
local function effectCounts()
    local count,folders=0,0
    for _,item in ipairs(workspace.HTCClientEffects:GetChildren()) do
        if item.Name=="PacketBurst" then
            folders+=1
            for _,part in ipairs(item:GetChildren()) do if part:IsA("BasePart") then count+=1 end end
        end
    end
    return count,folders
end
local originalCamera,originalFov=workspace.CurrentCamera.CameraType,workspace.CurrentCamera.FieldOfView
local temporaryPortalParent,portalFolder,temporaryReturn
local ok,problem=xpcall(function()
    phase("startup readiness and current modal")
    waitFor(function() return player:GetAttribute("HTCSettingsReady") and player:GetAttribute("HTCQualityReady") and player:GetAttribute("Faction") and playerEffects() end,"Production client ready",30)
    task.wait(.6)
    closeMenu()
    phase("server entitlement selection and avatar attachments")
    check(control:InvokeServer("Home"),"Safe test position")
    waitFor(function() return player:GetAttribute("InSafeZone")==true end,"Safe-zone attribute")
    preference({LowDetail=false,ReducedMotion=false,ColorPalette="Default"})
    selectCosmetic("Trail","CyanTrail")
    selectCosmetic("Title","GoldTitle")
    local trail=waitFor(function() return cosmetic("SignalTrail") end,"Equipped trail is constructed")
    local title=waitFor(function() return cosmetic("SupporterTitle") end,"Equipped title is constructed")
    check(trail.Attachment0.Parent==rootPart() and trail.Attachment1.Parent==rootPart(),"Paid trail attaches to the real avatar")
    check(title.Adornee==rootPart() and title.AlwaysOnTop==false,"Title uses the actual avatar and respects opaque occlusion")
    phase("Full trail during actual keyboard movement")
    sampleTrail(true)
    phase("Lite and Reduced Motion suppress trail")
    preference({LowDetail=true})
    sampleTrail(false)
    preference({LowDetail=false,ReducedMotion=true})
    sampleTrail(false)
    preference({ReducedMotion=false})
    phase("replace remove and re-equip cosmetics without attachment leaks")
    selectCosmetic("Trail","SunsetTrail")
    check(cosmetic("SignalTrail")~=trail and trail.Parent==nil,"Changing cosmetic replaces its trail")
    local attachments=0
    for _,child in ipairs(rootPart():GetChildren()) do if child.Name=="HTCOwnedTrailA" or child.Name=="HTCOwnedTrailB" then attachments+=1 end end
    check(attachments==2,"Changing selection does not leak avatar attachments")
    selectCosmetic("Trail","")
    check(cosmetic("SignalTrail")==nil,"Removing the cosmetic destroys its trail")
    selectCosmetic("Trail","AuroraTrail")
    check(cosmetic("SignalTrail")~=nil,"A different owned trail can be equipped again")
    selectCosmetic("Title","")
    check(cosmetic("SupporterTitle")==nil,"Removing title clears its billboard")
    selectCosmetic("Title","GoldTitle")

    phase("late custom navigation target and label")
    local destination=rootPart().Position+Vector3.new(20,0,-20)
    player:SetAttribute("HTCNavLabel",nil)
    player:SetAttribute("HTCNavTarget",destination)
    local firstNav=waitFor(nav,"Late custom target builds a navigation effect")
    check((firstNav.MapWaypoint.Position-destination).Magnitude<.01,"Navigation preserves exact Vector3 destination")
    task.wait(.1)
    player:SetAttribute("HTCNavLabel","LATE ROUTE LABEL")
    waitFor(function() local current=nav() local marker=current and current:FindFirstChild("HomeMarker") return marker and marker:FindFirstChildWhichIsA("TextLabel").Text:find("LATE ROUTE LABEL",1,true) end,"Late route label is reflected without stale text")
    for _,case in ipairs({{"Deuteranopia",Color3.fromRGB(245,188,98)},{"Protanopia",Color3.fromRGB(222,191,255)},{"Tritanopia",Color3.fromRGB(221,219,253)}}) do
        phase("saved palette "..case[1])
        preference({ColorPalette=case[1]})
        local current=waitFor(nav,"Palette rebuild keeps navigation")
        check(current.FullRAMHomeNavigation.Color.Keypoints[1].Value==case[2],"Route color follows saved palette "..case[1])
        check(cosmetic("SignalTrail") and cosmetic("SupporterTitle"),"Palette refresh preserves paid cosmetic selection")
        task.wait(.55)
    end
    player:SetAttribute("HTCNavTarget",nil)
    player:SetAttribute("HTCNavLabel",nil)
    waitFor(function() return nav()==nil end,"Empty RAM and no route clear navigation")

    phase("late world-return fallback after portal stream-out")
    -- Temporarily stream the local portal folder out to exercise the real late fallback.
    portalFolder=workspace.HackTheCity:FindFirstChild("Portals")
    if portalFolder then temporaryPortalParent=portalFolder.Parent portalFolder.Parent=nil end
    temporaryReturn=workspace:GetAttribute("HTCWorldReturnPosition2")
    workspace:SetAttribute("HTCWorldReturnPosition2",nil)
    check(control:InvokeServer("FallbackStart"),"Server stages full RAM in a remote world")
    waitFor(function() return player:GetAttribute("World")==2 and player:GetAttribute("Ram")==player:GetAttribute("Capacity") end,"Remote-world full-RAM attributes")
    task.wait(.3)
    workspace:SetAttribute("HTCWorldReturnPosition2",destination)
    waitFor(function() local current=nav() return current and current:FindFirstChild("StreamedRouteTarget") end,"Late world-return attribute builds the fallback route")
    check((nav().StreamedRouteTarget.Position-destination).Magnitude<.01,"Late fallback uses the received position")
    workspace:SetAttribute("HTCWorldReturnPosition2",temporaryReturn)
    if portalFolder then portalFolder.Parent=temporaryPortalParent temporaryPortalParent=nil end
    check(control:InvokeServer("FallbackEnd"),"Server restores ordinary RAM and world")
    waitFor(function() return player:GetAttribute("Ram")==0 and nav()==nil end,"Fallback cleans up after RAM is restored")

    preference({LowDetail=false,ReducedMotion=false,ColorPalette="Default"})
    aimCamera()
    for cycle=1,2 do
        phase("bounded effect pool cycle "..cycle)
        check(control:InvokeServer("Burst"),"Server emits cosmetic-only stress packets")
        local maximum,maximumFolders=0,0
        local deadline=os.clock()+1.2
        repeat
            local count,folders=effectCounts()
            maximum=math.max(maximum,count) maximumFolders=math.max(maximumFolders,folders)
            check(count<=240 and folders<=36,"Live transient effects remain within production budgets")
            run.RenderStepped:Wait()
        until os.clock()>deadline
        check(maximum>0,"Stress packets created observable production particles")
        waitFor(function() return select(1,effectCounts())==0 end,"Transient particles expire",5)
        waitFor(function() return (player:GetAttribute("HTCEffectPoolSize") or 0)>0 end,"Expired particles return to the production pool",5)
        check(player:GetAttribute("HTCEffectPoolSize")<=128,"Reused pool stays bounded after cycle "..cycle)
        print("[HTC CLIENT VFX POOL]",cycle,maximum,maximumFolders,player:GetAttribute("HTCEffectPoolSize"))
    end

    phase("photo camera actual keyboard movement and P exit")
    check(control:InvokeServer("Home"),"Return to safety for real camera test")
    waitFor(function() return player:GetAttribute("InSafeZone")==true end,"Photo test safety")
    workspace.CurrentCamera.CameraType=Enum.CameraType.Custom
    workspace.CurrentCamera.FieldOfView=63
    local storedFov=workspace.CurrentCamera.FieldOfView
    local function identity(object)
        if not object then return "nil" end
        local gotId,id=pcall(function() return object:GetDebugId(8) end)
        return object:GetFullName()..(gotId and (" #"..id) or " [engine debug id unavailable]")
    end
    print("[HTC CLIENT VFX CAMERA]","entry requestedFov=63 storedFov="..string.format("%.9f",storedFov),"subject="..identity(workspace.CurrentCamera.CameraSubject),"humanoid="..identity(player.Character.Humanoid))
    player:SetAttribute("HTCPhotoMode",true)
    waitFor(function() return workspace.CurrentCamera.CameraType==Enum.CameraType.Scriptable end,"Photo mode owns the actual camera")
    check(not player.PlayerGui.HackTheCityUI.Root.Visible,"Photo hides gameplay HUD")
    check(next(cas:GetBoundActionInfo("HTCPhotoInput"))~=nil,"Photo input context is registered")
    local startPosition=workspace.CurrentCamera.CFrame.Position
    virtual:SendKey(true,Enum.KeyCode.W,false) task.wait(.25) virtual:SendKey(false,Enum.KeyCode.W,false)
    check((workspace.CurrentCamera.CFrame.Position-startPosition).Magnitude>1,"Actual keyboard input moves the photo camera")
    virtual:SendKey(true,Enum.KeyCode.P,false) task.wait(.07) virtual:SendKey(false,Enum.KeyCode.P,false)
    waitFor(function() return not player:GetAttribute("HTCPhotoMode") and workspace.CurrentCamera.CameraType==Enum.CameraType.Custom end,"P exits photo and restores Custom camera")
    local restoredFov,restoredSubject=workspace.CurrentCamera.FieldOfView,workspace.CurrentCamera.CameraSubject
    local expectedSubject=player.Character.Humanoid
    print("[HTC CLIENT VFX CAMERA]","exit actualFov="..string.format("%.9f",restoredFov),"storedFov="..string.format("%.9f",storedFov),"delta="..string.format("%.9f",restoredFov-storedFov),"subject="..identity(restoredSubject),"expected="..identity(expectedSubject),"exactSubject="..tostring(restoredSubject==expectedSubject))
    check(math.abs(restoredFov-storedFov)<=1e-3 and math.abs(restoredFov-63)<=1e-3,"Photo restores FOV within engine float precision")
    check(restoredSubject==expectedSubject,"Photo restores the exact current character Humanoid subject")
    check(next(cas:GetBoundActionInfo("HTCPhotoInput"))==nil and player.PlayerGui.HackTheCityUI.Root.Visible,"Photo exit releases bindings and restores HUD")
    phase("persistent photo exit button")
    player:SetAttribute("HTCPhotoMode",true)
    waitFor(function() return workspace.CurrentCamera.CameraType==Enum.CameraType.Scriptable end,"Second photo session")
    click(guiButton("ExitPhotoMode"),function() return player:GetAttribute("HTCPhotoMode")==false end)
    check(workspace.CurrentCamera.CameraType==Enum.CameraType.Custom,"Persistent real exit button restores camera")
    phase("photo automatic unsafe exit and unsafe entry rejection")
    player:SetAttribute("HTCPhotoMode",true)
    waitFor(function() return workspace.CurrentCamera.CameraType==Enum.CameraType.Scriptable end,"Safety-exit photo session")
    check(control:InvokeServer("Unsafe"),"Server moves the real avatar outside safety")
    waitFor(function() return player:GetAttribute("InSafeZone")==false and player:GetAttribute("HTCPhotoMode")==false and workspace.CurrentCamera.CameraType==Enum.CameraType.Custom end,"Leaving safety exits photo automatically")
    player:SetAttribute("HTCPhotoMode",true)
    waitFor(function() return player:GetAttribute("HTCPhotoMode")==false end,"Unsafe photo entry is rejected")
    check(control:InvokeServer("Home"),"Restore safe test location")
    waitFor(function() return player:GetAttribute("InSafeZone")==true end,"Safe before cleanup")
    if errorConnection then check(#errors==0,"No production client errors: "..table.concat(errors," | "))
    else print("[HTC CLIENT VFX LIMIT] ScriptContext error observer unavailable; inspect the Studio CLI creator-error log.") end
    print("[HTC CLIENT VFX RUNTIME] PASS",checks,"checks; staged entitlements, real selection, trails/title, quality, palette, late nav, bounded pooling, actual keyboard/button photo exit")
    print("[HTC CLIENT VFX LIMIT] Focus loss and physical gamepad disconnect are read-only reviewed; public VirtualInput does not inject those lifecycle events.")
end,debug.traceback)
if not ok then problem=currentPhase..": "..tostring(problem) warn("[HTC CLIENT VFX FAILED PHASE]",problem) end
pcall(function() virtual:SendKey(false,Enum.KeyCode.W,false) virtual:SendKey(false,Enum.KeyCode.D,false) end)
player:SetAttribute("HTCPhotoMode",false)
player:SetAttribute("HTCNavTarget",nil)
player:SetAttribute("HTCNavLabel",nil)
if temporaryPortalParent and portalFolder then portalFolder.Parent=temporaryPortalParent end
if temporaryReturn then workspace:SetAttribute("HTCWorldReturnPosition2",temporaryReturn) end
workspace.CurrentCamera.CameraType=originalCamera
workspace.CurrentCamera.FieldOfView=originalFov
if errorConnection then errorConnection:Disconnect() end
resultRemote:FireServer({Success=ok,Error=problem,Checks=checks})
CLIENT_VFX_LOCAL_SOURCE]====]

assert(game:GetService("RunService"):IsStudio() and game:GetService("RunService"):IsServer())
local Data=require(game.ServerScriptService["4_DataAndFactionManager"])
local Tycoon=require(game.ServerScriptService["5_TycoonEngine"])
local Config=require(game.ReplicatedStorage["1_GameConfig"])
local player=game.Players:GetPlayers()[1]
assert(player and player:GetAttribute("SaveStatus")=="Studio session only","VFX fixture requires an isolated Studio profile")
local profile=Data.Get(player)
if not profile.Faction then assert(Data.SetFaction(player,"Offensive",false)) profile=Data.Get(player) end
local function clone(value)
    if type(value)~="table" then return value end
    local copy={}
    for key,item in pairs(value) do copy[key]=clone(item) end
    return copy
end
local original=clone(profile)
profile.Ram=0 profile.World=1
for _,id in ipairs({"CyanTrail","SunsetTrail","AuroraTrail","GoldTitle"}) do profile.Monetization.Owned[id]=true end
Data.Touch(player)
Tycoon.Rebuild(player)
Tycoon.TeleportHome(player,true)
local folder=Instance.new("Folder") folder.Name="HTCClientVFXDiagnostic" folder.Parent=game.ReplicatedStorage
local control=Instance.new("RemoteFunction") control.Name="Control" control.Parent=folder
local resultRemote=Instance.new("RemoteEvent") resultRemote.Name="Result" resultRemote.Parent=folder
local result,burstCount=nil,0
control.OnServerInvoke=function(who,command)
    if who~=player then return false end
    if command=="Home" then return Tycoon.TeleportHome(player,true)
    elseif command=="Unsafe" then player.Character:PivotTo(CFrame.new(0,5,-95)) return true
    elseif command=="FallbackStart" then profile.World=2 profile.Ram=Config.GetCapacity(profile) Data.Touch(player) return true
    elseif command=="FallbackEnd" then profile.World=1 profile.Ram=0 Data.Touch(player) return true
    elseif command=="Burst" and burstCount<2 then
        burstCount+=1
        task.spawn(function()
            for _=1,12 do
                for _=1,8 do game.ReplicatedStorage.HTCRemotes.VFX:FireClient(player,"Miss",{UserId=player.UserId}) end
                task.wait(.04)
            end
        end)
        return true
    end
    return false
end
local connection=resultRemote.OnServerEvent:Connect(function(who,packet) if who==player and type(packet)=="table" then result=packet end end)
local driver=script.ClientVFXDriver:Clone() driver.Parent=player.PlayerGui driver.Disabled=false
local deadline=os.clock()+150
repeat task.wait(.1) until result or os.clock()>deadline
local noReceipt=true
for id,receipt in pairs(profile.Monetization.Receipts) do
    local prior=original.Monetization.Receipts[id]
    if not prior or prior.ProductId~=receipt.ProductId then noReceipt=false end
end
local realProfile=Data.Get(player)
realProfile.Settings=original.Settings realProfile.SettingsRevision=(realProfile.SettingsRevision or 0)+1
realProfile.Ram=original.Ram realProfile.World=original.World
realProfile.Monetization=original.Monetization
Data.Touch(player)
connection:Disconnect() driver:Destroy() folder:Destroy()
assert(result and result.Success,tostring(result and result.Error or "VFX client deadline"))
assert(noReceipt,"Staged entitlement fixture never produces a purchase receipt")
print("[HTC CLIENT VFX FIXTURE] PASS",result.Checks,"client assertions; zero receipts/purchases; profile restored")
