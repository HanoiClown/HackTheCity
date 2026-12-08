"""Prepare an explicit update for the already-authorized private test experience."""
from pathlib import Path
import xml.etree.ElementTree as ET
root=Path(__file__).resolve().parents[1]
tree=ET.parse(root/'HackTheCity_Codex.rbxlx')
paths={'ModuleScript':None}
command=['assert(game:GetService("RunService"):IsStudio() and not game:GetService("RunService"):IsRunning()); assert(game.PlaceId==112385740887778 and game.GameId==10771111819,"Wrong private test experience");']
count=0
for node in tree.getroot().iter('Item'):
    kind=node.attrib.get('class')
    if kind not in ('ModuleScript','Script','LocalScript'): continue
    name=node.findtext("Properties/string[@name='Name']")
    source=node.findtext("Properties/ProtectedString[@name='Source']")
    if name=='1_GameConfig':
        assert 'HackTheCity_Codex_v1' in source
        source=source.replace('HackTheCity_Codex_v1','HackTheCity_Codex_PrivateTest_20261016_B')
    parent='game.StarterPlayer.StarterPlayerScripts' if kind=='LocalScript' else 'game.ReplicatedStorage' if name[0] in '12' else 'game.ServerScriptService'
    assert ']========]' not in source
    command.append(f'do local s=assert({parent}:FindFirstChild("{name}")); assert(s:IsA("{kind}")); s.Source=[========[{source}]========]; end;')
    count+=1
assert count==9
command.append('print("[HTC SETTINGS CLOUD] Updated nine production sources; private datastore B, autosave60; ready to publish");')
(root/'tests/update_private_settings_command.luau').write_text('\n'.join(command),encoding='utf-8')
print('Prepared private-only nine-source command')
