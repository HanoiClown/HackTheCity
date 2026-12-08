# Independent integration and security review

Reviewed 2026-10-16. Scope: docs/REQUEST.txt, docs/CONTRACT.md, and all nine src/*.lua files under HackTheCity_Codex. No files outside this project were inspected or changed. This review is static; Studio runtime validation belongs to the root agent. Previously passing compilation/behavior tests were not rerun. Source files were changing concurrently, so references identify the reviewed code and may shift after fixes.

## Fix verification update

The follow-up static review confirms findings 1–5 have been addressed in current source:

- Tycoon rotates the upgrader by 90 degrees and places its cosmetic machinery in a collision group that does not collide with physical data; the working belt retains normal collision (`5_TycoonEngine.lua:188`, `5:480`, `5:501`).
- The death handler removes unbanked RAM before respawn (`7_GameServer.lua:385`).
- Save writes a deep-copy snapshot with RAM zero, leaving current-session RAM untouched; Load also clears any legacy persisted RAM (`4_DataAndFactionManager.lua:394`, `4:420`).
- Shutdown waits for the sessions table to empty up to its deadline, including already-releasing and loading sessions (`4:525`).
- Every load receives a unique server-ID/GUID token used consistently for acquiring, saving and releasing its lease (`4:326`, `4:350`, `4:429`).
- The minor rooftop placement gap is also resolved: fourth-floor satellite and laser purchases render at roof elevation (`5:480`).

Final follow-up: backpack now has the required 180-degree Y rotation (`9_ClientVFXAndAnimations.lua:419`); the current-world button is disabled and labeled CURRENT WORLD (`8_ClientUIAndQTE.lua:349`); the gear menu discloses death/reset/leave RAM loss (`8:247`); and the client caches and blinks nearby status lights with bounded work (`9:37`, `9:60`). All six actionable review findings and the LED/current-world/rooftop gaps are now resolved in source. The sections below preserve the original findings and rationale; they are not an outstanding defect list. No unresolved P1/P2 defect was identified in the reviewed changes.
## Important findings raised during implementation

1. **P1 — Upgrader columns obstruct the physical conveyor.** `src/2_ProceduralModels.lua:460` builds solid columns at local X +/-4 across Z +/-1.6, while `src/5_TycoonEngine.lua:475` places the upgrader without rotation at (0,1.1,-12). Cubes move along +X at Z=-12 (`5:751`, `5:818`) and must cross X=9 (`5:812`). Therefore the first column lies directly across the transport route. Rotate the upgrader by 90 degrees around Y, or use explicit data/cosmetic collision filtering. The geometric intersection is certain; verify actual cube collection after buying Packet Amplifier in Studio.

2. **P1 — Reset/death returns unbanked RAM safely home.** Reviewed `src/7_GameServer.lua:385` only cleaned City state on death, and `7:399` respawned through `Tycoon.TeleportHome(player,true)`. Cleanup cleared combat state (`src/6_CityHackingAndPvP.lua:861`). RAM survived, so Reset Character replaced the intended risky walk home. Remove unbanked RAM on death, or preserve a suitable unsafe respawn location. Clearly disclose the chosen death rule. Root has begun a fix; verify latest source and runtime before closing this item.

3. **P1 — Rejoining bypasses carrying RAM home independently of death.** RAM is included in persisted profiles (`src/4_DataAndFactionManager.lua:79`, `4:416`), while an existing player is sent home on load (`src/7_GameServer.lua:424`). Leaving in the city and rejoining transports the preserved unbanked data directly to the safe base. A death-only fix does not address it. Either make unbanked RAM session-only with an explicit player-facing rule, or restore RAM-bearing players to an authorized world/location outside their base.

4. **P1 — Shutdown does not await releases already in progress.** `src/4_DataAndFactionManager.lua:523` counts only sessions whose `Releasing` flag is false. If PlayerRemoving already started its yielding release/save, Shutdown can see zero pending work and return immediately while that save is unfinished. Loading sessions also return early from Release, so the counter can reach zero before a late-acquired lease is released. Wait for all sessions/in-flight loads/releases to finish until the shutdown deadline, not only newly started Release calls. Static control-flow certainty; verify with a delayed fake UpdateAsync and overlapping Release/Shutdown.

5. **P1 — Same-server reconnect can reuse an in-flight old lease.** The datastore lease identifier is global `game.JobId` (`src/4_DataAndFactionManager.lua:17`). Load accepts a matching ID (`4:347`, `4:367`); Save/Release checks only that ID (`4:424`). If the same user rejoins the same server while the previous Player instance is still releasing, both loads/saves can legitimately see the same lease ID. An old release can then overwrite or clear the new session's lease. Use a unique token per Data.Load (job ID plus GUID) and check that token, or serialize sessions by UserId until release completes. This is a concrete possible asynchronous interleaving; it was not reproduced against live DataStore.

6. **P2 — Backpack display faces into the avatar.** Backpack labels/rails/indicator lights are on local -Z (`src/2_ProceduralModels.lua:757`, `2:763`, `2:766`); the client attaches the model behind the torso at +Z without rotation (`src/9_ClientVFXAndAnimations.lua:368`). Rotate the backpack 180 degrees around Y when welding. Verify rear-view wearables in Studio for both R6 and R15.

## Interfaces and security checks found consistent

- All nine script placements and module names agree with the contract. The world-ready handshake precedes server binding. Models implement every configured city and tycoon kind.
- QTE success is awarded on the server with session token, current step, minimum hit time, deadline, range, live-character, faction, revision, and world checks. Stale replies are ignored. Cancellation, completion, stun, death and timeout release point locks. Interception uses x1.5 only for the opposite state. No static duplicate-reward path found.
- Purchases check server-owned price, ownership, prerequisite, floor unlock, and funds without intervening yields. Upgrade tiers are sequential. Capsule rarity and drone selection occur on the server; proximity, world, rebirth and inventory checks exist.
- PvP validates opposing factions, live characters, world, range, line of sight, both safe zones, cooldown and immunity. RAM transfer is capacity limited and only accepted data is removed. No static RAM duplication path found.
- Hard faction reset replaces the profile, increments SessionRevision, cancels city actions, rebuilds the base and clears cubes. Rebirth keeps the advertised equipment/drones and resets RAM/base/cash. Transactions use finite-number guards.
- Model pivots use the interaction part's inverse-position PivotOffset, preserving the requested ground origin while leaving prompts near ground level. Wearable parts are noncolliding, massless and welded; drones are anchored client cosmetics. No model-pivot interface mismatch found in the reviewed state.
- Four floor thresholds (0/1/3/5), three world thresholds (0/2/5), world reward multipliers (1/5/25), three equipped drones, five rarity tiers, 20 drone entries, upload timing, laser owner collision filtering and full-RAM navigation are implemented.

## Specification coverage and remaining validation

The requested major gameplay loops exist; no missing core subsystem was identified. Original presentation observations below are retained for context. LED blinking, rooftop equipment and current-world UI have since been resolved as noted above:

- Server-rack status lights are static: WorldBuilder's blinking-light registry only gathers city hackables (`src/3_WorldBuilder.lua:131`), not tycoon racks created later. The user explicitly requested blinking server LEDs.
- The fourth-floor satellite/laser models are placed inside Floor 4 via the generic floor offset (`src/5_TycoonEngine.lua:474`); the roof is accessible by lift but has no purchased rooftop machinery. This is less literal than the requested roof with satellite/laser equipment.
- RAM backpack indicators are fixed lights rather than reflecting RAM fullness. The HUD and navigation do reflect it; model-fill animation is a visual enhancement, not an economy blocker.
- `RETURN TO PLAZA` in the current-world menu (`src/8_ClientUIAndQTE.lua:346`) does not match `City.Teleport`, which returns success without moving when already in that world (`src/6_CityHackingAndPvP.lua:705`). Rename the button to CURRENT DISTRICT or implement the stated move with normal proximity/combat checks.
- The shared city factories give Quantum Citadel distinct colors/skyline/obelisk decoration, but no separate bunker or military-server hackable type. Existing banks and telecoms serve the same underlying city gameplay.

Studio should exercise: fresh faction selection; conveyor through amplifier; all upper-floor lifts; QTE correct/miss/timeout/move-away/stun; one capsule and Equip Best; timed uploads; two-client PvP safe/LOS/capacity/cooldown; reset/death/rejoin; mobile portrait UI; backpack orientation. Live datastore behavior requires separate published-session validation. A clean single-client F5 launch alone does not establish those multiplayer or persistence behaviors.


## Independent combat execution evidence

Added `tests/combat_behavior.luau` and `tests/run_combat.py`. Executed the runner with the bundled Python runtime and `tools/luau/luau.exe` after the final production fixes:

```text
PASS combat behavior: 136 assertions across 22 deterministic scenarios
```

The runner reads the current production Config, extracts and executes `City.Attack`, `calculateTransfer`, `finishSession`, `stunPlayer`, `restoreStun`, `stepStuns`, validation helpers, and the real `Data.AddRam`/`Data.RemoveRam` implementations. It does not copy/reimplement their policy. A temporary composed script stays inside this project's tests directory and is removed after execution.

Covered: safe attacker/victim; same faction; cross-world; range rejection and inclusive 24-stud boundary; raycast cover and target-hit outcomes; dead attacker/victim; stunned attacker; exact 35% theft; integer rounding; near-full/full backpack capacity; empty victim; RAM conservation; 8-second attacker cooldown across different victims; 8-second victim immunity across different attackers; 2.5-second stun boundary; continuous movement suppression and restoration; respawn guard; both QTE sessions, lock attributes, prompt-refresh calls and hacking flags cleared on a hit but retained on rejection; event counts; malformed/self targets.

Boundaries: deterministic vectors/time, player/character attributes, safe-zone lookup and raycast responses, remotes, and point-display refresh are mocked. These tests establish server policy/control flow and economy transitions, not Roblox raycast geometry, physical replication, avatar animation, network ownership, or multi-client latency. Root independently reported actual Studio smoke coverage of conveyor/upgrader/passive income/upload/shop/gacha/equipment/hard reset; this reviewer did not repeat or independently observe that UI session.
