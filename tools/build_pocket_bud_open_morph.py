#!/usr/bin/env python3
"""Add the single GroveBudOpen morph target used by First Steps Grove.

This tool consumes the unmodified Batch 01 Pocket Birth Bud GLB and writes a
separate morph-only GLB. It preserves the source mesh and embedded
material/texture data. Pass the currently fitted destination GLB as the
optional third argument to carry its uniform root transform into the output:

    python3 tools/build_pocket_bud_open_morph.py INPUT.glb OUTPUT.glb \
        assets/environment/woodland/grove_flora/pocket_birth_bud.glb
"""
import json
import math
import struct
from pathlib import Path
from typing import Optional

SHAPE_NAME = "GroveBudOpen"
FLARE_FRACTION = 0.50
DROP_FRACTION = 0.25
VERTICAL_START_FRACTION = 0.25
VERTICAL_FULL_FRACTION = 0.75


def smoothstep(a: float, b: float, x: float) -> float:
    if b <= a:
        return 1.0 if x >= b else 0.0
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def read_glb(path: Path):
    data = path.read_bytes()
    magic, version, total_len = struct.unpack_from("<4sII", data, 0)
    if magic != b"glTF" or version != 2 or total_len != len(data):
        raise ValueError("expected valid GLB 2.0")
    json_len, json_type = struct.unpack_from("<II", data, 12)
    if json_type != 0x4E4F534A:
        raise ValueError("missing JSON chunk")
    doc = json.loads(data[20:20 + json_len].decode("utf-8"))
    bin_header = 20 + json_len
    bin_len, bin_type = struct.unpack_from("<II", data, bin_header)
    if bin_type != 0x004E4942:
        raise ValueError("missing BIN chunk")
    blob = bytearray(data[bin_header + 8:bin_header + 8 + bin_len])
    return doc, blob


def copy_mesh_node_fit(doc, fit_doc) -> None:
    source_nodes = [node for node in doc.get("nodes", []) if "mesh" in node]
    fitted_nodes = [node for node in fit_doc.get("nodes", []) if "mesh" in node]
    if len(source_nodes) != len(fitted_nodes) or not source_nodes:
        raise ValueError("fit reference must have matching mesh nodes")
    transform_keys = ("matrix", "translation", "rotation", "scale")
    for source_node, fitted_node in zip(source_nodes, fitted_nodes):
        if source_node["mesh"] != fitted_node["mesh"]:
            raise ValueError("fit reference mesh-node order does not match input")
        for key in transform_keys:
            source_node.pop(key, None)
            if key in fitted_node:
                source_node[key] = fitted_node[key]


def read_accessor(doc, blob, accessor_index, width):
    acc = doc["accessors"][accessor_index]
    if acc["componentType"] != 5126 or acc["type"] != f"VEC{width}":
        raise ValueError(f"expected float VEC{width} accessor, got {acc}")
    view = doc["bufferViews"][acc["bufferView"]]
    stride = view.get("byteStride", width * 4)
    offset = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    count = acc["count"]
    values = []
    for i in range(count):
        values.append(struct.unpack_from("<" + "f" * width, blob, offset + stride * i))
    return values


def smooth_radial_open(position, normal, tangent, center, ymin, height):
    x, y, z = position
    nx, ny, nz = normal
    tx, ty, tz, tw = tangent
    dx, dz = x - center[0], z - center[1]
    radial = math.hypot(dx, dz)
    weight = smoothstep(
        ymin + height * VERTICAL_START_FRACTION,
        ymin + height * VERTICAL_FULL_FRACTION,
        y,
    )
    if weight <= 0.0:
        return position, normal, (tx, ty, tz)
    scale = 1.0 + FLARE_FRACTION * weight
    opened_position = (
        center[0] + dx * scale,
        y - height * DROP_FRACTION * weight,
        center[1] + dz * scale,
    )

    # Transform normals/tangents with the local differential of the smooth
    # flare. This avoids the dark inverted-triangle defects caused by folding
    # a single connected shell around per-vertex hinge axes.
    lo = ymin + height * VERTICAL_START_FRACTION
    hi = ymin + height * VERTICAL_FULL_FRACTION
    t = min(1.0, max(0.0, (y - lo) / (hi - lo)))
    weight_derivative = 6.0 * t * (1.0 - t) / (hi - lo) if 0.0 < t < 1.0 else 0.0
    rx, rz = (dx / radial, dz / radial) if radial > 1e-7 else (0.0, 0.0)
    nxr = nx * rx + nz * rz
    nxt = -nx * rz + nz * rx
    txr = tx * rx + tz * rz
    txt = -tx * rz + tz * rx
    y_scale = 1.0 - height * DROP_FRACTION * weight_derivative
    radial_y_shear = FLARE_FRACTION * weight_derivative * radial
    opened_nxr = nxr / scale
    opened_nxt = nxt / scale
    opened_ny = ny / y_scale - radial_y_shear * nxr / (scale * y_scale)
    opened_normal = (opened_nxr * rx - opened_nxt * rz, opened_ny, opened_nxr * rz + opened_nxt * rx)
    nlen = math.sqrt(sum(v * v for v in opened_normal)) or 1.0
    opened_normal = tuple(v / nlen for v in opened_normal)
    opened_txr = scale * txr + radial_y_shear * ty
    opened_txt = scale * txt
    opened_ty = y_scale * ty
    opened_tangent = (opened_txr * rx - opened_txt * rz, opened_ty, opened_txr * rz + opened_txt * rx)
    tlen = math.sqrt(sum(v * v for v in opened_tangent)) or 1.0
    opened_tangent = tuple(v / tlen for v in opened_tangent)
    return opened_position, opened_normal, opened_tangent


def vec3_accessor(values):
    return b"".join(struct.pack("<3f", *v) for v in values)


def add_view(doc, offset, payload):
    view_index = len(doc.setdefault("bufferViews", []))
    doc["bufferViews"].append({"buffer": 0, "byteOffset": offset, "byteLength": len(payload), "target": 34962})
    return view_index


def add_accessor(doc, view_index, count, kind, values=None):
    accessor = {"bufferView": view_index, "componentType": 5126, "count": count, "type": kind}
    if values and kind == "VEC3":
        mins = [min(row[i] for row in values) for i in range(3)]
        maxs = [max(row[i] for row in values) for i in range(3)]
        accessor["min"] = mins
        accessor["max"] = maxs
    index = len(doc.setdefault("accessors", []))
    doc["accessors"].append(accessor)
    return index


def main(source: Path, destination: Path, fit_reference: Optional[Path] = None) -> None:
    doc, blob = read_glb(source)
    if fit_reference is not None:
        fitted_doc, _ = read_glb(fit_reference)
        copy_mesh_node_fit(doc, fitted_doc)
    mesh = doc["meshes"][0]
    if len(mesh["primitives"]) != 1:
        raise ValueError("expected one primitive")
    primitive = mesh["primitives"][0]
    if primitive.get("targets"):
        raise ValueError("source already has morph targets")
    attrs = primitive["attributes"]
    pos = read_accessor(doc, blob, attrs["POSITION"], 3)
    base_normals = read_accessor(doc, blob, attrs["NORMAL"], 3)
    base_tangents4 = read_accessor(doc, blob, attrs["TANGENT"], 4)
    if not (len(pos) == len(base_normals) == len(base_tangents4)):
        raise ValueError("morph attribute vertex counts differ")
    bounds = doc["accessors"][attrs["POSITION"]]
    mins, maxs = bounds["min"], bounds["max"]
    center = ((mins[0] + maxs[0]) * 0.5, (mins[2] + maxs[2]) * 0.5)
    ymin = mins[1]
    height = max(1e-6, maxs[1] - mins[1])
    radius = max(math.hypot(v[0] - center[0], v[2] - center[1]) for v in pos)

    delta_positions, delta_normals, delta_tangents = [], [], []
    moved = 0
    max_delta = 0.0
    for p, n, t in zip(pos, base_normals, base_tangents4):
        target_p, target_n, target_t = smooth_radial_open(p, n, t, center, ymin, height)
        dp = tuple(target_p[i] - p[i] for i in range(3))
        dn = tuple(target_n[i] - n[i] for i in range(3))
        dt = tuple(target_t[i] - t[i] for i in range(3))
        delta_positions.append(dp)
        delta_normals.append(dn)
        delta_tangents.append(dt)
        delta = math.sqrt(sum(v * v for v in dp))
        if delta > 1e-5:
            moved += 1
        max_delta = max(max_delta, delta)

    payloads = [vec3_accessor(delta_positions), vec3_accessor(delta_normals), vec3_accessor(delta_tangents)]
    target = {}
    for semantic, payload, values in zip(("POSITION", "NORMAL", "TANGENT"), payloads, (delta_positions, delta_normals, delta_tangents)):
        while len(blob) % 4:
            blob.append(0)
        view_index = add_view(doc, len(blob), payload)
        blob.extend(payload)
        target[semantic] = add_accessor(doc, view_index, len(pos), "VEC3", values if semantic == "POSITION" else None)
    primitive["targets"] = [target]
    mesh["weights"] = [0.0]
    mesh["extras"] = {**mesh.get("extras", {}), "targetNames": [SHAPE_NAME]}
    doc["buffers"][0]["byteLength"] = len(blob)

    json_bytes = json.dumps(doc, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    json_bytes += b" " * ((-len(json_bytes)) % 4)
    blob += b"\0" * ((-len(blob)) % 4)
    total = 12 + 8 + len(json_bytes) + 8 + len(blob)
    out = bytearray(struct.pack("<4sII", b"glTF", 2, total))
    out.extend(struct.pack("<II", len(json_bytes), 0x4E4F534A))
    out.extend(json_bytes)
    out.extend(struct.pack("<II", len(blob), 0x004E4942))
    out.extend(blob)
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_bytes(out)
    print(f"output={destination}")
    print(f"vertices={len(pos)} moved={moved} max_position_delta={max_delta:.4f}m radius={radius:.4f}m height={height:.4f}m")
    print(f"bytes={len(out)} source_bytes={source.stat().st_size} delta_bytes={len(out)-source.stat().st_size}")


if __name__ == "__main__":
    import sys

    if len(sys.argv) not in (3, 4):
        raise SystemExit("usage: build_pocket_bud_open_morph.py INPUT.glb OUTPUT.glb [FIT_REFERENCE.glb]")
    fit_reference = Path(sys.argv[3]) if len(sys.argv) == 4 else None
    main(Path(sys.argv[1]), Path(sys.argv[2]), fit_reference)
