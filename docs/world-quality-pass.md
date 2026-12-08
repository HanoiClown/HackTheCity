# World quality pass — 2026-10-16

## Scope

Updated only `src/2_ProceduralModels.lua`, `src/3_WorldBuilder.lua`, and the dedicated geometry test `tests/studio_world_visual.luau`. World origins, model APIs, ownership attributes, gameplay quantities, and external-asset-free construction are preserved. The parent agent owns the place build, Studio, city status UI, and client presentation; the gameplay agent owns tycoon pads, labels, and lifts.

## Confirmed causes

- Every island had three structural layers ending at Y=0. The pre-change Studio CLI test recorded six coplanar earth/bedrock-to-surface pairs across all three islands.
- Full-length perpendicular road and sidewalk ribbons occupied the same planes at road junctions. The plaza also crossed those ribbons.
- The capsule plaza ended at Y=0.005, almost coincident with the island surface.
- Facade signs and city status labels shared the same visual area. Large emissive solids and strong bloom reduced shape readability.

## Implemented changes

- Rebuilt island layers as contiguous strata: grass top 0, earth top -2, bedrock top -14. Coastal rock facets stay below the walking surface.
- Replaced crossing ribbons with disjoint street segments and explicitly partitioned junction tiles. Each island has eight street junctions and a separate central pedestrian hub. Asphalt, concrete walks, curbs, plaza inlays, and services promenade have purposeful structural heights.
- Painted lane dashes, edge lines, crosswalks, and tactile corners with depth-respecting top SurfaceGuis. Markings no longer require coplanar or near-coplanar physical parts.
- Added a construction-time equal-plane overlap audit covering 500 registered ground surfaces. World readiness follows this audit; its result is exposed through `GroundSurfaceAuditPassed` and `AuditedGroundSurfaces`.
- Raised the capsule podium to a real platform and adjusted capsule, portal, and public upload placement to their supporting surfaces. Plot origins remain at Y=0.
- Added `StatusAnchor` Attachments to all 122 hackables. Shop, cafe, telecom, bank, and tower mounts sit beside the entrance at local Y=4.5, left of the facade sign. Other objects receive compact interaction-level anchors.
- Moved/resized storefront and bank signage, bounded facade reading distances, and retained physical depth occlusion. Added side windows, mullions, and sills to improve building silhouettes at street angles.
- Replaced large glowing core/crystal solids with colored solid bodies and narrow luminous edges. Softened bloom, atmospheric glare, and exposure while retaining the bright cartoony cyber palette.
- Added six transit shelters, district gardens, financial reflecting pools, quantum crystal gardens, benches, canopy solar cells, and structural skybridge supports. Existing city content is preserved.

## Verification

- Official Luau compiler: files 2 and 3 and `tests/studio_world_visual.luau` compile successfully.
- Independent numerical reconstruction: 140 / 180 / 180 structural road/walk surfaces, zero same-height overlaps.
- Before evidence: `tests/evidence/geometry-before.log` records all six structural layer pairs coplanar.
- After evidence: parent-run Studio CLI, `tests/evidence/world-visual-quality.log`, completed the actual-engine test successfully:

  `PASS 3 islands 500 surfaces 64 painted roads 6 clear plots 122 status anchors 248 physical signs 9511 parts`

The engine test checks layer planes, all tagged ground rectangle intersections, eight junctions per world, 64 painted asphalt segments, six in-bounds plots clear of roads, all 122 anchors, building anchor positions, facade sign occlusion/distance, portals/capsules, bloom settings, anchored geometry, and the static part budget. The resulting world is below the 14,000-part test ceiling.

The log also contains a Studio MaterialManager plugin profiling warning; it did not stop world construction or any test assertion.

## Integration and practical limits

City status presentation should use the new `StatusAnchor` Attachment as its Adornee. Final screen-space label management is in the parent-owned scripts 6 and 9. Tycoon duplicate pads and conveyor decks are handled in script 5 by the gameplay agent. Geometry checks establish structural correctness; final player-camera composition, moving-camera shimmer, and combined UI readability remain part of the parent's Studio visual review.
