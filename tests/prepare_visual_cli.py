"""Build the temporary single-player visual diagnostic; never edit the place."""
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / "tests/studio_visual_expansion.luau").read_text(encoding="utf-8")
for marker, filename in (
    ("-- INSERT_AMBIENCE_PROBE", "studio_ambience_probe_client.luau"),
    ("-- INSERT_GLASS_PROBE", "glass_base_regression_client.luau"),
):
    assert source.count(marker) == 1
    source = source.replace(marker, (ROOT / "tests" / filename).read_text(encoding="utf-8"))
match = re.search(r"VISUAL_LOCAL_SOURCE\n(.*?)\nVISUAL_LOCAL_SOURCE", source, re.S)
assert match, "Missing client driver block"
client = match[1]
server = source[source.index("]====]") + len("]====]"):]

def quote(value):
    assert "]========]" not in value
    return "[========[" + value + "]========]"

command = "local clientSource=" + quote(client) + "\nlocal serverSource=" + quote(server) + '''
if game == nil then
    assert(loadstring(clientSource, "VisualDriver"))
    assert(loadstring(serverSource, "HTCVisualExpansionDiagnostic"))
    print("[HTC VISUAL EXPANSION] EMBEDDED SYNTAX PASS")
    return
end
assert(game:GetService("RunService"):IsStudio(), "Studio-only temporary diagnostic")
assert(not game.ServerScriptService:FindFirstChild("HTCVisualExpansionDiagnostic"), "Visual fixture already injected")
local fixture=Instance.new("Script")
fixture.Name="HTCVisualExpansionDiagnostic"
fixture.Disabled=true
fixture.Source=serverSource
local driver=Instance.new("LocalScript")
driver.Name="VisualDriver"
driver.Disabled=true
driver.Source=clientSource
driver.Parent=fixture
fixture.Parent=game.ServerScriptService
fixture.Disabled=false
local result=game:GetService("StudioTestService"):ExecutePlayModeAsync("HTC-visual-expansion")
print("[HTC VISUAL EXPANSION] DISPATCH",result)
if result ~= nil then fixture:Destroy() end
'''
path = ROOT / "tests/run_visual_expansion_cli.luau"
path.write_text(command, encoding="utf-8")
print(path)
