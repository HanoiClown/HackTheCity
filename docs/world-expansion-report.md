# City/base expansion

Product files: 2_ProceduralModels.lua, 3_WorldBuilder.lua, 5_TycoonEngine.lua.

## Added world content

Activities live in `workspace.HackTheCity.Activities`, with WorldId=1 and explicit ActivityId attributes. Complete activity and interactive models use Atomic streaming; there is no persistent whole-world model.

- Arena: symmetric cover, spawn markings, bounded deck/walls, flag posts and rules. SpawnA=(665,3,180), SpawnB=(735,3,180), Bounds center=(700,12,180), size=(120,24,90).
- Heist: archive building with server rows, vault lock, cargo cases, roof structure and three physical consoles. Entry=(1170,3,-180), Vault=(1225,3,-130), Extract=(1170,3,-125). Console approach is four studs toward local negative Z.
- Operations hub: furnished information canopy at the downtown network promenade.
- TrainingTerminal: physical practice console and local PracticePrompt. It grants no rewards itself; client training owns the QTE.
- EscortStart=(-112,2,-155), EscortEnd=(112,2,-155), with roadside departure/arrival signs. Server escort owns the moving cargo.
- Six district banners reflect ContestOwner1/2/3 attributes and display faction text as well as color.

The arena and archive are on separate offshore platforms, clear of existing islands and all six plots. Existing 500-surface road partition is unchanged.

## Base behavior

`Tycoon.ApplyDecor(player,{Id})` buys/selects only configured owned decorations through Data.Transact. It validates current session, owned-base presence, activity mode, wallet and rebirth gate. Owned items can be selected again without another charge. Applying decor rebuilds only the decor collection and recolors authored base surfaces; production and packets remain intact. Fixed sign styles, three themes, lounge/archive furniture, and rookie/veteran trophies use procedural geometry and no freeform text.

`Tycoon.GetPurchasePreview(player,id)` and `GetPurchasePreviews(player)` expose Cost, current Income, effective Increment, PaybackSeconds, Mode, and Owned. Passive previews use the same effective multiplier as payouts, including specialization. Dropper/upgrader previews are explicitly conveyor estimates; infrastructure has no invented payback.

Arena/Heist and unknown activity modes deny purchase, decor, uploads, lifts and voluntary Home. Passive production/packets pause during restricted modes. Forced spawn/cleanup Home and lifecycle rebuild/release remain usable. Home requests streaming and rechecks character/session/mode/RAM/combat after the yield. Both voluntary and forced returns also recheck HTCActivityEpoch, so an activity entered and exited during streaming cannot receive a stale teleport. Purchase/Upload/Income events report accepted progress; income is grouped into bounded intervals and flushed on departure.

Player HTCUploadPosition and workspace HTCWorldReturnPosition1/2/3 retain exact navigation coordinates when distant Atomic models stream out. Upload position is refreshed by every base build and cleared on release. World 1 uses the downtown spawn; worlds 2/3 use their actual return portal interaction points.

The corrected non-refractive base glazing remains intact. SurfaceGui and BillboardGui normal depth behavior is preserved.

## Validation and fixtures

- Official Luau compiler passed all three product files.
- `tests/run_world_expansion.py`: 79 production-helper assertions passed, covering exact income/payback, specialization, conveyor estimates, malformed decor, wallet/ownership, repeat selection, rebirth gate, base presence, restricted-mode guards, paid cosmetic entitlement, exact-cost purchase events and stream-yield lifecycle races.
- `tests/studio_activity_geometry.luau`: actual-engine contract test for anchors, supporting decks, streaming modes and preserved road audit; parent executes in Studio.
- `tests/glass_base_regression_client.luau`: uses the actual current base IncomePanel and UploadScreen. Nine selectable client scenes cover frontal/oblique, one/two source-derived panes, Full/Lite, opaque wall, back faces and floor occlusion. It fails immediately if the live base still has old Glass. Invoke `workspace.HTCGlassRegression.Show:Invoke(1..9)` in Client context; Cleanup event restores camera, HUD and quality. Only the extra diagnostic pane/control wall are temporary clones; production screens remain in place.
- `tests/studio_ambience_probe_client.luau`: observes production Rainfall/ElectricMotor/ServerVentilation IsLoaded and TimeLength without preloading, then verifies Full/Lite/Reduced-motion actor and part budgets, non-physical cosmetics and the 128-item pool cap. Preferences are restored after success or failure. Parent executes this actual-client test.

Actual rendered and multiplayer results are recorded by the integrating parent agent; compile/pure tests alone do not establish those results.

## Optional paid cosmetic

NeonDecor checks both authoritative ownership and selected Decor before rendering. Its30 shadowless, non-physical parts comprise two rear hologram plinths and edge inlays, with6 detail-level2 and24 detail-level3 parts. There are no added lights/emitters or gameplay multipliers. An ASCII HTCDecorCosmetic attribute listener refreshes only appearance and disconnects on plot release. `tests/studio_paid_decor.luau` validates live selection/unequip, atomic geometry, exact budget and unchanged production in a session-only Studio profile, then restores original cosmetics. It does not invoke a purchase or mint a real receipt.
