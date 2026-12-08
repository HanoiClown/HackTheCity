"""Prepare a standalone Studio CLI diagnostic, without changing a place artifact."""
from pathlib import Path
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / "tests/studio_client_expansion.luau").read_text(encoding="utf-8")
local = re.search(r"CLIENT_EXPANSION_LOCAL_SOURCE\n(.*?)\nCLIENT_EXPANSION_LOCAL_SOURCE", source, re.S)
assert local
with tempfile.TemporaryDirectory(prefix="client-driver-", dir=ROOT / "tests") as temp:
    driver_path = Path(temp) / "driver.luau"
    driver_path.write_text(local.group(1), encoding="utf-8")
    subprocess.run([str(ROOT / "tools/luau/luau-compile.exe"), "--null", str(driver_path)], check=True)

def quote(value):
    assert "]========]" not in value
    return "[========[" + value + "]========]"

wrapped = '''
assert(game:GetService("RunService"):IsStudio())
local complete=false
task.delay(210,function() if not complete then game:GetService("StudioTestService"):EndTest({Success=false,Error="Client expansion deadline"}) end end)
local success,problem=xpcall(function()
    local deadline=os.clock()+55
    local data=require(game.ServerScriptService["4_DataAndFactionManager"])
    repeat task.wait(.1) until (workspace:GetAttribute("HTCServerReady") and #game.Players:GetPlayers()>0 and data.Get(game.Players:GetPlayers()[1]) and game.Players:GetPlayers()[1].Character and game.Players:GetPlayers()[1].Character:FindFirstChild("HumanoidRootPart")) or os.clock()>deadline
    task.wait(2)
''' + source + '''
end,debug.traceback)
complete=true
print("[HTC CLIENT EXPANSION CLI RESULT]",success,problem)
game:GetService("StudioTestService"):EndTest({Success=success,Error=problem})
'''
command = '''assert(game:GetService("RunService"):IsStudio())
local fixture=Instance.new("Script")
fixture.Name="HTCClientExpansionQA"
fixture.Disabled=true
fixture.Source=''' + quote(wrapped) + '''
local driver=Instance.new("LocalScript")
driver.Name="ClientExpansionDriver"
driver.Disabled=true
driver.Source=''' + quote(local.group(1)) + '''
driver.Parent=fixture
fixture.Parent=game.ServerScriptService
fixture.Disabled=false
local result=game:GetService("StudioTestService"):ExecutePlayModeAsync("HTC-client-expansion")
print("[HTC CLIENT EXPANSION CLI DISPATCH]",result)
if result~=nil then
    assert(type(result)=="table" and result.Success==true,"Client expansion fixture failed")
    fixture:Destroy()
end
'''
target = ROOT / "tests/run_client_expansion_cli.luau"
target.write_text(command, encoding="utf-8")
print(target)
