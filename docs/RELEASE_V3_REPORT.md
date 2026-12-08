# Hack the City: Full Release v3.0 Report

- **BuildId:** `full-release-v3.0-20261208`
- **Place File:** `HackTheCity_Codex.rbxlx` (`776,005` bytes, 9 production scripts, XML roundtrip verified)
- **SHA-256:** `7b845bdcbdf8318b779108b56e2263a42ecd15afa39c2e3220c5cd42a3bd489f`
- **Target Roblox Experience:** `UniverseId = 10771111819`, `PlaceId = 112385740887778`
- **License:** Proprietary All Rights Reserved ([LICENSE](../LICENSE))

## Production Architecture (9 Scripts, 100% Procedural)

| Script | Service | Type | Lines | Static Check |
| :--- | :--- | :--- | ---: | :--- |
| `src/1_GameConfig.lua` | ReplicatedStorage | ModuleScript | 980 | analyze=0, warnings=0, compile=0 |
| `src/2_ProceduralModels.lua` | ReplicatedStorage | ModuleScript | 1,239 | analyze=0, warnings=0, compile=0 |
| `src/3_WorldBuilder.lua` | ServerScriptService | Script | 1,236 | analyze=0, warnings=0, compile=0 |
| `src/4_DataAndFactionManager.lua` | ServerScriptService | ModuleScript | 1,121 | analyze=0, warnings=0, compile=0 |
| `src/5_TycoonEngine.lua` | ServerScriptService | ModuleScript | 1,509 | analyze=0, warnings=0, compile=0 |
| `src/6_CityHackingAndPvP.lua` | ServerScriptService | ModuleScript | 2,632 | analyze=0, warnings=0, compile=0 |
| `src/7_GameServer.lua` | ServerScriptService | Script | 817 | analyze=0, warnings=0, compile=0 |
| `src/8_ClientUIAndQTE.lua` | StarterPlayerScripts | LocalScript | 2,949 | analyze=0, warnings=0, compile=0 |
| `src/9_ClientVFXAndAnimations.lua` | StarterPlayerScripts | LocalScript | 2,294 | analyze=0, warnings=0, compile=0 |

All geometry, models, UI, animations, and effects are generated in code with zero external asset IDs beyond built-in `rbxasset://sounds/...` audio files. No scripts from `tests/` are embedded in `HackTheCity_Codex.rbxlx`.

## Audit Fixes and v3.0 Systems Delivered

1. **Independent Per-District Territory Control:** World 1 (Downtown), World 2 (Cyber-Plaza), and World 3 (Quantum Citadel) each run an independent normalized faction contest (`ContestOwner_1/2/3`), updating district banners and granting `+15%` Data/Upload payout in controlled districts.
2. **Global Unstreamed Map and Compact Minimap/Radar:** `ReplicatedStorage.HTCMapRegistry` replicates deterministic coordinates for all hackables, portals, capsules, public uploads, vendors, leaderboard, arena, heist, activity hub, training terminal, courier, and server events across all 3 worlds regardless of `StreamingEnabled`. HUD includes a toggleable 5 Hz minimap (`M` / `DPadUp` / button).
3. **Night Readability, High-Scale Portrait Layout, and Input Hardening:** All world signs use `LightInfluence = 0`, midnight lighting clamps `Brightness >= 1.2` and `Bloom` (`Intensity <= 0.6`, `Threshold >= 1.4`), Lite mode preserves affordability indicators, `resize()` ignores `(1, 1)` startup frames, `TextScale = 1.3` stays non-overlapping and fitted on `390x844` and `360x640`, and `GamepadDisconnected`/`GamepadConnected` updates keybind hints cleanly.
4. **DataStore v3 Migration:** `Data.MigrateProfile` upgrades v1/v2 profiles in-place without losing coins, rebirths, drones, settings, or monetization entitlements. `Data.Load` reads `HackTheCity_Codex_PrivateTest_20261016_B` read-only when a live player has no `HackTheCity_Codex_v1` profile yet, failing closed on storage outages.
5. **Active Faction Cyber-Abilities and PvP Polish:** Offensive (`DDoS Surge`, `Ghost Cloak`, `Packet Dash`) and Defensive (`EMP Dome`, `Firewall Aegis`, `Trace Ping`) skills plus Slot 4 `Stealth Chip`, with safe-zone/Arena isolation, Bounty markers, streak announcements, HUD killfeed, and reduced-motion-aware hitstop/camera shake.
6. **Heist 2.0:** 3 timed `LaserGrid` walls, 2 patrolling `Sentinel` turrets with FOV/LOS detection (`-5s` alarm penalty and knockback), `LaserConsole`/`TurretConsole` overrides for `TechSpecialist`, role perks (`Breacher`, `TechSpecialist`, `Carrier`, `Lookout`), and `HighSecurity` difficulty (Rebirth 2+) unlocking the Tier 3 Vault Breaker trophy.
7. **Drone Fusion and Passive Traits:** 3-for-1 fusion up to `Apex` (preserving equipped and favorited drones and refunding 50% of upgrade materials), 4 fusion-only Apex drones, gameplay traits (`Scout`, `Attack`, `Shield`, `Mining`), and rarity-tiered procedural rings/thrusters/shields.
8. **Dynamic City Consequences and Black-Market Vendors:** Traffic Light 30s faction wave, Security Camera periodic rival surveillance pings, and 1 safe neutral `VendorKiosk` per world with rotating 10-minute deals (`QTE Stim`, `Stealth Chip`, `Salvage Pack`).
9. **Live Data Exchange Market:** Deterministic 3-minute per-world upload multiplier ticker (`0.85x` to `1.45x`) plus 60-second `2.0x` Zero-Day Spikes on HUD, world boards, and upload terminals.
10. **Daily Missions, 7-Day Streak, Achievements, Titles, and Plaza Leaderboard:** 3 daily UTC quests, 7-day login streak (free capsule on Day 7), 15 achievements with overhead and `TextChatService` titles, and Downtown 3D `LeaderboardHologram` backed by local server stats and `OrderedDataStore` (`HackTheCity_Codex_LB_v3_<stat>`).
11. **Base Overclock and 3D Polish:** Physical `OverclockSwitch` on each plot (`+50%` income for 60s, 180s cooldown, vent neon pulse and hum) and animated `DishRotor`/`OrbitalBeam` models on Satellite and Supercomputer tiers.

## Automated and Studio Verification Evidence

- **Static Analysis and Compilation (`py tools/analyze_all.py`):** 9/9 scripts passed with `0` errors and `0` warnings.
- **Place Build and Roundtrip (`py build_codex_rbxlx.py --verify-only`):** Exact XML roundtrip and SHA-256 manifest match.
- **12 Pure Automated Suites (`tests/evidence/v3-pure-tests.log`):** 12/12 PASS, including `tests/run_v3_features.py` (14,483 assertions), `run_behavior.py`, `run_combat.py`, `run_expansion.py`, `run_world_expansion.py`, `run_shop_dispatch.py`, `run_receipts.py`, `run_city_visual_behavior.py`, `run_label_visibility.py`, `run_settings_dispatch.py`, `client_expansion_behavior.py`, and `client_settings_behavior.py`.
- **Live 2-Client Roblox Studio Diagnostic (`tests/evidence/v3-studio-cli.log`):**
  - `[HTC] READY (full-release-v3.0-20261208): 3 worlds, 6 plots, 40 tycoon upgrades, 24 drones.`
  - `[HTC V3] PASS 46 assertions`, `[HTC CLI TEST RESULT] true nil`.
  - Verified real ProximityPrompt QTE capture over remotes, independent World 1/2/3 contests, `2.30x` Market * Territory upload payout, DDoS slow/jam, EMP Dome exact 50% steal reduction (`35 MB`), Fair Arena skill block, 3-for-1 fusion + favorite/equipped protection + 15 material refund, Heist 2.0 LaserGrid `-5s` alarm penalty, idempotent daily/streak claims, populated Downtown Leaderboard Row1, and client SkillBar/Minimap/World-3 Map/`TextScale = 1.3` portrait bounds.
  - Zero runtime errors or infinite yield warnings from any of the 9 production scripts on server or either client.
- **Visual Checks (Live Studio Play):**
  - `tests/evidence/v3-faction-select.jpg`: Faction Select modal with procedural 3D server rack preview and immediate full-width load after fixing the 1-frame `(1, 1)` `ViewportSize` guard in `resize()`.
  - `tests/evidence/v3-drones-fusion.jpg`: Drones `FUSE 3-FOR-1` tab showing eligible fusion count and equipped/favorite protection.
  - `tests/evidence/v3-rewards-daily.jpg`: Operations `DAILY + TITLES` tab showing 7-Day Login Streak, Daily Missions, Heist 2.0, and Districts tabs.
  - `tests/evidence/v3-midnight-hud.jpg`: Midnight (`ClockTime = 0`) Downtown Plaza readability with 3D `LeaderboardHologram`, `EXCHANGE` Market Ticker, compact `RADAR [M]` Minimap, and `[1..4]` SkillBar with zero overlap after tightening `Client.ResizeV3` medium-viewport spacing.

## Honest Verification Boundaries

- No live Robux debit transaction was performed (paid shop delivery was validated against mocked storage boundaries and Marketplace catalog API contracts).
- No physical smartphone or physical hardware gamepad was attached during testing (mobile portrait layouts and gamepad bindings were verified programmatically in Studio and pure suites).
- Open Cloud CLI publish (`tools/publish_roblox.py`) passed `--dry-run`; actual upload uses either `ROBLOX_API_KEY` or Studio's logged-in Publish flow.
