# Client animation and VFX polish

Edited only `src/9_ClientVFXAndAnimations.lua` and this report for the polish task. Existing VFX packets and all server-side gameplay remain unchanged.

## Visible changes

- R6/R15 additive Motor6D poses ease into hacking, firing and stun. R15 elbows, wrists and waist participate. Idle breathing and restrained velocity-based lean complement the avatar's normal animation without moving its root or camera.
- Hacking workbench eases in/out and follows the player smoothly. Individual keys depress, code updates at a controlled cadence, a scanline crosses the screen, signal bars respond, and a narrow curved beam links to the active city point.
- Combat uses a short raised-weapon/recoil/recovery envelope. A bright narrow core, soft surrounding beam and moving electrical branches connect the moving hand to the victim. Impact pixels and a restrained ground ring reinforce the hit. Stun uses orbiting stars and an actual segmented ring.
- Capture packets follow curved paths into the player's moving backpack, rather than flying toward an outdated position. Packet arrival pulses the pack; physical RAM lights and its display show fill percentage and FULL/UPLOAD state.
- Capsule rolls now show anticipation, accelerating orbit facets, opening, rarity-colored burst, drone scale-in/turntable, rarity/name, and a soft fade. New rolls replace an earlier reveal for that player. The effect originates next to the matching capsule when available.
- Drones follow a critically damped position spring, bank with movement, rotate native rotor accents and leave short ion trails while moving. Teleports snap the formation into a reasonable position rather than dragging pets across the map.
- Full-RAM navigation preserves its attachments while the target is unchanged, uses a narrow layered beam with traveling packets, and shows walking distance. In Downtown it points to the owner's upload terminal; in other worlds it points to that world's return portal to Downtown. World changes refresh the route. This preserves the Home restriction while carrying RAM. First-person gear hiding and base-rebuild attachment cleanup are retained.

## Performance and cleanup

All transient visual sequences use one RenderStepped scheduler: maximum 36 timelines and 240 transient parts, including temporary reveal model parts. Effects cull beyond 230 studs; character effects cull beyond 220, with distant character updates limited to 30 Hz. Drone trails stop outside 120 studs. Cached world status lights use an amortized 192-light budget every 0.18 seconds and gentle dimming.

Death, respawn, removal, script destruction and target removal clean up models, links, lights and external attachments. Temporary particles no longer create delayed tasks per particle. Source and destination attachments used by attacks have explicit ownership cleanup. The navigation target is referenced but never destroyed by cleanup. Cosmetic parts remain massless, noncolliding and nonqueryable. There are no external assets, camera shakes, gameplay reward writes or root CFrame writes.

## Validation

- Official Luau 0.742 compiler: `luau-compile.exe --null src/9_ClientVFXAndAnimations.lua` exited 0 after the final edits; bytecode size 59 KB.
- Numeric check confirmed the drone spring agrees at 30/60/144 FPS to within 1e-9 for a stationary target and approaches without overshoot.
- Static checks confirmed all seven existing VFX message types, explicit effect caps, no root/camera CFrame assignments, and no TODO markers.
- Reviewed the supplied Studio screenshot for the existing bright cyber/cartoon direction. The parent owns rebuilt-place Studio playback and visual verification; source compilation alone does not validate Roblox runtime behavior or measured frame rate.
