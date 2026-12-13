class_name WorldDesignerContext
extends RefCounted

## Scene-owned dependencies provided by the authored-world composition.
## Callbacks keep the editor independent from loader, HUD and streamer classes.

var world_root: Node3D
var runner: Node3D
var sky: WorldSky

## Returns a ShWorldEditorFocusResult for the addon's pointer focus query.
var focus_query: Callable
var runner_position_query: Callable

## Primary streaming interest changes to the editor camera while the editor is
## open. The opaque support lease keeps the runner's current cell ready.
var set_streaming_focus: Callable
var restore_runner_streaming_focus: Callable
var retain_runner_support: Callable
var release_runner_support: Callable

## These guards deliberately separate initial entry from active-session checks.
## Entry must reject developer opt-out, network/modal conflicts and an open
## debug sky preview. Active checks must not interpret the editor's own HUD
## modal as a denial.
var entry_denial_reason: Callable
var active_denial_reason: Callable
var write_denial_reason: Callable

var set_world_modal: Callable
var guard_system_back: Callable
var clear_gameplay_input: Callable

## A missing edit port or authority creates a read-only curated preview.
var edit_port: WorldDesignerEditPort
var authority_context: RefCounted


func has_required_scene_bindings() -> bool:
	return is_instance_valid(world_root) \
		and is_instance_valid(runner) \
		and is_instance_valid(sky) \
		and focus_query.is_valid() \
		and runner_position_query.is_valid() \
		and set_streaming_focus.is_valid() \
		and restore_runner_streaming_focus.is_valid() \
		and retain_runner_support.is_valid() \
		and release_runner_support.is_valid() \
		and entry_denial_reason.is_valid() \
		and active_denial_reason.is_valid() \
		and set_world_modal.is_valid() \
		and guard_system_back.is_valid() \
		and clear_gameplay_input.is_valid() \
		and (edit_port == null or write_denial_reason.is_valid())
