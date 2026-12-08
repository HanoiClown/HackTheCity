# Client quality pass — 16 October 2026

Scope: `src/8_ClientUIAndQTE.lua` only, plus this report. The world, VFX script, place artifact and Studio are owned by the coordinating agent. No external assets or additional gameplay scripts were introduced.

## Player-facing improvements

- Added an actionable HUD objective with progress. It prioritizes active uploads, carried/full RAM, an affordable rebirth, then the next eligible base purchase. It explains the next physical action and opens the City guide when tapped. Progress uses server snapshots; there is no state polling.
- Home now clearly requires empty RAM. Its disabled label says `CARRY RAM HOME`; Upload shows `UPLOADING...` during an active transfer. Safe-zone combat is identified on the Attack button and explains the restriction when pressed.
- Each equipment shop starts with the equipped tier, the next tier, a direct stat comparison and the amount still needed. Locked tiers retain sequential purchase requirements. Existing 3D previews, tier indicators and equipped highlights remain.
- Drone inventory now offers All Drones / Active Crew filters and Power / Rarity sorting. Power uses the same sum of income, data and speed bonuses as the server's Equip Best score. Empty filtered results explain how to activate a crew. Equipped UID changes rebuild the filtered view while preserving scroll position.
- Capsule cards explain the physical pad requirement and show useful disabled reasons for rebirth locks, another world, insufficient funds and a full collection. The exact server-defined rarity odds remain visible.
- World menus explain portal proximity, empty-RAM Home travel and combat/hacking restrictions. The current world remains disabled. Locked worlds state the required rebirth count.
- Rebirth shows the next permanent income multiplier and any floors/worlds unlocked by that specific rebirth. The reset/retention policy remains explicit. Faction switching starts with the player's current identity and keeps the separate destructive typed `RESET` confirmation.
- Added a City guide with separate How to Play and Settings tabs. The guide describes building, hacking, uploads, upgrades, rebirths and PvP rules, using Config values where relevant.
- Settings are explicitly session-only: Reduced Motion removes menu scale/position movement and preview orbit while preserving brief state fades and functional QTE timing; Full/Lite detail changes visible preview budget and update rate. The matching world/VFX preferences are exposed through the agreed attributes below.
- Short-height layouts collapse the HUD objective and use a single-row menu dock. Gear comparison and Guide objective blocks allow multiline text. Menus preserve their footer, scrolling, touch targets and responsive tab widths.

## QTE and lifecycle

- Keyboard input is exactly `Q/W/E/R/A/S/D/F`, matching the updated Config. Numeric hotkeys and their translation table were removed. Keyboard hints show the allowed rows and the required key; mobile keeps the large tap target.
- ContextActionService binds these keys only while a valid QTE is active. Built-in PlayerModule controls are disabled once per challenge to clear movement held before entry, then restored on server End, death, character removal, script destruction or the local maximum-session watchdog.
- Keypresses still send only `{Session, Step, Key}`. Timing, misses, progress and rewards remain server-owned. Targets arriving without an active Start, stale steps, closed sessions, invalid keys and targets received while dead are ignored.
- Menu visibility attributes are set when opening and closing, and forced false on death, character removal and destruction. Existing completed/cancelled Tween cleanup remains intact; no Tween-to-target retention was reintroduced.
- Preview factories remain lazy, bounded and isolated in WorldModels. Offscreen models are destroyed. Full permits up to 10 visible previews with at most 2 creations per update; Lite permits 6 and at most 1, at half the update rate.

## Agreed local attributes

| Attribute | Values | Ownership |
| --- | --- | --- |
| `HTCMenuOpen` | boolean | UI writes; VFX consumes to suppress clutter |
| `HTCQTEActive` | boolean | UI writes during active QTE |
| `HTCVisualQuality` | `Full` / `Lite` | UI initializes only if absent; Settings changes it |
| `HTCReducedMotion` | boolean | UI initializes only if absent; Settings changes it |

## Verification

- Official `tools/luau/luau-compile.exe --null src/8_ClientUIAndQTE.lua` passed after all edits and formatting: 1 KLOC, 85 KB bytecode; 1,239 source lines.
- Exact eight-key client declaration matches Config; no `Enum.KeyCode.One/Two/Three/Four` entries remain.
- Numerical target/ring/timer layout check passed 45 combinations across available GUI sizes 320×568, 375×728, 568×300, 844×346 and 1280×680. Checked all 0.18 / 0.5 / 0.82 horizontal and vertical positions against status overlap and viewport padding.
- Verified nine `.lua` source files remain in `src`.
- Reviewed source lifecycle for repeated Target packets, stale steps/sessions, End, death, character removal, delayed PlayerModule initialization, local timeout, forced menu closure and destruction.
- At implementation time, reviewed existing desktop/mobile screenshots as visual context without operating Studio. The coordinating agent's subsequent desktop/mobile visual QA is recorded below.

Remaining integration assumption: Roblox's default `PlayerModule:GetControls()` is present. It is loaded with bounded waits and protected require; if unavailable, the temporary ContextActionService bindings still provide keyboard capture. No RemoteEvent or RemoteFunction contract was expanded.

## Low Detail Mode follow-up

The Settings tab now leads with a larger `LOW DETAIL MODE` card and an explicit ON/OFF control. Its status badge identifies `FULL DETAIL ACTIVE` or `LOW DETAIL ACTIVE`; selected state also changes its accent and button color. The description names distant/tiny scenery, shadows, local lights, decorative effects and the smaller 3D preview budget. Gameplay/rewards are explicitly unaffected, and the Settings header states that preferences apply to the current session only.

Reduced Motion remains a separate card in the same Settings tab, with a matching status badge. No extra menu, continuous decorative animation or unmeasured FPS claim was introduced. The local attribute contract remains `HTCVisualQuality = "Full" / "Lite"`; the coordinating agent implements its world geometry/light/shadow effects in file 9.

Verification after the follow-up: official Luau compilation passed (85 KB bytecode, 1,248 source lines). Static checks confirmed both active-state labels, explicit ON/OFF wording, removal of the ambiguous `VISUAL DETAIL` label and preservation of the Full/Lite toggle contract. Only source 8 and this report changed; no Studio control or artifact build was performed.

## Final integrated visual QA

The coordinating agent tested the latest sources in Studio on 16 October 2026. Desktop checks covered Guide/Settings Full ↔ Lite, Gear tabs and scrolling, Home, and the drone inventory with three owned drones: Equip Best changed two active drones to three. Evidence includes [Low Detail enabled](../tests/evidence/quality-settings-low-on.png), [Gear scrolling](../tests/evidence/quality-gear-scroll.png) and [drone inventory](../tests/evidence/quality-drone-inventory.png).

iPhone XR simulation covered landscape and portrait; portrait used a temporary `PlayerGui.ScreenOrientation = Portrait` override. A stepped VirtualInput gesture scrolled the real `MenuContent` from Y=0 to Y=191.208 at **07:05:17.392 UTC**. Portrait Settings successfully switched Low Detail Mode OFF → ON and updated its button and badge. See [landscape](../tests/evidence/quality-mobile-landscape.png), [scroll result](../tests/evidence/quality-mobile-scroll.png), [portrait Gear](../tests/evidence/quality-mobile-portrait-gear.png) and [portrait Low Detail enabled](../tests/evidence/quality-mobile-settings-low.png).

The final read-only review reported no blocking findings. This is Studio/emulator evidence; no physical phone or measured FPS result is claimed. The complete screenshot index and resolved city-card visibility finding are in [quality-review.md](quality-review.md). This final documentation update changed no source, place artifact or published experience.
