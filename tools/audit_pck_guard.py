#!/usr/bin/env python3
"""
XiaojuWorld v25+ PCK Integrity & Anti-Bloat Guard.

Usage:
    python D:\\xiaojuWorld\\renewal\\tools\\audit_pck_guard.py <path_to_XiaojuWorld.pck> [--max-mb 1450]

Exit codes:
    0 = PASS (all structural, anti-bloat, media, and cleanliness gates passed)
    1 = FAIL (one or more gate violations detected)
    2 = CLI / file error
"""

import argparse
import hashlib
import os
import struct
import sys

REQUIRED_OGV_BASENAMES = {
    "blossom.ogv",
    "daily.ogv",
    "everyday.ogv",
    "frost.ogv",
    "moon_episode8.ogv",
    "poem.ogv",
    "rehearsal.ogv",
    "studio.ogv",
    "sunset.ogv",
    "waiting.ogv",
    "wall_audio.ogv",
    "wall_stage.ogv",
}

FORBIDDEN_EXACT_PATHS = {
    "scenes/world/main.tscn.remap",
    "scripts/renewal/restyle/batch3_verify.gd",
    "scripts/renewal/restyle/batch4_verify.gd",
    "data/renewal/mc_tex_pack_v1.res",
    "data/renewal/road_layout_cache.res",
    "data/renewal/road_snap_cache.res",
    "data/renewal/world_bridges_cache_v10.res",
    "scripts/renewal/rebuild/assets/palace_collision_20261107.glb",
    "scripts/renewal/rebuild/assets/palace_art_release.glb",
    "scripts/renewal/rebuild/assets/palace_world.glb",
    "scripts/renewal/rebuild/assets/mountain_gate.glb",
}

SUPERSEDED_IF_REPLACEMENT_EXISTS = {
    "data/renewal/road_geom_cache_v10.res": "data/renewal/road_geom_near_v10.res",
    "scripts/renewal/rebuild/assets/river_patches/bed_v11.res": "scripts/renewal/rebuild/assets/river_patches/bed_cells_meta_v11.res",
    "scripts/renewal/rebuild/assets/river_patches/bed_tinted_union_v11.res": "scripts/renewal/rebuild/assets/river_patches/bed_cells_meta_v11.res",
    "scripts/renewal/rebuild/assets/river_patches/water_v11.res": "scripts/renewal/rebuild/assets/river_patches/bed_cells_meta_v11.res",
    "scripts/renewal/rebuild/assets/river_patches/bed_chunks_pack_v11.res": "scripts/renewal/rebuild/assets/river_patches/bed_chunks_near_v11.res",
    "scripts/renewal/rebuild/assets/river_patches/water_chunks_pack_v11.res": "scripts/renewal/rebuild/assets/river_patches/water_chunks_near_v11.res",
    "scripts/renewal/rebuild/assets/river_patches/bed_colliders_v11.res": "scripts/renewal/rebuild/assets/river_patches/bed_colliders_near_v11.res",
    "scripts/renewal/rebuild/assets/palace_traversal_20261107.glb": "data/renewal/palace_traversal_s2.scn",
    "scripts/renewal/rebuild/assets/sky_rock_kit_20261107.glb": "data/renewal/sky_rock_kit_v10.res",
    "assets/renewal/models/s1_landform_terraced.glb": "data/renewal/s1_landform_terraced.scn",
    "assets/renewal/models/s2_cliffs_terraced.glb": "data/renewal/s2_cliffs_terraced.scn",
    "assets/renewal/models/s2_foliage_voxel.glb": "data/renewal/s2_foliage_voxel.scn",
    "assets/renewal/models/s2_pool_beds.glb": "data/renewal/s2_pool_beds.scn",
    "assets/yuushya/yuushya_props_kit.glb": "data/renewal/yuushya_props_kit_v10.res",
    "assets/haien/haien_hero_kit.glb": "data/renewal/haien_hero_kit_v10.res",
    "assets/bazaar/bazaar_arch_kit_v2.glb": "data/renewal/bazaar_asset_kit_v5.res",
    "assets/bazaar/bazaar_props_kit_v2.glb": "data/renewal/bazaar_asset_kit_v5.res",
    "assets/bazaar/bazaar_v7_kit.glb": "data/renewal/bazaar_asset_kit_v5.res",
}


def read_pck_entries(path: str):
    with open(path, "rb") as f:
        magic = f.read(4)
        if magic != b"GDPC":
            raise ValueError(f"Invalid PCK magic: {magic!r}")
        ver, mj, mn, pt, _flags = struct.unpack("<5I", f.read(20))
        _file_base = struct.unpack("<Q", f.read(8))[0]
        if ver >= 3:
            dir_base = struct.unpack("<Q", f.read(8))[0]
            f.seek(dir_base)
        else:
            f.seek(16 * 4, 1)
        count = struct.unpack("<I", f.read(4))[0]
        entries = []
        for _ in range(count):
            plen = struct.unpack("<I", f.read(4))[0]
            raw_name = f.read(plen).rstrip(b"\x00").decode("utf-8", "replace")
            f.seek(8 + 8 + 16 + 4, 1)
            norm = raw_name[6:] if raw_name.startswith("res://") else raw_name
            entries.append(norm.replace("\\", "/"))
    return ver, f"{mj}.{mn}.{pt}", entries


def compute_sha256_and_size(path: str):
    h = hashlib.sha256()
    total = 0
    with open(path, "rb") as f:
        while True:
            buf = f.read(4 * 1024 * 1024)
            if not buf:
                break
            total += len(buf)
            h.update(buf)
    return total, h.hexdigest().upper()


def main() -> int:
    parser = argparse.ArgumentParser(description="XiaojuWorld PCK anti-bloat & integrity guard")
    parser.add_argument("pck", help="Path to XiaojuWorld.pck")
    parser.add_argument(
        "--max-mb",
        type=float,
        default=1450.0,
        help="Maximum allowed PCK size in MiB before triggering bloat alert (default: 1450.0)",
    )
    parser.add_argument(
        "--no-sha256",
        action="store_true",
        help="Skip SHA-256 hashing for faster local check",
    )
    args = parser.parse_args()

    if not os.path.isfile(args.pck):
        print(f"ERROR: PCK not found: {args.pck}", file=sys.stderr)
        return 2

    ver, godot_ver, entries = read_pck_entries(args.pck)
    entry_set = set(entries)

    if args.no_sha256:
        size_bytes = os.path.getsize(args.pck)
        sha256 = "SKIPPED"
    else:
        size_bytes, sha256 = compute_sha256_and_size(args.pck)
    size_mb = size_bytes / (1024.0 * 1024.0)

    gdc_files = [e for e in entries if e.endswith(".gdc")]
    gd_remap_files = [e for e in entries if e.endswith(".gd.remap")]
    gd_files = [e for e in entries if e.endswith(".gd")]
    scn_files = [e for e in entries if e.endswith(".scn")]
    ogv_files = [e for e in entries if e.endswith(".ogv")]
    ogv_basenames = {os.path.basename(e) for e in ogv_files}

    qa_leaks = [
        e for e in entries
        if e.startswith("scripts/renewal/qa/")
        or e.startswith("probe/")
        or e.startswith("Godot/")
        or e.endswith(".bak")
    ]
    forbidden_hits = [e for e in entries if e in FORBIDDEN_EXACT_PATHS]

    duplicate_raw_stream = []
    if "assets/world_clean/far.scn" in entry_set:
        duplicate_raw_stream = [
            e for e in entries
            if e.startswith("assets/world/stream_precision160/") and e.endswith(".scn")
        ]

    duplicate_superseded = [
        f"{old} (replaced by {new})"
        for old, new in SUPERSEDED_IF_REPLACEMENT_EXISTS.items()
        if old in entry_set and new in entry_set
    ]

    failures = []
    if gdc_files:
        failures.append(f"GDC_FORBIDDEN: found {len(gdc_files)} .gdc files (e.g. {gdc_files[:3]})")
    if gd_remap_files:
        failures.append(f"GD_REMAP_FORBIDDEN: found {len(gd_remap_files)} .gd.remap files (e.g. {gd_remap_files[:3]})")
    if "scenes/world/main.tscn" not in entry_set:
        failures.append("MISSING_ENTRY: scenes/world/main.tscn not found in PCK")
    if "project.binary" not in entry_set:
        failures.append("MISSING_PROJECT_BINARY: project.binary not found in PCK")

    missing_ogv = sorted(REQUIRED_OGV_BASENAMES - ogv_basenames)
    if missing_ogv:
        failures.append(f"MISSING_OGV: missing {len(missing_ogv)} required videos: {missing_ogv}")
    if len(ogv_files) != len(REQUIRED_OGV_BASENAMES):
        failures.append(f"OGV_COUNT_MISMATCH: expected {len(REQUIRED_OGV_BASENAMES)}, got {len(ogv_files)}")

    if qa_leaks:
        failures.append(f"QA_OR_TEMP_LEAK: found {len(qa_leaks)} leaked files (e.g. {qa_leaks[:5]})")
    if forbidden_hits:
        failures.append(f"FORBIDDEN_LEGACY_FILES: {forbidden_hits}")
    if duplicate_raw_stream:
        failures.append(f"DUPLICATE_RAW_STREAM_SCNS: {len(duplicate_raw_stream)} uncleaned stream_precision160/*.scn coexisting with assets/world_clean/")
    if duplicate_superseded:
        failures.append(f"DUPLICATE_SUPERSEDED_ASSETS: {duplicate_superseded}")
    if size_mb > args.max_mb:
        failures.append(f"SIZE_BUDGET_EXCEEDED: {size_mb:.2f} MiB > limit {args.max_mb:.2f} MiB")

    print(
        f"PCK_GUARD ver={ver} godot={godot_ver} size={size_bytes} ({size_mb:.2f} MiB) "
        f"files={len(entries)} gd={len(gd_files)} gdc={len(gdc_files)} "
        f"gd_remap={len(gd_remap_files)} scn={len(scn_files)} ogv={len(ogv_files)}"
    )
    print(f"SHA256={sha256}")

    if failures:
        print("STATUS=FAIL")
        for item in failures:
            print(f"  - {item}")
        return 1

    print("STATUS=PASS (0 gdc, 0 gd.remap, 12/12 ogv, 0 QA/temp leaks, 0 duplicate assets)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
