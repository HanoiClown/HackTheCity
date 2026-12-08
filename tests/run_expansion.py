"""Run shipped Config/Data and extracted expansion controllers with deterministic Roblox boundaries."""
from pathlib import Path
import re
import subprocess
import tempfile
import sys

ROOT = Path(__file__).resolve().parents[1]
city = (ROOT/'src/6_CityHackingAndPvP.lua').read_text(encoding='utf-8-sig')
def function(name, prefix='local function'):
    found = re.search(r'(?ms)^'+re.escape(prefix+' '+name)+r'\(.*?^end', city)
    assert found, name
    return found.group(0)
config = (ROOT/'src/1_GameConfig.lua').read_text(encoding='utf-8-sig')
data = (ROOT/'src/4_DataAndFactionManager.lua').read_text(encoding='utf-8-sig')
boundary = (ROOT/'tests/expansion_boundary.luau').read_text(encoding='utf-8')
setup, mocks = boundary.split('-- CONFIG_INSERT --')
script = setup+'\nlocal Config=(function()\n'+config+'\nend)()\n'+mocks
script += '\nlocal function loadDataModule()\n'+data+'\nend\nlocal Data=loadDataModule()\nlocal City={}\n'
start = city.index('local activities = {}')
end = city.index('\nlocal function finite', start)
script += city[start:end]+'\n'
for name in ('finite','clock','liveCharacter','canAct','ownedDrone','validUid','rollDrone'):
    script += function(name)+'\n'
script += '''
local function finishSession() end
local function restoreStun() end
local function interactionPart(item) return item end
local function notify(player,message) player.LastNotice=message end
local function nearCapsule() return true end
local capsuleCooldowns={}
local random={NextNumber=function() return 0 end,NextInteger=function(_,a) return a end}
'''
# rollDrone closes over random, therefore bind the fixture before the real helper.
script = script.replace(function('rollDrone')+'\n','') + function('rollDrone')+'\n'
script += function('City.RollCapsule', 'function')+'\n'
start = city.index('-- Expansion controllers')
end = city.index('\nfunction City.Init(',start)
script += city[start:end]+'\n'
script += (ROOT/'tests/expansion_behavior.luau').read_text(encoding='utf-8')
with tempfile.NamedTemporaryFile('w',suffix='.luau',dir=ROOT/'tests',encoding='utf-8',delete=False) as temp:
    temp.write(script)
    path=Path(temp.name)
try:
    result=subprocess.run([str(ROOT/'tools/luau/luau.exe'),str(path)],capture_output=True,text=True)
    print(result.stdout,end='')
    print(result.stderr,end='',file=sys.stderr)
    sys.exit(result.returncode)
finally:
    path.unlink(missing_ok=True)
