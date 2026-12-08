"""Publish HackTheCity_Codex.rbxlx to Roblox via Open Cloud Places API.

Usage:
  py tools/publish_roblox.py --dry-run
  $env:ROBLOX_API_KEY = "<key>"; py tools/publish_roblox.py --place-id 112385740887778
"""

import argparse
import hashlib
import json
import os
import subprocess
import sys
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_UNIVERSE_ID = 10771111819
DEFAULT_PLACE_ID = 112385740887778
PLACE_PATH = ROOT / "HackTheCity_Codex.rbxlx"
MANIFEST_PATH = ROOT / "build_manifest.json"


def verify_place(place_path: Path) -> dict:
    proc = subprocess.run(
        [sys.executable, str(ROOT / "build_codex_rbxlx.py"), "--verify-only"],
        cwd=str(ROOT),
        capture_output=True,
        text=True,
    )
    if proc.returncode != 0:
        raise RuntimeError(f"Place verification failed:\n{proc.stdout}\n{proc.stderr}")
    data = place_path.read_bytes()
    sha256 = hashlib.sha256(data).hexdigest()
    manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    if manifest.get("sha256") != sha256:
        raise RuntimeError(
            f"Manifest SHA mismatch: manifest={manifest.get('sha256')} actual={sha256}"
        )
    sources = manifest.get("sources", [])
    if len(sources) != 9:
        raise RuntimeError(f"Expected 9 production scripts, found {len(sources)}")
    return {
        "bytes": len(data),
        "sha256": sha256,
        "build_id": manifest.get("build_id", "unknown"),
        "scripts": len(sources),
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Publish HackTheCity_Codex.rbxlx to Roblox Open Cloud")
    parser.add_argument("--universe-id", type=int, default=int(os.environ.get("ROBLOX_UNIVERSE_ID", DEFAULT_UNIVERSE_ID)))
    parser.add_argument("--place-id", type=int, default=int(os.environ.get("ROBLOX_PLACE_ID", DEFAULT_PLACE_ID)))
    parser.add_argument("--version-type", choices=["Published", "Saved"], default="Published")
    parser.add_argument("--place-file", type=Path, default=PLACE_PATH)
    parser.add_argument("--dry-run", action="store_true", help="Verify place and print target endpoint without uploading")
    args = parser.parse_args()

    info = verify_place(args.place_file)
    url = (
        f"https://apis.roblox.com/universes/v1/{args.universe_id}/places/{args.place_id}"
        f"/versions?versionType={args.version_type}"
    )

    if args.dry_run:
        print(json.dumps({
            "mode": "dry-run",
            "endpoint": url,
            "place_file": str(args.place_file),
            "verified": info,
            "api_key_present": bool(os.environ.get("ROBLOX_API_KEY")),
        }, indent=2))
        return 0

    api_key = os.environ.get("ROBLOX_API_KEY", "").strip()
    if not api_key:
        print(
            "ROBLOX_API_KEY is not set. Set ROBLOX_API_KEY in the environment or publish "
            "HackTheCity_Codex.rbxlx via Roblox Studio (File -> Publish to Roblox As...).",
            file=sys.stderr,
        )
        return 2

    payload = args.place_file.read_bytes()
    req = urllib.request.Request(
        url,
        data=payload,
        method="POST",
        headers={
            "x-api-key": api_key,
            "Content-Type": "application/xml",
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=120) as resp:
            body = resp.read().decode("utf-8", errors="replace")
            print(json.dumps({
                "status": resp.status,
                "endpoint": url,
                "verified": info,
                "response": json.loads(body) if body.strip().startswith("{") else body,
            }, indent=2))
            return 0
    except urllib.error.HTTPError as exc:
        detail = exc.read().decode("utf-8", errors="replace")
        print(f"Open Cloud HTTP {exc.code}: {detail}", file=sys.stderr)
        return 1
    except urllib.error.URLError as exc:
        print(f"Open Cloud network error: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
