"""Run real client settings/frame-policy helpers against deterministic traces.

No Roblox UI, fake production FPS controls, or copied policy implementation.
Only a temporary standalone Luau harness is generated, then removed.
"""
from pathlib import Path
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
SOURCE = (ROOT / "src" / "8_ClientUIAndQTE.lua").read_text(encoding="utf-8-sig")
policy = re.search(
    r"(?s)-- BEGIN CLIENT_SETTINGS_POLICY[^\n]*\n(.*?)-- END CLIENT_SETTINGS_POLICY", SOURCE
)
assert policy, "Production client policy markers missing"


def helper(name: str) -> str:
    match = re.search(r"(?ms)^local function " + name + r"\(.*?^end", SOURCE)
    assert match, f"Production helper missing: {name}"
    return match.group(0)


harness = policy.group(1) + r'''
local checks = 0
local function check(value, message)
    checks += 1
    assert(value, message)
end
local function trace(advisor, fps, seconds, eligible)
    local offers = 0
    for _ = 1, math.floor(fps * seconds + 0.5) do
        if stepFrameAdvisor(advisor, 1 / fps, eligible ~= false) then offers += 1 end
    end
    return offers
end
local function warmed()
    local advisor = newFrameAdvisor()
    check(trace(advisor, 60, 21) == 0, "No offer during normal-rate warmup")
    resetFrameAdvisor(advisor, 0)
    return advisor
end

-- Revision ordering models independent State and RemoteFunction arrivals.
local settings, revision = {LowDetail = false, ReducedMotion = false}, -1
local changed
settings, revision, changed = acceptSettingsRevision(settings, revision, {
    Settings = {LowDetail = false, ReducedMotion = false}, SettingsRevision = 0,
})
check(changed and revision == 0, "Default revision zero is accepted on initial load")
settings, revision, changed = acceptSettingsRevision(settings, revision, {
    Settings = {LowDetail = true, ReducedMotion = false}, SettingsRevision = 2,
})
check(changed and settings.LowDetail and revision == 2, "Newer action response applies")
for _, stale in ipairs({0, 1, 2}) do
    settings, revision, changed = acceptSettingsRevision(settings, revision, {
        Settings = {LowDetail = false, ReducedMotion = true}, SettingsRevision = stale,
    })
    check(not changed and revision == 2 and settings.LowDetail and not settings.ReducedMotion, "Stale/equal snapshot cannot roll back settings")
end
for _, invalid in ipairs({-1, 2.5, math.huge, 0/0, "3", false}) do
    local _, nextRevision, accepted = acceptSettingsRevision(settings, revision, {
        Settings = {LowDetail = false, ReducedMotion = false}, SettingsRevision = invalid,
    })
    check(not accepted and nextRevision == 2, "Malformed revision is ignored")
end
for _, invalid in ipairs({{}, {LowDetail = "true", ReducedMotion = false}, {LowDetail = false, ReducedMotion = 1}}) do
    local _, _, accepted = acceptSettingsRevision(settings, revision, {Settings = invalid, SettingsRevision = 3})
    check(not accepted, "Settings must contain strict booleans")
end
local packet = {Settings = {LowDetail = false, ReducedMotion = true}, SettingsRevision = 4}
settings, revision, changed = acceptSettingsRevision(settings, revision, packet)
packet.Settings.ReducedMotion = false
check(changed and settings.ReducedMotion and revision == 4, "Accepted settings are copied independently of the packet")

local warmup = newFrameAdvisor()
check(trace(warmup, 24, 19) == 0, "Low-rate startup does not skip the twenty-second warmup")
check(trace(warmup, 24, 15) == 0, "Two low windows do not trigger an offer")
check(trace(warmup, 24, 3) == 1, "Three sustained low windows trigger exactly one offer")
check(trace(warmup, 18, 120) == 0, "Offer does not repeat during the session")
local severe = newFrameAdvisor()
check(trace(severe, 3, 34) == 0, "Sustained 3 FPS still respects warmup and three full windows")
check(trace(severe, 3, 5) == 1, "Sustained 3 FPS is measured rather than mistaken for repeated loading")

for _, fps in ipairs({28, 30, 60, 120}) do
    check(trace(newFrameAdvisor(), fps, 100) == 0, "Normal/threshold frame rate never offers: " .. fps)
end
local intermittent = warmed()
check(trace(intermittent, 24, 10.2) == 0, "Short low-rate excursion alone does not offer")
check(trace(intermittent, 60, 6) == 0, "Recovered normal window clears the streak")
check(trace(intermittent, 24, 10.2) == 0, "Separated excursions cannot combine into a recommendation")

local unfocused = warmed()
trace(unfocused, 24, 10.2)
check(trace(unfocused, 8, 30, false) == 0, "Background/menu/QTE frames are excluded")
check(unfocused.LowWindows == 0 and unfocused.WindowTime == 0, "Loss of eligibility clears prior low windows")
check(trace(unfocused, 24, 14) == 0, "Focus recovery requires fresh windows after settling")
check(trace(unfocused, 24, 6) == 1, "Sustained real low rate after focus recovery can offer")

local loading = warmed()
trace(loading, 24, 10.2)
check(not stepFrameAdvisor(loading, 3, true), "Multi-second loading stall is excluded")
check(loading.LowWindows == 0 and loading.Warmup == 5, "Loading stall clears streak and adds a settling interval")
check(trace(loading, 24, 14) == 0, "Loading stall cannot complete the prior low-rate streak")
check(trace(loading, 24, 7) == 1, "Fresh sustained low rate after loading can offer")

local respawn = warmed()
trace(respawn, 24, 10.2)
resetFrameAdvisor(respawn, 20)
check(trace(respawn, 24, 34) == 0, "Respawn restarts warmup and sustained-window measurement")
check(trace(respawn, 24, 3) == 1, "Post-respawn measurement eventually offers for sustained low rate")
local spikes = warmed()
for _ = 1, 20 do
    trace(spikes, 60, 2)
    stepFrameAdvisor(spikes, 0.2, true)
end
check(not spikes.Offered, "Isolated frame spikes do not masquerade as sustained low rate")
local isolatedHitch = warmed()
trace(isolatedHitch, 60, 3)
check(not stepFrameAdvisor(isolatedHitch, 0.8, true), "One 800 ms hitch does not immediately trigger an offer")
check(trace(isolatedHitch, 60, 30) == 0 and not isolatedHitch.Offered, "Normal frames around one 800 ms hitch do not complete three low windows")

-- Exercise the real authoritative-packet adapter with local attribute recording.
local confirmedSettings = {LowDetail = false, ReducedMotion = false}
local settingsRevision, settingsReady = -1, false
local settingsPending, settingsPendingKey, settingsMessage = false, nil, nil
local settingsPendingValue, settingsPendingRevision, settingsRequestSerial = nil, -1, 0
local recommendationWanted = false
local frameAdvisor = newFrameAdvisor()
local player = {Attributes = {}}
function player:SetAttribute(name, value) self.Attributes[name] = value end
'''
harness += "\n" + helper("suppressRecommendation") + "\n" + helper("applySettingsPacket")
harness += r'''
check(applySettingsPacket({Settings = {LowDetail = true, ReducedMotion = true}, SettingsRevision = 0}), "Initial saved settings applied")
check(settingsReady and player.Attributes.HTCSettingsReady == true, "Client settings-ready attribute follows valid initial snapshot")
check(player.Attributes.HTCVisualQuality == "Lite" and player.Attributes.HTCReducedMotion == true, "Saved preferences map to existing local graphics attributes")
check(frameAdvisor.Suppressed and trace(frameAdvisor, 20, 100) == 0, "Initial saved Lite never prompts")

confirmedSettings = {LowDetail = false, ReducedMotion = false}
settingsRevision, settingsReady = -1, false
frameAdvisor = newFrameAdvisor()
applySettingsPacket({Settings = {LowDetail = false, ReducedMotion = false}, SettingsRevision = 0})
check(not frameAdvisor.Suppressed and player.Attributes.HTCVisualQuality == "Full", "Initial Full is eligible for measured advice")
recommendationWanted = true
suppressRecommendation()
check(not recommendationWanted and trace(frameAdvisor, 20, 100) == 0, "Manual Full choice suppresses this session's offer")

settingsPending, settingsPendingKey = true, "LowDetail"
settingsPendingValue, settingsPendingRevision, settingsRequestSerial = true, 0, 7
applySettingsPacket({Settings = {LowDetail = false, ReducedMotion = true}, SettingsRevision = 1})
check(settingsPending and settingsRequestSerial == 7, "Unrelated newer setting does not acknowledge an in-flight toggle")
applySettingsPacket({Settings = {LowDetail = true, ReducedMotion = true}, SettingsRevision = 2})
check(not settingsPending and settingsRequestSerial == 8, "Authoritative State acknowledges the pending value and invalidates its late reply")
check(not applySettingsPacket({Settings = {LowDetail = false, ReducedMotion = false}, SettingsRevision = 1}), "Delayed action response cannot revert newer acknowledged state")
check(player.Attributes.HTCVisualQuality == "Lite" and player.Attributes.HTCReducedMotion, "Confirmed local graphics remain unchanged after a stale reply")
print("[HTC CLIENT SETTINGS] PASS", checks, "assertions; real helpers, revision races, measured-frame traces, focus/loading/respawn, one-session advice")
'''

with tempfile.TemporaryDirectory(prefix="client-settings-", dir=ROOT / "tests") as directory:
    target = Path(directory) / "client_settings_behavior.luau"
    target.write_text(harness, encoding="utf-8")
    result = subprocess.run([str(ROOT / "tools" / "luau" / "luau.exe"), str(target)], capture_output=True, text=True)
    print(result.stdout, end="")
    if result.stderr:
        print(result.stderr, end="")
    raise SystemExit(result.returncode)
