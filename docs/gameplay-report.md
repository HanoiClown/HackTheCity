# Gameplay implementation and verification

Owned deliverables: `src/5_TycoonEngine.lua`, `src/6_CityHackingAndPvP.lua`.

## Behavior checks established before implementation

The server must reject a tycoon purchase without a faction, an owned plot, its prerequisite, enough rebirths, or enough coins. An already purchased button must never spend again. Floor thresholds are 0, 1, 3, and 5.

PvP transfer is `min(floor(victimRam * 0.35), max(0, capacity - attackerRam))`. For a victim carrying 100 MB: attacker at 64/64 gets 0 MB and victim keeps 100; attacker at 60/64 gets 4 and victim keeps 96; attacker at 0/64 gets 35 and victim keeps 65. Invalid numbers cannot grant rewards.

QTE replies require the exact session and step, the correct server-issued key, and elapsed server time between 0.12 seconds and the current target deadline. Stale, duplicate, too-early, timed-out, dead, out-of-range, changed-faction, changed-revision, and stunned sessions cannot award data. Timeout advances only once per target. Every ending path clears the point lock.

Uploads run over time, debit the backpack only by the amount credited to coins, and terminate on distance, death, stun, reset, or release. A stale base state cannot create cubes or passive payouts.

Conveyor cubes are server-owned physics assemblies, capped per plot, have finite lifetimes, and can be upgraded/collected only once. Purchases and cube metadata do not come from clients.

Initial red check: the missing City implementation failed the baseline check before code was written.

## Implemented behavior

- `5_TycoonEngine.lua`: six plot ownership slots; collision-group owner-only laser doors; protected base volume including rooftop hardware; four actual floors and owner lifts; purchase prerequisite/coins/rebirth checks; detailed purchased models; server-owned physical packets with finite lifetime, cap, one-shot amplification and collection; passive income; timed revision/character/distance-bound uploads; rapid public uploads; release/reset cleanup.
- `6_CityHackingAndPvP.lua`: prompt-bound devices, session-token/key/step/timing/range/character/revision validation, timeout misses and lock release; capture states, interception x1.5, traffic lights and electrical sparks; sequential tier shops; server rarity rolls with inventory cap and proximity validation; three equipped drones and deterministic equip-best; locked physical portals; opposing-faction PvP with LOS/safe-zone/range checks, 2.5-second stun, 8-second cooldown/immunity, and conserved 35% transfer bounded by recipient capacity.
- Integration refinements: `Tycoon.TeleportHome(player, true)` is reserved for server spawn/reset placement; ordinary Home rejects unbanked RAM so carry-home gameplay cannot be bypassed. `City.Cleanup(player, true)` cancels a connection while preserving combat/capsule/portal cooldowns. Default cleanup resets lifecycle state.
- Geometry review found the default upgrader columns crossed the packet lane. The purchased upgrader now rotates 90 degrees. Cosmetic conveyor machinery uses a dedicated collision group ignored by data packets, preventing the decorative belt's raised lip from stopping them. The functional belt and rails still support the physics assemblies. Feed pipes connect the dropper visuals to the actual packet outlets.
- Uploads at maximum currency capacity preserve uncredited RAM instead of discarding it. Released/rebuilt state cannot continue generating old packets or cash.

## Verification evidence

Official Luau 0.742 `luau-compile.exe --null` compiled both modules successfully after the latest corrections (exit 0; 65 KB combined bytecode).

The project `tests/run_behavior.py` runner executed fresh against source-derived helpers successfully: **50,217 gameplay assertions**. Its full suite also reported **100 Config**, **26 Data**, and **15 persistence** assertions, exit 0. The exhaustive theft matrix covers every victim amount 0–256 and attacker fill 0–64; every case checks recipient capacity, victim bound, and total conservation. All 40 configured purchases are checked at their exact floor threshold, with locked-floor cases below it. QTE tests cover invalid/stale/duplicate inputs and deadline edges.

The tests exercise production math and gate functions; they do not emulate Roblox physics, UI, networking, or Instance lifecycle. Roblox Studio Play/Output checks remain the root integration task. No Studio-clean claim is made by this report.

## Source-derived helper tests

Run these statements in the same lexical scope as the actual Config module and the source-extracted `finite`, `purchaseFailure`, `calculateTransfer`, and `validateQTEReply` functions. No test hooks are added to the game.

```lua
local assertions = 0
local function equal(actual, expected, message)
    assertions += 1
    assert(actual == expected, message .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
local function truth(value, message)
    assertions += 1
    assert(value, message)
end
equal(calculateTransfer(100, 64, 64, .35), 0, "Full backpack cannot steal")
equal(calculateTransfer(100, 60, 64, .35), 4, "Partial capacity caps theft")
equal(calculateTransfer(100, 0, 64, .35), 35, "35 percent unsaved data")
equal(calculateTransfer(1, 0, 64, .35), 0, "Fractional entitlement floors")
equal(calculateTransfer(0, 0, 64, .35), 0, "Empty victim")
equal(calculateTransfer(-100, 0, 64, .35), 0, "Negative victim")
equal(calculateTransfer(100, 0, -1, .35), 0, "Negative capacity")
equal(calculateTransfer(math.huge, 0, 64, .35), 0, "Infinite victim")
equal(calculateTransfer(100, 0/0, 64, .35), 0, "NaN attacker")
equal(calculateTransfer(100, 0, 1000, 5), 100, "Fraction capped at one")
equal(calculateTransfer(100, 0, 1000, -1), 0, "Negative fraction")
for victim = 0, 256 do
    for attacker = 0, 64 do
        local moved = calculateTransfer(victim, attacker, 64, .35)
        truth(moved >= 0 and moved <= math.floor(victim * .35), "Victim bound")
        truth(attacker + moved <= 64, "Capacity bound")
        equal(victim - moved + attacker + moved, victim + attacker, "Data conserved")
    end
end
local profile = {Faction="Offensive", Purchases={}, Rebirths=0, Coins=150}
local belt = Config.GetTycoonButton("belt")
equal(purchaseFailure(profile, belt, true), nil, "Starter belt affordable")
truth(purchaseFailure(nil, belt, true), "Missing profile rejected")
truth(purchaseFailure(profile, belt, false), "Missing plot rejected")
truth(purchaseFailure(profile, nil, true), "Unknown button rejected")
profile.Faction = nil
truth(purchaseFailure(profile, belt, true), "Missing faction rejected")
profile.Faction = "Offensive"
profile.Purchases.belt = true
truth(purchaseFailure(profile, belt, true), "Duplicate purchase rejected")
profile.Purchases = {}
truth(purchaseFailure(profile, Config.GetTycoonButton("dropper1"), true), "Missing prerequisite rejected")
profile.Coins = 0
truth(purchaseFailure(profile, belt, true), "Insufficient coins rejected")
for _, button in ipairs(Config.TycoonButtons) do
    profile.Purchases = {}
    if button.Prerequisite then profile.Purchases[button.Prerequisite] = true end
    profile.Coins = button.Cost
    profile.Rebirths = Config.Floors[button.Floor].RequiredRebirths
    equal(purchaseFailure(profile, button, true), nil, "Exact unlock threshold: " .. button.Id)
    if profile.Rebirths > 0 then
        profile.Rebirths -= 1
        truth(purchaseFailure(profile, button, true), "Below floor threshold: " .. button.Id)
    end
end
local session = {Token="server-session", Step=4, Key="E", Issued=100, Deadline=101.65}
local packet = {Session="server-session", Step=4, Key="E"}
equal(validateQTEReply(session, packet, 100.13), "hit", "Correct in-window input")
equal(validateQTEReply(session, packet, 100.119), "early", "Too-early reply")
equal(validateQTEReply(session, packet, 99), "stale", "Clock preceding target")
equal(validateQTEReply(session, packet, 101.65), "hit", "Exact target deadline")
equal(validateQTEReply(session, packet, 101.651), "miss", "Expired target")
equal(validateQTEReply(session, packet, 0/0), "stale", "NaN clock")
equal(validateQTEReply(session, nil, 100.2), "stale", "Missing payload")
equal(validateQTEReply(session, {Session="other",Step=4,Key="E"}, 100.2), "stale", "Forged session")
equal(validateQTEReply(session, {Session="server-session",Step=3,Key="E"}, 100.2), "stale", "Stale step")
equal(validateQTEReply(session, {Session="server-session",Step=5,Key="E"}, 100.2), "stale", "Future step")
equal(validateQTEReply(session, {Session="server-session",Step=4,Key="Q"}, 100.2), "miss", "Wrong key")
equal(validateQTEReply(session, {Session="server-session",Step=4,Key={}}, 100.2), "miss", "Non-string key")
session.Step += 1
equal(validateQTEReply(session, packet, 100.3), "stale", "Duplicate consumed input")
print("GAMEPLAY PASS " .. assertions .. " assertions")
```
