"""Run Luau static analysis and bytecode compilation on all nine production scripts."""
from __future__ import annotations

from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "src"
ANALYZE = ROOT / "tools" / "luau" / "luau-analyze.exe"
COMPILE = ROOT / "tools" / "luau" / "luau-compile.exe"
SCRIPTS = [
    "1_GameConfig.lua",
    "2_ProceduralModels.lua",
    "3_WorldBuilder.lua",
    "4_DataAndFactionManager.lua",
    "5_TycoonEngine.lua",
    "6_CityHackingAndPvP.lua",
    "7_GameServer.lua",
    "8_ClientUIAndQTE.lua",
    "9_ClientVFXAndAnimations.lua",
]


def main() -> int:
    failed = False
    for name in SCRIPTS:
        path = SRC / name
        if not path.exists():
            print(f"FAIL {name}: missing")
            failed = True
            continue
        an = subprocess.run(
            [str(ANALYZE), name],
            cwd=str(SRC),
            capture_output=True,
            text=True,
        )
        lines = [
            line for line in (an.stdout + "\n" + an.stderr).splitlines()
            if line.strip() and "SameLineStatement" not in line
        ]
        cp = subprocess.run(
            [str(COMPILE), "--null", str(path)],
            capture_output=True,
            text=True,
        )
        cp_err = (cp.stdout + "\n" + cp.stderr).strip()
        ok = an.returncode == 0 and len(lines) == 0 and cp.returncode == 0
        status = "OK" if ok else "FAIL"
        print(f"{status} {name}: analyze={an.returncode} warnings={len(lines)} compile={cp.returncode}")
        for line in lines:
            print(f"  [analyze] {line}")
        if cp.returncode != 0 and cp_err:
            print(f"  [compile] {cp_err}")
        if not ok:
            failed = True
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
