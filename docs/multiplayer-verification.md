# Live two-client multiplayer verification

**Result: PASS — all 165 assertions completed in an actual Roblox Studio Server & Clients session with two real clients.** These assertions include gameplay checks, setup checks, client observations, and cleanup checks. No requested multiplayer case was excluded or skipped.

## Evidence

- Actual attacker: **Player1, UserId -1**, Offensive faction.
- Actual victim: **Player2, UserId -2**, Defensive faction.
- Both clients ready: **2026-10-15 20:57:00.051 UTC**.
- Final PASS and cleanup: **2026-10-15 20:57:28.452 UTC**.
- Local date/time in Asia/Qyzylorda: **2026-10-16 01:57:28.452 UTC+05:00**. The evidence filename uses this local date.
- Original Studio server log: `0.743.0.7431133_20261015T205630Z_Studio_A8D49_last.log`.
- Preserved evidence: [multiplayer-live-20261016.log](../tests/evidence/multiplayer-live-20261016.log).
- Evidence SHA-256: `733F81ADE885B835305FC03D4FECB67D642FA159F3CB87A458CFACC4BBF51CA6`.

The preserved file contains exactly **20 timestamped CreatorOutput messages beginning `[HTC MULTI TEST]`**. It excludes command/source echoes and unrelated Studio log content.

## Observed behavior

| Check | Live result |
| --- | --- |
| Real client attack path | Both temporary client drivers used the production `Action:InvokeServer("Attack", {TargetUserId=...})` path; no direct `City.Attack` invocation. Negative Studio UserIds were accepted. |
| 35% theft | Empty attacker versus victim carrying 1000 MB produced **350 MB / 650 MB**, preserving the total 1000 MB. |
| Stun duration and movement | Server stun deadline was exactly **2.5 seconds**. During an actual client movement probe, the victim's HRP stayed within the test's **1.25-stud horizontal tolerance** while stunned. The observer recorded restored movement at **2.583 seconds**, within the harness's heartbeat tolerance. WalkSpeed, jump settings, AutoRotate, and actual HRP movement were checked after restoration. |
| Attacker cooldown | Attacks were rejected immediately and before the **8-second** deadline, then accepted after it. |
| Target immunity | Attacks were independently rejected while the victim's **8-second** immunity remained active, including shortly before expiry, and accepted afterward. |
| Client replication | Both actual clients observed the correct opposing factions and conserved RAM attributes, their own updated State events, and correct Attack/Stun VFX identities and 2.5-second duration. |
| Full backpack | An attacker at **64/64 MB** took **0 MB**; the victim retained **1000 MB**. |
| Partial capacity | An attacker at **60/64 MB** took exactly **4 MB**; the victim retained **996 MB**. |
| Range | An out-of-range request was rejected without changing RAM. |
| Line of sight | A real server physics raycast hit the temporary wall; the attack was rejected as behind cover without changing RAM. |
| Self and same faction | Both attack cases were rejected without changing RAM. |
| Safe zones | Both attacker-inside/victim-outside and attacker-outside/victim-inside cases used actual bases and were rejected without changing RAM. |
| Cleanup | Temporary cloned client scripts, control remote/folder, and wall were removed. Both players were restored to fresh opposing starter profiles. |

## Scope and reproduction

The two-player immunity isolation fixture used the existing `City.Cleanup(attacker)` lifecycle function to clear only the attacker's cooldown after an actual successful hit. It preserved the victim's real server-applied immunity. No private timer, production validation, production source, or account whitelist was modified. Natural attacker cooldown expiry was tested separately before that isolation fixture.

The harness used Studio session-only profiles and refused persistent-profile mutation. This report establishes the multiplayer behavior exercised by that run; cloud persistence is a separate test. No requested multiplayer checks were excluded. It does not assert that unrelated Studio diagnostics were absent.

Reproduction harness: [studio_multiplayer.luau](../tests/studio_multiplayer.luau). Injection and cleanup instructions: [multiplayer-test-guide.txt](multiplayer-test-guide.txt). The diagnostic files are outside `src` and are not included by the production place builder.
