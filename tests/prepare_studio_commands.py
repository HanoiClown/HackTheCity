"""Generate reviewable Command Bar payloads from local sources; never publishes."""
from pathlib import Path
import xml.etree.ElementTree as ET
import sys

ROOT = Path(__file__).resolve().parents[1]
def quote(source):
    assert ']========]' not in source
    return '[========[' + source + ']========]'

source = (ROOT / 'tests/studio_multiplayer.luau').read_text(encoding='utf-8')
command = 'local src=' + quote(source) + ''';
local s=Instance.new('Script'); s.Name='HTCMultiplayerTest'; s.Disabled=true; s.Source=src;
local d=Instance.new('LocalScript'); d.Name='CombatDriver'; d.Disabled=true;
d.Source=assert(src:match('MULTIPLAYER_LOCAL_SOURCE\\n(.-)\\nMULTIPLAYER_LOCAL_SOURCE'));
d.Parent=s; s.Parent=game.ServerScriptService; s.Disabled=false;
print('[HTC MULTI TEST] Fixture installed for next local server');
'''
(ROOT / 'tests/inject_multiplayer_command.luau').write_text(command, encoding='utf-8')

clean = '--clean' in sys.argv
tree = ET.parse(ROOT / ('HackTheCity_Codex.rbxlx' if clean else 'tests/HackTheCity_PrivatePersistenceTest.rbxlx'))
commands = ["assert(game.PlaceId == 112385740887778, 'Wrong test place');"]
if clean:
    commands.append("for _, name in ipairs({'HTCPrivatePersistenceTest', 'HTCPrivatePersistenceDisplay'}) do local s=game:FindFirstChild(name, true); if s then s:Destroy() end end;")
def walk(item, parent='game'):
    name = item.findtext('./Properties/string[@name="Name"]')
    path = parent + ':FindFirstChild(' + quote(name) + ')'
    source = item.findtext('./Properties/ProtectedString[@name="Source"]')
    if source is not None:
        if clean and name == '1_GameConfig':
            source = source.replace('HackTheCity_Codex_v1', 'HackTheCity_Codex_PrivateTest_20261016_B')
        commands.append('do local p=' + parent + '; assert(p); local s=p:FindFirstChild(' + quote(name) + '); if not s then s=Instance.new(' + quote(item.attrib['class']) + '); s.Name=' + quote(name) + '; s.Parent=p end; s.Source=' + quote(source) + '; end;')
    for child in item.findall('Item'):
        walk(child, path)
for item in tree.getroot().findall('Item'):
    walk(item)
commands.append("print('[HTC CLOUD] Updated private test sources');")
(ROOT / 'tests/update_private_command.luau').write_text('\n'.join(commands), encoding='utf-8')
print('Prepared multiplayer and isolated cloud update commands')
