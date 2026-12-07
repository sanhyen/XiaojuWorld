#!/usr/bin/env python3
"""Verify XiaojuWorld-OSS contains 0 personal UserMedia/userdata, 0 .gdc, and 0 files >= 50 MiB."""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MAX_FILE_BYTES = 50 * 1024 * 1024
FORBIDDEN_PARTS = {"usermedia", "userdata", "source_media", ".godot", "probe"}
FORBIDDEN_EXTS = {".ogv", ".gdc", ".pck", ".exe", ".mp4"}


def main() -> int:
    errors = []
    count = 0
    largest = ("", 0)
    for p in ROOT.rglob("*"):
        if not p.is_file():
            continue
        rel = p.relative_to(ROOT).as_posix()
        if rel.startswith(".git/"):
            continue
        count += 1
        sz = p.stat().st_size
        if sz > largest[1]:
            largest = (rel, sz)
        if sz >= MAX_FILE_BYTES:
            errors.append(f"OVERSIZED (>=50 MiB): {rel} ({sz / (1024*1024):.2f} MiB)")
        parts = {part.lower() for part in p.relative_to(ROOT).parts}
        if parts & FORBIDDEN_PARTS:
            errors.append(f"FORBIDDEN DIR: {rel}")
        ext = p.suffix.lower()
        if ext in FORBIDDEN_EXTS or rel.lower().endswith(".gd.remap"):
            errors.append(f"FORBIDDEN EXT: {rel}")
        if rel.lower().endswith(".bak") and rel.lower() != "project/_project.binary.bak":
            errors.append(f"FORBIDDEN BAK: {rel}")
        if p.name == "first_import_0170.json":
            errors.append(f"FORBIDDEN IMPORT MARKER: {rel}")

    print(f"OSS_HYGIENE files={count} largest={largest[0]} ({largest[1]/(1024*1024):.2f} MiB)")
    if errors:
        for e in errors:
            print("FAIL:", e, file=sys.stderr)
        return 1
    print("OSS_HYGIENE_PASS")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
