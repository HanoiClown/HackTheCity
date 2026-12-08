# Tycoon text through glazing — 2026-10-16

## Diagnosis

The passive-income physical panel sits inside the base. Its `SurfaceGui` correctly uses `AlwaysOnTop=false`, but the intervening base wall used Roblox's refractive `Glass` material. Roblox documents that this material changes transparency rendering and hides semitransparent content behind it. The same rendering symptom has been independently reproduced for SurfaceGui text. This explains why the opaque panel carrier can remain visible while its text disappears through a window.

Sources: [Roblox BasePart material behavior](https://create.roblox.com/docs/reference/engine/classes/BasePart/Material), [normal SurfaceGui occlusion](https://create.roblox.com/docs/ui/in-experience-containers), [direct Glass/text reproduction](https://devforum.roblox.com/t/textlabel-does-not-appear-behind-glass/475305).

## Change

`src/5_TycoonEngine.lua` now constructs base windows and the owner door through `readableGlazing`. It uses tinted, translucent `SmoothPlastic` with reflectance 0.025. Colors, sizes, transparency values, placement, collision, ownership, and collision groups remain unchanged. Every floor is covered.

These explicitly authored see-through panes carry `HTCLabelTransparent=true`, allowing the separate client label visibility code to skip them when appropriate. Floors, pillars, frames, invisible safe-zone volumes, and other geometry do not receive this attribute. The collector remains unchanged because it is non-queryable decoration and its physical sign is outside the collector body.

Both physical SurfaceGuis and nearby BillboardGuis retain `AlwaysOnTop=false`. No overlays, per-screen visibility loops, new geometry, or extra lights were introduced. Solid walls/floors and back faces continue to occlude physical text using the engine's normal rendering.

## Validation

- Official Luau compilation passes for the updated tycoon source.
- `tests/studio_glass_labels.luau` inspects actual generated tycoons without changing player profiles or world objects. It checks materials, exact transparency, collision/ownership, the precise pane count, opt-in restrictions, depth-tested screens, face orientation, and bounded reading distances. Actual engine rays inspect the front and side glazing paths to the income panel and verify that a solid floor/roof still blocks an upper-level view.
- The existing `tests/tycoon_visual_contract.luau` remains applicable without changes because its normal-depth UI contract is preserved.
- Actual Studio execution passed at 09:33:39 UTC: 14 panes, 11 screens, 283 assertions, including front/side rays through glazing and solid-floor obstruction. Evidence: `tests/evidence/settings-glass-runtime.log`.
- The rendered A/B reproduction uses cloned production income panels behind identically tinted panes: corrected SmoothPlastic on the left displays the text; the original refractive Glass on the right hides it. Evidence: `tests/evidence/glass-material-ab.png`. This fixture is separate from the delivered place.
