local vmeta={}
local function vec(x,y,z) return setmetatable({X=x or 0,Y=y or 0,Z=z or 0},vmeta) end
vmeta.__add=function(a,b) return vec(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
vmeta.__sub=function(a,b) return vec(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
vmeta.__mul=function(a,b) return vec(a.X*b,a.Y*b,a.Z*b) end
vmeta.__index=function(v,key)
    if key=='Magnitude' then return math.sqrt(v.X*v.X+v.Y*v.Y+v.Z*v.Z) end
    if key=='Lerp' then return function(a,b,t) return a+(b-a)*t end end
end
local Vector3={new=vec,zero=vec()}
local Color3={fromRGB=function(r,g,b) return {R=r/255,G=g/255,B=b/255} end}
local cm={}
local CFrame={new=function(x,y,z) return setmetatable({Position=type(x)=='table' and x or vec(x,y,z)},cm) end}
cm.__add=function(a,b) return CFrame.new(a.Position+b) end
cm.__index={PointToObjectSpace=function(a,b) return b-a.Position end}
-- CONFIG_INSERT --
local now=100
local delayed={}
local deferred={}
local task={spawn=function() end,defer=function(fn) table.insert(deferred,fn) end,wait=function() coroutine.yield() end,delay=function(seconds,fn) table.insert(delayed,{At=now+seconds,Fn=fn}) end}
local function object(name)
    local obj={Name=name,Parent=true,Attributes={},Children={}}
    function obj:FindFirstChild(key) return self.Children[key] end
    function obj:FindFirstChildOfClass(key) return self.Children[key] end
    function obj:SetAttribute(key,value) self.Attributes[key]=value end
    function obj:GetAttribute(key) return self.Attributes[key] end
    function obj:IsA(key) return key=='BasePart' or key=='Part' end
    function obj:IsDescendantOf(other) return self==other end
    function obj:Destroy() self.Parent=nil end
    return setmetatable(obj,{__newindex=function(self,key,value)
        rawset(self,key,value)
        if key=='Parent' and type(value)=='table' and value.Children then value.Children[self.Name]=self end
        if key=='CFrame' then rawset(self,'Position',value.Position) end
    end})
end
local Instance={new=function(class) return object(class) end}
local Enum={Material={Neon='Neon'},RaycastFilterType={Exclude='Exclude'}}
local RaycastParams={new=function() return {} end}
local players={}
local Players={GetPlayers=function() return players end}
local World=object('HackTheCity')
World.Activities=object('Activities') World.Children.Activities=World.Activities
local locations={Entry=vec(100,0,0),Vault=vec(120,0,0),Extract=vec(100,0,25),SpawnA=vec(300,0,0),SpawnB=vec(315,0,0),Bounds=vec(307,10,0),EscortStart=vec(),EscortEnd=vec(50,0,0)}
for name,position in pairs(locations) do
    local part=object(name) part.CFrame=CFrame.new(position) part.Size=vec(120,24,90)
    World.Activities.Children[name]=part
end
local workspace=object('Workspace')
function workspace:GetServerTimeNow() return now end
function workspace:Raycast() return self.Hit end
local services={Players=Players,RunService={IsStudio=function() return true end},DataStoreService={},
    HttpService={GenerateGUID=function() return 'guid-'..tostring(now) end},ReplicatedStorage={WaitForChild=function() return 'Config' end}}
local HttpService=services.HttpService
local game={JobId='',GetService=function(_,name) return services[name] end}
local function require() return Config end
local Remotes={VFX={FireAllClients=function() end}}
local Tycoon={TeleportHome=function(player) player.Character:PivotTo(CFrame.new(0,5,0)) return true end,
    ApplyDecor=function() return true,'Decor delegated' end}
local function makePlayer(id)
    local p=object('Player'..id) p.UserId=id p.DisplayName=p.Name p.Parent=Players
    local char=object('Character') local root=object('HumanoidRootPart') root.Position=vec() root.CFrame=CFrame.new()
    char.Children.HumanoidRootPart=root char.Children.Humanoid={Health=100,WalkSpeed=18}
    function char:PivotTo(cf) root.Position=cf.Position root.CFrame=cf end
    p.Character=char
    function p:Kick(reason) self.KickReason=reason end
    table.insert(players,p) return p
end
