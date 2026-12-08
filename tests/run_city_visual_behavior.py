"""Exercise shipped visual budgets and timing, without a render engine."""
from pathlib import Path
import subprocess
root = Path(__file__).resolve().parents[1]
source = (root/'src/9_ClientVFXAndAnimations.lua').read_text(encoding='utf-8-sig')
assert '-- BEGIN CITY VISUAL POLICY' in source, 'City ambience policy is not implemented'
policy = source.split('-- BEGIN CITY VISUAL POLICY',1)[1].split('-- END CITY VISUAL POLICY',1)[0]
test = policy + '''
local checks = 0
for t=0,2400,7 do
    local full=cityVisualPolicy(t,false,false)
    local lite=cityVisualPolicy(t,true,false)
    local calm=cityVisualPolicy(t,false,true)
    assert(full.Hour>=0 and full.Hour<24)
    assert(full.Rain>=0 and full.Rain<=1)
    assert(full.RainDrops<=72 and full.Pedestrians<=8 and full.Traffic<=4)
    assert(lite.RainDrops==0 and lite.Puddles==0 and lite.Pedestrians<=2 and lite.Traffic<=1)
    assert(calm.RainDrops==0 and calm.Pedestrians<=2 and calm.Traffic<=1)
    assert(full.Hour==lite.Hour and lite.Hour==calm.Hour, 'quality must not change city clock')
    checks+=6
end
local a,b=cityVisualPolicy(239,false,false),cityVisualPolicy(240,false,false)
assert(math.abs(a.Rain-b.Rain)<.03, 'weather transition must not flash')
assert(cityVisualPolicy(320,false,false).Rain==1)
assert(cityVisualPolicy(0,false,false).Rain==0)
assert(cityVisualPolicy(600,false,false).Hour==2)
print('PASS city visual policy',checks+4,'assertions')
'''
target=root/'tests/generated_city_visual_behavior.luau'
target.write_text(test,encoding='utf-8')
subprocess.run([str(root/'tools/luau/luau.exe'),str(target)],check=True)
