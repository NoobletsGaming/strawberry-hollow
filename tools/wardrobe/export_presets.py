"""Historical offline export of wardrobe parts on the original Chibi skeleton.

Open ChibiRunner.blend in background and run this script with -- --chibi,
-- --jade or -- --shaun. Runtime animations come from the production runner.
"""
import argparse
import runpy
import sys
from pathlib import Path

import bpy

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from export_output_guard import checked_output_path, checked_output_root
from build_fit import (
    DEFAULT_SOURCE_ROOT, PROJECT_ROOT, _apply_game_unit_scale, _compact_material_slots,
    _copy_mesh_object, _fit_native_mouth, _make_role_faces,
    _remove_fixed_mouth, _retain_faces, resolve_source_root, split_native_wardrobe,
)
from fit_parts import (
    JADE_OBJECTS, _add_hair_sway_shape_keys, _append_objects, _apply_hair_review_decimate,
    _assign_weights, _convert_renderable, _fit_hair_rest_shape, _parts_collection,
    _role_for, add_shaun_parts,
)


def native_parts(source):
    known = _make_role_faces(source)
    groups = {
        "face": set(), "hair": set(), "eyewear": set(), "top": known["hoodie"] | known["hands"],
        "bottoms": set(), "shoes": set(), "scarf": known["scarf"],
    }
    for face in source.data.polygons:
        if face.index in groups["top"] or face.index in groups["scarf"]:
            continue
        vertex = face.vertices[0]
        if vertex < 8484:
            slot = "face"
        elif vertex < 11866:
            slot = "hair"
        elif vertex < 15090:
            slot = "eyewear"
        elif 23018 <= vertex < 24300 or 26858 <= vertex < 27310:
            slot = "bottoms"
        elif vertex >= 24300:
            slot = "shoes"
        else:
            raise RuntimeError(f"Unassigned native face {face.index}")
        groups[slot].add(face.index)
    if sum(map(len, groups.values())) != len(source.data.polygons):
        raise RuntimeError("Chibi bundle must preserve every surface")
    parts = []
    for slot, faces in groups.items():
        part = _copy_mesh_object(source, slot + " | Chibi")
        _retain_faces(part, faces)
        _compact_material_slots(part, "M_Chibi_ScarfPeach" if slot == "scarf" else None)
        parts.append(part)
    bpy.data.objects.remove(source, do_unlink=True)
    return parts


def jade_parts(rig, source_root):
    collection = _parts_collection(bpy.context.scene)
    source = source_root / "characters/jade/Jade.blend"
    outfit = ("Jade couture", "Blouse |", "Torso |", "Hand |", "Leg", "Boot |", "Gold necklace", "Pendant")
    appended = _append_objects(source, JADE_OBJECTS + outfit, "Jade", collection)
    parts = []
    for original in appended:
        obj = _convert_renderable(original)
        name = obj.name.split(" | ", 1)[1]
        if name.startswith("Boot |"):
            slot, role, weights = "shoes", "sneaker", "Shaun"
        elif name.startswith("Leg"):
            slot, role, weights = "bottoms", "leg", "Shaun"
        elif "fluted skirt" in name or "hem band" in name:
            slot, role, weights = "bottoms", "skirt", "Shaun"
        elif name.startswith(outfit):
            slot, weights = "top", "Shaun"
            role = "arm" if name.startswith("Hand |") or any(
                prefix in name for prefix in (" left ", " right ")
            ) else "shirt"
        else:
            role, weights = _role_for("Jade", name), "Jade"
            slot = {"hair": "hair", "glasses": "eyewear"}.get(role, "face")
        if slot == "hair":
            _apply_hair_review_decimate(obj)
            _fit_hair_rest_shape(obj)
            _add_hair_sway_shape_keys(obj)
        _assign_weights(obj, rig, weights, role)
        parts.append((slot, obj))
    return parts


def shaun_slot(obj):
    match obj["wardrobe_role"]:
        case "hair":
            return "hair"
        case "arm" | "shirt":
            return "top"
        case "trousers" | "cuff" | "calf":
            return "bottoms"
        case "sneaker":
            return "shoes"
        case _:
            return "face"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    preset = parser.add_mutually_exclusive_group(required=True)
    for name in ("chibi", "jade", "shaun"):
        preset.add_argument("--" + name, dest="character", action="store_const", const=name)
    parser.add_argument(
        "--source-root", type=Path, default=DEFAULT_SOURCE_ROOT,
        help="Source-art checkout or its resources directory (default: sibling resources/).",
    )
    parser.add_argument("--output-dir", type=Path, required=True)
    args = parser.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
    character = args.character
    try:
        destination = checked_output_root(args.output_dir, PROJECT_ROOT)
        output_file = checked_output_path(destination / (character + ".glb"), destination, PROJECT_ROOT)
    except (OSError, ValueError) as exc:
        parser.error(str(exc))
    source_root = resolve_source_root(args.source_root)
    rig = bpy.data.objects["Armature"]
    if character == "chibi":
        parts = native_parts(bpy.data.objects["SKM_ChibiRunner"])
    else:
        scarf, hoodie, hands, mouth = split_native_wardrobe(rig)
        for obj in (scarf, hoodie, hands):
            bpy.data.objects.remove(obj, do_unlink=True)
        slots = jade_parts(rig, source_root) if character == "jade" else [
            (shaun_slot(obj), obj) for obj in add_shaun_parts(source_root, rig)
        ]
        originals = [obj for _, obj in slots]
        _fit_native_mouth(mouth, originals)
        slots = [(slot, obj) for slot, obj in slots if " | Smile | " not in obj.name]
        _remove_fixed_mouth(originals)
        for slot, obj in slots + [("face", mouth)]:
            obj.name = f"{slot} | {obj.name}"
        parts = [obj for _, obj in slots] + [mouth]
    _apply_game_unit_scale(rig, parts)
    uv_tools = runpy.run_path(str(PROJECT_ROOT / "tools" / "unwrap_missing_uvs.py"))
    uv_tools["unwrap_missing_uvs"](parts)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in parts + [rig]:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = rig
    destination.mkdir(parents=True, exist_ok=True)
    result = bpy.ops.export_scene.gltf(
        filepath=str(output_file), export_format="GLB",
        use_selection=True, export_animations=False, export_skins=True,
        export_morph=True, export_morph_normal=False,
    )
    if "FINISHED" not in result:
        raise RuntimeError(f"Failed to export {character}")


if __name__ == "__main__":
    main()
