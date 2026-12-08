"""Execute the actual private GameServer dispatch/rate/handler functions."""
from pathlib import Path
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / "src/7_GameServer.lua").read_text(encoding="utf-8-sig")

def function(name, prefix="local function", required=True):
    match = re.search(r"(?ms)^" + re.escape(prefix + " " + name) + r"\(.*?^end", source)
    if not match:
        assert not required, f"Missing production function: {name}"
        return ""
    return match.group(0)

rates = re.search(r"(?ms)^local rates = \{.*?^\}", source)
assert rates, "Production rate policies missing"
script = '''
local started, shuttingDown, alive = true, false, false
local rateBuckets, handlers = {}, {}
local settingsCalls = 0
local profile = {Faction=nil, Settings={LowDetail=false,ReducedMotion=false}, SettingsRevision=0}
local workspace = {GetServerTimeNow=function() return 100 end}
local function isAlive() return alive end
local function snapshot() return profile end
local City = {CanPerform=function() return true end}
local Data = {
    Get=function() return profile end,
    UpdateSettings=function(_, patch)
        settingsCalls += 1
        local changed = false
        for key, value in pairs(patch) do
            changed = changed or profile.Settings[key] ~= value
            profile.Settings[key] = value
        end
        if changed then profile.SettingsRevision += 1 end
        return true, "", {Settings=table.clone(profile.Settings), SettingsRevision=profile.SettingsRevision}
    end,
}
handlers.BuyTycoon=function() error("dead gameplay action must never execute") end
'''
script += function("response") + "\n" + rates.group(0) + "\n" + function("allowed") + "\n"
script += function("handlers.UpdateSettings", "function", required=False) + "\n" + function("dispatch") + "\n"
script += (ROOT / "tests/settings_dispatch_behavior.luau").read_text(encoding="utf-8")
with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", suffix=".luau", prefix="settings_dispatch_generated_", dir=ROOT / "tests", delete=False) as file:
    file.write(script)
    generated = Path(file.name)
try:
    result = subprocess.run([str(ROOT / "tools/luau/luau.exe"), str(generated)], capture_output=True, text=True)
    print(result.stdout, end="")
    print(result.stderr, end="")
    raise SystemExit(result.returncode)
finally:
    generated.unlink()
