#!/usr/bin/env python3
"""Rebuild the deterministic, four-cell First Steps review fixture."""

from __future__ import annotations

import hashlib
import json
import math
from pathlib import Path


ROOT = Path(__file__).resolve().parent
CELLS = [(-1, -1), (-1, 0), (0, -1), (0, 0)]
LEVEL_ID = "a4a71921-ec1b-496a-a172-000000000172"
REVISION_ID = "c8d9f234-074c-4ef8-bef8-000000000172"
SAMPLE_COUNT = 64 * 64
BASE = 64
CREEK_MIN_X = -24
CREEK_MAX_X = 24


def creek_center(x: float) -> float:
    """A small meander keeps the crossing short and gives its banks a shape."""
    return 20.0 + 2.0 * math.sin((x + 16.0) * 0.10)


def height(x: int, z: int) -> float:
    ground = 0.035 * math.sin((x + 9) * 0.075) + 0.025 * math.cos(z * 0.09)
    ground += 0.015 * math.sin((x + z) * 0.06)
    distance = abs(z - creek_center(x))
    if CREEK_MIN_X <= x <= CREEK_MAX_X:
        if distance <= 1:
            ground -= 0.38
        elif distance < 4:
            ground -= 0.38 * (4 - distance) / 3
    return round(ground, 4)


ROUTE = [
    ((-4, -4), (-16, -8)),
    ((-16, -8), (-16, 20)),
    ((-16, 28), (8, 28)),
    ((8, 28), (32, 28)),
    ((32, 28), (32, -10)),
    ((32, -10), (36, -10)),
]


def distance_to_segment(x: float, z: float, a: tuple[int, int], b: tuple[int, int]) -> float:
    ax, az = a
    bx, bz = b
    dx, dz = bx - ax, bz - az
    denominator = dx * dx + dz * dz
    t = 0.0 if denominator == 0 else max(0.0, min(1.0, ((x - ax) * dx + (z - az) * dz) / denominator))
    px, pz = ax + t * dx, az + t * dz
    return math.hypot(x - px, z - pz)


def control_word(base: int, overlay: int, blend: int = 0) -> int:
    return (base << 27) | (overlay << 22) | (blend << 14)


def terrain_control(x: int, z: int) -> int:
    stream_distance = abs(z - creek_center(x))
    if CREEK_MIN_X <= x <= CREEK_MAX_X and stream_distance <= 1:
        return control_word(2, 2)
    bank_distance = abs(stream_distance - 3.4)
    if CREEK_MIN_X <= x <= CREEK_MAX_X and bank_distance <= 1.4:
        blend = max(40, min(220, round(220 * (1.4 - bank_distance) / 1.4)))
        return control_word(0, 3, blend)
    route_distance = min(distance_to_segment(x, z, a, b) for a, b in ROUTE)
    if route_distance <= 1.5:
        return control_word(1, 1)
    if route_distance <= 2.8:
        blend = max(1, min(255, round(255 * (2.8 - route_distance) / 1.3)))
        return control_word(0, 1, blend)
    return 0


def water_volume(x: int, z: int) -> float:
    if CREEK_MIN_X <= x <= CREEK_MAX_X and abs(z - creek_center(x)) <= 1:
        end_factor = max(0.25, min(1.0, (CREEK_MAX_X - abs(x)) / 4))
        return round(0.30 * end_factor, 4)
    return 0.0


def cell_for(x: float, z: float) -> tuple[int, int]:
    return math.floor(x / BASE), math.floor(z / BASE)


def placement(
    placement_id: str,
    asset_id: str,
    x: float,
    y: float,
    z: float,
    scale: float = 1.0,
    overrides: dict | None = None,
    yaw_degrees: float = 0.0,
) -> tuple[tuple[int, int], dict]:
    cell = cell_for(x, z)
    half_yaw = math.radians(yaw_degrees) / 2
    return cell, {
        "placement_id": placement_id,
        "asset_id": asset_id,
        "position_m": [round(x - cell[0] * BASE, 4), round(y, 4), round(z - cell[1] * BASE, 4)],
        "rotation_xyzw": [0.0, round(math.sin(half_yaw), 7), 0.0, round(math.cos(half_yaw), 7)],
        "scale": scale,
        "overrides": overrides or {},
    }


def placements_by_cell() -> dict[tuple[int, int], list[dict]]:
    records = [
        placement("17a00000-0000-4000-8000-000000000001", "nature.plant.leaf_shrub", -7, height(-7, -2), -2, 1.8),
        placement("17a00000-0000-4000-8000-000000000002", "nature.plant.strawberry", -3, height(-3, 0), 0, 1.5),
        placement("17a00000-0000-4000-8000-000000000003", "nature.plant.clover_patch", -12, height(-12, -6), -6, 1.2),
        placement("17a00000-0000-4000-8000-000000000004", "station.balance_beam", -42, 0.42, -12, 1.0,
                  {"beam_length": 8.0, "beam_radius": 0.25}, 90),
        placement("17a00000-0000-4000-8000-000000000005", "scenery.fungus_block", -34, height(-34, 5), 5, 1.3),
        placement("17a00000-0000-4000-8000-000000000006", "nature.flower.mixed_bellflowers", -39, height(-39, 12), 12, 1.0),
        placement("17a00000-0000-4000-8000-000000000007", "scenery.autumn_leaf_bridge", -16, 0.0, creek_center(-16), 1.0,
                  {"collision_mode": 2}),
        placement("17a00000-0000-4000-8000-000000000008", "scenery.autumn_leaf_bridge", 10, 0.0, creek_center(10), 1.0,
                  {"collision_mode": 1}),
        placement("17a00000-0000-4000-8000-000000000009", "nature.stone.creek_skimmer", -22, height(-22, 16), 16, 1.2),
        placement("17a00000-0000-4000-8000-000000000010", "nature.moss.creek_bank", 18, height(18, 24), 24, 1.15),
        placement("17a00000-0000-4000-8000-000000000011", "nature.plant.moss_tuft", 8, height(8, 32), 32, 1.2),
        placement("17a00000-0000-4000-8000-000000000012", "nature.flower.wildflower_sprout", 29, height(29, 29), 29, 1.0),
        placement("17a00000-0000-4000-8000-000000000013", "nature.tree.ancient_oak", 34, height(34, -10), -10, 1.0),
        placement("17a00000-0000-4000-8000-000000000014", "nature.flower.violet_tussock", 28, height(28, -11), -11, 1.0),
    ]
    # Layer existing shared creek-side assets tightly around the short crossing
    # and warm path. Placement IDs are stable within this review revision.
    records.extend([
        placement("17a00000-0000-4000-8000-000000000015", "nature.plant.leaf_shrub", -20, height(-20, 12), 12, 2.0, yaw_degrees=18),
        placement("17a00000-0000-4000-8000-000000000016", "nature.plant.leaf_shrub", -12, height(-12, 27), 27, 1.9, yaw_degrees=-24),
        placement("17a00000-0000-4000-8000-000000000017", "scenery.fungus_block", -21, height(-21, 16), 16, 1.35),
        placement("17a00000-0000-4000-8000-000000000018", "scenery.fungus_block", -19, height(-19, 24), 24, 1.25),
        placement("17a00000-0000-4000-8000-000000000019", "scenery.fungus_block", -12, height(-12, 17), 17, 1.15),
        placement("17a00000-0000-4000-8000-000000000020", "scenery.fungus_block", -13, height(-13, 25), 25, 1.4),
        placement("17a00000-0000-4000-8000-000000000021", "nature.stone.creek_skimmer", -23, height(-23, 20), 20, 1.05),
        placement("17a00000-0000-4000-8000-000000000022", "nature.stone.creek_skimmer", -10, height(-10, 19), 19, 0.9),
        placement("17a00000-0000-4000-8000-000000000023", "nature.moss.creek_bank", -20, height(-20, 16), 16, 1.0),
        placement("17a00000-0000-4000-8000-000000000024", "nature.moss.creek_bank", -13, height(-13, 24), 24, 1.15),
        placement("17a00000-0000-4000-8000-000000000025", "nature.plant.moss_pillow", -18, height(-18, 13), 13, 1.2),
        placement("17a00000-0000-4000-8000-000000000026", "nature.plant.moss_pillow", -10, height(-10, 29), 29, 1.15),
        placement("17a00000-0000-4000-8000-000000000027", "nature.plant.satin_grass", -11, height(-11, -10), -10, 1.2),
        placement("17a00000-0000-4000-8000-000000000028", "nature.plant.clover_patch", -5, height(-5, -10), -10, 1.1),
        placement("17a00000-0000-4000-8000-000000000029", "nature.plant.strawberry", -2, height(-2, 3), 3, 1.35),
        placement("17a00000-0000-4000-8000-000000000030", "nature.flower.violet_tussock", -11, height(-11, 5), 5, 1.15),
        placement("17a00000-0000-4000-8000-000000000031", "nature.flower.mixed_bellflowers", -21, height(-21, 10), 10, 1.0),
        placement("17a00000-0000-4000-8000-000000000032", "nature.flower.wildflower_sprout", -14, height(-14, 9), 9, 1.0),
        placement("17a00000-0000-4000-8000-000000000033", "nature.plant.leaf_shrub", 5, height(5, 18), 18, 1.7, yaw_degrees=36),
        placement("17a00000-0000-4000-8000-000000000034", "scenery.fungus_block", 8, height(8, 16), 16, 1.2),
        placement("17a00000-0000-4000-8000-000000000035", "nature.moss.creek_bank", 17, height(17, 25), 25, 1.15),
        placement("17a00000-0000-4000-8000-000000000036", "nature.stone.creek_skimmer", 22, height(22, 22), 22, 1.1),
        placement("17a00000-0000-4000-8000-000000000037", "nature.plant.moss_tuft", 18, height(18, 31), 31, 1.3),
        placement("17a00000-0000-4000-8000-000000000038", "nature.flower.arching_bellflowers", 24, height(24, 34), 34, 1.0),
        placement("17a00000-0000-4000-8000-000000000039", "nature.plant.satin_grass", 29, height(29, 35), 35, 1.2),
        placement("17a00000-0000-4000-8000-000000000040", "scenery.fungus_block", 22, height(22, 35), 35, 1.4),
        placement("17a00000-0000-4000-8000-000000000041", "nature.plant.moss_pillow", 36, height(36, 22), 22, 1.2),
        placement("17a00000-0000-4000-8000-000000000042", "nature.plant.painted_shrub", 35, height(35, 17), 17, 1.5),
        placement("17a00000-0000-4000-8000-000000000043", "nature.flower.woodland_blossoms", 37, height(37, -15), -15, 1.1),
        placement("17a00000-0000-4000-8000-000000000044", "scenery.fungus_block", 30, height(30, -14), -14, 1.15),
        placement("17a00000-0000-4000-8000-000000000045", "nature.plant.crossing_strawberry", 39, height(39, -6), -6, 1.2),
    ])
    result = {cell: [] for cell in CELLS}
    for cell, record in records:
        result[cell].append(record)
    return result


def encode_json(value: dict) -> bytes:
    return (json.dumps(value, ensure_ascii=True, separators=(",", ":")) + "\n").encode("utf-8")


def write_fixture() -> str:
    chunks_dir = ROOT / "chunks"
    chunks_dir.mkdir(parents=True, exist_ok=True)
    refs = []
    placements = placements_by_cell()
    for cell in CELLS:
        heights = []
        controls = []
        volumes = []
        for local_z in range(BASE):
            world_z = cell[1] * BASE + local_z
            for local_x in range(BASE):
                world_x = cell[0] * BASE + local_x
                heights.append(height(world_x, world_z))
                controls.append(terrain_control(world_x, world_z))
                volumes.append(water_volume(world_x, world_z))
        chunk = {
            "cell": [cell[0], cell[1]],
            "height_samples_m": heights,
            "control_samples_u32": controls,
            "placements": placements[cell],
        }
        if cell[1] == 0 and any(volumes):
            chunk["water_volume_samples_m3"] = volumes
            # Keep chunk field order aligned with sh_world_format's v3 codec.
            chunk = {
                "cell": chunk["cell"],
                "height_samples_m": chunk["height_samples_m"],
                "control_samples_u32": chunk["control_samples_u32"],
                "water_volume_samples_m3": volumes,
                "placements": chunk["placements"],
            }
        data = encode_json(chunk)
        digest = hashlib.sha256(data).hexdigest()
        relative_path = f"chunks/{digest}.json"
        (ROOT / relative_path).write_bytes(data)
        refs.append({"cell": [cell[0], cell[1]], "file": relative_path, "sha256": digest})

    manifest = {
        "format": "sh_world",
        "schema_version": 3,
        "level_id": LEVEL_ID,
        "revision_id": REVISION_ID,
        "parent_revision_id": None,
        "display_name": "First Steps Pilot",
        "catalog": {"id": "sh.chibi", "major": 1, "min_minor": 2},
        "bounds_cells": {"min": [-1, -1], "max": [0, 0]},
        "spawn": {"position_m": [-4.0, 1.5, -4.0], "yaw_deg": 0.0},
        "environment": {"preset_id": "environment.woodland"},
        "chunks": refs,
    }
    manifest_bytes = encode_json(manifest)
    (ROOT / "world.json").write_bytes(manifest_bytes)
    referenced_files = {Path(record["file"]).name for record in refs}
    for old_chunk in chunks_dir.glob("*.json"):
        if old_chunk.name not in referenced_files:
            old_chunk.unlink()
    return hashlib.sha256(manifest_bytes).hexdigest()


if __name__ == "__main__":
    print(f"level_id={LEVEL_ID}")
    print(f"revision_id={REVISION_ID}")
    print(f"manifest_sha256={write_fixture()}")
