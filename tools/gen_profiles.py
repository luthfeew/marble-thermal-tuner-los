#!/usr/bin/env python3
"""
Generate encrypted mi_thermald override profiles for Marble Thermal Tuner (LineageOS).

The templates in tools/templates/ are plaintext thermal configs (decrypted from the
balanced / performance / unleashed presets of luthfeew/marble-thermal-tuner).
For each temperature T the temperature thresholds (trig/clr) of the throttle-related
blocks are shifted by (T - BASE[mode]) degrees, then re-encrypted with Xiaomi's
AES-128-CBC scheme (key = IV = "thermalopenssl.h", PKCS#7 padding).

Output: profiles/<mode>/t<T>/thermal-*.conf and profiles/bypass/thermal-*.conf

Requires: pip install pycryptodome
"""
from __future__ import annotations

import re
import shutil
import sys
from pathlib import Path

try:
    from Crypto.Cipher import AES
except ImportError:
    sys.exit(
        "ERROR: PyCryptodome is required to build profiles.\n"
        "Install it with:  python -m pip install pycryptodome"
    )

ROOT = Path(__file__).resolve().parent.parent
TEMPLATES = ROOT / "tools" / "templates"
OUT = ROOT / "profiles"

KEY = b"thermalopenssl.h"  # 16 bytes, key = IV (hardcoded in mi_thermald)
TEMP_MIN = 38
TEMP_MAX = 55
BASE = {"balanced": 46, "performance": 49}

MANAGED_FILES = [
    "thermal-mgame.conf",
    "thermal-hp-mgame.conf",
    "thermal-tgame.conf",
    "thermal-cgame.conf",
    "thermal-per-cgame.conf",
    "thermal-yuanshen.conf",
    "thermal-per-normal.conf",
]

# Only these blocks carry temperature-based throttling limits. Battery charging
# protection (MONITOR-BAT), brownout (MONITOR-BCL), flash and modem blocks are
# intentionally left untouched.
SHIFT_BLOCK_RE = re.compile(
    r"^.*-(?:SS-CPU\d+|MONITOR-(?:TEMP_STATE|CCC|BOOST_LIMIT|GPU|BACKLIGHT))$"
)
TEMP_LINE_RE = re.compile(r"^([ \t]*)(trig|clr)([ \t]+)(.*)$")


def encrypt(plain: bytes) -> bytes:
    pad = 16 - (len(plain) % 16)
    padded = plain + bytes([pad]) * pad
    return AES.new(KEY, AES.MODE_CBC, KEY).encrypt(padded)


def decrypt(blob: bytes) -> bytes:
    plain = AES.new(KEY, AES.MODE_CBC, KEY).decrypt(blob)
    pad = plain[-1]
    if not (1 <= pad <= 16) or plain[-pad:] != bytes([pad]) * pad:
        raise ValueError("bad PKCS#7 padding")
    return plain[:-pad]


def shift_config(text: str, delta_c: int) -> str:
    """Shift trig/clr values in throttle blocks by delta_c degrees (1 C = 1000 mC)."""
    if delta_c == 0:
        return text
    delta_mc = delta_c * 1000
    out: list[str] = []
    block = None
    for line in text.splitlines(keepends=True):
        body, nl = line, ""
        if body.endswith("\r\n"):
            body, nl = body[:-2], "\r\n"
        elif body.endswith("\n"):
            body, nl = body[:-1], "\n"
        stripped = body.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            block = stripped[1:-1]
            out.append(line)
            continue
        if block and SHIFT_BLOCK_RE.match(block):
            m = TEMP_LINE_RE.match(body)
            if m:
                prefix, key, sep, values = m.groups()
                shifted = re.sub(
                    r"-?\d+",
                    lambda mm: str(int(mm.group(0)) + delta_mc),
                    values,
                )
                out.append(f"{prefix}{key}{sep}{shifted}{nl}")
                continue
        out.append(line)
    return "".join(out)


def validate_config(name: str, text: str) -> None:
    if not text.lstrip().startswith("["):
        raise ValueError(f"{name}: does not start with a [block]")
    for ch in text:
        if ch not in "\n\r\t" and not (32 <= ord(ch) < 127):
            raise ValueError(f"{name}: non-printable character {ord(ch)}")
    block = None
    fields: dict[str, list] = {}
    counts = 0

    def check_block() -> None:
        nonlocal counts
        if block is None:
            return
        keys = [k for k in ("trig", "clr", "target") if k in fields]
        if not keys:
            return
        counts += 1
        if len(keys) != 3:
            raise ValueError(f"{name}: [{block}] has incomplete trig/clr/target")
        t, c, g = fields["trig"], fields["clr"], fields["target"]
        if not (len(t) == len(c) == len(g)):
            raise ValueError(
                f"{name}: [{block}] length mismatch trig={len(t)} clr={len(c)} target={len(g)}"
            )
        if not t:
            raise ValueError(f"{name}: [{block}] empty table")
        if max(max(t), max(c)) > 1000:
            # Temperature table in millidegrees Celsius (BCL/SOC tables use small ints).
            for i, (trig, clr) in enumerate(zip(t, c)):
                if not (0 < trig <= 120000):
                    raise ValueError(f"{name}: [{block}] trig[{i}]={trig} out of range")
                if not (0 < clr <= 120000):
                    raise ValueError(f"{name}: [{block}] clr[{i}]={clr} out of range")
                if clr >= trig:
                    raise ValueError(f"{name}: [{block}] clr[{i}]={clr} >= trig[{i}]={trig}")

    for line in text.splitlines():
        s = line.strip()
        if not s or s.startswith("#"):
            continue
        if s.startswith("[") and s.endswith("]"):
            check_block()
            block = s[1:-1]
            fields = {}
            continue
        if block is None:
            raise ValueError(f"{name}: content before first block")
        parts = s.split()
        key, vals = parts[0], parts[1:]
        if key in ("trig", "clr", "target"):
            if key == "target":
                # target may contain compound tokens such as "1+1+1" or "cpu4+hotplug_cpu5".
                fields[key] = vals
            else:
                try:
                    fields[key] = [int(v) for v in vals]
                except ValueError as exc:
                    raise ValueError(f"{name}: [{block}] {key} is not numeric: {vals}") from exc
    check_block()
    if counts == 0:
        raise ValueError(f"{name}: no throttle tables found")


def write_profile(dest: Path, texts: dict[str, str]) -> None:
    dest.mkdir(parents=True, exist_ok=True)
    for fname, text in texts.items():
        validate_config(fname, text)
        blob = encrypt(text.encode("utf-8"))
        if decrypt(blob).decode("utf-8") != text:
            raise ValueError(f"{fname}: encrypt/decrypt round trip failed")
        (dest / fname).write_bytes(blob)


def main() -> int:
    if OUT.exists():
        shutil.rmtree(OUT)
    OUT.mkdir(parents=True)

    total_files = 0
    total_bytes = 0

    for mode in ("balanced", "performance"):
        base = BASE[mode]
        for temp in range(TEMP_MIN, TEMP_MAX + 1):
            delta = temp - base
            texts = {}
            for fname in MANAGED_FILES:
                tpl_path = TEMPLATES / mode / fname
                if not tpl_path.is_file():
                    sys.exit(f"ERROR: missing template {tpl_path}")
                texts[fname] = shift_config(tpl_path.read_text(encoding="utf-8"), delta)
            dest = OUT / mode / f"t{temp}"
            write_profile(dest, texts)
            total_files += len(MANAGED_FILES)
            total_bytes += sum(p.stat().st_size for p in dest.iterdir())

    # Bypass = reference "unleashed" template (all userspace throttle thresholds 90 C).
    texts = {}
    for fname in MANAGED_FILES:
        tpl_path = TEMPLATES / "bypass" / fname
        if not tpl_path.is_file():
            sys.exit(f"ERROR: missing template {tpl_path}")
        texts[fname] = tpl_path.read_text(encoding="utf-8")
    dest = OUT / "bypass"
    write_profile(dest, texts)
    total_files += len(MANAGED_FILES)
    total_bytes += sum(p.stat().st_size for p in dest.iterdir())

    manifest = [
        f"modes=balanced,performance,bypass",
        f"temp_min={TEMP_MIN}",
        f"temp_max={TEMP_MAX}",
        f"balanced_base={BASE['balanced']}",
        f"performance_base={BASE['performance']}",
        "temp_unit=C",
        "cipher=AES-128-CBC-PKCS7",
        f"files={','.join(MANAGED_FILES)}",
    ]
    (OUT / "manifest.txt").write_text("\n".join(manifest) + "\n", encoding="utf-8")

    print(
        f"Generated {total_files} encrypted configs "
        f"({total_bytes / 1024:.0f} KiB) in {OUT}"
    )
    print(
        f"Profiles: balanced t{TEMP_MIN}..t{TEMP_MAX}, "
        f"performance t{TEMP_MIN}..t{TEMP_MAX}, bypass"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
