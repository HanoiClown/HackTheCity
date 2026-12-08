# Paid cosmetics, navigation and photo runtime fixture

Prepared 2026-10-16. This pass reads source9 and adds separate tests only. Production source8 remains frozen; no purchase, receipt processing, publishing or native UI automation is performed.

## Fixture

`tests/prepare_client_vfx_fixture.py` compiles and packages `tests/studio_client_vfx.luau` into `tests/run_client_vfx_cli.luau`. Root runs the latter through Studio CLI. Driver, server and wrapper compile successfully.

The server requires `SaveStatus == "Studio session only"` on the actual player. It stages four cosmetic ownership flags in that temporary profile, then the client uses normal production selection and settings remotes. The fixture restores its staged settings and ownership and asserts that no receipt was created.

Runtime checks cover:

- Trail/title creation from real server selection attributes, attachment to the avatar, replacement without duplicate attachments, removal and re-equipping.
- Actual keyboard movement above the trail threshold, Full display, Lite suppression and Reduced Motion suppression.
- All three accessibility palette changes, exact navigation beam colors, preservation of owned cosmetic selections and error observation when the engine permits ScriptContext access.
- Late custom navigation target and label. The local portal folder is temporarily streamed out and restored to exercise a late world-return fallback attribute with full RAM.
- Two server-driven cosmetic burst cycles, live 240-part/36-timeline bounds, expiry and reuse of a pool capped at 128. No gameplay reward event is invoked.
- Actual Scriptable photo camera, virtual keyboard camera movement, P exit, real persistent exit button, FOV/subject/Custom camera restoration, context release, HUD restoration and automatic exit/refusal outside safety.

## Confirmed runtime result

Root's final actual-client Studio run reported **PASS 223** at **2026-10-16 11:34:07.485 UTC**, in `20261016T113341Z_Studio` log evidence. Cosmetic selection, quality suppression, palettes, late navigation, pooling and photo checks above passed. The stress run reached the production limits of **240 live parts / 36 timelines**, with the recycled pool capped at **128**. Later sampling, including 16 pooled parts during the second cycle, remained within that cap.

Photo exit restored the stored FOV exactly at the engine value **63.000003815**, and `exactSubject=true` confirmed the same current character Humanoid object. The fixture's numeric tolerance is 0.001; object identity remains strict. No purchase or receipt was created, and the staged profile was restored.

Three diagnostic-only corrections preceded this result: wait for the current visible/enabled close button after startup; sample trail state after render updates and sustained horizontal movement instead of immediately after input/falling velocity; compare FOV with float tolerance while retaining exact subject comparison. Phase and state logs expose future failures, and the profile backup now deep-copies the actual profile including receipts. These corrections changed only the test fixture; they required no production source changes.

## Read-only findings

One concrete integration defect was reported and fixed by the source9 owner: both client scripts named their photo ScreenGui `HTCPhotoControls`; source9's bottom movement row also overlapped source8's higher-layer persistent exit in portrait. Source9 now uses `HTCPhotoCameraControls`, places movement controls above the exit and wraps the compact instruction label. Source8 remains the owner of its independent persistent exit.

No further blocking defect was found in the reviewed paid-cosmetic, palette or photo paths. Cosmetic rebuilds destroy old folders and attachments; record removal disconnects selection listeners. Palette changes rebuild navigation and refresh existing semantic wearables without replacing paid ownership. Camera exit restores Custom mode, current humanoid, FOV, mouse behavior and movement controls; the active photo input context is unbound. Window focus loss calls this exit, and controller disconnection resets analog movement/look vectors.

The public [VirtualInput API](https://create.roblox.com/docs/reference/engine/classes/VirtualInput) exposes keyboard, mouse and pointer injection. It does not expose window-focus or controller-disconnection lifecycle injection. Those callbacks were reviewed from source; this fixture does not claim actual hardware-disconnect or focus-loss coverage. No physical phone, hardware gamepad or FPS measurement is claimed.
