"""Run production City combat functions against deterministic Roblox boundaries.

No production source is changed. A transient combined script is created inside
this project's tests folder, executed by the bundled Luau runtime, then removed.
"""
from pathlib import Path
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def extract(source: str, name: str, local: bool = True) -> str:
    prefix = "local function " if local else "function "
    pattern = rf"(?ms)^{re.escape(prefix + name)}\(.*?^end\s*$"
    match = re.search(pattern, source)
    if not match:
        raise AssertionError(f"Production function not found: {name}")
    return match.group(0)


def main() -> int:
    city = (ROOT / "src/6_CityHackingAndPvP.lua").read_text(encoding="utf-8-sig")
    data = (ROOT / "src/4_DataAndFactionManager.lua").read_text(encoding="utf-8-sig")
    config = (ROOT / "src/1_GameConfig.lua").read_text(encoding="utf-8-sig")
    test = (ROOT / "tests/combat_behavior.luau").read_text(encoding="utf-8-sig")
    prelude, assertions = test.split("-- INSERT_PRODUCTION_SOURCE_HERE", 1)
    pieces = [prelude, "local Config=(function()\n" + config + "\nend)()"]
    for name in ("finite", "clock", "notify", "liveCharacter", "canAct", "finishSession",
                 "calculateTransfer", "restoreStun", "stunPlayer", "stepStuns"):
        pieces.append(extract(city, name))
    for name in ("Data.AddRam", "Data.RemoveRam"):
        pieces.append(extract(data, name, local=False))
    pieces.append(extract(city, "City.Attack", local=False))
    # The original 22 scenarios exercise hit-resolution policy. Telegraph timing
    # is tested separately below, using the same unwrapped production entrypoint.
    pieces.append("local function resolveAttack(player,target) return City.Attack(player,target,true) end")
    pieces.append(assertions.replace("City.Attack(", "resolveAttack("))
    pieces.append((ROOT / "tests/combat_expansion_behavior.luau").read_text(encoding="utf-8"))
    script = "\n\n".join(pieces)
    with tempfile.NamedTemporaryFile(mode="w", suffix=".luau", prefix="combat_run_",
                                     dir=ROOT / "tests", encoding="utf-8", delete=False) as handle:
        handle.write(script)
        path = Path(handle.name)
    try:
        result = subprocess.run([str(ROOT / "tools/luau/luau.exe"), str(path)],
                                capture_output=True, text=True, timeout=30)
        print(result.stdout, end="")
        print(result.stderr, end="", file=sys.stderr)
        return result.returncode
    finally:
        path.unlink(missing_ok=True)


if __name__ == "__main__":
    raise SystemExit(main())
