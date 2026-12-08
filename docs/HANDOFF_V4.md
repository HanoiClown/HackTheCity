# Hack the City: Handoff Guide for Main PC & v4.0 Upgrade Roadmap

Use this document to resume work seamlessly on a new PC in Antigravity. Tell the agent:
> "Read `docs/HANDOFF_V4.md` and let's start working on Hack the City v4.0."

---

## 1. Project & Repository Identity

- **Game Name (Roblox):** `💻 Hack the City [UPDATE v3.0]`
- **GitHub Repository (Private):** `https://github.com/HanoiClown/HackTheCity` (branch: `main`)
- **License:** Proprietary All Rights Reserved (`LICENSE`, Copyright 2026 HanoiClown). Never publish source code publicly or change to a permissive license.
- **Target Roblox Experience:**
  - `UniverseId`: `10771111819`
  - `PlaceId`: `112385740887778`
  - **Genre / Subgenre:** `Simulation` -> `Tycoon` (3-month Roblox lock until `Jan 7, 2027`)
  - **Game Access:** `Public`
  - **Content Maturity Rating:** Global `Mild` (`Violence (Repeated/Mild)`), IARC ratings assigned (`ESRB E10+`, `PEGI 7`, `USK 6+`, `ACB PG`, `RARS 16+`, etc.)
  - **Store Media (Uploaded & Approved):**
    - Icon (`512x512`): `docs/media/icon_512x512.png`
    - Thumbnail (`1920x1080`): `docs/media/thumbnail_1920x1080.png`
- **Important Pending Publish Action:** As of Dec 8, 2026, Roblox Place Version History showed `Version 8 (Oct 16, 2026)` as the latest **Published** version and `Version 9 (Dec 8, 2026)` as saved/unpublished. Open `HackTheCity.rbxlx` in Roblox Studio and click `File -> Publish to Roblox` (or run `py tools/publish_roblox.py` with `ROBLOX_API_KEY` set) to make v3.0 live on servers.

---

## 2. Current Production Architecture (v3.0 Baseline)

- **BuildId:** `full-release-v3.0-20261208`
- **Place File:** `HackTheCity.rbxlx` (`776,135` bytes, `sha256: db1f3013223a115f7823fd34064708f0534513ab5445e19c2732f049356a86a0`)
- **Builder:** `py build_rbxlx.py` (verify with `py build_rbxlx.py --verify-only`)
- **Static Analysis:** `py tools/analyze_all.py` (9/9 scripts: `analyze=0 warnings=0 compile=0`)
- **Pure Test Suites:** 12/12 passing (see `tests/evidence/v3-pure-tests.log`, including `py tests/run_v3_features.py` with 14,483 assertions). No files from `tests/` are ever embedded in `HackTheCity.rbxlx`.
- **DataStore Compatibility (DO NOT RENAME):**
  - Primary DataStore: `HackTheCity_Codex_v1`
  - Legacy Migration Store (read-only fallback): `HackTheCity_Codex_PrivateTest_20261016_B`
  - Leaderboards (`OrderedDataStore`): `HackTheCity_Codex_LB_v3_<stat>`
  - Keep internal DataStore names intact so existing player saves are never lost. Do not put `_Codex` in any filenames or repo/place names.

### 9 Production Scripts (`src/`)
1. `src/1_GameConfig.lua` (`ReplicatedStorage`, ModuleScript): All configs, 3 worlds (`Downtown District`, `Cyber-Plaza Financial City`, `Quantum Citadel`), 2 factions (`Offensive Hacker`, `Defensive Hacker`), 40 tycoon buttons across 4 floors, 24 drones (6 rarities up to `Apex`), 3 capsules, 6 skills + `Stealth Chip`, Heist 2.0, daily quests, 15 achievements, vendor deals, market ticker, and monetization products.
2. `src/2_ProceduralModels.lua` (`ReplicatedStorage`, ModuleScript): 100% procedural `Part` geometry for 14 model kinds, 24 drones, vendors, upload terminals.
3. `src/3_WorldBuilder.lua` (`ServerScriptService`, Script): Builds 3 islands, 500 verified non-overlapping ground slabs, 6 plots, 122 hackables, 38 buildings, portals, capsules, `VendorW1..W3`, `PublicUpload`/`PublicUploadW3`, `Activities` (`Heist`, `Arena`, `Escort`, `TrainingTerminal`), `LeaderboardHologram`, and `ReplicatedStorage.HTCMapRegistry`.
4. `src/4_DataAndFactionManager.lua` (`ServerScriptService`, ModuleScript): Session-locked saves, v1/v2 -> v3 migration, legacy store fallback, OrderedDataStore leaderboards.
5. `src/5_TycoonEngine.lua` (`ServerScriptService`, ModuleScript): 6 plots, 4 floors, conveyors/droppers, `OverclockSwitch`, home/rapid uploads, rebirths, safe-zone protection.
6. `src/6_CityHackingAndPvP.lua` (`ServerScriptService`, ModuleScript): QTE hacking, independent W1/W2/W3 territory control (`ContestOwner_1/2/3`), PvP stun/RAM steal/bounty/streaks/killfeed, 6 cyber skills + Stealth Chip, traffic lights/cameras, Heist 2.0, Fair Arena, Escort, Black Market vendors, Live Data Exchange market, 3-for-1 Drone Fusion.
7. `src/7_GameServer.lua` (`ServerScriptService`, Script): Server bootstrap, rate-limited `HTCRemotes.Action` dispatcher, income/save loop, `MarketplaceService.ProcessReceipt`.
8. `src/8_ClientUIAndQTE.lua` (`StarterPlayerScripts`, LocalScript): HUD, Dock menus, QTE + Practice UI, 5 Hz minimap (`M` / `DPadUp`), SkillBar, Vendor modal, responsive portrait/desktop/gamepad/`TextScale = 1.3` layouts.
9. `src/9_ClientVFXAndAnimations.lua` (`StarterPlayerScripts`, LocalScript): Client beams, domes, dashes, capsules, drone orbits, rotor/orbital animations, night lighting, hitstop/camera shake (`ReducedMotion`-aware), audio.

---

## 3. Existing Monetization Inventory (`src/1_GameConfig.lua`)

Currently **12 Developer Products** (`UniverseId = 10771111819`) and **0 GamePasses**:
- **Tips (no advantage):** `Tip5` (5 R$, `3718936466`), `Tip10` (10 R$, `3718936534`), `Tip25` (25 R$, `3718936557`), `Tip49` (49 R$, `3718936566`), `Tip99` (99 R$, `3718936572`).
- **Cosmetics (permanent):** `CyanTrail` (19 R$, `3718936602`), `SunsetTrail` (29 R$, `3718936608`), `AuroraTrail` (49 R$, `3718936622`), `GoldTitle` (39 R$, `3718936679`), `NeonDecor` (49 R$, `3718936686`).
- **Short Boosts (15 min):** `UploadBoost` (19 R$, +25% upload speed, `3718936692`), `IncomeBoost` (29 R$, +25% base income, `3718936696`).

---

## 4. Planned v4.0 Upgrades (Chart-Ready Quality)

### A. 4x Visual & City Detail Overhaul
- Replace basic procedural `Part` landmarks, buildings, ATMs, terminals, vendors, server racks, weapons, and 24 drones with detailed **Blender-generated `MeshPart` + PBR `SurfaceAppearance`** (`ColorMap`, `NormalMap`, `RoughnessMap`, `MetalnessMap`) and Roblox Studio MCP `generate_mesh` / `generate_material` / `generate_texture` assets.
- Upgrade atmosphere & lighting: `Lighting.Technology = Future`, `Atmosphere`, subtle `DepthOfField`, neon reflections on wet roads, animated holographic billboards, flying background cyber traffic, street steam/particles, and ambient NPC citizens/patrol bots.
- Consider migrating place storage to **Rojo + binary `.rbxl`** once custom `MeshPart` and `Animation` assets are introduced, while keeping `src/` clean and statically checked.

### B. Smooth 3rd-Person PvP & Interaction Animations (R15)
- Author custom R15 `KeyframeSequence` / `Animation` tracks (via Blender Rig Exporter or Roblox Studio Animation Editor + MCP `generate_animation`) blended via `Animator`:
  - `Glitch-Blaster` / `EMP-Taser` combat idle, aim, recoil, sprint.
  - Holographic cyberdeck typing stance during QTE hacking.
  - Distinct casts for all 6 skills (`Packet Dash` lean + trail, `EMP Dome` ground slam, `Ghost Cloak` vanish, `DDoS Surge` palm pulse, `Firewall Aegis` brace, `Trace Ping` visor scan).
  - Hit reactions (electric stun shock, knockback stagger), parkour roll / double jump.
- Upgrade 3rd-person camera & audio: smooth over-the-shoulder PvP offset, dash FOV punch, floating damage/stolen-RAM numbers, custom mastered SFX uploaded to Roblox Audio (escalating QTE combo pitch, crisp upload payout sound, bass EMP drop).

### C. High-Converting Monetization Expansion (Roblox-Safe)
- **Permanent GamePasses:**
  1. `2x BitCash / Income` (~299 R$)
  2. `VIP Hacker` (~249-399 R$: +50% income, gold tag/aura, 25% vendor discount, bonus daily quest)
  3. `+2 Equipped Drone Slots` (~299 R$: 5 equipped drones instead of 3)
  4. `2x RAM & Turbo Upload` (~199 R$)
  5. `Auto-Base` (~149 R$: auto-collect + auto-overclock)
  6. `Cyber-Hoverboard & Fast Travel` (~149 R$)
- **High-CTR Developer Products:**
  1. One-time `Starter Pack` (49-79 R$: guaranteed Epic drone + starter BitCash + 30m 2x boost + 3 Stealth Chips)
  2. `Server-Wide Events` (`Server 2x Zero-Day Spike 10m` ~99 R$, `Server 2x Capsule Luck 15m` ~149 R$) with server-wide announcement banner
  3. Dynamic `BitCash Packs` (4 tiers scaled to player's current World/Rebirth)
  4. `RAM Rescue` (25-49 R$ prompt on stun/death with high RAM to save 100% unbanked RAM)
  5. `Hacker Pass` (free + premium seasonal reward track)
- **Compliance Rule:** Never sell randomized lootboxes/capsules directly for Robux (keeps global IARC ratings clean and avoids regional bans). Sell guaranteed drones, slots, boosts, and server events.

### D. Chart Retention & Play Together Mechanics
- 60-second guided Beam onboarding from spawn -> first ATM -> upload -> first drone.
- Playtime Reward chests (5 / 15 / 30 / 60 min) + Offline Base Income claim.
- Friend Boost (`+10% BitCash` per friend in server), Crew/Syndicate wars, Drone Trading, and periodic `Cyber-Core Raid` server boss.

---

## 5. Main PC Setup Checklist

1. **Install required tools:**
   - **Git** + **GitHub CLI (`gh`)**
   - **Roblox Studio** (signed in; enable `Assistant Settings -> Enable Studio as MCP server` -> `Quick connect -> Antigravity`)
   - **Blender 4.x** (ensure `blender` is in `PATH` so Antigravity can run `blender --background --python ...` scripts)
   - **Python 3.11+** with `Pillow` and `numpy` (`pip install pillow numpy`)
   - **FFmpeg** (for SFX processing) and optionally **Rojo** (`aftman` / `rokit`)
2. **Clone repository:**
   ```powershell
   gh auth login
   git clone https://github.com/HanoiClown/HackTheCity.git
   cd HackTheCity
   ```
3. **Verify baseline build before editing:**
   ```powershell
   py tools/analyze_all.py
   py build_rbxlx.py --verify-only
   ```
4. **Open in Antigravity** and start working on v4.0!
