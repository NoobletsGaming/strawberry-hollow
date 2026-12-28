"""Historical wardrobe fit proof for offline source-art review only.

--source-root accepts either the source-art checkout or its resources directory.
"""

from __future__ import annotations

import argparse
import bmesh
import json
import struct
import sys
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))
sys.dont_write_bytecode = True
from blender_common import iter_action_fcurves as _iter_action_fcurves
from blender_common import resolve_source_root as _resolve_source_root
from export_output_guard import checked_output_path, checked_output_root

import bpy
from mathutils import Matrix, Vector


PROJECT_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_SOURCE_ROOT = PROJECT_ROOT.parent / "source-art" / "resources"


def resolve_source_root(path):
    """Resolve wardrobe sources while preserving direct resources roots."""
    return _resolve_source_root(path, "characters")


# Repeatable evidence samples used by the fit review renders and Godot harness.
CLIP_FRAMES = {
    "standing": ("Anim_Chibi_Idle", 1),
    "sprint": ("Anim_Chibi_Sprint", 6),
    "overhead_hang": ("Anim_Chibi_LedgeHang", 45),
}
CHARACTER = "Shaun" if "--shaun" in sys.argv else "Jade"
MOUTH_OBJECT = f"{CHARACTER} | Mouth | native Chibi morph"
FIXED_MOUTH_OBJECTS = {
    f"{CHARACTER} | Smile | open",
    f"{CHARACTER} | Smile | rosy tongue",
}
MOUTH_DEPTH_COMPENSATION = {
    # The original head also deforms with these expression shapes. Jade's
    # contour is fixed, so preserve the native X/Z motion and ease only the
    # mouth's depth back in front of her static skin.
    "Expr_Happy": 0.70,
    "Expr_Focused": 0.40,
}


EXPECTED_SOURCE_VERTICES = 29868
EXPECTED_SOURCE_FACES = 29696


def _island_bounds(mesh, vertex_ids):
    coords = [mesh.vertices[index].co for index in vertex_ids]
    return tuple((round(min(point[axis] for point in coords), 1),
                  round(max(point[axis] for point in coords), 1))
                 for axis in range(3))


def _validate_island(mesh, face_ids_by_vertex_range, start, end, expected_bounds,
                     expected_material, label):
    if end > len(mesh.vertices) or end <= start:
        raise RuntimeError(f"Native source vertex range is invalid for {label}: [{start}, {end})")
    vertex_ids = set(range(start, end))
    bounds = _island_bounds(mesh, vertex_ids)
    if not face_ids_by_vertex_range[(start, end)]:
        raise RuntimeError(f"Native source vertex island has no faces: {label}")
    polygons = [mesh.polygons[index] for index in face_ids_by_vertex_range[(start, end)]]
    material_names = set()
    for poly in polygons:
        material = mesh.materials[poly.material_index] if poly.material_index < len(mesh.materials) else None
        material_names.add(material.name if material else "<missing>")
    if material_names != {expected_material}:
        raise RuntimeError(
            f"Unexpected materials in native island {label}: {material_names}; "
            f"expected only {expected_material}"
        )
    for axis, (actual, expected) in enumerate(zip(bounds, expected_bounds)):
        if abs(actual[0] - expected[0]) > 0.2 or abs(actual[1] - expected[1]) > 0.2:
            raise RuntimeError(
                f"Unexpected spatial bounds in native island {label} axis {axis}: "
                f"{bounds}; expected {expected_bounds}"
            )
    print("VALIDATED_SOURCE_ISLAND", label, {
        "vertices": end - start,
        "faces": len(polygons),
        "material": expected_material,
        "bounds_xyz": bounds,
    })
    return set(face_ids_by_vertex_range[(start, end)])


def _make_role_faces(source):
    mesh = source.data
    if len(mesh.vertices) != EXPECTED_SOURCE_VERTICES or len(mesh.polygons) != EXPECTED_SOURCE_FACES:
        raise RuntimeError(
            f"Unexpected native source topology: {len(mesh.vertices)} vertices / "
            f"{len(mesh.polygons)} faces; expected {EXPECTED_SOURCE_VERTICES} / "
            f"{EXPECTED_SOURCE_FACES}"
        )

    # Verified connected components from the native mesh are vertex-index
    # ranges. Assign polygons by their vertices and reject any component with a
    # face crossing an island boundary.
    ranges = {
        (8306, 8484): "M_Chibi_Mouth",
        (15090, 15560): "M_Chibi_HoodieMint",
        (15560, 15814): "M_Chibi_CreamTrim",
        (15814, 16348): "M_Chibi_CreamTrim",
        (16348, 17086): "M_Chibi_HoodieMintDark",
        (17086, 17448): "M_Chibi_CreamTrim",
        (17448, 17562): "M_Chibi_CreamTrim",
        (17562, 17740): "M_Chibi_ScarfPeach",
        (17740, 17854): "M_Chibi_CreamTrim",
        (17854, 18032): "M_Chibi_ScarfPeach",
        (18032, 18608): "M_Chibi_ScarfPeach",
        (18608, 18922): "M_Chibi_ScarfPeach",
        (18922, 19044): "M_Chibi_CreamTrim",
        (19044, 19226): "M_Chibi_ScarfPeach",
        (19226, 19480): "M_Chibi_HoodieMint",
        (19480, 19622): "M_Chibi_CreamTrim",
        (19622, 20156): "M_Chibi_ShortsLavender",
        (20156, 20458): "M_Chibi_ScarfPeach",
        (20458, 20820): "M_Chibi_Skin",
        (20820, 21122): "M_Chibi_Skin",
        (21122, 21376): "M_Chibi_HoodieMint",
        (21376, 21518): "M_Chibi_CreamTrim",
        (21518, 22052): "M_Chibi_ShortsLavender",
        (22052, 22354): "M_Chibi_ScarfPeach",
        (22354, 22716): "M_Chibi_Skin",
        (22716, 23018): "M_Chibi_Skin",
    }
    face_ids_by_range = {key: [] for key in ranges}
    vertex_to_range = {}
    for bounds in ranges:
        for vertex_id in range(*bounds):
            if vertex_id in vertex_to_range:
                raise RuntimeError(f"Overlapping native source vertex ranges: {bounds}")
            vertex_to_range[vertex_id] = bounds
    for poly in mesh.polygons:
        labels = {vertex_to_range.get(vertex_id) for vertex_id in poly.vertices
                  if vertex_id in vertex_to_range}
        if len(labels) > 1:
            raise RuntimeError(f"A native source face crosses semantic wardrobe islands: {poly.index}")
        if labels:
            bounds = next(iter(labels))
            if any(vertex_id not in vertex_to_range for vertex_id in poly.vertices):
                raise RuntimeError(f"A native source face crosses into an unselected island: {poly.index}")
            face_ids_by_range[bounds].append(poly.index)

    def validate(start, end, xyz_bounds, label):
        return _validate_island(mesh, face_ids_by_range, start, end,
                                xyz_bounds, ranges[(start, end)], label)

    hoodie = set()
    for start, end, xyz_bounds, label in (
        (15090, 15560, ((-16.6, 16.6), (-14.6, 14.0), (25.0, 56.6)), "hoodie torso"),
        (15560, 15814, ((-16.6, 16.6), (-14.5, 14.1), (23.7, 32.3)), "hoodie lower trim"),
        (15814, 16348, ((-8.4, 8.4), (-15.7, -11.5), (30.0, 37.9)), "hoodie front trim"),
        (16348, 17086, ((-11.4, 11.4), (4.5, 17.9), (43.5, 55.5)), "hoodie back panel"),
        (17086, 17448, ((-1.9, 1.9), (12.6, 15.0), (30.8, 44.1)), "hoodie rear trim"),
        (17448, 17562, ((2.9, 4.2), (-14.3, -9.4), (42.1, 51.6)), "right front shoulder trim"),
        (17562, 17740, ((2.9, 4.3), (-14.8, -13.4), (40.4, 42.5)), "right scarf shoulder seam"),
        (17740, 17854, ((-4.2, -2.9), (-14.3, -9.4), (42.1, 51.6)), "left front shoulder trim"),
        (17854, 18032, ((-4.3, -2.9), (-14.8, -13.4), (40.4, 42.5)), "left scarf shoulder seam"),
        (19226, 19480, ((7.0, 24.4), (-5.5, 6.0), (34.0, 51.4)), "right hoodie sleeve"),
        (19480, 19622, ((19.0, 25.5), (-3.8, 3.9), (32.8, 39.4)), "right sleeve cuff"),
        (21122, 21376, ((-24.4, -7.0), (-5.5, 6.0), (34.0, 51.4)), "left hoodie sleeve"),
        (21376, 21518, ((-25.5, -19.0), (-3.8, 3.9), (32.8, 39.4)), "left sleeve cuff"),
    ):
        hoodie |= validate(start, end, xyz_bounds, label)

    scarf = set()
    for start, end, xyz_bounds, label in (
        (18032, 18608, ((-14.1, 14.1), (-13.0, 13.6), (51.0, 58.2)), "scarf neck wrap"),
        (18608, 18922, ((-21.1, -5.1), (4.4, 43.1), (22.8, 57.0)), "scarf tail cloth"),
        (18922, 19044, ((-17.3, -5.4), (35.1, 38.9), (26.6, 30.8)), "scarf tail cream edging"),
        (19044, 19226, ((-19.0, -9.8), (2.7, 34.6), (36.2, 56.8)), "scarf tail fold"),
    ):
        scarf |= validate(start, end, xyz_bounds, label)

    mouth = validate(
        8306, 8484,
        ((-3.2, 3.2), (-25.0, -23.2), (65.6, 66.8)),
        "native Chibi mouth",
    )

    hands = set()
    for start, end, xyz_bounds, label in (
        (19622, 20156, ((22.4, 28.8), (-3.0, 3.0), (29.6, 36.0)), "right glove cuff"),
        (20156, 20458, ((25.1, 27.7), (-1.2, 2.0), (33.2, 35.9)), "right glove trim"),
        (20458, 20820, ((26.1, 29.9), (-2.1, 1.7), (28.9, 32.7)), "right hand palm"),
        (20820, 21122, ((24.8, 27.2), (-3.6, -1.2), (30.2, 32.6)), "right hand fingertips"),
        (21518, 22052, ((-28.8, -22.4), (-3.0, 3.0), (29.6, 36.0)), "left glove cuff"),
        (22052, 22354, ((-27.7, -25.1), (-1.2, 2.0), (33.2, 35.9)), "left glove trim"),
        (22354, 22716, ((-29.9, -26.1), (-2.1, 1.7), (28.9, 32.7)), "left hand palm"),
        (22716, 23018, ((-27.2, -24.8), (-3.6, -1.2), (30.2, 32.6)), "left hand fingertips"),
    ):
        hands |= validate(start, end, xyz_bounds, label)

    roles = {"scarf": scarf, "hoodie": hoodie, "hands": hands, "mouth": mouth}
    all_faces = set().union(*roles.values())
    if len(all_faces) != sum(map(len, roles.values())):
        raise RuntimeError("Native wardrobe source islands unexpectedly overlap")
    print("NATIVE_ROLE_FACES", {name: len(faces) for name, faces in roles.items()})
    return roles


def _copy_mesh_object(source, object_name):
    result = source.copy()
    result.data = source.data.copy()
    result.name = object_name
    result.data.name = object_name + " | mesh"
    for collection in source.users_collection:
        collection.objects.link(result)
    return result


def _retain_faces(obj, face_ids):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.faces.ensure_lookup_table()
    bm.faces.index_update()
    delete_faces = [face for face in bm.faces if face.index not in face_ids]
    bmesh.ops.delete(bm, geom=delete_faces, context='FACES')
    loose_edges = [edge for edge in bm.edges if not edge.link_faces]
    if loose_edges:
        bmesh.ops.delete(bm, geom=loose_edges, context='EDGES')
    loose_verts = [vert for vert in bm.verts if not vert.link_edges]
    if loose_verts:
        bmesh.ops.delete(bm, geom=loose_verts, context='VERTS')
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()
    obj.data.name = obj.name + " | mesh"
    if not obj.data.polygons:
        raise RuntimeError(f"Face isolation produced an empty mesh: {obj.name}")


def _compact_material_slots(obj, preferred_first=None):
    used_indices = sorted({poly.material_index for poly in obj.data.polygons})
    old_materials = list(obj.data.materials)
    if preferred_first:
        preferred = next((index for index in used_indices
                          if old_materials[index] and old_materials[index].name == preferred_first), None)
        if preferred is None:
            raise RuntimeError(f"{obj.name} has no used {preferred_first} material surface")
        used_indices = [preferred] + [index for index in used_indices if index != preferred]
    remap = {old_index: new_index for new_index, old_index in enumerate(used_indices)}
    remapped_indices = [remap[poly.material_index] for poly in obj.data.polygons]
    obj.data.materials.clear()
    for index in used_indices:
        obj.data.materials.append(old_materials[index])
    for poly, material_index in zip(obj.data.polygons, remapped_indices):
        poly.material_index = material_index
    obj.data.update()


def split_native_wardrobe(rig):
    source = bpy.data.objects.get("SKM_ChibiRunner")
    if source is None or source.type != 'MESH':
        raise RuntimeError("Expected native skinned mesh SKM_ChibiRunner")
    roles = _make_role_faces(source)

    hoodie = _copy_mesh_object(source, "01 | Hoodie and sleeves | native")
    hands = _copy_mesh_object(source, "02 | Hands | native")
    mouth = _copy_mesh_object(source, MOUTH_OBJECT)

    # Keep the source object in its original collection and object position so
    # the scarf surface is the first exported MeshInstance3D for the binder.
    source.name = "00 | Scarf | native canonical mesh"
    source.data.name = source.name + " | mesh"
    _retain_faces(source, roles["scarf"])
    _retain_faces(hoodie, roles["hoodie"])
    _retain_faces(hands, roles["hands"])
    _retain_faces(mouth, roles["mouth"])
    # Keep the semantic scarf material as surface zero for Godot's body-scarf
    # binder. All original material datablocks and their atlas textures remain.
    _compact_material_slots(source, "M_Chibi_ScarfPeach")
    _compact_material_slots(hoodie)
    _compact_material_slots(hands)
    _compact_material_slots(mouth, "M_Chibi_Mouth")
    mouth["wardrobe_character"] = CHARACTER
    mouth["wardrobe_role"] = "native_mouth"

    for obj in (source, hoodie, hands, mouth):
        if obj.parent != rig:
            obj.parent = rig
        armature_modifiers = [mod for mod in obj.modifiers if mod.type == 'ARMATURE']
        if not armature_modifiers:
            mod = obj.modifiers.new("Native Chibi armature", 'ARMATURE')
            mod.object = rig
        else:
            for mod in armature_modifiers:
                mod.object = rig
    return [source, hoodie, hands, mouth]


def _fit_native_mouth(mouth_obj, mixed_parts, forward_offset=0.65):
    target = next((obj for obj in mixed_parts if obj.name == f"{CHARACTER} | Smile | open"), None)
    if target is None:
        raise RuntimeError("Cannot position the native mouth without the authored smile placement reference")
    if mouth_obj.data.shape_keys is None:
        raise RuntimeError("Extracted native mouth lost its expression shape keys")
    required_keys = {
        "Blink_L", "Blink_R", "Expr_Happy", "Expr_Focused", "Expr_Effort", "Expr_Surprised",
    }
    key_names = {key.name for key in mouth_obj.data.shape_keys.key_blocks}
    missing_keys = required_keys - key_names
    if missing_keys:
        raise RuntimeError(f"Native mouth is missing shape keys: {sorted(missing_keys)}")
    if (not mouth_obj.data.materials or not mouth_obj.data.materials[0]
            or mouth_obj.data.materials[0].name != "M_Chibi_Mouth"):
        raise RuntimeError("Native mouth must retain M_Chibi_Mouth as its first surface")

    source_coords = [vertex.co.copy() for vertex in mouth_obj.data.vertices]
    source_center = Vector(tuple(
        (min(point[axis] for point in source_coords) + max(point[axis] for point in source_coords)) * 0.5
        for axis in range(3)
    ))
    target_points = [target.matrix_world @ vertex.co for vertex in target.data.vertices]
    target_center_world = Vector(tuple(
        (min(point[axis] for point in target_points) + max(point[axis] for point in target_points)) * 0.5
        for axis in range(3)
    ))
    # Keep the native dimensions intact. A small forward offset puts its front
    # surface just ahead of the fitted face at the mouth, including at the
    # expression shape-key extremes.
    target_center_world.y -= forward_offset
    target_center_local = mouth_obj.matrix_world.inverted_safe() @ target_center_world
    offset = target_center_local - source_center
    mouth_obj.data.transform(Matrix.Translation(offset), shape_keys=True)
    shape_keys = mouth_obj.data.shape_keys.key_blocks
    for key_name, depth in MOUTH_DEPTH_COMPENSATION.items():
        key = shape_keys.get(key_name)
        if key is None:
            raise RuntimeError(f"Native mouth lost depth-compensated shape key {key_name}")
        for point in key.data:
            point.co.y -= depth
    mouth_obj.data.update()
    mouth_obj["native_mouth_positioning"] = "basis center aligned to authored smile; shifted forward from skin"
    mouth_obj["native_mouth_offset_xyz"] = tuple(float(value) for value in offset)
    mouth_obj["native_mouth_shape_keys"] = sorted(required_keys)
    print("FITTED_NATIVE_MOUTH", {
        "node": mouth_obj.name,
        "material": mouth_obj.data.materials[0].name,
        "keys": sorted(key_names),
        "depth_compensation": MOUTH_DEPTH_COMPENSATION,
        "offset_xyz": tuple(round(value, 4) for value in offset),
        "target_center_world": tuple(round(value, 4) for value in target_center_world),
    })


def _remove_fixed_mouth(mixed_parts):
    fixed = {obj.name: obj for obj in mixed_parts if obj and obj.name in FIXED_MOUTH_OBJECTS}
    if set(fixed) != FIXED_MOUTH_OBJECTS:
        raise RuntimeError(
            f"Expected fixed mouth meshes {sorted(FIXED_MOUTH_OBJECTS)}, found {sorted(fixed)}"
        )
    result = [obj for obj in mixed_parts if obj.name not in FIXED_MOUTH_OBJECTS]
    for obj in fixed.values():
        bpy.data.objects.remove(obj, do_unlink=True)
    if any(obj.name in FIXED_MOUTH_OBJECTS for obj in bpy.context.scene.objects):
        raise RuntimeError("A fixed smile object remains visible in the mixed scene")
    print("REMOVED_FIXED_JADE_MOUTH", sorted(fixed))
    return result


def _ensure_animation_state(rig, frame=1):
    animation = rig.animation_data_create()
    animation.use_nla = False
    idle = bpy.data.actions.get(CLIP_FRAMES["standing"][0])
    if idle is None:
        raise RuntimeError("Native idle action is missing")
    animation.action = idle
    if idle.slots:
        animation.action_slot = idle.slots[0]
    rig.data.pose_position = 'POSE'
    bpy.context.scene.frame_set(frame)


def _set_review_view():
    target = Vector((0.0, 0.0, 56.0))
    eye = Vector((80.0, -225.0, 79.0))
    rotation = (target - eye).to_track_quat('-Z', 'Y')
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type != 'VIEW_3D':
                continue
            space = area.spaces.active
            space.region_3d.view_location = target
            space.region_3d.view_rotation = rotation
            space.region_3d.view_distance = 180.0
            space.region_3d.view_perspective = 'ORTHO'
            space.overlay.show_overlays = False
            space.shading.type = 'SOLID'
            space.shading.color_type = 'MATERIAL'
            space.shading.light = 'STUDIO'
            space.shading.show_shadows = True
            space.shading.show_cavity = True


def _convert_curves_for_gltf(objects):
    curves = [obj for obj in objects if obj and obj.type == 'CURVE']
    if not curves:
        return
    bpy.ops.object.select_all(action='DESELECT')
    for obj in curves:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = curves[0]
    bpy.ops.object.convert(target='MESH', keep_original=False)
    for obj in curves:
        if obj.type != 'MESH':
            raise RuntimeError(f"Curve conversion failed for {obj.name}")


def _apply_game_unit_scale(rig, export_objects, factor=0.01):
    """Convert the Blender authoring centimeters to the game's meters.

    This mirrors tools/export_parkour_assets.py: scale the armature rest data,
    mesh vertices, and pose-bone location curves. Blender's glTF exporter then
    computes the corresponding inverse bind matrices from the scaled rest data.
    The editable proof was saved earlier at its native authoring scale.
    """
    scale_matrix = Matrix.Scale(factor, 4)
    rig.data.transform(scale_matrix)
    for obj in export_objects:
        if obj.type != 'MESH':
            continue
        if obj.data.users > 1:
            obj.data = obj.data.copy()
        world = obj.matrix_world.copy()
        obj.data.transform(scale_matrix, shape_keys=True)
        obj.data.update()
        world.translation *= factor
        obj.matrix_world = world
    for action in bpy.data.actions:
        if not action.name.startswith("Anim_Chibi_"):
            continue
        for curve in _iter_action_fcurves(action):
            if curve.data_path.startswith("pose.bones[") and curve.data_path.endswith(".location"):
                for key in curve.keyframe_points:
                    key.co[1] *= factor
                    key.handle_left[1] *= factor
                    key.handle_right[1] *= factor
    bpy.context.view_layer.update()
    print("APPLIED_GAME_UNIT_SCALE", factor,
          "armature_pelvis", tuple(round(value, 5) for value in rig.data.bones["pelvis"].head_local))


def _glb_animations(path):
    with path.open('rb') as stream:
        magic, version, total_length = struct.unpack('<III', stream.read(12))
        if magic != 0x46546C67 or version != 2 or total_length != path.stat().st_size:
            raise RuntimeError("Exported file is not a valid GLB 2.0 container")
        chunk_length, chunk_type = struct.unpack('<II', stream.read(8))
        if chunk_type != 0x4E4F534A:
            raise RuntimeError("GLB JSON chunk is missing")
        document = json.loads(stream.read(chunk_length).decode('utf-8'))
    return [entry.get('name', '') for entry in document.get('animations', [])]


def _validate_glb_native_mouth(path):
    with path.open('rb') as stream:
        stream.seek(12)
        chunk_length, chunk_type = struct.unpack('<II', stream.read(8))
        if chunk_type != 0x4E4F534A:
            raise RuntimeError("GLB JSON chunk is missing during mouth validation")
        document = json.loads(stream.read(chunk_length).decode('utf-8'))
    nodes = document.get('nodes', [])
    matches = [node for node in nodes if node.get('name') == MOUTH_OBJECT]
    if len(matches) != 1 or 'mesh' not in matches[0]:
        raise RuntimeError(f"GLB must contain one mesh node named {MOUTH_OBJECT}")
    mesh = document['meshes'][matches[0]['mesh']]
    targets = mesh.get('extras', {}).get('targetNames', [])
    required_keys = {
        "Blink_L", "Blink_R", "Expr_Happy", "Expr_Focused", "Expr_Effort", "Expr_Surprised",
    }
    missing_keys = required_keys - set(targets)
    if missing_keys:
        raise RuntimeError(f"Exported native mouth is missing morph targets: {sorted(missing_keys)}")
    surface_materials = [
        document['materials'][primitive['material']].get('name', '')
        for primitive in mesh.get('primitives', [])
        if 'material' in primitive
    ]
    if "M_Chibi_Mouth" not in surface_materials:
        raise RuntimeError("Exported native mouth is missing its M_Chibi_Mouth material surface")
    fixed_names = FIXED_MOUTH_OBJECTS & {node.get('name', '') for node in nodes}
    if fixed_names:
        raise RuntimeError(f"Static mouth objects were not removed from GLB: {sorted(fixed_names)}")
    print("VALIDATED_GLB_NATIVE_MOUTH", {
        "node": matches[0]['name'],
        "surface_materials": surface_materials,
        "morph_targets": targets,
    })


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--source-root", type=Path, default=DEFAULT_SOURCE_ROOT,
        help="Source-art checkout or its resources directory (default: sibling resources/).",
    )
    parser.add_argument("--output-dir", type=Path, required=True, help="Separate offline review directory.")
    parser.add_argument("--shaun", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
    source_root = resolve_source_root(args.source_root)
    try:
        output_dir = checked_output_root(args.output_dir, PROJECT_ROOT)
    except (OSError, ValueError) as exc:
        parser.error(str(exc))
    name = "Shaun fit" if args.shaun else "Mixed fit"
    try:
        proof_blend = checked_output_path(output_dir / (name + ".blend"), output_dir, PROJECT_ROOT)
        glb_path = checked_output_path(output_dir / (name + ".glb"), output_dir, PROJECT_ROOT)
    except (OSError, ValueError) as exc:
        parser.error(str(exc))
    expected = source_root / "characters/chibi/ChibiRunner.blend"
    if not bpy.data.filepath or Path(bpy.data.filepath).resolve() != expected:
        bpy.ops.wm.open_mainfile(filepath=str(expected))

    scene = bpy.context.scene
    rig = bpy.data.objects.get("Armature")
    if rig is None or rig.type != 'ARMATURE':
        raise RuntimeError("Expected native Chibi armature object Armature")

    core_parts = split_native_wardrobe(rig)

    wardrobe_dir = Path(__file__).resolve().parent
    if str(wardrobe_dir) not in sys.path:
        sys.path.insert(0, str(wardrobe_dir))
    try:
        from fit_parts import add_mixed_parts, add_shaun_parts
    except ImportError as exc:
        raise RuntimeError(f"Missing wardrobe module at {wardrobe_dir / 'fit_parts.py'}") from exc

    if CHARACTER == "Shaun":
        for obj in core_parts[:3]:
            bpy.data.objects.remove(obj, do_unlink=True)
        core_parts = core_parts[3:]
        mixed_parts = add_shaun_parts(source_root, rig)
    else:
        mixed_parts = add_mixed_parts(source_root, rig)
    if not isinstance(mixed_parts, (list, tuple)) or not mixed_parts:
        raise RuntimeError("fit_parts.add_mixed_parts returned no renderable objects")
    mixed_parts = list(mixed_parts)
    mouth_obj = next((obj for obj in core_parts if obj.name == MOUTH_OBJECT), None)
    if mouth_obj is None:
        raise RuntimeError("Native mouth extraction did not produce the requested node")
    _fit_native_mouth(mouth_obj, mixed_parts)
    mixed_parts = _remove_fixed_mouth(mixed_parts)
    renderables = [obj for obj in mixed_parts if obj and obj.type in {'MESH', 'CURVE'}]
    if len(renderables) != len(mixed_parts):
        skipped = [obj.name for obj in mixed_parts if not obj or obj.type not in {'MESH', 'CURVE'}]
        print("IGNORED_NON_RENDERABLE_PARTS", skipped)
    if not renderables:
        raise RuntimeError("fit_parts returned no mesh or curve objects")

    _ensure_animation_state(rig)
    _set_review_view()
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.preferences.filepaths.save_version = 0
    proof_blend.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(proof_blend))
    print("SAVED_MODULAR_MASTER", str(proof_blend))

    # Export a temporary, flattened GLB for the Godot animation harness. The
    # editable proof above retains curves as authored, while GLB gets meshes.
    _convert_curves_for_gltf(renderables)
    export_objects = core_parts + renderables
    if rig not in export_objects:
        export_objects.append(rig)
    _apply_game_unit_scale(rig, export_objects)
    bpy.ops.object.select_all(action='DESELECT')
    for obj in export_objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = rig
    output_dir.mkdir(parents=True, exist_ok=True)
    result = bpy.ops.export_scene.gltf(
        filepath=str(glb_path),
        export_format='GLB',
        use_selection=True,
        export_animations=True,
        export_animation_mode='ACTIONS',
        export_nla_strips=False,
        export_skins=True,
        export_morph=True,
        export_morph_normal=False,
        export_force_sampling=True,
    )
    if 'FINISHED' not in result or not glb_path.exists():
        raise RuntimeError(f"Blender glTF export failed: {result}")

    exported_animations = _glb_animations(glb_path)
    required_actions = [action for action, _frame in CLIP_FRAMES.values()]
    missing = [action for action in required_actions if action not in exported_animations]
    if missing:
        print("GLB_ANIMATION_NAMES", exported_animations)
        raise RuntimeError(f"GLB is missing required action clips: {', '.join(missing)}")
    _validate_glb_native_mouth(glb_path)
    print("EXPORTED_GLB", str(glb_path))
    print("EXPORTED_ANIMATION_COUNT", len(exported_animations))
    print("REVIEW_CLIP_FRAMES", CLIP_FRAMES)
    print("GLB_FIRST_MESH_OBJECT", core_parts[0].name)


if __name__ == '__main__':
    main()
