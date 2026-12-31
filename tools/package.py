#!/usr/bin/env python3
"""
Build the flashable KernelSU module ZIP for Marble Thermal Tuner (LineageOS).

Steps:
  1. Regenerate encrypted profiles with tools/gen_profiles.py
  2. Package only runtime files into dist/Marble-Thermal-Tuner-LOS-<version>.zip

Usage: python tools/package.py
"""
from __future__ import annotations

import hashlib
import subprocess
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

RUNTIME_FILES = [
    "module.prop",
    "common.sh",
    "customize.sh",
    "apply.sh",
    "status.sh",
    "post-fs-data.sh",
    "service.sh",
    "hotinstall.sh",
    "uninstall.sh",
    "META-INF/com/google/android/update-binary",
    "META-INF/com/google/android/updater-script",
    "webroot/index.html",
]

EXEC_FILES = {
    "common.sh",
    "customize.sh",
    "apply.sh",
    "status.sh",
    "post-fs-data.sh",
    "service.sh",
    "hotinstall.sh",
    "uninstall.sh",
    "META-INF/com/google/android/update-binary",
}


def read_prop(name: str) -> str:
    for line in (ROOT / "module.prop").read_text(encoding="utf-8").splitlines():
        if line.startswith(name + "="):
            return line.split("=", 1)[1].strip()
    return ""


def main() -> int:
    gen = ROOT / "tools" / "gen_profiles.py"
    result = subprocess.run([sys.executable, str(gen)], cwd=str(ROOT))
    if result.returncode != 0:
        return result.returncode

    profiles = ROOT / "profiles"
    profile_files = sorted(p for p in profiles.rglob("*") if p.is_file())
    if not profile_files:
        sys.exit("ERROR: profiles/ is empty after generation")

    for rel in RUNTIME_FILES:
        if not (ROOT / rel).is_file():
            sys.exit(f"ERROR: missing runtime file {rel}")

    version = read_prop("version") or "v1.0"
    dist = ROOT / "dist"
    dist.mkdir(exist_ok=True)
    out = dist / f"Marble-Thermal-Tuner-LOS-{version}.zip"
    if out.exists():
        out.unlink()

    entries: list[tuple[Path, str]] = []
    for rel in RUNTIME_FILES:
        entries.append((ROOT / rel, rel))
    for p in profile_files:
        entries.append((p, p.relative_to(ROOT).as_posix()))

    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
        for path, arcname in entries:
            info = zipfile.ZipInfo(arcname, date_time=(2026, 1, 1, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            mode = 0o100755 if arcname in EXEC_FILES else 0o100644
            info.external_attr = (mode & 0xFFFF) << 16
            zf.writestr(info, path.read_bytes())

    digest = hashlib.sha256(out.read_bytes()).hexdigest()
    print(f"Built {out.relative_to(ROOT)} ({out.stat().st_size / 1024:.0f} KiB)")
    print(f"SHA256 {digest}")
    print(f"Entries {len(entries)} (runtime {len(RUNTIME_FILES)}, profiles {len(profile_files)})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
