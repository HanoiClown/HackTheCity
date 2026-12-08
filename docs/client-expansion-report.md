# Client expansion and optional shop — 2026-10-16

Scope: `src/8_ClientUIAndQTE.lua` plus separate diagnostic tests. The production game still uses nine scripts. This pass did not build or publish a place, operate Studio, or modify another source owner's files.

## Playable client paths

- Six navigation routes organize the larger game: Map, Operations, Gear, Drones, Profile, Guide. Existing faction/reset, shops, capsules, worlds, rebirth, HUD and saved settings remain reachable.
- The interactive map shows streamed targets, uploads, portals, activities, local position and nearby visible rivals. Filters, zoom and follow work locally; selecting a destination sends a navigation attribute to the VFX controller rather than teleporting the player. Other players' private upload stations are excluded.
- Operations show server-owned story/choice progress and claims, cooperative lobby membership and unique roles, ready/start/interact/leave controls, objective routes, arena queue/score/leave, city events, escort participation and faction scores. Arena attack selection uses the actual opponent ID even when factions match.
- Profile includes real specialization, one-charge insurance, transaction history and owned base styles. Gear includes current effective passive-income/payback previews for base purchases; equipment affordability estimates are labeled separately.
- Drone collection is paged in groups of eight with equipped/favorite filters, level effects, material upgrade costs, guarded duplicate recycling, three saved loadouts and capsule pity. Recycling requires a second click and rejects equipped, favorite and last-copy drones.
- Saved text scale, HUD side, semantic color palettes and ambience volume use the existing revision-aware settings flow. Local attributes bridge these settings to source9. Current confirmed values remain active during pending or failed saves.
- Controller navigation uses selectable production controls, menu scrolling and gameplay contexts. Eight controller inputs map to the same Q/W/E/R/A/S/D/F server keys. QTE consumes its inputs only while active and prevents duplicate button/keyboard submission.
- The world training terminal opens local twelve-target practice with timing choices, reaction/accuracy feedback and an explicit exit. Practice never sends production QTE input or grants loot. Death, focus loss and activity transitions release the context.
- Safe-zone photo mode sets the agreed local attribute; source9 owns its camera. An independent exit overlay survives hidden HUD, with P/controller Select and button exits. Studio HUD displays the current build ID.

## Optional shop

Profile → Support + Shop renders the real catalog as Cosmetics, Boosts and Support. Owned cosmetics can be equipped or removed through server actions. Active boost remaining time uses the saved absolute deadline, including offline time.

Displayed purchase prices come from client `MarketplaceService:GetProductInfoAsync` for the current account; configured planned prices are never a fallback. Both server availability and a valid client price are required before the explicit purchase action can send `PurchaseProduct {Key}`. Unavailable, invalid, unconfigured and pending-purchase states disable buying. Cosmetic selection uses `Expansion {Op="SelectCosmetic", Category, Id}`.

Contextual offers are optional shop links, never purchase prompts. They require a recent real upload/heist/rebirth success, at least three minutes after loading, a live focused player idle in a safe zone, sufficient screen room and no QTE/menu/photo/combat/upload/hacking/activity/purchase/graphics suggestion. They are limited to two per session with an eight-minute cooldown and sixty seconds of quiet after respawn/death. Later dismisses; “No more offers this session” suppresses further offers. Owned cosmetics are excluded. Short screens omit the offer entirely.

Regional-price implementation follows [Roblox regional pricing](https://create.roblox.com/docs/production/monetization/regional-pricing) and the [MarketplaceService API](https://create.roblox.com/docs/reference/engine/classes/MarketplaceService). No purchase or Robux spend was performed by this client test pass.

## Verification

- Official Luau compiler: source8 passes, 174 KB bytecode. The standalone fixture wrapper and extracted actual-client driver also compile.
- `tests/client_settings_behavior.py`: **57 assertions pass** for authoritative revisions, acknowledgement races and measured-frame recommendations, including sustained very slow frames and transient/focus/loading cases.
- `tests/client_expansion_behavior.py`: **387 assertions pass** against extracted production helpers. Covers accessibility validation, map bounds, pagination, recycling guards, all eight controller mappings, exact live/practice remote separation, actual modal/QTE/action layout at five desktop/portrait/landscape sizes and both handednesses with text scales 0.85/1/1.3, optional-offer exclusions/caps/cooldowns, and the real explicit-purchase price/pending gate.
- `tests/run_client_expansion_cli.luau` is prepared from `tests/studio_client_expansion.luau` by `tests/prepare_client_expansion_fixture.py`. It injects temporary Studio-only scripts, requires an isolated Studio profile, exercises real controls and server state, checks controller bindings/selectability, bounded portrait/landscape geometry, practice without remote input/rewards, shop unavailable states and photo exit. It never changes the production artifact and never clicks a purchase button.

Runtime execution and screenshots belong to the root integration pass. Root reported the earlier expanded core gameplay suite passing 114 checks and geometry suite passing 173 checks. This report does not claim that the new client fixture has run until root supplies its result. Resizing the actual GUI is layout coverage, not physical phone testing; controller binding/focus checks are not a hardware gamepad test. No FPS or physical-device performance claim is made.

### Actual-client integration result

Root subsequently ran the regenerated client fixture against artifact 617938 with the photo-overlay integration fix. At **11:21:33 UTC**, the fixture reported **PASS 320** and `CLI RESULT true nil`, with zero practice remote inputs or loot. The first preflight run caught a diagnostic-only guard error: `SaveStatus` belongs to the player attribute/root server snapshot rather than `Data.Snapshot`; the guard was corrected before this successful run. No production8 change was needed. Independent server-owner review found no blocking expansion, cosmetic-selection, price-gate or practice protocol mismatch.

## Integration and cleanup

All currency, rewards, claims, equipment, activity and purchase effects remain server-owned. Map discovery is cached and streaming-aware, menu binding lists are rebuilt with their contents, UI tweens clean up, preview work is bounded, and price requests use one bounded worker with a ten-minute cache. Practice, gameplay actions, world registry, photo overlay and tracked connections are released on script destruction. A final practice timeout is checked before accessing the next target, avoiding a nil target when the final timeout closes practice.
