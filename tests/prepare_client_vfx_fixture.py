"""Package a temporary Studio-only VFX diagnostic; never modify the place."""
from pathlib import Path
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / "tests/studio_client_vfx.luau").read_text(encoding="utf-8")
match = re.search(r"CLIENT_VFX_LOCAL_SOURCE\n(.*?)\nCLIENT_VFX_LOCAL_SOURCE", source, re.S)
assert match
client = match.group(1)
server = source[source.index("]====]") + len("]====]"):]
wrapped = '''assert(game:GetService("RunService"):IsStudio())
local complete=false
task.delay(210,function() if not complete then game:GetService("StudioTestService"):EndTest({Success=false,Error="VFX fixture deadline"}) end end)
local success,problem=xpcall(function()
    local Data=require(game.ServerScriptService["4_DataAndFactionManager"])
    local deadline=os.clock()+55
    repeat task.wait(.1) until (workspace:GetAttribute("HTCServerReady") and game.Players:GetPlayers()[1] and Data.Get(game.Players:GetPlayers()[1]) and game.Players:GetPlayers()[1].Character and game.Players:GetPlayers()[1].Character:FindFirstChild("HumanoidRootPart")) or os.clock()>deadline
    task.wait(2)
''' + server + '''
end,debug.traceback)
complete=true
print("[HTC CLIENT VFX CLI RESULT]",success,problem)
game:GetService("StudioTestService"):EndTest({Success=success,Error=problem})
'''
with tempfile.TemporaryDirectory(prefix="client-vfx-", dir=ROOT / "tests") as temp:
    for name, content in (("ClientVFXDriver", client), ("HTCClientVFXQA", wrapped)):
        path = Path(temp) / (name + ".luau")
        path.write_text(content, encoding="utf-8")
        subprocess.run([str(ROOT / "tools/luau/luau-compile.exe"), "--null", str(path)], check=True)

def quote(value):
    assert "]========]" not in value
    return "[========[" + value + "]========]"

command = '''assert(game:GetService("RunService"):IsStudio())
local fixture=Instance.new("Script")
fixture.Name="HTCClientVFXQA"
fixture.Disabled=true
fixture.Source=''' + quote(wrapped) + '''
local driver=Instance.new("LocalScript")
driver.Name="ClientVFXDriver"
driver.Disabled=true
driver.Source=''' + quote(client) + '''
driver.Parent=fixture
fixture.Parent=game.ServerScriptService
fixture.Disabled=false
local result=game:GetService("StudioTestService"):ExecutePlayModeAsync("HTC-client-vfx")
print("[HTC CLIENT VFX CLI DISPATCH]",result)
if result~=nil then
    fixture:Destroy()
    assert(type(result)=="table" and result.Success==true,"Actual-client VFX fixture failed")
end
'''
target = ROOT / "tests/run_client_vfx_cli.luau"
target.write_text(command, encoding="utf-8")
print(target)
