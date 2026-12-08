# Client implementation report

## Delivered

- `8_ClientUIAndQTE.lua`: 658 nonblank lines. Complete responsive HUD; cash, rebirths, world, RAM, base income and upload rate; visible Home/Upload/Attack; Internet/Gadget/Backpack sequential shops; drone collection, equip toggles and Equip Best; capsule prices and rarity probabilities; world requirements; rebirth policy and confirmation; initial faction choice and typed `RESET` destructive faction switch. No external assets.
- `9_ClientVFXAndAnimations.lua`: 756 nonblank lines. Attribute-driven wearable updates for every player; locally welded backpack, gadget and faction-specific 20+ part weapon; R6/R15 Motor6D typing, firing and kneeling poses; 40+ part holographic keyboard; segmented lightning Beams, capture data cubes, capsule reveals, stun stars, sinusoidal drone following and full-RAM navigation to owned upload terminal.

## Verified

- Runtime follow-up: current-world travel now shows disabled `CURRENT WORLD`. World/base `StatusLight` bulbs are cached through descendant add/remove events and blink locally within 180 studs. A 0.18-second Heartbeat cadence checks at most 192 cached bulbs per pass; there is one initial city scan and no per-frame workspace scan. Original color/transparency stay unchanged, the original local modifier is restored on distance/removal/shutdown, and character/effect bulbs are excluded by the city ancestry check.

- Independent-review follow-up: rotated the backpack weld 180 degrees around Y so its local negative-Z display faces outward. The Backpack shop now states: "Death, resetting, or leaving loses unbanked RAM. Upload first."

- Official `tools/luau/luau-compile.exe --null src/8_ClientUIAndQTE.lua src/9_ClientVFXAndAnimations.lua` exits 0: both sources compile to 84 KB bytecode collectively.
- Checked remote names, argument shapes, config entries, factories and replicated attributes against producer sources 1, 2, 4, 5 and 7.
- Gameplay implementer confirms every QTE retry/timeout increments Step. Client consumes one submission per Session/Step; stale targets are ignored; server controls expiration, score and rewards. ContextActionService owns the eight QTE keys, including numeric keys, with the Roblox backpack hotbar disabled to prevent competing input.
- Reset input survives routine economy state updates. UI request paths use pcall and per-action busy state. Initial state retrieval has bounded retries; subsequent HUD changes use server State events, with no frame polling.
- Mobile menus size to the viewport and scroll; dock changes to two rows on narrow displays. Active QTE hides competing HUD/actions and uses its own safe central target region. No UI scale reduction makes touch controls tiny.
- VFX parts are local, noncolliding, nonqueryable and massless. Wearable parts weld to the character, drone parts remain anchored. Character removal disconnects attribute handlers and destroys owned effects. Original Motor6D C0/Transform are restored. Cosmetic visibility work is throttled and distant drones stop pivot updates.

## Runtime integration checks for root

- Studio runtime was not exercised by this subagent; root owns opening the assembled place and inspecting Output/screenshots.
- Exercise initial selection, gear purchase, a city QTE, full RAM/home/upload, capsule reveal/equip, and both faction weapons in a two-player city session.
- Inspect portrait and landscape layouts with Studio device emulation. Check long item names and scrolling after increasing rebirths/drone count.
- Inspect R6 and R15 hand alignment against the generated Models factories. These cosmetic offsets are authored from the contract's origin-aligned factories and may need a small visual adjustment after runtime inspection.
- Navigation chooses the owned plot's recursively named UploadTerminal (a visible terminal model part or the accessible terminal pad, both valid targets).

## Scope

Only the two assigned client source files and this report were written. No other project directory was touched. The supplied specification fixes the dark navy/cyan/lime cartoon UI direction, so no design approval gate was introduced.


