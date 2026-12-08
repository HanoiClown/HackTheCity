# Client menu polish

## Scope and visual direction

Refined `src/8_ClientUIAndQTE.lua` only. Preserved the established navy, cyan, lime, gold and faction-color identity and every remote contract. The existing desktop and iPhone XR screenshots were inspected before editing. Their main weakness was flat, text-only menus rather than unreadable controls, so the refinement retains large touch targets and adds real product visuals and state clarity.

## Implemented

- Procedural `ViewportFrame` previews show the actual model factories: every equipment tier, owned drone, capsule pod, world portal and faction server rack. No uploaded imagery, meshes, fonts, or sounds.
- Gear displays current equipment, the primary upgrade stat, tier progression, cost, sequential locks, affordability and equipped outlines.
- Drone inventory shows rarity color, actual 3D companions, separate cash/data/speed bonuses, combined crew multipliers, active collection state, full-crew controls, and a useful empty state linking to capsules.
- Capsules show real pods and labeled rarity probability bars, including zero-probability entries. World travel shows actual portals, data multipliers and explicit current/locked states.
- Rebirth adds a live savings meter and unlocked-floor progression. Faction selection adds a server showcase; destructive switching retains the complete warning and typed RESET, with a summary of the affected progress.
- Headers, category tabs, persistent banked-cash/capacity footer and drawn chip details create a coherent terminal interface. Disabled text remains fully opaque for readability. Info text now has a dark backing against bright world geometry.
- Short modal opening and closing transitions animate scale, group opacity and backdrop together. Button hover, press and keyboard-focus feedback use one shared helper. Reopening cancels pending closes safely.
- Notifications slide and fade as bounded groups with status labels and a dismissal-time indicator. HUD cash and RAM numbers interpolate between authoritative snapshots.
- QTE adds a solid target backing, animated target arrival, numeric time remaining, percentage connection text and server-confirmed success/miss pulses. Input still sends only one packet per server Session/Step and never invents progression or rewards.

## Performance and lifecycle

- Model previews are lazy: at most two new models are built per 0.05-second preview update and at most ten visible previews are active. Offscreen previews are destroyed; closed menus stop updating. Inventory rows can exist without constructing hundreds of models.
- Preview cameras move at 20 Hz only while a menu is visible. No per-frame state polling or workspace scans were introduced.
- Scene models are anchored, noncolliding, nonqueryable, and isolated in ViewportFrame WorldModels. They cannot affect the live world.
- Global UI, remote, viewport and character connections are tracked and disconnected at script destruction. Old humanoid death handlers are disconnected on respawn. Preview models and interrupted tweens are cleaned up.
- Narrow displays keep all three gear tabs visible. Short landscape windows suppress secondary header text to preserve scrollable content. Modal size uses the available GUI height after safe insets.

## Validation and handoff

Independent-review fixes: shared tweens now disconnect lifecycle listeners, remove their matching registry entry, and destroy themselves on completion, cancellation, or target destruction. QTE placement now derives center bounds from both the 118-pixel target and its timer label. In a 300-pixel-tall available GUI the compact status panel leaves the full target and timer within the viewport, including the server's Y=0.82 extreme.

`tools/luau/luau-compile.exe --null src/8_ClientUIAndQTE.lua` exits 0, producing 68 KB bytecode. Contracts, closure ownership, preview bounds, typed-reset persistence, and pending-close interruption were reviewed in source. No web detector was run because the target is native Roblox UI, not HTML/CSS.

Root owns the Studio runtime and final screenshots. Verify initial faction selection; all three gear tabs; inventory empty and populated states; capsule/world/rebirth/reset screens; QTE hit/miss; and portrait/landscape scrolling. Especially inspect ViewportFrame framing on the largest backpack and tower tiers and the 320–375-pixel menu width. This report does not claim final screenshots were inspected after the changes.

