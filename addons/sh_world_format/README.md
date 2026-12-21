# sh_world_format

`sh_world_format` is a small, data-only codec for portable level revisions. It
validates manifest and chunk JSON, checks a supplied asset catalog, verifies
content-addressed chunk bytes, and provides the signed 64 m X/Z grid helpers.
It does not load Godot resources, execute scripts, write files, or create scene
nodes. Strawberry Hollow and other games supply the chunk byte reader and
runtime catalog.

## Compatibility

- Godot 4.7.2 or later in the Godot 4.7 API line.
- No addon or runtime dependencies.
- Format `sh_world`, schema versions 1, 2, and 3. Version 2 adds terrain
  material samples and catalog-declared ordered-reference records. Version 3
  adds connected-water volume samples. Existing version 1 and version 2 chunk
  bytes remain unchanged when those chunks do not contain water.
- The addon has no runtime files to write. Callers decide where verified bytes
  are stored and when a fully validated revision becomes active.
- Asset and environment aliases are reserved for a later schema version. In
  version 1, IDs are canonical and stable; renaming presentation labels does
  not change `level_id`, `revision_id`, `placement_id`, or `asset_id`.

Copy `addons/sh_world_format/` into a Godot project. The public entry point is
`res://addons/sh_world_format/world_format.gd`, with global class
`SHWorldFormat`.

## Read a revision

```gdscript
const WorldFormat = preload("res://addons/sh_world_format/world_format.gd")

var catalog := {
	"id": "strawberryhollow.worldassets",
	"major": 1,
	"minor": 2,
	"environments": {"woodland.spring": true},
	"assets": {
		"scenery.fungus_block": {
			"scale_min": 0.5,
			"scale_max": 2.0,
			"overrides": {"saturation": {"type": "number", "min": 0.0, "max": 1.0}},
		},
		"station.balance_beam": {
			"scale_min": 0.5,
			"scale_max": 2.0,
			"overrides": {},
		},
	},
}

var result := WorldFormat.read_level(manifest_bytes, func(relative_path: String) -> PackedByteArray:
	return directory_reader.read_bytes(relative_path), catalog)
if not result.ok:
	push_warning("World revision rejected (%s): %s" % [result.code, result.detail])
	return

var manifest: Dictionary = result.data.manifest
var chunks: Dictionary = result.data.chunks # Vector2i -> normalized chunk Dictionary
```

`read_manifest(manifest_bytes)` validates only the manifest and returns
`data.manifest`; it never invokes a chunk reader. `read_level(...)` validates
the manifest and catalog before calling the reader. Every reader path is
canonical `chunks/<64 lowercase hex digits>.json`. The returned chunk map is
keyed by `Vector2i`; its record keeps JSON coordinate arrays so runtime code can
convert transforms once at its boundary.

The runtime catalog has exactly these fields. IDs use lowercase ASCII letters
and digits in dot-separated components; single internal underscores or hyphens
may separate alphanumeric groups, as in `scenery.fungus_block` and
`station.balance_beam`.

- `id: String`, `major: int`, `minor: int`
- `environments: Dictionary` keyed by lowercase dotted preset ID
- `assets: Dictionary` keyed by lowercase dotted asset ID; each value has
  `scale_min`, `scale_max`, and `overrides`
- Each override definition has `type: "number"`, `min`, and `max`; an optional
  `values` array restricts the setting to a finite numeric whitelist. Asset
  and override policies may specify `min_catalog_minor` when that ID or
  setting requires a newer catalog.
- An asset may declare an optional `feature_data` object keyed by dotted
  feature IDs. Each policy has `type: "ordered_refs"`, `min_count`,
  `max_count`, `target_asset_ids`, and `min_catalog_minor`. The codec supports
  at most 8 policies per asset, 1–128 references per record, and 1–16 target
  asset IDs per policy. Each count range must stay within 1–128, and the
  catalog minor must satisfy every declared policy.

The manifest requires the same catalog ID and major version, and runtime minor
version greater than or equal to manifest `min_minor`. Referenced environments
and assets must exist. Placement scale and numeric overrides must be in their
registered ranges and any declared whitelist. Script names, resource paths,
nonnumeric overrides, and unknown fields are rejected.

## Version 1 records

The manifest has exactly these fields:

```json
{
  "format": "sh_world",
  "schema_version": 1,
  "level_id": "00000000-0000-4000-8000-000000000001",
  "revision_id": "00000000-0000-4000-8000-000000000002",
  "parent_revision_id": null,
  "display_name": "Sample Woodland",
  "catalog": {"id": "strawberryhollow.worldassets", "major": 1, "min_minor": 0},
  "bounds_cells": {"min": [-1, -1], "max": [0, 0]},
  "spawn": {"position_m": [0.0, 0.0, 0.0], "yaw_deg": 0.0},
  "environment": {"preset_id": "woodland.spring"},
  "chunks": [
    {"cell": [-1, -1], "file": "chunks/0000000000000000000000000000000000000000000000000000000000000000.json", "sha256": "0000000000000000000000000000000000000000000000000000000000000000"},
    {"cell": [-1, 0], "file": "chunks/1111111111111111111111111111111111111111111111111111111111111111.json", "sha256": "1111111111111111111111111111111111111111111111111111111111111111"},
    {"cell": [0, -1], "file": "chunks/2222222222222222222222222222222222222222222222222222222222222222.json", "sha256": "2222222222222222222222222222222222222222222222222222222222222222"},
    {"cell": [0, 0], "file": "chunks/3333333333333333333333333333333333333333333333333333333333333333.json", "sha256": "3333333333333333333333333333333333333333333333333333333333333333"}
  ]
}
```

`bounds_cells` is an inclusive dense rectangle. Its manifest index must contain
every cell exactly once. In this example, it contains the four cells around the
origin: `[-1, -1]`, `[-1, 0]`, `[0, -1]`, and `[0, 0]`. A chunk index path must
match its digest exactly; the reader never receives an arbitrary path.

Each chunk has exactly `cell`, `height_samples_m`, and `placements`. Heights
contain exactly 4,096 finite metres in Z-row order with X varying fastest.
Each placement has exactly:

```json
{
  "placement_id": "00000000-0000-4000-8000-000000000003",
  "asset_id": "scenery.fungus_block",
  "position_m": [12.0, 3.5, 6.0],
  "rotation_xyzw": [0.0, 0.0, 0.0, 1.0],
  "scale": 1.0,
  "overrides": {"saturation": 0.6}
}
```

Placement X/Z are local to the indexed cell and must be in `[0, 64)` after
conversion to engine `Vector3` precision. Y remains a world-space metre value.
Quaternion order is X, Y, Z, W and the quaternion must be unit length within
`0.0001`. Placement UUIDs are unique across the entire revision.

## Version 2 records

Version 2 keeps the manifest envelope and adds two bounded data fields. Chunks
may include terrain material words:

```json
{
  "cell": [0, 0],
  "height_samples_m": [0.0],
  "control_samples_u32": [4294967295],
  "placements": []
}
```

`control_samples_u32`, when present, contains exactly 4,096 exact unsigned
32-bit integers in the same Z-row order as the height samples. The words store
Terrain3D texture IDs, blend weight, and the auto-texture flag. Hole, navigation,
and reserved low bits are rejected. A missing field means the level's loader
uses its immutable seed material baseline; it does not mean an all-zero map.
The same version allows a placement to carry `feature_data` only when its
registered asset declares the matching policy. Its one wire type is an ordered
list of stable placement references:

```json
{
  "kind": "example.ordered_link",
  "ordered_refs": [
    {
      "level_id": "00000000-0000-4000-8000-000000000001",
      "placement_id": "00000000-0000-4000-8000-000000000003",
      "expected_asset_id": "example.anchor"
    },
    {
      "level_id": "00000000-0000-4000-8000-000000000001",
      "placement_id": "00000000-0000-4000-8000-000000000004",
      "expected_asset_id": "example.anchor"
    }
  ]
}
```

The record has exactly `kind` and `ordered_refs`; each reference has exactly
`level_id`, `placement_id`, and `expected_asset_id`. References are distinct,
ordered, and cannot point back to their owning placement. The catalog policy
sets the record's count range and allowed target asset IDs. `read_level`
checks that every referenced UUID belongs to the manifest's level, exists
somewhere in the loaded chunks, and still has the referenced asset ID. An
asset that declares feature policies must carry a matching record. The world
manifest's `catalog.min_minor` must satisfy the minimum version of each used
asset, override, and feature policy.

For example, a portable catalog can declare the policy without using any
game-specific class or resource:

```gdscript
"example.link_group": {
	"scale_min": 1.0,
	"scale_max": 1.0,
	"overrides": {},
	"feature_data": {
		"example.ordered_link": {
			"type": "ordered_refs",
			"min_count": 1,
			"max_count": 4,
			"target_asset_ids": ["example.anchor"],
			"min_catalog_minor": 3,
		},
	},
}
```

There is no arbitrary placement extension bag. Future data remains a strict
schema addition with catalog-declared policy. `encode_chunk(chunk)` chooses
the minimum schema required by the chunk, while
`encode_chunk(chunk, version)` can select one explicitly. The v1 chunk field
order and bytes are unchanged. Existing v2 chunk field order and bytes also
remain unchanged.

## Version 3 records

Version 3 adds an optional per-sample water volume field to chunks:

```json
{
  "cell": [0, 0],
  "height_samples_m": [0.0],
  "water_volume_samples_m3": [0.25],
  "placements": []
}
```

`water_volume_samples_m3`, when present, contains exactly 4,096 finite values
in cubic metres in the same Z-row order as terrain heights. Every value must be
between 0 and 10,000 inclusive. Water is absent from versions 1 and 2; those
readers fail closed with `unsupported_version` when they encounter the field.
Chunks with controls or ordered references still require only version 2, and
unchanged version 1 and version 2 records keep their original canonical bytes.

## Cell math

Cells use floor division by 64 m on X and Z; Y is never used in the cell index.
`local_for_position` preserves Y, and `world_for_position` reverses the X/Z
offset. Since Godot `Vector3` uses float32 components, an infinitesimal
negative boundary remainder may be clamped to the largest float32 below 64 m
(`63.999996185302734`) so the result remains in its indexed owner cell.

| World X or Z | Cell | Local coordinate |
| ---: | ---: | ---: |
| `-64.001` | `-2` | about `63.999` |
| `-64.0` | `-1` | `0.0` |
| `-0.001` | `-1` | about `63.999` |
| `0.0` | `0` | `0.0` |
| `63.999` | `0` | `63.999` |
| `64.0` | `1` | `0.0` |

## Public API

### `SHWorldFormat`

- `read_manifest(manifest_bytes: PackedByteArray) -> Result`: validate a
  manifest without reading chunks.
- `read_level(manifest_bytes: PackedByteArray, read_chunk: Callable,
  catalog: Dictionary) -> Result`: validate catalog compatibility, read and
  verify chunks, and return normalized data. `read_chunk` accepts one canonical
  relative path and returns its bytes; empty bytes mean unreadable.
- `encode_manifest(manifest: Dictionary) -> PackedByteArray`: validate then
  encode with fixed field and cell order; returns empty bytes for invalid input.
- `encode_chunk(chunk: Dictionary, schema_version: int = -1) -> PackedByteArray`:
  validate local data shape then encode with fixed field and placement UUID
  order; `-1` selects the minimum schema required by the chunk. It returns
  empty bytes for invalid input. Registered asset checks happen in `read_level`.
- `required_schema_version_for_chunk(chunk: Dictionary) -> int`: reports the
  minimum version implied by controls, ordered references, or water fields so
  revision stores can promote the manifest before writing. Strict validation
  remains in `encode_chunk`.
- `required_catalog_minor_for_chunk(chunk: Dictionary, catalog: Dictionary = {}) -> int`:
  reports the minimum catalog minor required by a typed feature record so
  revision stores can promote the manifest requirement before writing.
- `sha256_hex(bytes: PackedByteArray) -> String`: lowercase SHA-256 digest.
- `is_canonical_uuid(value: Variant) -> bool` and
  `is_sha256_hex(value: Variant) -> bool`: shared spelling checks.
- `cell_for_position(world_position: Vector3) -> Vector2i`.
- `local_for_position(world_position: Vector3) -> Vector3`.
- `world_for_position(cell: Vector2i, local_position: Vector3) -> Vector3`.
- Constants: `FORMAT_NAME`, `LEGACY_SCHEMA_VERSION`, `SCHEMA_VERSION` (latest,
  currently 3), named thresholds `SCHEMA_VERSION_WITH_TERRAIN_CONTROLS`,
  `SCHEMA_VERSION_WITH_PLACEMENT_FEATURE_DATA`, and
  `SCHEMA_VERSION_WITH_WATER_VOLUME`, `CELL_SIZE_M`, `HEIGHT_SAMPLE_COUNT`,
  `CONTROL_SAMPLE_COUNT`, and input/count limits.

### `SHWorldFormat.Result`

The nested `RefCounted` result exposes `ok: bool`, `code: StringName`,
`detail: String`, and `data: Dictionary`. Use
`SHWorldFormat.Result.success(data)` or
`SHWorldFormat.Result.failure(code, detail)` when adapting the codec in a
caller. Common failure codes include `unsupported_version`,
`catalog_incompatible`, `missing_environment`, `missing_asset`,
`invalid_chunk_path`, `chunk_hash_mismatch`, and `chunk_unavailable`.

### Encoding workflow

1. Call `encode_chunk(chunk)` for each chunk.
2. Hash the exact returned bytes with `sha256_hex(bytes)`.
3. Put `file: "chunks/<digest>.json"` and the same `sha256` in its manifest
   entry.
4. Call `encode_manifest(manifest)` after the complete dense index is ready.

The encoder does not touch the filesystem. Its dictionaries use a fixed field
order, chunk cells sort by X then Z, placement arrays sort by UUID, and override
keys sort lexically. These properties make identical validated input bytes
reproducible.

## Limits and validation

- Manifest: 1 MiB maximum.
- Chunk: 4 MiB maximum; manifest plus all chunk input: 128 MiB maximum.
- At most 4,096 chunks, with each bounds dimension also capped at 4,096 cells.
- At most 10,000 placements per chunk and 100,000 across one revision.
- Cell coordinates are limited to signed `[-1,000,000, 1,000,000]`.
- Position magnitudes are at most 1,000,000 m; height magnitudes at most
  100,000 m; scale is positive and at most 1,000.
- Manifest and chunk objects reject unknown or missing fields. Numeric schema
  integers must be finite whole numbers and are normalized to `int`.
- Catalog definitions allow numeric overrides with bounded ranges and optional
  finite numeric whitelists; typed feature kinds are explicitly declared.
- No filesystem paths other than the canonical content-addressed chunk path
  enter the codec. It never evaluates content as code or passes content to
  `ResourceLoader`.

## Standalone example and tests

The example at `addons/sh_world_format/tests/examples/round_trip.gd` runs using only
this addon. From the game repository root:

```sh
godot --headless --path . --script res://tools/launch.gd -- -- --headless --script res://addons/sh_world_format/tests/examples/round_trip.gd
godot --headless --path . --script res://tests/run_all.gd -- --only addons/sh_world_format/tests/test_world_format.gd
godot --headless --path . --script res://tests/run_all.gd -- --only addons/sh_world_format/tests/test_world_format_boundary.gd
godot --headless --path . --script res://tests/run_all.gd -- --only addons/sh_world_format/tests/test_world_format_portability.gd
```
