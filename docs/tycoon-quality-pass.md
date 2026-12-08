# Tycoon visual quality pass

Scope: `src/5_TycoonEngine.lua`. No economy configuration, save format, purchase prerequisites, floor unlock thresholds, conveyor payouts, upload rates, collision-group rules, or server authorization checks changed.

## Findings and changes

- The upload model's circular pad and the separate interaction pad both had a top surface at local Y=1.5. Their footprints overlapped. The direct `Plot.UploadTerminal` remains at the same position for navigation and range checks, but is now an invisible, noncolliding, nonqueryable anchor. The model supplies the only visible platform. Its existing screen shows empty, ready, uploading, and cash-cap states.
- Permanent signs previously used fixed 140–270 pixel Billboards visible at 115 studs. Lift title, locked-floor requirement, owner/entry label, and floor label could occupy the same screen area. Lift, floor, entry, total income, and collector signage now use physical SurfaceGuis. Each lift has one dashboard showing its current floor and either the actual next destination or exact rebirth progress. The redundant floating next-floor sign was removed.
- Up and ground-return controls remain available on the same accessible levels. Their controls sit below the dashboard, and tycoon prompts use `OneGlobally` exclusivity with a downward UI offset so only the nearest prompt competes for attention.
- Purchase choices now occupy a clear front-left construction bay, away from the central entrance and purchased machinery. Labels include the actual upgrade, full price, and either `READY TO BUILD` or the remaining amount. The prompt, indicator strip, and text update together as the balance changes. Existing purchase success/error notifications remain.
- Purchase and per-machine income Billboards use stud-based dimensions, text-size caps, 42/30-stud ranges, and the three managed-label attributes consumed by the client clutter manager. Attributes are assigned before parenting. They respect world depth instead of drawing through geometry.
- The functional conveyor remains the sole visible transport deck. The short model's duplicate belt, slats, and rollers are hidden; its housing/rails/sign detail remains. New belt markings have a 0.12-stud support clearance and cannot affect physics or ray tests. Upgrader orientation and machinery/data collision separation remain intact.
- The safe-zone marker volume is invisible, removing a second translucent box over every glass wall. Small perimeter beacons and the physical entry sign convey the zone. The actual safe-zone bounds and owner-only laser-door collision stay intact. Door visuals, lift/purchase platforms, roof rails, and interior lighting use smaller accent areas and softer illumination.
- Floor trim, entrance mat, lift edging, and belt markings have explicit separation from their support surfaces. Decorative parts cannot collide, touch, or intercept raycasts.

## Verification completed

- Official Luau compiler: `src/5_TycoonEngine.lua` and `tests/tycoon_visual_contract.luau` compile successfully.
- Existing source-derived regression suite: configuration **110**, data **26**, persistence **15**, and gameplay **50,217** assertions pass.
- New source-derived presentation checks: **966 assertions pass**, including all accessible lift states at 0–20 rebirths, exact purchase affordability boundaries for all 40 upgrades, terminal states, and all **59 legal purchase subsets** across the four floor graphs. Every reachable purchase state fits the two-slot clear bay.
- The helper tests execute the actual `liftPresentation`, `purchasePresentation`, and `terminalPresentation` bodies extracted from file 5 with the actual configuration; they do not maintain copied production helpers.

## Studio geometry verification

`tests/tycoon_visual_contract.luau` is also a temporary normal Studio server Script. Run it during Play after one player has selected a faction. No LocalScript or production hook is needed. With no arguments it rebuilds empty and fully purchased bases at rebirth counts 0, 1, 3, and 5, checks actual generated instances and clearances, then restores the original session profile fields and rebuilds the original base even if an assertion fails.

The Studio branch checks one physical dashboard per lift, the correct number of active up controls, the invisible navigation anchor, unchanged owner door collision and safe volume, managed nearby labels, prompt exclusivity, purchase-bay clearance, separated trim, and the sole visible conveyor deck. It logs `[HTC TYCOON VISUAL] STUDIO PASS ...` on success. Do not package or publish the diagnostic Script.

Studio execution and camera-based inspection of this pass remain for the root agent; this report does not claim those have run. The existing multiplayer evidence predates this visual pass. No unresolved logic failure was observed in the completed compiler or source-derived checks.
