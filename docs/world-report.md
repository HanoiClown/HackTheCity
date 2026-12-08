# Procedural models and world implementation

Implemented only `src/2_ProceduralModels.lua`, `src/3_WorldBuilder.lua`, and this report inside `C:/Users/Hanoi_Clown/Desktop/HackTheCity_Codex`. The other project folder was never accessed.

## Models

The library contains 28 supported construction kinds: all ten city objects, all ten tycoon machines, UploadTerminal, Capsule, Portal, Tree, Streetlight, Backpack, Gadget, and Drone. Objects use native parts, cylinders, spheres, SurfaceGui text, Glass and Neon with no uploaded assets. Major assets have multiple individual trim, fastener, keyboard, fan, blade, pane, antenna and light components; banks and server clusters exceed fifty parts.

Model origins stay at the requested CFrame while the invisible PrimaryPart sits at an accessible interaction point. PrimaryPart.PivotOffset preserves the ground origin. This is important for both prompts and the client's wearable welding. Wearable factories return unparented, unanchored, massless, noncolliding models with no touch/query participation. Backpack silhouettes acquire contacts, antennas, vault radiators and rack fans by tier. Gadgets include separate USB and quantum implant construction, scanner antenna/dish, cyberdeck keyboard, and holographic screen. Drones use scout, skull, shield, virus and orbital AI silhouettes.

The compact decorative Conveyor measures approximately 12.8 by 5.5 studs, aligned with X. The gameplay module owns its physical data lane. Named integration parts include Belt, DataOutput, UpgradeGate, UploadTerminal, RedLamp/AmberLamp/GreenLamp with LightRole, and SparkOrigin. Models.SetDisplay changes all Display labels for captured signage.

## Worlds

Three circular islands use the Config centers and sizes. They contain 122 hackable points: 38 Downtown, 42 Financial City, 42 Quantum Citadel. This includes 38 hackable buildings/towers and 84 street props. There are six inter-world portals, one capsule machine per world, 52 modeled trees, 60 modeled streetlights, roads with sidewalks and crossings, a plaza and spawn marker per world, and a real neutral SpawnLocation downtown.

Downtown has six free 90 by 90 plots at radius 290, each facing the city. Origin is at world ground Y=0; Spawn is local (0,3,-53). Plot decorations are outside the footprint and parented to the island so rebuilding the base does not remove city signs. Downtown outer roads are shortened to avoid the rotated plot footprints. No bases are prebuilt. The Financial City contains a PublicUpload model marked RapidUpload=true and UploadMultiplier=3 for the gameplay binder.

Lighting includes atmosphere, modest bloom, warm sun, increased saturation and soft shadows. Island signatures distinguish the neighborhood park, financial skyscrapers/stock ticker/skybridge, and the quantum obelisks and aerial crown. All static world parts are anchored and do not produce touch events. One loop every 2.4 seconds animates neutral traffic lamps and equipment status lights; construction launches no per-object loops.

## Verification evidence

- Official Luau 0.742 `luau-compile.exe --null` completed with exit code 0 for both files after the final edits. Models compiled to 61 KB; WorldBuilder to 32 KB.
- A Python separating-axis geometry check confirmed all six plot squares fit inside the Downtown island and do not intersect the road/sidewalk rectangles or the ten Downtown building footprints.
- Source checks found 986 model lines and 610 world lines, exceeding the requested minimum; no TODO markers were present.
- Parent's first actual Studio F5 test identified that Workspace.FallenPartsDestroyHeight cannot be assigned from a normal Script. The assignment was removed; the XML builder owns that property. The corrected world source recompiled with exit code 0. Subsequent Studio runtime/visual testing is performed by the parent against the rebuilt place.

## Assumptions and limits

World geometry is deterministic and configured for the supplied island sizes (760/780/800). Interior building rooms are represented by detailed exterior facades; hacking happens on reachable street-facing interaction anchors. The source compiler and geometric checks do not establish frame rate, mobile performance or full multiplayer behavior; actual Studio validation is required for those claims.
