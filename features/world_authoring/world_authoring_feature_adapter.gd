class_name WorldAuthoringFeatureAdapter
extends RefCounted

## Typed game-side bridge for one authored-world tool. Adapters build plans from
## validated intent; WorldAuthoringEdits remains the only transaction/history
## owner. AuthoredWorldRoot invokes the runtime hooks inside its atomic handoff.

var _feature_kind: StringName = &""
var feature_kind: StringName:
	get: return _feature_kind


func _init(kind: StringName = &"") -> void:
	_feature_kind = kind


## Match only the feature's typed intent. Raw chunk dictionaries are not intents.
func accepts_intent(_intent: Variant) -> bool:
	return false


## Build complete proposed chunk payloads and a read-only support-cell set.
func build_patch_plan(
	_intent: Variant,
	_snapshot: Dictionary
) -> WorldAuthoringEdits.PatchPlan:
	return null


## Return an empty StringName to allow the proposed snapshot.
func validate_patch(
	_before_snapshot: Dictionary,
	_after_snapshot: Dictionary,
	_plan: WorldAuthoringEdits.PatchPlan
) -> StringName:
	return &"feature_adapter_not_implemented"


## Prepare a reversible, unpublished live-render handoff.
func stage_patch(
	_root: Node,
	_before_snapshot: Dictionary,
	_after_snapshot: Dictionary,
	_plan: WorldAuthoringEdits.PatchPlan
) -> Variant:
	return false


## Publish the prepared feature view. Failure causes the root to roll back all
## feature and streamed-chunk leases before the workspace changes.
func commit_patch(_root: Node, _lease: Variant) -> bool:
	return true


## Restore the staged or already-committed feature view.
func rollback_patch(_root: Node, _lease: Variant) -> bool:
	return true


## Release temporary state after the workspace receipt has committed.
func finalize_patch(_root: Node, _lease: Variant) -> void:
	pass
