class_name ShWorldEditorSessionOptions
extends Resource
## Host-neutral callbacks and presentation options for one editor session.

@export var theme: Theme
@export var toolbar_scene: PackedScene
@export var show_lighting_controls: bool = true
@export var show_history_controls: bool = true
@export var return_button_label: String = "Return to Player"
@export var safe_area_insets: Vector4 = Vector4.ZERO
@export var initial_lighting_hour: float = 12.0
@export var initial_lighting_playing: bool = false
@export var start_in_touch_pan_mode: bool = true
@export_range(0.25, 100.0, 0.25) var min_zoom_distance: float = 6.0
@export_range(1.0, 4096.0, 1.0) var default_zoom_distance: float = 48.0
@export_range(2.0, 8192.0, 1.0) var max_zoom_distance: float = 512.0

## Callable(position: Vector2) -> ShWorldEditorFocusResult. Return HIT only
## after the host confirms the target is ready for interaction.
var focus_query: Callable = Callable()

## Callable() -> Vector3. Used by the return-to-player camera action.
var runner_position_query: Callable = Callable()
