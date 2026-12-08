"""Exercise the shipped Config/Data modules; only Roblox/time/storage boundaries are mocked.

No network requests, Marketplace purchase, or real datastore write occurs.
The store simulates commits with lost replies and repeat UpdateAsync callbacks.
"""
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
boundary = (ROOT / 'tests/expansion_boundary.luau').read_text(encoding='utf-8')
setup, mocks = boundary.split('-- CONFIG_INSERT --')
config = (ROOT / 'src/1_GameConfig.lua').read_text(encoding='utf-8-sig')
data = (ROOT / 'src/4_DataAndFactionManager.lua').read_text(encoding='utf-8-sig')
script = 'local epoch=2000000000\nlocal os={time=function() return epoch end,clock=os.clock}\nlocal warn=function() end\n'
script += setup + '\nlocal Config=(function()\n' + config + '\nend)()\n' + mocks
script += '\nlocal function loadDataModule()\n' + data + '\nend\n'
script += (ROOT / 'tests/receipts_behavior.luau').read_text(encoding='utf-8')
with tempfile.NamedTemporaryFile('w', suffix='.luau', dir=ROOT/'tests', encoding='utf-8', delete=False) as tmp:
    tmp.write(script)
    path = Path(tmp.name)
try:
    result = subprocess.run([str(ROOT/'tools/luau/luau.exe'), str(path)], capture_output=True, text=True)
    print(result.stdout, end='')
    print(result.stderr, end='', file=sys.stderr)
    sys.exit(result.returncode)
finally:
    path.unlink(missing_ok=True)
