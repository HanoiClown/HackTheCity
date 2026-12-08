# Independent quality-pass review

Reviewed the current changes in sources 1, 2, 3, 5, 6, 8 and 9 against `backups/before-quality-pass-20261016/src`. This was a read-only source review; only this report was written. No Studio automation, production edits or artifact rebuilds were performed.

## Findings

No confirmed new runtime exception, progression regression, geometry blocker or control-restoration defect was found in the reviewed diff. Previously fixed issues are not repeated here.

## Checks

- **World geometry:** roads are partitioned into segments and intersections; road paint uses SurfaceGui elements instead of competing thin parts. Central promenade, plaza, island layers and plot walkway heights are separated. New shelter/garden geometry does not introduce an apparent overlap with the road grid. The embedded ground audit checks equal-height rectangles; it is not a universal audit of every model surface.
- **Models and status labels:** `StatusAnchor` is an Attachment on each hackable's primary part, with coordinates converted into that part's object space before model placement. City status labels use that Attachment, and their new card children match the names used by `refreshPoint`.
- **Tycoon:** moved purchase pads occupy the available-choice bay rather than machinery positions. Current prerequisite chains keep the ordinary active set small. Lift destinations cover all unlocked floors and the roof without indexing a nonexistent fifth Config floor. Upload screen access matches the model's Display child. Setting the collector nonqueryable/nontouchable does not disable collection: payouts use the existing packet-position test, not a Touched event.
- **Label manager:** registration/removal uses a dense array plus index map; cleanup restores original Enabled values and ProximityPromptService settings. Stud-sized tycoon billboards are projected through camera-space edge points; pixel-sized city cards contribute their offset dimensions. Screen bounds, overlap rejection, category limits and stable tie-breaking are present. Menu/QTE attributes suppress prompts and managed labels.
- **QTE:** Config and client accept exactly Q, W, E, R, A, S, D, F. Disabling PlayerModule controls clears pre-existing movement, and the action binding captures these keys during the challenge. End, death, CharacterRemoving, timeout and script destruction all release the binding/control lock. A late PlayerModule initialization respects an existing lock. Target packets require an active matching session; repeated steps and the last closed session are rejected. Initial text focus is released before input starts.
- **UI:** force-closing a menu clears its public open attribute and prevents a delayed close from hiding a later menu. Inventory signatures now include equipped UIDs, so the equipped filter refreshes after changes. Capsule availability respects current world, cash, rebirths and capacity. Short-screen HUD and dock sizing avoid the previous fixed desktop dock width.
- **Visual preferences:** preferences are client-session attributes shared by the UI and VFX scripts. Lite reduces model creation cadence, visible preview count, transient caps and effect density. Reduced Motion removes major preview/drone/particle/ring movement and screen flashes while preserving QTE timing. Existing brief effects can finish after changing preferences; that is not a gameplay mutation.

## Boundaries and targeted runtime follow-up

- **Resolved — city-card visibility:** the earlier `AlwaysOnTop=false` discussion is superseded by the final implementation. Source 6 uses `AlwaysOnTop=true` and includes object name/state in the native prompt. Source 9 suppresses the duplicate city card while that prompt is shown; each nearby onscreen city-card candidate raycasts from camera to anchor and rejects any hit before selection. Whole cards are therefore suppressed behind occluders rather than drawing through walls. This is a bounded visibility pass, not a full-workspace raycast every frame.
- Very small windows with both width below 620 and available height below 440 use six narrow dock buttons in one row. Standard iPhone XR landscape and portrait were subsequently checked by the coordinating agent as recorded below; arbitrary narrow, short editor windows and physical-device performance remain outside that coverage.
- The QTE key/control logic is consistent statically. Actual key delivery, held-W release, death during a challenge and restored movement should be established by the parent's keyboard fixture. A server-side fixture that sets faction without closing the client faction menu will leave ProximityPromptService intentionally disabled; that setup does not reproduce ordinary faction-button flow.
- Parent-reported world engine check at the initial review passed: 3 islands, 500 audited ground surfaces, 64 painted roads, 6 clear plots, 122 status anchors, 248 signs and 9,511 parts. This reviewer did not independently rerun that Studio check. These counts and the initial keyboard-fixture work describe that review stage, not a fresh measurement of the final build.

No additional source fix is requested on the basis of this static review.

## Final coordinating-agent QA — 16 October 2026

The final read-only review found no blocking issue. Actual desktop interaction covered Guide/Settings Full ↔ Lite, Gear tabs and scrolling, Home, and Equip Best changing a collection of three drones from two active to three. Full/Low cafe views and the lift panel were captured for visual inspection.

The latest-source mobile run covered iPhone XR landscape and portrait in Studio. Portrait was enabled only for the test using `PlayerGui.ScreenOrientation = Portrait`. A real stepped VirtualInput gesture moved `MenuContent.CanvasPosition.Y` from **0 to 191.208 at 07:05:17.392 UTC**. In portrait Settings, Low Detail Mode switched OFF → ON with the correct button text and status badge. Physical-phone behavior and FPS were not measured.

| Evidence | Screenshots |
| --- | --- |
| World detail comparison | [Full cafe](../tests/evidence/quality-full-cafe.png), [Low cafe](../tests/evidence/quality-low-cafe.png) |
| Desktop settings and menus | [Low Detail ON](../tests/evidence/quality-settings-low-on.png), [Gear scroll](../tests/evidence/quality-gear-scroll.png), [drone inventory](../tests/evidence/quality-drone-inventory.png), [lift panel](../tests/evidence/quality-lift-panel.png) |
| Mobile layout and scrolling | [landscape](../tests/evidence/quality-mobile-landscape.png), [scroll result](../tests/evidence/quality-mobile-scroll.png), [portrait Gear](../tests/evidence/quality-mobile-portrait-gear.png), [portrait](../tests/evidence/quality-mobile-portrait.png), [portrait Low Detail ON](../tests/evidence/quality-mobile-settings-low.png) |

This final update records the coordinating agent's runtime results and verified evidence files. It changes documentation only; it does not publish, rebuild the artifact or modify production sources.
