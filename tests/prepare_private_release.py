"""Prepare the authorized private-place release; never publish from Python."""
from pathlib import Path
import hashlib
import json
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
PLACE_ID = 112385740887778
UNIVERSE_ID = 10771111819
BUILD_ID = "city-expansion-20261016-r2"
tree = ET.parse(ROOT / "HackTheCity_Codex.rbxlx")
manifest = json.loads((ROOT / "build_manifest.json").read_text(encoding="utf-8"))
sources = []
for item in tree.getroot().iter("Item"):
    if item.get("class") not in ("ModuleScript", "Script", "LocalScript"):
        continue
    name = item.findtext("Properties/string[@name='Name']")
    source = item.find("Properties/ProtectedString[@name='Source']")
    expected = (ROOT / "src" / (name + ".lua")).read_text(encoding="utf-8-sig")
    assert source.text == expected, name
    if name == "1_GameConfig":
        assert BUILD_ID in expected
        assert expected.count('"HackTheCity_Codex_v1"') == 1
        source.text = expected.replace('"HackTheCity_Codex_v1"', '"HackTheCity_Codex_PrivateTest_20261016_B"')
    sources.append((name, item.get("class"), source.text))
assert len(sources) == 9
target = ROOT / "tests" / "HackTheCity_PrivateRelease.rbxlx"
tree.write(target, encoding="utf-8", xml_declaration=True)
command = '''-- Authorized private release only. No test instances are inserted.
assert(game:GetService("RunService"):IsStudio() and not game:GetService("RunService"):IsRunning(), "Edit mode only")
local expected = {
'''
for name, kind, source in sources:
    assert "]========]" not in source
    command += f'    ["{name}"]={{Class="{kind}",Source=[========[{source}]========]}},\n'
command += '''}
local count=0
for _,object in ipairs(game:GetDescendants()) do
    if object:IsA("LuaSourceContainer") then
        local entry=assert(expected[object.Name],"Unexpected script in private release: "..object:GetFullName())
        -- Studio's script editor can expose CRLF for an opened source, although
        -- the XML and Luau long-string parser use LF. Compare text after only
        -- that line-ending conversion; all content must still match exactly.
        local actual=object.Source:gsub("\\r\\n","\\n")
        if actual~=entry.Source then
            local first=1
            while first<=math.min(#actual,#entry.Source) and actual:byte(first)==entry.Source:byte(first) do first+=1 end
            print("[HTC PRIVATE SOURCE DIAGNOSTIC]",object.Name,#actual,#entry.Source,first,
                string.format("%q",actual:sub(math.max(1,first-40),first+60)),string.format("%q",entry.Source:sub(math.max(1,first-40),first+60)))
        end
        assert(object.ClassName==entry.Class and actual==entry.Source,"Private source mismatch: "..object.Name)
        expected[object.Name]=nil
        count+=1
    end
end
assert(count==9 and next(expected)==nil,"Exactly nine clean production sources required")
local Config=require(game.ReplicatedStorage["1_GameConfig"])
assert(Config.BuildId=="city-expansion-20261016-r2" and Config.DataStoreName=="HackTheCity_Codex_PrivateTest_20261016_B")
assert(Config.Monetization.UniverseId==10771111819)
print("[HTC PRIVATE RELEASE] Source equality verified",Config.BuildId,count,"destination",112385740887778)
local ok,problem=pcall(function()
    game:GetService("AssetService"):SavePlaceAsync({PlaceId=112385740887778,SaveWithoutPublish=false})
end)
print("[HTC PRIVATE PUBLISH RESULT]",ok,problem)
assert(ok,problem)
'''
(ROOT / "tests" / "publish_private_release.luau").write_text(command, encoding="utf-8")
print(target)
print("Private copy SHA256", hashlib.sha256(target.read_bytes()).hexdigest())
print("Publication requires separately invoking the explicit Studio command.")
