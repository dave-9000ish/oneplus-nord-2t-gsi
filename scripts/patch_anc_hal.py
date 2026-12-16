#!/usr/bin/env python3
"""Reproducible WaitHbmReady binary patcher for OnePlus Nord 2T anc.hal.so."""

import argparse
import hashlib
from pathlib import Path
import subprocess
import sys

ORIG_SHA256 = "a439a7f39fb0ed06fdd6c4300acb4e586de9e6e375034afebf01da66df3cff57"
PATCHED_SHA256 = "8b9685e54fde171a3218d2cf41734508824e20acd14da6daa175ca1dd6419c34"
PATCH_OFFSET = 0x1652C
# ldr w8, [x22, #0xa0]; cmp w8, #1; b.ne +0x0c
ORIG_BYTES = bytes.fromhex("c8a240b91f05007161000054")
# mov w0, #0x20000 (131072 us); bl usleep@plt; nop
PATCH_BYTES = bytes.fromhex("4000a052043900941f2003d5")


def pull_from_device() -> bytes:
    """Pull /odm/lib64/anc.hal.so from a rooted adb device."""
    proc = subprocess.run(
        ["adb", "exec-out", "su", "-c", "cat /odm/lib64/anc.hal.so"],
        capture_output=True,
        check=False,
    )
    if proc.returncode != 0 or not proc.stdout:
        raise RuntimeError(
            f"Failed to pull /odm/lib64/anc.hal.so via adb (rc={proc.returncode}): "
            f"{proc.stderr.decode('utf-8', 'ignore').strip()}"
        )
    return proc.stdout


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Patch WaitHbmReady in OnePlus Nord 2T (CPH2399) anc.hal.so"
    )
    src = parser.add_mutually_exclusive_group(required=True)
    src.add_argument("--input", type=Path, help="Path to stock anc.hal.so")
    src.add_argument(
        "--pull",
        action="store_true",
        help="Pull /odm/lib64/anc.hal.so from connected rooted device via adb",
    )
    parser.add_argument(
        "--output",
        type=Path,
        default=Path("magisk-module/odm/lib64/anc.hal.so"),
        help="Output path for patched anc.hal.so (default: magisk-module/odm/lib64/anc.hal.so)",
    )
    args = parser.parse_args()

    data = pull_from_device() if args.pull else args.input.read_bytes()
    in_hash = hashlib.sha256(data).hexdigest()

    if in_hash == PATCHED_SHA256:
        print(f"Input is already patched (sha256={in_hash}).")
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_bytes(data)
        return 0

    if in_hash != ORIG_SHA256:
        print(
            f"Error: unexpected input SHA-256: {in_hash}\n"
            f"Expected stock CPH2399_14.0.0.3102 anc.hal.so: {ORIG_SHA256}",
            file=sys.stderr,
        )
        return 1

    actual = data[PATCH_OFFSET : PATCH_OFFSET + len(ORIG_BYTES)]
    if actual != ORIG_BYTES:
        print(
            f"Error: unexpected bytes at 0x{PATCH_OFFSET:x}: {actual.hex()} "
            f"(expected {ORIG_BYTES.hex()})",
            file=sys.stderr,
        )
        return 1

    patched = bytearray(data)
    patched[PATCH_OFFSET : PATCH_OFFSET + len(PATCH_BYTES)] = PATCH_BYTES
    out_bytes = bytes(patched)
    out_hash = hashlib.sha256(out_bytes).hexdigest()

    if out_hash != PATCHED_SHA256:
        print(
            f"Error: output SHA-256 mismatch: {out_hash} != {PATCHED_SHA256}",
            file=sys.stderr,
        )
        return 1

    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_bytes(out_bytes)
    print(f"Patched anc.hal.so -> {args.output} (sha256={out_hash})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
