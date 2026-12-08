"""Exercise the shipped city-label line-of-sight helper with deterministic hits."""
from pathlib import Path
import subprocess

root = Path(__file__).resolve().parents[1]
source = (root / 'src/9_ClientVFXAndAnimations.lua').read_text(encoding='utf-8-sig')
start = source.index('-- BEGIN LABEL SIGHT HELPER')
end = source.index('-- END LABEL SIGHT HELPER')
helper = source[start:end]
harness = '''
local hits, calls = {}, 0
local labelRayParams = {}
local workspace = {}
function workspace:Raycast(origin, direction, params)
    calls += 1
    assert(origin == 0 and direction == 10)
    return hits[calls]
end
local function blocker(marked, transparency, basePart)
    return {Instance={Transparency=transparency,
        IsA=function(_, name) return basePart ~= false and name=="BasePart" end,
        GetAttribute=function(_, name) return name=="HTCLabelTransparent" and marked end}}
end
''' + helper + '''
local checks=0
local exclusions={"effects", "character"}
local function check(sequence, expected, count)
    hits, calls=sequence,0
    assert(hasLabelLineOfSight(0,10,exclusions)==expected)
    assert(calls==count)
    assert(#exclusions==2, "Never mutate shared exclusions")
    checks+=3
end
check({},true,1)
check({blocker(false,0)},false,1)
check({blocker(false,.8)},false,1)
check({blocker(true,.1)},false,1)
check({blocker(true,.72)},true,2)
check({blocker(true,.72),blocker(true,.9)},true,3)
check({blocker(true,.72),blocker(false,0)},false,2)
check({blocker(true,.9,false)},false,1)
local many={}
for i=1,8 do many[i]=blocker(true,.72) end
check(many,false,8)
print("PASS label visibility",checks,"assertions")
'''
target = root/'tests/generated_label_visibility.luau'
target.write_text(harness, encoding='utf-8')
subprocess.run([str(root/'tools/luau/luau.exe'), str(target)], check=True)
