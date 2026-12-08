# Saved client settings and measured Low Detail advice

Changed only `src/8_ClientUIAndQTE.lua`, the standalone `tests/client_settings_behavior.py`, and this report. No production module, place artifact, publication or Studio UI was changed by this agent.

## Saved preferences

- The UI reads authoritative `Settings = {LowDetail: boolean, ReducedMotion: boolean}` and integer `SettingsRevision` from profile snapshots and `UpdateSettings.Result`.
- Initial revision 0 is accepted. Only increasing revisions apply after that; an older State packet or delayed action response cannot roll back newer preferences. Accepted values map to the existing **local** player attributes `HTCVisualQuality = Full/Lite` and `HTCReducedMotion`. `HTCSettingsReady` becomes true after the initial valid settings packet.
- Toggles send a partial strict-boolean `UpdateSettings` payload. Both controls are disabled while a request is outstanding, and graphics retain their last confirmed values instead of changing optimistically. A matching newer State event also acknowledges the request and invalidates a late RemoteFunction reply.
- A failed request leaves confirmed settings active and restores the controls with an inline explanation. After ten seconds without acknowledgement, the UI explains the slow connection while keeping that request serialized. The rest of the game remains usable; an eventual State acknowledgement or reply releases the setting controls.
- Settings copy describes account persistence for this game. It explicitly labels unpublished Studio changes as lasting only for the test session, and shows saving/retry status when supplied by the server. Rebirth/faction-reset retention is provided by the server contract; no new reset policy was added in the client.

Stable QA names: `LowDetailToggle`, `ReducedMotionToggle`, `LowDetailStatus`, `ReducedMotionStatus`, each badge's `StatusText`, and `SettingsSaveStatus`.

## Optional Low Detail recommendation

- Uses measured `RenderStepped` frame intervals, with no device-brand or model assumptions. It waits for **20 seconds of eligible gameplay**, then requires **three complete consecutive five-second windows averaging below 28 FPS**.
- Focus loss, Roblox menus, game menus, QTE, active text input, pending settings changes and a dead/respawning avatar exclude sampling and reset the streak. A fresh respawn restarts the 20-second warmup. Multi-second loading stalls (`dt > 2`) reset the streak with a settling interval; sustained 3 FPS remains measurable.
- The recommendation appears once per session, offers `ENABLE LOW DETAIL` and `LATER`, and never changes graphics automatically. Initial saved Low Detail and an explicit manual Full choice suppress the offer for that session. Later dismisses the current offer without changing settings.
- The small nonmodal card stays outside menus/QTE and uses a brief fade that respects Reduced Motion. Portrait uses the objective's space; landscape uses free space beside the HUD. If a small viewport has no clear space without covering controls, the optional suggestion waits until space is available. It adds no modal backdrop or gameplay-input lock.
- Sampling is constant work per frame. Focus/menu connections use the existing cleanup collection; destruction invalidates outstanding request callbacks and clears readiness.

Stable QA names: frame `LowDetailSuggestion`, buttons `RecommendationEnable` and `RecommendationLater`. No production FPS-forcing or diagnostic-injection switches were added.

## Verification

Official `luau-compile.exe --null src/8_ClientUIAndQTE.lua` passed: **94 KB bytecode**. The standalone Python test extracts the real marked production policy and packet-adapter functions, generates a temporary Luau harness, executes it with the official Luau CLI, and removes the harness afterward.

**57 assertions passed**, covering revision 0, out-of-order State/action responses, equal/stale revision rejection, strict booleans, packet-copy isolation, authoritative acknowledgement of an in-flight toggle, initial saved Lite, manual Full suppression, warmup, three sustained low windows, normal/28 FPS boundary traces, separated transient slowdowns, focus/menu/QTE eligibility loss, respawn, loading pauses, once-per-session behavior, sustained 3 FPS and a single 800 ms hitch surrounded by normal frames.

Run the test with a working Python interpreter: `python tests/client_settings_behavior.py`. This machine used the bundled Python at `C:/Users/Hanoi_Clown/.cache/codex-runtimes/codex-primary-runtime/dependencies/python/python.exe`; its system `python` alias was unavailable.

An independent source review identified the initial severe-frame-rate exclusion, which was corrected before the final freeze and covered by the new tests. These deterministic traces validate policy; they are not physical-device FPS measurements. Actual saved-account, rejoin, button interaction and Studio integration checks are owned by the coordinating agent.
