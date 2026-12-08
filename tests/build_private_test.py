"""Create an isolated private-test place. Never replaces the deliverable."""
from pathlib import Path
import subprocess
import re
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
tree = ET.parse(ROOT / 'HackTheCity_Codex.rbxlx')
root = tree.getroot()
scripts = list(root.iter('Item'))
by_name = {item.findtext('./Properties/string[@name="Name"]'): item for item in scripts}
config_source = by_name['1_GameConfig'].find('./Properties/ProtectedString[@name="Source"]')
assert config_source is not None
assert 'HackTheCity_Codex_v1' in config_source.text
config_source.text = config_source.text.replace('HackTheCity_Codex_v1', 'HackTheCity_Codex_PrivateTest_20261016_B')
# Only the isolated private artifact changes the existing production setting.
# Preserve Data.Save, Release, Shutdown and their callbacks byte-for-byte.
config_source.text, interval_changes = re.subn(
    r'(?m)^Config\.SaveInterval\s*=\s*60\s*$',
    'Config.SaveInterval = 86400 -- private leave/rejoin fixture: no periodic save during test',
    config_source.text,
)
assert interval_changes == 1, 'Expected one Config.SaveInterval=60 declaration'
for filename, name, kind, parent in [
    ('live_persistence.luau', 'HTCPrivatePersistenceTest', 'Script', 'ServerScriptService'),
    ('live_persistence_client.luau', 'HTCPrivatePersistenceDisplay', 'LocalScript', 'StarterPlayerScripts'),
]:
    path = ROOT / 'tests' / filename
    subprocess.run([str(ROOT / 'tools/luau/luau-compile.exe'), '--null', str(path)], check=True)
    node = ET.SubElement(by_name[parent], 'Item', {'class': kind, 'referent': 'RBX_' + name})
    properties = ET.SubElement(node, 'Properties')
    ET.SubElement(properties, 'string', name='Name').text = name
    ET.SubElement(properties, 'ProtectedString', name='Source').text = path.read_text(encoding='utf-8-sig')
    ET.SubElement(properties, 'bool', name='Disabled').text = 'false'
output = ROOT / 'tests' / 'HackTheCity_PrivatePersistenceTest.rbxlx'
tree.write(output, encoding='utf-8', xml_declaration=True)
print('Built isolated diagnostic place:', output)

