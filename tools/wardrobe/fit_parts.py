"""Append and bind Jade's head pieces and Shaun's lower outfit to Chibi's rig.

The source masters remain untouched. All imported geometry retains its
authoring-space position and receives an Armature modifier with explicit
weights for the original ``ChibiRunner.blend`` deform bones.
"""

from collections import defaultdict
import math
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector


JADE_OBJECTS = (
    "Face | Chibi head contour",
    "Neck | Chibi neck joint",
    "Ears | rounded",
    "Nose | button",
    "Eye ink",
    "Catchlights",
    "Upper lid",
    "Eyebrow",
    "Rosy cheek",
    "Spectacles |",
    "Smile |",
    "Gold stud",
    "Hair |",
)

SHAUN_OBJECTS = (
    "Chinos | cropped sage body",
    "Calf |",
    "Chino |",
    "Sneaker |",
)
SHAUN_REVIEW_OBJECTS = SHAUN_OBJECTS + tuple(
    prefix for prefix in JADE_OBJECTS if prefix not in ("Spectacles |", "Gold stud")
) + ("Camp shirt |", "Sleeve |", "Arm |", "Hand |", "Torso |")

_HEAD_BONES = ("head", "neck_01", "spine_02", "spine_01", "pelvis")
_SIDE_BONES = ("clavicle_l", "upperarm_l", "lowerarm_l",
               "clavicle_r", "upperarm_r", "lowerarm_r")
_LOWER_BONES = ("thigh_l", "thigh_r", "calf_l", "calf_r",
                "foot_l", "foot_r", "ball_l", "ball_r")

HAIR_SWAY_SHAPES = (
    "HairSway_PosX",
    "HairSway_NegX",
    "HairSway_PosY",
    "HairSway_NegY",
)
HAIR_SWAY_MAX_OFFSET = 3.2


def _smoothstep(value):
    value = max(0.0, min(1.0, value))
    return value * value * (3.0 - 2.0 * value)


def _matches(name, prefixes):
    return any(name.startswith(prefix) for prefix in prefixes)


def _parts_collection(scene):
    collection = bpy.data.collections.get("Wardrobe | Mixed Fit Parts")
    if collection is None:
        collection = bpy.data.collections.new("Wardrobe | Mixed Fit Parts")
    if collection.name not in scene.collection.children:
        scene.collection.children.link(collection)
    return collection


def _clear_previous_parts(scene):
    for obj in list(scene.objects):
        if obj.get("wardrobe_fit_parts", False):
            bpy.data.objects.remove(obj, do_unlink=True)


def _append_objects(filepath, prefixes, character, collection):
    if not filepath.is_file():
        raise FileNotFoundError(f"Wardrobe master is missing: {filepath}")
    with bpy.data.libraries.load(str(filepath), link=False) as (source, destination):
        names = [name for name in source.objects if _matches(name, prefixes)]
        if not names:
            raise RuntimeError(f"No {character} wardrobe objects matched in {filepath.name}")
        destination.objects = names

    result = []
    for obj in destination.objects:
        if obj is None:
            continue
        collection.objects.link(obj)
        old_world = obj.matrix_world.copy()
        if obj.parent is not None:
            obj.parent = None
            obj.matrix_world = old_world
        if not obj.name.startswith(f"{character} |"):
            obj.name = f"{character} | {obj.name}"
        obj["wardrobe_fit_parts"] = True
        obj["wardrobe_character"] = character
        result.append(obj)
    return result


def _convert_renderable(obj):
    """Make curved glasses and shoe stitching deformable mesh objects."""
    if obj.type not in {"CURVE", "SURFACE", "FONT"}:
        return obj
    if bpy.context.object and bpy.context.object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    world = obj.matrix_world.copy()
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.convert(target="MESH")
    converted = bpy.context.view_layer.objects.active
    converted.matrix_world = world
    return converted


def _apply_hair_review_decimate(obj):
    """Apply the review-only reduction on this appended hair copy, if present."""
    modifier = next((
        mod for mod in obj.modifiers
        if mod.type == "DECIMATE" and "review" in mod.name.lower()
    ), None)
    if modifier is None:
        modifier = obj.modifiers.new("Wardrobe hair review decimate", "DECIMATE")
        modifier.ratio = 0.085
    if bpy.context.object and bpy.context.object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    changed = obj.data.validate(verbose=False, clean_customdata=True)
    obj["wardrobe_hair_review_faces"] = len(obj.data.polygons)
    obj["wardrobe_hair_mesh_validated"] = True
    obj["wardrobe_hair_validation_repaired"] = bool(changed)


def _fit_hair_rest_shape(obj):
    """Ease lower locks behind the scarf and clear of the resting arm silhouette."""
    inverse = obj.matrix_world.inverted_safe()
    eased = 0
    tip_vertices = 0
    max_tip_shift = 0.0
    for vertex in obj.data.vertices:
        point = obj.matrix_world @ vertex.co
        original = point.copy()
        low_hair = _smoothstep((58.0 - point.z) / 22.0)
        back = _smoothstep((point.y - 10.0) / 15.0)
        side = _smoothstep((abs(point.x) - 13.0) / 15.0)
        if low_hair <= 0.0:
            continue
        # Rear locks sit just behind the scarf, while the side locks flare
        # outward by a small amount around the upper arms.
        point.y += 1.35 * low_hair * back
        point.x += (1.05 * low_hair * side * (1.0 - 0.45 * back)
                    * (1.0 if point.x >= 0.0 else -1.0))
        # Lift both low sidelock tips behind the hand/forearm. Smooth windows
        # cover the observed contact zone and taper to zero around the wave.
        abs_x = abs(point.x)
        tip_x = _smoothstep((abs_x - 18.0) / 4.0) * (1.0 - _smoothstep((abs_x - 26.0) / 4.0))
        tip_y = _smoothstep((point.y - 3.0) / 3.0) * (1.0 - _smoothstep((point.y - 9.0) / 3.0))
        tip_z = _smoothstep((point.z - 34.0) / 4.0) * (1.0 - _smoothstep((point.z - 41.0) / 4.0))
        tip = tip_x * tip_y * tip_z
        point.y += 2.5 * tip
        point.z += 2.5 * tip
        if tip > 0.01:
            tip_vertices += 1
            max_tip_shift = max(max_tip_shift, 2.5 * tip)
        if (point - original).length > 0.01:
            eased += 1
        vertex.co = inverse @ point
    obj.data.update()
    obj["wardrobe_hair_rest_fit"] = "back locks offset; low sidelock tips lifted behind forearms"
    obj["wardrobe_hair_fit_vertices"] = eased
    obj["wardrobe_hair_sidelock_vertices"] = tip_vertices
    obj["wardrobe_hair_sidelock_max_shift"] = max_tip_shift


def _add_hair_sway_shape_keys(obj):
    """Add gentle, tip-only gust shapes to the appended hair copy.

    The crown and curtain fringe remain fixed. Lower side and rear locks ease
    toward four authored local directions, with the largest offset only at
    the long tips. The source Jade master is never changed.
    """
    if obj.data.shape_keys is not None:
        existing = {key.name for key in obj.data.shape_keys.key_blocks}
        if set(HAIR_SWAY_SHAPES).issubset(existing):
            return
        raise RuntimeError(
            f"Hair copy {obj.name!r} already has unexpected shape keys: {sorted(existing)}"
        )

    basis = obj.shape_key_add(name="Basis", from_mix=False)
    shape_blocks = {
        name: obj.shape_key_add(name=name, from_mix=False)
        for name in HAIR_SWAY_SHAPES
    }
    world_matrix = obj.matrix_world.copy()
    inverse_basis = world_matrix.inverted_safe().to_3x3()
    for vertex in obj.data.vertices:
        point = world_matrix @ vertex.co
        # Hair below the jaw gains displacement gradually down the length.
        # The soft lateral/rear mask includes the side locks and back waves,
        # but leaves the face-framing fringe and crown anchored.
        low = _smoothstep((77.0 - point.z) / 31.0)
        side_lock = _smoothstep((abs(point.x) - 9.0) / 12.0)
        rear_lock = 0.82 * _smoothstep((point.y - 2.0) / 10.0)
        lock = max(side_lock, rear_lock)
        influence = low * lock
        if influence <= 1e-5:
            continue

        # A slight cross-flow curl preserves the sculpted S-wave silhouette
        # while a gust moves the lower locks as a continuous shape.
        phase = math.sin((point.z - 36.0) * 0.11 + (1.0 if point.x >= 0.0 else -1.0) * 0.55)
        curve = influence * phase * 0.32
        base = basis.data[vertex.index].co
        for name, key in shape_blocks.items():
            axis = name.removeprefix("HairSway_")
            sign = 1.0 if axis.startswith("Pos") else -1.0
            if axis.endswith("X"):
                offset_world = Vector((
                    sign * HAIR_SWAY_MAX_OFFSET * influence,
                    curve * sign,
                    0.12 * HAIR_SWAY_MAX_OFFSET * influence,
                ))
            else:
                offset_world = Vector((
                    -curve * sign,
                    sign * HAIR_SWAY_MAX_OFFSET * influence,
                    0.12 * HAIR_SWAY_MAX_OFFSET * influence,
                ))
            key.data[vertex.index].co = base + inverse_basis @ offset_world

    obj.data.update()
    obj["wardrobe_hair_sway_shapes"] = ",".join(HAIR_SWAY_SHAPES)
    obj["wardrobe_hair_sway_max_offset"] = HAIR_SWAY_MAX_OFFSET
    obj["wardrobe_hair_sway_anchored_crown"] = True


def _hair_weights(point):
    z = point.z
    if z >= 72.0:
        weights = {"head": 1.0}
    elif z >= 58.0:
        t = (72.0 - z) / 14.0
        weights = {"head": 1.0 - 0.45 * t, "neck_01": 0.45 * t}
    elif z >= 50.0:
        t = (58.0 - z) / 8.0
        weights = {
            "head": 0.55 * (1.0 - t),
            "neck_01": 0.45 + 0.20 * t,
            "spine_02": 0.35 * t,
        }
    elif z >= 44.0:
        t = (50.0 - z) / 6.0
        weights = {
            "neck_01": 0.65 * (1.0 - t),
            "spine_02": 0.35 * (1.0 - t) + 0.70 * t,
            "spine_01": 0.30 * t,
        }
    elif z >= 34.5:
        t = (44.0 - z) / 9.5
        weights = {
            "spine_02": 0.70 * (1.0 - t),
            "spine_01": 0.30 * (1.0 - t) + 0.70 * t,
            "pelvis": 0.30 * t,
        }
    else:
        weights = {"pelvis": 1.0}

    # Lateral locks get only a mild, continuously blended shoulder influence.
    # The lower lengths stay on the smooth head/spine/pelvis chain, avoiding
    # abrupt upperarm/lowerarm switches at the elbow.
    side = _smoothstep((abs(point.x) - 15.0) / 13.0)
    shoulder = 0.12 * side * _smoothstep((z - 38.0) / 8.0) * (1.0 - _smoothstep((z - 51.0) / 7.0))
    if shoulder > 0.001:
        bone = "clavicle_l" if point.x >= 0.0 else "clavicle_r"
        weights = {name: value * (1.0 - shoulder) for name, value in weights.items()}
        weights[bone] = weights.get(bone, 0.0) + shoulder
    total = sum(weights.values())
    return {name: value / total for name, value in weights.items() if value > 0.001}


def _neck_weights(point):
    z = point.z
    if z >= 62.0:
        return {"head": 1.0}
    if z >= 57.0:
        head = 0.72 * _smoothstep((z - 57.0) / 5.0)
        return {"head": head, "neck_01": 1.0 - head}
    if z >= 53.5:
        return {"neck_01": 1.0}
    spine = 0.78 * _smoothstep((53.5 - z) / 3.5)
    return {"neck_01": 1.0 - spine, "spine_02": spine}


def _pants_weights(point):
    z = point.z
    if z >= 21.0 and abs(point.x) < 2.7:
        return {"pelvis": 1.0}
    thigh = "thigh_l" if point.x >= 0.0 else "thigh_r"
    if z >= 21.0:
        pelvis = _smoothstep((z - 21.0) / 5.0)
        return {"pelvis": pelvis, thigh: 1.0 - pelvis}
    calf = 1.0 - _smoothstep((z - 14.5) / 3.4)
    return {thigh: 1.0 - calf, f"calf_{_limb_side(point)}": calf}


def _limb_side(point):
    return "l" if point.x >= 0.0 else "r"


def _calf_weights(point):
    side = _limb_side(point)
    foot_weight = 1.0 - _smoothstep((point.z - 7.0) / 1.25)
    return {f"calf_{side}": 1.0 - foot_weight, f"foot_{side}": foot_weight}


def _foot_weights(point):
    side = _limb_side(point)
    ball = _smoothstep((-point.y - 3.5) / 2.5)
    return {f"foot_{side}": 1.0 - ball, f"ball_{side}": ball}


def _weights_for(character, role, point):
    if character == "Jade":
        if role == "hair":
            return _hair_weights(point)
        if role == "neck":
            return _neck_weights(point)
        return {"head": 1.0}
    if role == "neck":
        return _neck_weights(point)
    if role == "trousers":
        return _pants_weights(point)
    if role == "calf":
        return _calf_weights(point)
    if role == "cuff":
        return _pants_weights(point)
    if role == "sneaker":
        return _foot_weights(point)
    if role == "skirt":
        # Both sides follow the pelvis at the waist and share opposite leg
        # influence near the center so the single skirt cannot split.
        pelvis = _smoothstep((point.z - 12.0) / 13.0)
        left = _smoothstep((point.x + 8.0) / 16.0)
        return {"pelvis": pelvis, "thigh_l": left * (1.0 - pelvis),
                "thigh_r": (1.0 - left) * (1.0 - pelvis)}
    if role == "leg":
        return _pants_weights(point) if point.z >= 12.0 else _calf_weights(point)
    if role == "shirt":
        waist = _smoothstep((point.z - 25.0) / 19.0)
        return {"spine_01": 1.0 - waist, "spine_02": waist}
    if role == "arm":
        side = _limb_side(point)
        reach = 0.5 * (abs(point.x) + 58.4 - point.z)
        shoulder = _smoothstep((reach - 8.0) / 5.0)
        elbow = _smoothstep((reach - 14.2) / 6.0)
        wrist = _smoothstep((reach - 20.7) / 5.0)
        return {
            "spine_02": 1.0 - shoulder,
            f"upperarm_{side}": shoulder * (1.0 - elbow),
            f"lowerarm_{side}": elbow * (1.0 - wrist),
            f"hand_{side}": wrist,
        }
    raise RuntimeError(f"No wardrobe weighting rule for {character} {role}")


def _role_for(character, source_name):
    if character == "Jade":
        if source_name.startswith("Hair |"):
            return "hair"
        if source_name.startswith("Neck |"):
            return "neck"
        if source_name.startswith("Face |"):
            return "head_skin_overlay"
        if source_name.startswith("Spectacles |"):
            return "glasses"
        return "face_detail"
    if source_name.startswith("Chinos |"):
        return "trousers"
    if source_name.startswith("Calf |"):
        return "calf"
    if source_name.startswith("Chino |"):
        return "cuff"
    if source_name.startswith("Sneaker |"):
        return "sneaker"
    raise RuntimeError(f"Unclassified wardrobe object: {source_name}")


def _sculpt_shaun_curls(objects):
    """Merge shallow overlapping curls into the chestnut crown."""
    hair = [obj for obj in objects if obj.name.startswith("Shaun | Hair |")]
    crown = next(obj for obj in hair if "underlayer" in obj.name)
    material = crown.data.materials[0].copy()
    material.name = "Shaun | satin chestnut"
    for node in material.node_tree.nodes:
        if node.type == "BSDF_PRINCIPLED":
            node.inputs["Roughness"].default_value = 0.56
            node.inputs["Specular IOR Level"].default_value = 0.29
    center = Vector((0.0, 1.4, 84.0))
    bpy.ops.object.select_all(action="DESELECT")
    for index, obj in enumerate(hair):
        matrix = obj.matrix_world
        inverse = matrix.inverted_safe()
        for vertex in obj.data.vertices:
            point = matrix @ vertex.co
            if obj != crown:
                # Flatten the cylindrical locks toward the scalp, with varied relief.
                direction = (point - center).normalized()
                depth = (2.2 if "forelock" in obj.name else 3.1) + 0.7 * math.sin(index * 2.39)
                point -= direction * depth
                vertex.co = inverse @ point
        obj.select_set(True)
    bpy.context.view_layer.objects.active = crown
    bpy.ops.object.join()
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    crown.data.remesh_voxel_size = 0.49
    bpy.ops.object.voxel_remesh()
    smooth = crown.modifiers.new("Soften curl joins", "SMOOTH")
    smooth.factor = 0.65
    smooth.iterations = 16
    bpy.ops.object.modifier_apply(modifier=smooth.name)
    mesh = bmesh.new()
    mesh.from_mesh(crown.data)
    remaining = set(mesh.verts)
    islands = []
    while remaining:
        seed = remaining.pop()
        island = [seed]
        for vertex in island:
            for edge in vertex.link_edges:
                neighbor = edge.other_vert(vertex)
                if neighbor in remaining:
                    remaining.remove(neighbor)
                    island.append(neighbor)
        islands.append(island)
    islands.sort(key=len, reverse=True)
    bmesh.ops.delete(mesh, geom=[v for island in islands[1:] for v in island], context="VERTS")
    mesh.to_mesh(crown.data)
    mesh.free()
    reduce = crown.modifiers.new("Simplify connected curls", "DECIMATE")
    reduce.ratio = 0.44
    bpy.ops.object.modifier_apply(modifier=reduce.name)
    crown.data.validate()
    crown.data.materials.clear()
    crown.data.materials.append(material)
    for polygon in crown.data.polygons:
        polygon.use_smooth = True
    crown.name = "Shaun | Hair | connected chestnut curls"
    return crown


def _add_shaun_tip_shapes(hair):
    basis = hair.shape_key_add(name="Basis", from_mix=False)
    directions = (Vector((1, 0, 0)), Vector((-1, 0, 0)), Vector((0, 1, 0)), Vector((0, -1, 0)))
    for name, direction in zip(HAIR_SWAY_SHAPES, directions):
        target = hair.shape_key_add(name=name, from_mix=False)
        for index, vertex in enumerate(basis.data):
            point = vertex.co
            height = _smoothstep((point.z - 91.0) / 20.0)
            relief = _smoothstep(((point - Vector((0, 1.4, 84))).length - 23.0) / 11.0)
            target.data[index].co = point + (direction * 2.3 + Vector((0, 0, 0.8))) * height * relief


def add_shaun_parts(source_root, rig):
    collection = _parts_collection(bpy.context.scene)
    source = Path(source_root) / "characters" / "shaun" / "Shaun.blend"
    objects = _append_objects(source, SHAUN_REVIEW_OBJECTS, "Shaun", collection)
    parts = [_convert_renderable(obj) for obj in objects if not obj.name.startswith("Shaun | Hair |")]
    hair = _sculpt_shaun_curls(objects)
    _add_shaun_tip_shapes(hair)
    for obj in parts + [hair]:
        name = obj.name.split(" | ", 1)[1]
        if _matches(name, SHAUN_OBJECTS):
            _assign_weights(obj, rig, "Shaun", _role_for("Shaun", name))
            continue
        role = _role_for("Jade", name)
        if name.startswith(("Sleeve |", "Arm |", "Hand |")):
            _assign_weights(obj, rig, "Shaun", "arm")
        elif name.startswith(("Camp shirt |", "Torso |")):
            _assign_weights(obj, rig, "Shaun", "shirt")
        else:
            _assign_weights(obj, rig, "Jade", role, rigid_bone="head" if obj == hair else None)
    return parts + [hair]


def _assign_weights(obj, rig, character, role, rigid_bone=None):
    if obj.type != "MESH":
        raise TypeError(f"Expected a mesh after conversion: {obj.name} ({obj.type})")
    for group in list(obj.vertex_groups):
        obj.vertex_groups.remove(group)

    available = {bone.name for bone in rig.data.bones}
    buckets = defaultdict(lambda: defaultdict(list))
    for vertex in obj.data.vertices:
        point = obj.matrix_world @ vertex.co
        weights = {rigid_bone: 1.0} if rigid_bone else _weights_for(character, role, point)
        total = sum(weights.values())
        if total <= 0.0:
            continue
        normalized = {bone: max(0.0, weight / total) for bone, weight in weights.items()}
        # Integer-thousandth quantization keeps batch assignments fast while
        # preserving a per-vertex sum of exactly 1.000.
        units = {bone: int(round(weight * 1000.0)) for bone, weight in normalized.items()}
        correction = 1000 - sum(units.values())
        if units:
            strongest = max(normalized, key=normalized.get)
            units[strongest] += correction
        for bone, unit_weight in units.items():
            if unit_weight <= 0:
                continue
            weight = unit_weight / 1000.0
            if bone not in available:
                raise RuntimeError(f"Rig {rig.name} has no deform bone {bone!r}")
            bucket_weight = max(0.0, min(1.0, weight))
            if bucket_weight > 0.0:
                buckets[bone][bucket_weight].append(vertex.index)

    groups = {name: obj.vertex_groups.new(name=name) for name in buckets}
    for name, weight_buckets in buckets.items():
        group = groups[name]
        for weight, indices in weight_buckets.items():
            group.add(indices, weight, "REPLACE")

    world = obj.matrix_world.copy()
    obj.parent = rig
    obj.matrix_parent_inverse = rig.matrix_world.inverted_safe()
    obj.matrix_world = world
    modifier = obj.modifiers.new("Chibi wardrobe deformation", "ARMATURE")
    modifier.object = rig
    modifier.use_vertex_groups = True
    modifier.use_deform_preserve_volume = True
    obj["wardrobe_role"] = role
    obj["wardrobe_rig"] = rig.name


def add_mixed_parts(source_root, rig):
    """Append the approved Jade and Shaun pieces and bind them to ``rig``.

    ``source_root`` is the Chibi art checkout. ``rig`` must be the
    original ChibiRunner armature in the active scene. Returns every appended
    renderable as a mesh object, with stable character-prefixed names and
    ``wardrobe_character`` / ``wardrobe_role`` custom properties.
    """
    if rig is None or rig.type != "ARMATURE":
        raise TypeError("rig must be the Armature object from ChibiRunner.blend")
    required = set(_HEAD_BONES + _SIDE_BONES + _LOWER_BONES)
    missing = sorted(required - {bone.name for bone in rig.data.bones})
    if missing:
        raise RuntimeError(f"Rig {rig.name!r} is missing required bones: {', '.join(missing)}")

    root = Path(source_root).expanduser().resolve()
    jade_path = root / "characters" / "jade" / "Jade.blend"
    shaun_path = root / "characters" / "shaun" / "Shaun.blend"
    scene = bpy.context.scene
    collection = _parts_collection(scene)
    _clear_previous_parts(scene)

    jade = _append_objects(jade_path, JADE_OBJECTS, "Jade", collection)
    shaun = _append_objects(shaun_path, SHAUN_OBJECTS, "Shaun", collection)
    if not jade or not shaun:
        raise RuntimeError("Both character masters must contribute renderable parts")

    added = []
    for character, objects in (("Jade", jade), ("Shaun", shaun)):
        for obj in objects:
            source_name = obj.name.split(" | ", 1)[1]
            role = _role_for(character, source_name)
            obj = _convert_renderable(obj)
            if character == "Jade" and role == "hair":
                _apply_hair_review_decimate(obj)
                _fit_hair_rest_shape(obj)
                _add_hair_sway_shape_keys(obj)
            _assign_weights(obj, rig, character, role)
            obj["wardrobe_character"] = character
            added.append(obj)

    return added
