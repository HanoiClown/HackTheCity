"""Collect only task diagnostic lines from the latest successful Studio runs."""
from pathlib import Path
import os

ROOT = Path(__file__).resolve().parents[1]
LOGS = Path(os.environ["LOCALAPPDATA"]) / "Roblox" / "logs"
cases = {
    "Actual ambience and glass viewpoints": "[HTC AMBIENCE] PASS 226",
    "Actual interface": "[HTC CLIENT EXPANSION CLI RESULT] true nil",
    "Actual two-client activities, catalogue and paid decor": "[HTC CATALOG PASS] 90",
    "Actual cosmetics and photo camera": "[HTC CLIENT VFX CLI RESULT] true nil",
    "Actual two-client city combat": "[HTC MULTI TEST] PASS 239",
}
files = sorted(LOGS.glob("*_20261016T11*Studio*.log"), reverse=True)
output = ["City expansion r2 — successful real Studio diagnostics", "UTC timestamps retained. Test instances are not in the production artifact.", ""]
for title, marker in cases.items():
    for file in files:
        lines = file.read_text(encoding="utf-8", errors="replace").splitlines()
        if any(marker in line for line in lines):
            selected = [line for line in lines if "[HTC" in line]
            assert not any("CLI RESULT] false" in line or "CLI TEST RESULT] false" in line for line in selected), file.name
            output.extend([title, "Source: " + file.name, *selected, ""])
            break
    else:
        raise RuntimeError("Missing successful diagnostic: " + title)
target = ROOT / "tests" / "evidence" / "city-expansion-runtime-final.log"
target.write_text("\n".join(output) + "\n", encoding="utf-8")
print(target)
print(len(output), "task diagnostic lines; five successful runs")
