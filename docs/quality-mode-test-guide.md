# Actual quality-mode diagnostic

`tests/studio_quality_modes.luau` is a temporary Studio server Script with an embedded client driver. It uses the shipped quality manager and actual generated world instances. It does not edit production sources, profiles, currency, saves, character positions, or the final place.

## Running

Use the root-owned `tests/prepare_cli_test.py quality_modes` generator. It must recognize `QUALITY_LOCAL_SOURCE` and create a disabled LocalScript child named `QualityDriver`. Run its generated Studio CLI task against the freshly built place. The server fixture requires one real client and a completed generated world; it does not require selecting a faction or granting progression.

Both the server chunk and the separately extracted embedded client chunk compile with the official Luau compiler.

## Verified Studio result

The final frozen client/server fixture passed all nine phases on **2026-10-16 at 06:44:28.456 UTC**: **91,138 server assertions and 214,025 client assertions**. The CLI result was `true nil`. Evidence is saved in [quality-modes-runtime-final.log](../tests/evidence/quality-modes-runtime-final.log), containing the actual timestamped CreatorOutput messages.

The tested scene had **3,856 eligible cosmetic details and 182 world lights**. Full mode near the selected real city objects hid 3,064 distant details and enabled 16 nearest lights. Lite hid all 3,856 details and enabled 6 lights. Returning to Full restored the same nearby details and returned to 3,064 hidden / 16 lights. Both intermediate fade checks passed; at the distant camera position all 3,856 details were hidden and no lights were enabled. The server-added safe/unsafe probes and their removal passed, followed by a successful final Full transition and restoration of the original preference/camera state.

Both the actual server and client reported **`Enum.LightingStyle.Realistic`** and **`PrioritizeLightingQuality=true`**. These are observed runtime values, so this run does not require a lighting-technology change in the place builder.

The final run also passed the added isolation assertions: server light, effect, and global-shadow properties stayed unchanged during the client's quality toggles. The fixture remained frozen for this run; no quality-mode assertion remains pending.

## Assertions

- The real server and client each see more than 1,000 cosmetic parts tagged with detail level 2 or 3. The production registry count must match the eligible replicated instances.
- Every tagged part initially has collisions, queries, and touch disabled. Full/Lite changes preserve collision fields, collision groups, original transparency, and per-part shadow flags. Visible structural parts retain their local visibility. Animated `StatusLight` bulbs are excluded only from the static local-transparency comparison because their separate blink animation changes that property; their physical fields remain covered.
- Lite hides every eligible tagged part. Returning to Full makes the same nearby parts visible. Camera movement exercises intermediate fades at 127.5 studs for tier 3 and 220 studs for tier 2, distant culling, and restoration when the camera returns.
- Actual enabled `Light` instances, not just telemetry, must form the nearest eligible set, capped at 16 in Full and 6 in Lite, using the production range contract of 160/75 studs plus each light's range. Equal-distance cutoff ties are permitted within 0.025 studs. Actual enabled counts must match `HTCActiveLights`.
- The real `HTCBloom`/`HTCSun` effects and `Lighting.GlobalShadows` disable in Lite and restore their original Full states. Server light, effect, and shadow states remain unchanged, establishing that the visual preference is local to the tested client.
- A server-created safe decorative probe must enter the client registry and become hidden in Lite. A deliberately mistagged collidable/queryable probe must be excluded and retain visibility. Removal must restore registry/hidden counts without a leak. Both probes are placed far above the playable scene and destroyed during cleanup.
- The original quality preference, camera mode/position/focus/subject, and resulting post-effect/shadow preference are restored after success or assertion failure. A destruction fallback restores the preference and camera if the server aborts. The server removes both probes and the temporary driver/control folder in its cleanup path.

The fixture reports nine acknowledged phases. Logs use `[HTC QUALITY] BEGIN`, `PHASE`, and `PASS`; failure includes the specific violated condition. The fixture also prints actual server/client `Lighting.LightingStyle` and `Lighting.PrioritizeLightingQuality` through guarded property reads, without changing them. Unsupported properties are reported as `unavailable`.

No production debug hook, client-trusted reward, external asset, GUI automation, or build change was added. Do not publish the diagnostic fixture or embedded driver.
