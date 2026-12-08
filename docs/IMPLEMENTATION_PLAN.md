# Hack the City Implementation Plan

**Goal:** Build and validate the nine-module procedural Roblox game specified by the user.
**Architecture:** Server owns progression, persistence and combat; clients render UI and procedural cosmetics. Procedural world and model modules provide physical instances. Interfaces are fixed in CONTRACT.md.
**Tech Stack:** Roblox Luau, Roblox Studio, Python XML build, official Luau compiler.
**Spec:** User attachment copied to REQUEST.txt; implementation contract CONTRACT.md.

## Global constraints
- Work only inside Desktop/HackTheCity_Codex; never modify HackTheCity_Project.
- Exactly nine gameplay sources, high-detail part models, no TODO mechanics or external assets.
- Hard reset wipes every progression field; floors require 0/1/3/5 rebirths; worlds 0/2/5.
- PvP stun 2.5 seconds, cooldown/immunity 8 seconds, 35% unsaved data with capacity conservation.
- Server validates all economic and action inputs.

## Tasks
- [x] Root: Config, DataAndFactionManager, GameServer. Verify balance invariants, finite profile normalization, reset, action boundaries.
- [x] World agent: ProceduralModels, WorldBuilder. Verify required object types, detailed parts, prompt reachability, six plots and three worlds.
- [x] Gameplay agent: TycoonEngine, CityHackingAndPvP. Verify purchases, reset cleanup, QTE sessions, conservation and safe zones.
- [x] Client agent: ClientUIAndQTE, ClientVFXAndAnimations. Verify complete controls, mobile layout, cleanup and remote compatibility.
- [x] Root: deterministic Python builder and validation harness; compile all sources and parse XML.
- [x] Root + independent reviewer: integration review, fix issues; open exact built place and Play in Studio, inspect runtime diagnostics and UI.

## Review focus
1. Rejoin/save failures must not overwrite healthy player data; isolate Studio sessions.
2. Mid-QTE/reset/respawn must not keep stale locks, stun movement or income tasks.
3. Full backpack theft must conserve victim data; bases prevent combat on both sides.
4. Touch UI and small viewports must retain usable QTE and menu controls.
5. Buildings/prompts/base lifts must be reachable; no direct server rewards from client values.

## Interface preflight
| Producers / consumers | Contract | Finding |
|---|---|---|
| Config / all modules | Named tables, numeric tiers, string drone/button IDs | Fixed in CONTRACT.md |
| Models / World,Tycoon,VFX | Create and three wearable factories | Pivot is local origin; noncolliding cosmetics |
| World / Server,Tycoon,City | Ready attribute, folders and model attributes | Server waits for Ready |
| Data / Server,Tycoon,City | Mutable profile plus Touch and bounded transactions | No yield between spend and purchase |
| Server,City / UI,VFX | Explicit remote packets and attributes | Schema includes reset revisions and timestamps |

User requested immediate autonomous implementation, so routine design decisions and local verification proceed without an additional approval pause.

## Verification status — 2026-10-16
- [x] Config, profile/reset/persistence boundaries and gameplay helper assertions passed through the Luau CLI; counts and scope are recorded in verification.txt.
- [x] Independent integration/security review completed; six actionable findings fixed and re-reviewed.
- [x] Production combat functions passed 136 assertions across 22 deterministic scenarios. Engine physics/raycast outcomes are mocked boundaries in this suite.
- [x] Actual Studio smoke passed world generation, physical cube collection (12 BitCash observed), amplifier, passive income, upload, shops, capsule, equip and hard reset.
- [x] Actual Studio advanced diagnostics passed 172 assertions, including floor progression, rooftop equipment, portals, rapid upload, inventory limit and two client/server QTE captures with interception bonus.
- [x] Final source revision rebuilt (6,588 lines; 298,441-byte place), all nine sources compiled, XML/source match checked, CLI suites passed, and the exact fresh rbxlx launched successfully in Studio.
- [x] Studio iPhone XR device emulation exercised landscape/portrait faction selection, scrolling/join, HUD and portrait gear shop; screenshot saved as docs/studio-mobile.png.

Not claimed as completed: published DataStore write/rejoin/read roundtrip, actual two-player Studio PvP, and testing on a physical mobile device. Responsive/touch code and deterministic policy tests do not establish those results. Temporary Studio diagnostic scripts are excluded from the built game.

