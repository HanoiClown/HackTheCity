-- Temporary actual-client QA; this file never belongs to the production artifact.
--[====[CLIENT_EXPANSION_LOCAL_SOURCE
assert(game:GetService("RunService"):IsStudio())
local player=game.Players.LocalPlayer
local remotes=game.ReplicatedStorage:WaitForChild("HTCRemotes")
local control=game.ReplicatedStorage:WaitForChild("HTCClientExpansionDiagnostic").Control
local guiService=game:GetService("GuiService")
local cas=game:GetService("ContextActionService")
local virtual=game:GetService("UserInputService"):CreateVirtualInput()
local checks=0
local function check(value,message) assert(value,message) checks+=1 end
local function waitFor(predicate,message,seconds)
    local deadline=os.clock()+(seconds or 10)
    repeat if predicate() then return end task.wait(.1) until os.clock()>deadline
    error(message)
end
local gui=player.PlayerGui:WaitForChild("HackTheCityUI",30)
local root=gui:WaitForChild("Root")
local originalSize=root.Size
local function visible(object)
    local current=object
    while current and current~=gui do
        if current:IsA("GuiObject") and not current.Visible then return false end
        current=current.Parent
    end
    return true
end
local function byText(text,container)
    for _,object in ipairs((container or gui):GetDescendants()) do
        if object:IsA("TextButton") and object.Text==text and visible(object) then return object end
    end
end
local function byName(name) return gui:FindFirstChild(name,true) end
local function hasLabel(text)
    for _,object in ipairs(gui:GetDescendants()) do
        if object:IsA("TextLabel") and visible(object) and object.Text:find(text,1,true) then return true end
    end
    return false
end
local function reveal(button)
    local scroller=button:FindFirstAncestorOfClass("ScrollingFrame")
    if scroller then
        local relative=button.AbsolutePosition-scroller.AbsolutePosition+scroller.CanvasPosition
        if scroller.ScrollingDirection==Enum.ScrollingDirection.X then
            scroller.CanvasPosition=Vector2.new(math.max(0,relative.X-scroller.AbsoluteSize.X/2+button.AbsoluteSize.X/2),0)
        else
            scroller.CanvasPosition=Vector2.new(0,math.max(0,relative.Y-scroller.AbsoluteSize.Y/2+button.AbsoluteSize.Y/2))
        end
        task.wait(.12)
    end
end
local function click(button,predicate)
    check(button and button:IsA("TextButton"),"Production button exists")
    check(button:GetAttribute("Enabled")~=false,"Production button is enabled: "..button.Text)
    reveal(button)
    local center=button.AbsolutePosition+button.AbsoluteSize/2
    local inset=guiService:GetGuiInset()
    for _,position in ipairs({center+inset,center}) do
        virtual:SendMousePosition(position)
        virtual:SendMouseButton(position,Enum.UserInputType.MouseButton1,true)
        task.wait(.07)
        virtual:SendMouseButton(position,Enum.UserInputType.MouseButton1,false)
        local deadline=os.clock()+2
        repeat if predicate() then task.wait(.22) return end task.wait(.08) until os.clock()>deadline
    end
    error("Click failed: "..button.Name.." / "..button.Text)
end
local function close()
    if player:GetAttribute("HTCMenuOpen") then click(byText("X"),function() return not player:GetAttribute("HTCMenuOpen") end) end
end
local function open(text)
    close()
    click(byText(text,byName("MenuDock")),function() return player:GetAttribute("HTCMenuOpen") end)
end
local function state() return remotes.Action:InvokeServer("GetState").State end
local function drone(uid)
    for _,item in ipairs(gui:GetDescendants()) do if item:GetAttribute("DroneUid")==uid then return item end end
end
local function pageBounds()
    local panel=byName("Menu")
    check(panel.AbsolutePosition.X>=root.AbsolutePosition.X-1 and panel.AbsolutePosition.Y>=root.AbsolutePosition.Y-1,"Menu origin is inside root")
    check(panel.AbsolutePosition.X+panel.AbsoluteSize.X<=root.AbsolutePosition.X+root.AbsoluteSize.X+1,"Menu fits root width")
    check(panel.AbsolutePosition.Y+panel.AbsoluteSize.Y<=root.AbsolutePosition.Y+root.AbsoluteSize.Y+1,"Menu fits root height")
    local x=byText("X")
    check(x and x.AbsoluteSize.X>=40 and x.AbsoluteSize.Y>=40,"Close control remains usable")
    guiService.SelectedObject=x
    check(guiService.SelectedObject==x and x.Selectable,"Real close control supports selection focus")
    guiService.SelectedObject=nil
end
local ok,problem=xpcall(function()
    waitFor(function() return player:GetAttribute("HTCSettingsReady") and player:GetAttribute("Faction") end,"Production client ready")
    task.wait(.6)
    close()
    open("Map")
    waitFor(function() return byName("MapTarget") end,"Streamed map targets are rendered")
    click(byName("MapTarget"),function() return byName("TrackMapTarget"):GetAttribute("Enabled") end)
    click(byName("TrackMapTarget"),function() return typeof(player:GetAttribute("HTCNavTarget"))=="Vector3" end)
    check(type(player:GetAttribute("HTCNavLabel"))=="string","Map selection creates real navigation intent")

    open("Operations")
    check(byName("ClaimStory")~=nil,"Story card has a real claim action")
    click(byText("TEAM HEIST"),function() return byName("HeistPrimary")~=nil end)
    check(byName("HeistPrimary").Text=="JOIN HEIST LOBBY","Empty lobby exposes join")
    click(byText("ARENA"),function() return byName("ArenaQueue")~=nil end)
    click(byText("CITY EVENTS"),function() return byName("EscortJoin")~=nil end)
    pageBounds()

    open("Gear")
    click(byText("Base"),function() return byName("Build"..require(game.ReplicatedStorage["1_GameConfig"]).TycoonButtons[1].Id)~=nil end)
    check(next(state().PurchasePreviews)~=nil,"Base page receives actual server payback previews")

    open("Drones")
    click(byText("EQUIP BEST"),function() return hasLabel("3/3 ACTIVE") end)
    task.wait(.4)
    check(#state().EquippedDrones==3,"Real Equip Best equips three owned drones")
    local row=drone("qa-client-a")
    click(row:FindFirstChild("DroneFavorite"),function() local d=drone("qa-client-a") return d and d:FindFirstChild("DroneFavorite").Text=="FAVORITE: ON" end)
    click(drone("qa-client-a"):FindFirstChild("DroneUpgrade"),function() local d=drone("qa-client-a") return d and d:FindFirstChild("DroneUpgrade").Text:find("20 MATERIALS",1,true)~=nil end)
    click(byText("LOADOUTS"),function() return byName("SaveLoadout1")~=nil end)
    click(byName("SaveLoadout1"),function() return hasLabel(require(game.ReplicatedStorage["1_GameConfig"]).Drones[1].Name) end)
    task.wait(.35)
    check(#state().Expansion.DroneLoadouts[1]==3,"Real saved crew contains three UIDs")

    open("Profile")
    click(byText("INSURANCE"),function() return byName("BuyInsurance")~=nil end)
    click(byName("BuyInsurance"),function() return byName("BuyInsurance").Text=="NEXT CITY HIT PROTECTED" end)
    click(byText("HISTORY"),function() return hasLabel("Recent real transactions") end)
    check(#state().Expansion.History>0,"Transactions populate the history")
    click(byText("BASE STYLE"),function() return byName("Decorsunset")~=nil end)
    click(byName("Decorsunset"),function() local b=byName("Decorsunset") return b and b.Text=="EQUIPPED THEME" end)
    check(state().Decor.Selected.Theme=="sunset","Real decoration selection reaches the profile")
    click(byText("WORLDS"),function() return byText("CURRENT WORLD")~=nil end)
    click(byText("REBIRTH"),function() return hasLabel("Go higher") end)
    click(byText("SUPPORT + SHOP"),function() return byName("RefreshShopPrices")~=nil end)
    check(not byName("CityShopOffer").Visible,"Optional offer is hidden during menus and initial warmup")
    for _,kind in ipairs({{"Cosmetic","COSMETICS"},{"Boost","BOOSTS"},{"Tip","SUPPORT"}}) do
        if kind[1]~="Cosmetic" then click(byText(kind[2]),function() return byName("ShopBuy"..(kind[1]=="Boost" and "UploadBoost" or "Tip5"))~=nil end) end
        local count=0
        for _,entry in ipairs(state().Shop or {}) do
            if entry.Kind==kind[1] then
                local control=byName("ShopBuy"..entry.Key)
                check(control~=nil,"Real catalog item has a control: "..entry.Key)
                if not entry.Available and not entry.Owned then check(control:GetAttribute("Enabled")==false,"Unconfigured product cannot prompt a purchase") end
                count+=1
            end
        end
        check(count>0,"Catalog category is populated")
    end
    click(byName("SuppressShopOffers"),function() return byName("SuppressShopOffers").Text=="OFFERS HIDDEN THIS SESSION" end)
    pageBounds()

    open("Guide")
    click(byText("SETTINGS"),function() return byName("TextScaleControl")~=nil end)
    local response=remotes.Action:InvokeServer("UpdateSettings",{TextScale=1.3,HUDSide="Left",ColorPalette="Deuteranopia",AmbientVolume=.25})
    check(response.Ok,"Expanded saved preference patch is accepted")
    waitFor(function() return player:GetAttribute("HTCTextScale")==1.3 and player:GetAttribute("HTCHUDSide")=="Left" end,"Confirmed accessibility attributes apply")
    check(player:GetAttribute("HTCColorPalette")=="Deuteranopia" and player:GetAttribute("HTCAmbientVolume")==.25,"Color and ambience preferences cross the local bridge")
    for _,size in ipairs({Vector2.new(390,740),Vector2.new(844,390),Vector2.new(891,300)}) do
        root.Size=UDim2.fromOffset(math.min(size.X,workspace.CurrentCamera.ViewportSize.X),math.min(size.Y,workspace.CurrentCamera.ViewportSize.Y-40))
        task.wait(.3)
        pageBounds()
        check(byName("QuickActions").AnchorPoint.X==0,"Saved left-handed layout applies")
        for _,dockName in ipairs({"Map","Operations","Gear","Drones","Profile","Guide"}) do
            open(dockName)
            pageBounds()
        end
    end
    root.Size=originalSize
    task.wait(.3)
    close()
    control:FireServer({Kind="Training"})
    waitFor(function() local part=workspace.HackTheCity.Activities.TrainingTerminal.PrimaryPart return part and (player.Character.HumanoidRootPart.Position-part.Position).Magnitude<18 end,"Moved beside real training terminal")
    open("Guide")
    click(byText("PRACTICE"),function() return byName("PracticeCITYTIMING")~=nil end)
    click(byName("PracticeCITYTIMING"),function() return player:GetAttribute("HTCQTEActive") end)
    local binding=cas:GetBoundActionInfo("HTCQTEKeys")
    check(next(binding)~=nil,"Practice uses the real protected input context")
    local inputs={}
    for _,input in ipairs(binding.inputTypes or {}) do inputs[input.Name]=true end
    check(inputs.ButtonA and inputs.ButtonR1 and inputs.DPadRight and inputs.Q and inputs.F,"QTE context binds controller and the eight keyboard keys")
    for _=1,12 do
        task.wait(.27)
        local target
        for _,item in ipairs(byName("ConnectionChallenge"):GetDescendants()) do
            if item:IsA("TextButton") and #item.Text==1 and string.find("QWERASDF",item.Text,1,true) then target=item break end
        end
        if not target then break end
        local key=target.Text
        virtual:SendKey(true,Enum.KeyCode[key],false)
        task.wait(.06)
        virtual:SendKey(false,Enum.KeyCode[key],false)
        task.wait(.15)
    end
    waitFor(function() return not player:GetAttribute("HTCQTEActive") end,"Practice ends and restores movement",35)
    check(next(cas:GetBoundActionInfo("HTCQTEKeys"))==nil,"QTE bindings release after practice")
    check(next(cas:GetBoundActionInfo("HTCGameplayControls"))~=nil,"Gameplay context stays registered")
    close()
    control:FireServer({Kind="Home"})
    waitFor(function() return player:GetAttribute("InSafeZone")==true end,"Safe base for photo mode")
    open("Guide")
    click(byText("SETTINGS"),function() return byName("EnterPhotoMode")~=nil end)
    click(byName("EnterPhotoMode"),function() return player:GetAttribute("HTCPhotoMode")==true end)
    local exit=player.PlayerGui.HTCPhotoControls:FindFirstChild("ExitPhotoMode",true)
    check(player.PlayerGui.HTCPhotoControls.Enabled and exit.Visible,"Photo exit remains outside the hidden HUD")
    click(exit,function() return player:GetAttribute("HTCPhotoMode")==false end)
    check(root.Visible,"HUD restores after photo exit")
    print("[HTC CLIENT EXPANSION RUNTIME] PASS",checks,"checks; real controls, server transactions, bounded desktop/portrait/landscape layout, controller binding contract, practice and photo exit")
end,debug.traceback)
root.Size=originalSize
control:FireServer({Kind="Result",Success=ok,Error=problem,Checks=checks})
CLIENT_EXPANSION_LOCAL_SOURCE]====]

assert(game:GetService("RunService"):IsStudio())
local Data=require(game.ServerScriptService["4_DataAndFactionManager"])
local Tycoon=require(game.ServerScriptService["5_TycoonEngine"])
local Config=require(game.ReplicatedStorage["1_GameConfig"])
local player=game.Players:GetPlayers()[1]
assert(player:GetAttribute("SaveStatus")=="Studio session only","Fixture requires an isolated Studio profile")
assert(Data.SetFaction(player,"Offensive",false))
local profile=Data.Get(player)
profile.Coins=250000
profile.Rebirths=3
profile.Ram=0
profile.Materials=100
profile.OwnedDrones={{Uid="qa-client-a",Id=Config.Drones[1].Id},{Uid="qa-client-b",Id=Config.Drones[1].Id},{Uid="qa-client-c",Id=Config.Drones[2].Id}}
profile.EquippedDrones={"qa-client-a"}
Data.Touch(player)
Tycoon.Rebuild(player)
local folder=Instance.new("Folder")
folder.Name="HTCClientExpansionDiagnostic"
folder.Parent=game.ReplicatedStorage
local control=Instance.new("RemoteEvent")
control.Name="Control"
control.Parent=folder
local result,qteInputs=nil,0
local qte=game.ReplicatedStorage.HTCRemotes.QTEInput.OnServerEvent:Connect(function(who) if who==player then qteInputs+=1 end end)
local connection=control.OnServerEvent:Connect(function(who,packet)
    if who~=player or type(packet)~="table" then return end
    if packet.Kind=="Training" then
        local terminal=workspace.HackTheCity.Activities.TrainingTerminal
        player.Character:PivotTo(terminal:GetPivot()*CFrame.new(0,4,-7))
    elseif packet.Kind=="Home" then Tycoon.TeleportHome(player)
    elseif packet.Kind=="Result" then result=packet end
end)
local driver=script.ClientExpansionDriver:Clone()
driver.Parent=player.PlayerGui
driver.Enabled=true
local deadline=os.clock()+150
repeat task.wait(.1) until result or os.clock()>deadline
assert(result and result.Success,tostring(result and result.Error or "Actual-client fixture deadline"))
assert(qteInputs==0,"Practice never sends a production QTEInput packet")
assert(Data.Get(player).TotalHacks==0 and Data.Get(player).Ram==0,"Practice grants no hack or RAM rewards")
connection:Disconnect()
qte:Disconnect()
driver:Destroy()
folder:Destroy()
print("[HTC CLIENT EXPANSION FIXTURE] PASS",result.Checks,"client assertions; zero practice remote input or loot")
