"""Prepare a diagnostic Studio CLI script; no publishing or artifact mutation."""
from pathlib import Path
import argparse
import re

ROOT = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser()
parser.add_argument('test', choices=['smoke', 'advanced', 'multiplayer', 'keyboard', 'suite', 'quality_modes', 'settings', 'expansion', 'v3'])
args = parser.parse_args()
if args.test == 'settings':
    source = '\n'.join('do\n' + (ROOT / 'tests' / path).read_text(encoding='utf-8') + '\nend\n' for path in ['studio_settings.luau', 'studio_glass_labels.luau'])
elif args.test == 'suite':
    source = '\n'.join('do\n' + (ROOT / 'tests' / path).read_text(encoding='utf-8') + '\nend\n' for path in ['studio_smoke.luau', 'tycoon_visual_contract.luau', 'studio_advanced.luau'])
elif args.test == 'expansion':
    source = '\n'.join('do\n' + (ROOT / 'tests' / path).read_text(encoding='utf-8') + '\nend\n' for path in ['studio_activity_geometry.luau', 'studio_catalog_check.luau', 'studio_paid_decor.luau', 'studio_expansion.luau'])
else:
    source = (ROOT / 'tests' / ('studio_' + args.test + '.luau')).read_text(encoding='utf-8')

def quote(text):
    assert ']========]' not in text
    return '[========[' + text + ']========]'

players = 2 if args.test in ('multiplayer', 'expansion', 'v3') else 1
prelude = '''
assert(game:GetService("RunService"):IsStudio())
local deadline = os.clock() + 60
local players = game:GetService("Players")
repeat task.wait(0.2) until (#players:GetPlayers() >= PLAYER_COUNT and workspace:GetAttribute("HTCServerReady")) or os.clock() > deadline
local data = require(game.ServerScriptService["4_DataAndFactionManager"])
repeat
    local ready = #players:GetPlayers() >= PLAYER_COUNT
    for _, player in ipairs(players:GetPlayers()) do
        ready = ready and data.Get(player) ~= nil and player.Character ~= nil and player.Character:FindFirstChild("HumanoidRootPart") ~= nil
    end
    if ready then break end
    task.wait(0.2)
until os.clock() > deadline
task.wait(2)
'''.replace('PLAYER_COUNT', str(players))
wrapped = '''
local completed = false
task.delay(300, function()
    if not completed then game:GetService("StudioTestService"):EndTest({Success=false, Error="Diagnostic deadline"}) end
end)
local success, failure = xpcall(function(...)
''' + prelude + '\n' + source + '''
end, debug.traceback)
completed = true
print("[HTC CLI TEST RESULT]", success, failure)
game:GetService("StudioTestService"):EndTest({Success=success, Error=failure})
'''
command = '''assert(game:GetService("RunService"):IsStudio())
for _, old in ipairs(game.ServerScriptService:GetChildren()) do if old.Name == "HTCCLIDiagnostic" then old:Destroy() end end
local fixture=Instance.new("Script")
fixture.Name="HTCCLIDiagnostic"
fixture.Disabled=true
fixture.Source=''' + quote(wrapped) + '\n'
for marker, name in [('MULTIPLAYER_LOCAL_SOURCE', 'CombatDriver'), ('QTE_LOCAL_SOURCE', 'QTEDriver'), ('KEYBOARD_LOCAL_SOURCE', 'KeyboardDriver'), ('QUALITY_LOCAL_SOURCE', 'QualityDriver'), ('SETTINGS_LOCAL_SOURCE', 'SettingsDriver'), ('EXPANSION_LOCAL_SOURCE', 'ExpansionDriver'), ('V3_LOCAL_SOURCE', 'V3Driver')]:
    block = re.search(marker + r'\n(.*?)\n' + marker, source, re.S)
    if block:
        command += '\ndo local driver=Instance.new("LocalScript");driver.Name=' + quote(name) + ';driver.Disabled=true;driver.Source=' + quote(block[1]) + ';driver.Parent=fixture end\n'
command += '''fixture.Parent=game.ServerScriptService
fixture.Disabled=false
local service=game:GetService("StudioTestService")
local result=''' + (f'service:ExecuteMultiplayerTestAsync({players}, "HTC-{args.test}")' if players > 1 else f'service:ExecutePlayModeAsync("HTC-{args.test}")') + '''
print("[HTC CLI DISPATCH]",result)
-- Studio 0.743 may return nil during the Edit->Play transition. The server's
-- explicit TEST RESULT in the Studio log is the result, never this dispatch.
if result ~= nil then
    fixture:Destroy()
    assert(type(result)=="table" and result.Success==true, "Diagnostic failed")
end
'''
target = ROOT / 'tests' / ('run_' + args.test + '_cli.luau')
target.write_text(command, encoding='utf-8')
print(target.name)
