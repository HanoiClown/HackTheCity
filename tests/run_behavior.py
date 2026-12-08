from pathlib import Path
import subprocess
import sys
import re

ROOT = Path(__file__).resolve().parents[1]
source = ROOT / 'src' / '1_GameConfig.lua'
assert source.exists(), 'Config behavior cannot pass: 1_GameConfig.lua has not been implemented'
prelude = '''local Color3={fromRGB=function(r,g,b) return {R=r/255,G=g/255,B=b/255} end}
local Vector3={new=function(x,y,z) return {X=x,Y=y,Z=z} end}
'''
script = prelude + '\nlocal Config=(function()\n' + source.read_text(encoding='utf-8-sig') + '\nend)()\n'
script += (ROOT/'tests'/'config_behavior.luau').read_text(encoding='utf-8')
stub = '''
local function makeObject(name)
    local o={Name=name,_children={},_attrs={}}
    function o:FindFirstChild(key) return self._children[key] end
    function o:SetAttribute(key,value) self._attrs[key]=value end
    function o:GetAttribute(key) return self._attrs[key] end
    return setmetatable(o,{__newindex=function(self,key,value)
        rawset(self,key,value)
        if key=="Parent" and type(value)=="table" then value._children[self.Name]=self end
    end})
end
local function makePlayer(id)
    local p=makeObject("Player"..id); p.UserId=id; p.Parent=true; return p
end
local Instance={new=function(class) return makeObject(class) end}
local task={spawn=function() end,defer=function() end,delay=function() end,wait=function() end}
local services={
    Players={GetPlayers=function() return {} end},
    DataStoreService={},
    RunService={IsStudio=function() return true end},
    HttpService={GenerateGUID=function() return "test-session" end},
    ReplicatedStorage={WaitForChild=function() return "Config" end},
}
local game={JobId="",GetService=function(_,name) return services[name] end}
local function require() return Config end
'''
data_source=ROOT/'src'/'4_DataAndFactionManager.lua'
assert data_source.exists(), 'Data module not implemented'
script += stub+'\nlocal Data=(function()\n'+data_source.read_text(encoding='utf-8-sig')+'\nend)()\n'
script += (ROOT/'tests'/'data_behavior.luau').read_text(encoding='utf-8')
script += '\nlocal function loadDataModule()\n'+data_source.read_text(encoding='utf-8-sig')+'\nend\n'
script += (ROOT/'tests'/'persistence_behavior.luau').read_text(encoding='utf-8')
gameplay = (ROOT/'src'/'6_CityHackingAndPvP.lua').read_text(encoding='utf-8-sig')
tycoon = (ROOT/'src'/'5_TycoonEngine.lua').read_text(encoding='utf-8-sig')
for helper, code in [('finite',gameplay),('calculateTransfer',gameplay),('validateQTEReply',gameplay),('purchaseFailure',tycoon)]:
    match = re.search(r'(?ms)^local function '+helper+r'\(.*?^end',code)
    assert match, f'Production helper not found: {helper}'
    script += '\n'+match.group(0)+'\n'
report=(ROOT/'docs'/'gameplay-report.md').read_text(encoding='utf-8-sig')
test_block=re.search(r'(?s)```lua\n(.*?)\n```',report)
assert test_block, 'Gameplay boundary assertions missing'
script += test_block.group(1)+'\n'
target = ROOT/'tests'/'generated_behavior.luau'
target.write_text(script,encoding='utf-8')
result = subprocess.run([str(ROOT/'tools'/'luau'/'luau.exe'),str(target)],capture_output=True,text=True)
print(result.stdout,end='')
print(result.stderr,end='',file=sys.stderr)
sys.exit(result.returncode)
