# Independent audit of the 32 approved features

Reviewed the actual nine source files and the builder on 2026-10-16, rather than treating plan checkboxes or menu labels as implementation. This is source coverage, not a claim that every feature passed rendered, multiplayer, hardware or live-service validation. Sources are being integrated by the root agent; pending findings below must be reconciled against its final release report.

The work keeps nine production scripts. New diagnostic scripts are separate files under tests and must not be published. The actual `.rbxlx` reload, source/hash equality and release ID remain integration responsibilities.

| # | Approved feature | Actual implementation and boundary |
|---|---|---|
| 1 | Interactive map | `Client.MapEntries/UpdateMap/Pages.Map` in8 show player, public point state, owned/public uploads, portals, capsules, activities and nearby visible rivals. Filters, zoom, follow, selection and route attributes are real. It deliberately lists loaded destinations; it is not a global unstreamed point catalog. Source9 routes by pathfinding when a bounded path is available, otherwise shows direction. |
| 2 | Cooperative heist | City6 implements 2–4 unique-role lobby, ready/start, streaming travel, Vault/Extract progression, range/cadence checks, whole-crew contribution/extraction, timeout, reward and departure cleanup. World3 supplies an authored archive with Entry/Vault/Extract; Client8 provides controls and live status. This is a two-stage terminal operation, not an enemy-wave mission. |
| 3 | Specialization | Config1 exposes Production/Hacking/Support after rebirth1. Shared effective-stat helpers apply 20% income, 20% data or 25% upload bonuses; Support adds heist time. City arena uses separate equal-speed/weapon rules. UI exposes actual multipliers. |
| 4 | Fair arena | City6 has queue/leave, two-player pairing, fixed speed/range/cooldown, score/time win conditions, cover checks, dodge and boundary return. World3 supplies symmetric cover and two clear spawns. Ordinary RAM transfer is excluded. The integration owner subsequently verified the two-client expansion fixture; see the dated evidence addendum below. |
| 5 | Duplicate salvage and upgrades | City6 validates owned UID, duplicate count, equipped/favorite protection, material yield and material-priced levels. Config1 incorporates levels into equipped drone bonuses. Client8 has confirmation and collection controls. |
| 6 | Story contracts | Config1 has five authored objectives: hacks, upload, purchases, heist and escort. Real domain events update City6 progress; transactional claims advance the saved sequence once. Client8 displays objective/progress/reward. |
| 7 | Choice contracts | Hack and Upload routes have equal reward, separate targets, explicit progress reset on route switch, transactional claim and saved cycle. This is repeatable choice between two objectives. |
| 8 | City events | Blackout, NetworkRecovery, FirewallSiege and SignalRush rotate on server clocks. Contributions use real relevant device hacks or upload amounts, scale targets by player count and pay contributors once. Client8 displays live progress/time; source9 reacts visually. |
| 9 | Courier escort | City6 spawns a server-owned courier, requires joined allied proximity to advance, stalls for rivals, intercepts after a sustained interval and validates contributors for reward. World3 supplies clear start/end road markers; UI tracks the courier. Cargo art is a simple bounded glowing block. |
| 10 | Faction contest | City6 divides hack contribution totals by distinct contributors and publishes owner state. UI shows normalized scores. The current contest is server-wide, with the same owner applied to all three districts; it is not three independent territorial contests. |
| 11 | Attack telegraph and dodge | Real server attack delay rechecks distance/cover and character state; dodge has a .65-second window and6-second cooldown. Client8 binds keyboard/touch/controller; source9 renders warning/dodge effects. Arena has its own equal-rules resolution. |
| 12 | RAM insurance | One currency-priced charge reduces actual RAM transfer risk by25%, is consumed only when data is at risk and never creates data. Arena scoring bypasses insurance. UI accurately excludes death/leave protection. |
| 13 | Capsule pity | Capsule cost/inventory/equip/pity update in one transaction. Fifteenth unsuccessful rarity attempt guarantees Epic+, and a natural Mythic is not downgraded. Client8 shows remaining guarantee attempts and base odds. |
| 14 | Drone favorites | Persistent UID favorites have client toggles and server salvage protection. Normalization discards unknown references. |
| 15 | Three loadouts | Three saved validated equipped-UID lists; server save/equip, normalization and salvage cleanup; UI shows each crew. |
| 16 | Economy/loss history | Data4 bounds history at40 entries and aggregates matching events over30 seconds; Tycoon5 batches income events. Client8 presents history and timestamps. Spend/Loss sign defect was found by this audit and corrected in4; missing exact-cost base purchase events were added in5 with a duplicate-purchase regression test. This is an event ledger, not a separate completed-outing summary screen. |
| 17 | Equipment payoff preview | Tycoon5 computes actual effective passive increment/current income/payback; conveyor estimates are labelled and infrastructure has no fabricated payback. Server7 exposes all previews; Client8 renders them. Production specialization is included. |
| 18 | Base decoration | Config catalog, persisted owned/selected slots, guarded transaction and appearance-only rendering in5. Three themes, fixed signs, lounge/archive furniture and two trophies; factories in2. Paid NeonDecor is an additional entitlement-gated30-part cosmetic, not a requirement to access the base system. |
| 19 | Faction district accents | Six authored banners in3 listen to actual ContestOwner attributes and update words/colors. They share the server-wide contest result described in10. |
| 20 | Day/night | Source9 derives synchronized20-minute clock progression and bounded ambient/brightness changes from server time. Existing physical city lighting remains budgeted by quality/distance. Actual night readability needs rendered evidence. |
| 21 | Weather | Source9 cycles rain, atmosphere density/haze, floor-clipped streaks and wet pavement. Full budget72 streaks/10 puddles; Lite removes both, Reduced Motion removes streaks. Initial floor probes and retry for late-streamed pavement were corrected during review. |
| 22 | Pedestrians | Local procedural citizens use continuous promenade motion and react to weather/events. Full8, Lite/Reduced2; no physics/query/touch. They are ambient actors, not NPC conversation/quest agents. |
| 23 | Decorative traffic | Local cars follow the street loop and respond to real TrafficLight State. Full4, Lite/Reduced1; non-physical. This does not simulate collision-based traffic or carry players. |
| 24 | Safe photo mode | Client8 hides the HUD and exposes exit controls; source9 provides bounded free camera, keyboard/touch/sticks, focus/FOV handling and safe-zone/activity/death/focus cleanup. Camera.Focus and controller-disconnect resets were added after review. Actual devices still need validation. |
| 25 | Saved text scale/layout | Data4 validates and persists text scale .85–1.3 and HUDSide; Client8 updates text, menu rows and layout. High-scale portrait clipping needs screenshot checks. |
| 26 | Color accessibility | Three UI palette alternatives plus text/symbol states are implemented in8 and saved in4. Root also added source9 refreshEffectPalette and a change listener after this audit identified the missing VFX bridge. Actual color tokens now follow the saved palette. |
| 27 | Controller support | Client8 maps menu selection/actions and all eight QTE keys; photo mode accepts sticks and controller exit. Actual controller focus/selection and disconnect behavior require hardware or engine input tests. |
| 28 | Left-handed mobile | Saved HUDSide moves Home/Upload/Attack/Dodge controls while retaining standard movement controls. The integration owner subsequently verified bounded desktop, portrait and landscape layout in Studio; a physical phone was not exercised. |
| 29 | Practice QTE | Authored TrainingTerminal/PracticePrompt in3 opens local12-target practice in8 with keyboard/gamepad/tap, reaction result and cancel. Start validates distance; no reward request or server loot is generated. |
| 30 | Streaming | Builder enables StreamingEnabled, minimum128/target320. Interactive factories, plots, tycoons and activities are Atomic; no whole-world persistent model. City/Home request streaming and revalidate lifecycle. Stable upload/return coordinates keep full-RAM bearing when target models unload. Registries remove streamed-out instances. |
| 31 | Effect pooling | Source9 reuses up to128 transient Parts, bounds simultaneous effects/parts and cleans on script/owner exit. Atmosphere actors have separate explicit budgets. No delayed Tween targets pooled world parts; Tween use remains the HUD flash. |
| 32 | Spatial ambience | Source9 creates local weather/vehicle/server sounds with category-specific levels, playback rates, rolloff and bounded server-vent voices; global saved ambient-volume control. It uses bundled Roblox sounds, not uploaded audio assets. Actual client log confirms all7 observed sounds IsLoaded=true with nonzero TimeLength. |

## Findings handled during this review

- Full-RAM navigation disappeared when Atomic targets unloaded. Stable server attributes and client fallback targets were added, including late attribute-change refresh.
- Skipping path waypoints could draw routes through walls. Root removed decimation; routes exceeding the bounded node count fall back to direction.
- Photo camera rendering focus and controller disconnect state received cleanup fixes.
- Initial rain clipping, late-streamed puddle projection and pedestrian weather-transition jumps were corrected by root.
- Forced cleanup Home could overwrite an activity started during its streaming yield. Source5 now validates both activity mode and epoch, including a City→Arena→City cycle.
- Signed Spend/Loss history was corrected by the data owner; exact-cost base purchase Spend logging was added in5, while existing City gear spend logging was preserved.

## Evidence and remaining release gates

Source2/3/5 and the activity/glass/ambience/paid-decor diagnostics compile with the official Luau compiler. `tests/run_world_expansion.py` passed79 assertions against extracted shipped helpers, including actual income/payback, exact-cost base purchase events, paid cosmetic entitlement, transactional decor behavior and streaming lifecycle races. These tests do not emulate rendering or network physics.

`tests/run_visual_expansion_cli.luau` embeds the actual current glass and ambience probes. It accepts only session-only Studio profiles, prepares a real base, waits for Atomic replication, tests actual Sound loading, then exposes nine glass scenes for600 seconds. The fixture supplies Full/Lite, one/two panes, front/oblique, opaque wall, backface and floor cases; cleanup restores camera/preferences/session profile. The integration owner executed it in Studio; this audit agent did not operate Studio.

## Verified integration addendum — 2026-10-16

The integration owner reported these completed runs in the actual Roblox Studio engine. These are runtime results, separate from the source-coverage assessment above:

| Check | Verified result | Scope |
|---|---:|---|
| Activity/world geometry | 173 assertions | Actual generated world, activity stations and geometry contracts. |
| Expansion multiplayer | 114 assertions | Two actual Studio clients exercising the expansion server fixture. |
| Client expansion UI | 320 assertions | Real controls and transactions, desktop/portrait/landscape bounds, practice QTE, photo exit and controller binding contract. No physical controller was used. |
| Atmosphere/quality/audio | 226 assertions | Actual client quality budgets and loaded sounds; all7 observed bundled sounds loaded with nonzero duration. |

The audit independently inspected these four saved images of the real production Income and Upload panels:

- `tests/evidence/glass-actual-full-one-pane.png`: both text panels readable through one pane in Full.
- `tests/evidence/glass-actual-full-two-pane-oblique.png`: both readable through two panes at an oblique angle in Full.
- `tests/evidence/glass-actual-lite-two-pane-oblique.png`: both readable through two panes at an oblique angle in Lite.
- `tests/evidence/glass-opaque-wall-control.png`: the opaque control wall hides both panels normally.

The saved `tests/evidence/visual-expansion-cli.log` independently records seven production sounds loaded (two server vents, four motors, rainfall), Full131 ambient parts and Lite31. Its captured output ends during the Reduced-motion line; the complete226-assertion result above comes from the integration owner's runtime confirmation, not an invented completion line in that truncated log. The screenshots establish the listed views, not every possible camera angle. A rendered screenshot alone does not prove reward or persistence correctness, and pure logic tests alone do not prove rendering correctness.

Final VFX runtime verification, the final rebuilt artifact SHA-256/source equality, and publication of this current release remain pending the integration owner's final report. The private cloud place must still be treated as the previous release until the new publication and its BuildId are verified. Earlier real cloud rejoin evidence (`tests/evidence/cloud-after-rejoin.png`) and preference rejoin evidence (`settings-cloud-before-exit.png`, `settings-cloud-after-rejoin-on.png`, `settings-cloud-after-rejoin-mixed.png`, all under `tests/evidence`) remain valid for that prior release; they do not verify cloud persistence or publication of the new32-feature release.

There is no claim of testing a physical phone or gamepad, sustained production load, deliberately impaired network conditions, or every rendered day/night/weather view. New settings and progression persistence still need current-release cloud evidence. Controller support has a tested binding contract and Studio input coverage, not hardware certification.

## Monetization review boundary

Monetization is additional to the32 approved items. Config defines12 developer products with baseline prices of5–99 Robux, tied to private test Universe10771111819: five support products, three trails, GoldTitle, NeonDecor, UploadBoost and IncomeBoost. The UI obtains current Roblox metadata and the platform confirmation supplies the final price; configuration values are not a claim that every live account sees an identical price. Prompts require an explicit purchase action and server eligibility; cards or metadata requests do not open a purchase prompt.

Independent shop review is recorded in `docs/shop-independent-review.md`: actual extracted server dispatch passed65 assertions; the whole Data receipt suite was independently rerun and passed104 after the paid boost headroom defect was fixed. The checks cover delayed receipts, prompt identity, cancellation, persistence/retry and unknown datastore commit outcomes with controlled service boundaries. Paid NeonDecor is an appearance-only30-part entitlement with no income or collision advantage. Studio-staged ownership is not a paid transaction.

No real paid purchase, Robux debit or end-to-end live billing transport was tested. Catalogue configuration, scripted delivery tests and prior private publication must not be described as proof that the current release has completed an actual paid purchase. Use `py tests/run_world_expansion.py`, `py tests/run_shop_dispatch.py` and `py tests/run_receipts.py` to repeat the pure logic checks on Windows; use the separate Studio fixtures for engine behavior.

## Final integration result — 2026-10-16

Root confirmed the frozen r2 artifact: 9 production scripts, 617941 bytes, SHA-256 `305e30ff1aa213a2c41bb3632389633d6178f5d66fb8f33a366b4f8a8376dd0c`. The final real-client VFX test passed 223 assertions, including actual movement, owned cosmetic selection, all saved palettes, late navigation, bounded pooling and keyboard/button/unsafe photo exits. The final ordinary two-client city combat regression passed 239 assertions; arena/heist remained PASS114. Actual Marketplace metadata matched all12 configured prices (PASS90), and paid decor passed132 checks using isolated temporary Studio ownership, with no purchase.

Final runtime evidence is `tests/evidence/city-expansion-runtime-final.log`. New cloud publication did not complete: native Computer Use stopped because it could not verify the Windows browser URL, and the documented SavePlaceAsync call from Studio Edit mode returned a server-script-only error. The clean private release copy remains available for normal Studio publication; previous cloud/rejoin evidence must not be presented as a current-release cloud test. Physical devices and an actual paid transaction remain untested. See `city-expansion-release-report.txt` for the complete release status.