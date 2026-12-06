# Mobile touch and expert patterns

> Virtual joystick, responsive UI, safe-area snippets, Android back stack, haptics, shader precompile.

## Touch input

```gdscript
# Replace mouse/keyboard with touch
func _input(event: InputEvent) -> void:
    if event is InputEventScreenTouch:
        if event.pressed:
            on_touch_start(event.position)
        else:
            on_touch_end(event.position)
    
    elif event is InputEventScreenDrag:
        on_touch_drag(event.position, event.relative)
```

## Virtual Joystick

```gdscript

## Responsive UI

```gdscript

## Battery Optimization

```gdscript

## Safe Areas (Notches)

```gdscript
func apply_safe_area() -> void:
	var viewport := get_viewport()
	var safe_screen := Rect2(DisplayServer.get_display_safe_area())
	if not safe_screen.has_area():
		return # Some platforms return an empty safe-area rectangle.
	# DisplayServer returns screen coordinates; CanvasLayer/Control offsets use canvas coordinates.
	var screen_to_viewport := viewport.get_screen_transform().affine_inverse()
	var window_origin := Vector2(DisplayServer.window_get_position())
	var safe_viewport := Rect2(
		screen_to_viewport * (safe_screen.position - window_origin),
		screen_to_viewport.basis_xform(safe_screen.size)
	)
	var visible := viewport.get_visible_rect()
	$UI.offset_left = safe_viewport.position.x - visible.position.x
	$UI.offset_top = safe_viewport.position.y - visible.position.y
	$UI.offset_right = safe_viewport.end.x - visible.end.x
	$UI.offset_bottom = safe_viewport.end.y - visible.end.y
```

`InputEventScreenTouch.position` and `InputEventScreenDrag.position` are viewport-space input coordinates. Keep hit tests in that space with the stretched canvas UI; do not compare them directly with `get_display_safe_area()` screen coordinates. Convert the safe-area rectangle through the viewport screen transform, as above. Chibi uses this conversion for its `canvas_items` + `expand` touch HUD.

## Performance Settings

```ini

### 1. Android-Back-Button Handler (Navigation-Stack Popping)
Intercept the Android hardware Back button to pop a UI navigation stack. Disable `SceneTree.quit_on_go_back` and listen for `NOTIFICATION_WM_GO_BACK_REQUEST` in a global manager.

```gdscript
class_name MobileNavigationManager extends Node
## Autoload: Intercepts the Android Back button to pop UI screens.

var _ui_stack: Array[Control] = []

func _ready() -> void:
    # Stop the app from quitting immediately
    get_tree().set_quit_on_go_back(false)

func _notification(what: int) -> void:
    if what == NOTIFICATION_WM_GO_BACK_REQUEST:
        if _ui_stack.size() > 0:
            var screen := _ui_stack.pop_back()
            screen.hide()
        else:
            get_tree().quit()
```

### 2. Vibration-Intensity Haptic Profiles
Create nuanced haptic profiles by defining specific amplitudes and durations. For Android, ensure the `VIBRATE` permission is enabled in the export preset.

```gdscript
class_name MobileHaptics extends Node
## Executes predefined haptic feedback profiles.

func play_light_haptic() -> void:
    # 30ms duration, 20% strength
    Input.vibrate_handheld(30, 0.2)

func play_heavy_haptic() -> void:
    # 400ms duration, 100% strength
    Input.vibrate_handheld(400, 1.0)
```

### 3. Pipeline warmup (reduce measured first-use hitches)
Forward+/Mobile can gather mesh/surface pipeline data when a scene is instanced, even if it is not visible. That does not guarantee draw-time variants have been exercised. If profiling shows a first-draw hitch, render the actual effect behind an opaque loading cover in the same viewport and camera, then wait for a rendered frame before reveal. Compatibility requires a visible draw behind the cover. Compare fresh-cache pipeline counters and frame timings on the target renderer and driver; warmup may add loading time and does not guarantee zero hitches.

```gdscript
class_name MobileShaderPrecompiler extends Node3D
## Renders scenes during loading; caller keeps them visible to the active camera under an opaque loading cover.

@export var effects_to_precompile: Array[PackedScene] = []

func _ready() -> void:
    for scene in effects_to_precompile:
        var instance := scene.instantiate() as Node3D
        add_child(instance)
        # Keep representative variants visible to the gameplay camera. Set their
        # transforms/materials to the variants the player will encounter.
    await RenderingServer.frame_post_draw
    for child in get_children():
        child.queue_free()
```

This sample assumes the caller starts it only after an opaque cover is drawn, and that every sample scene is positioned inside the active camera. Instancing alone is useful for Forward+/Mobile surface discovery but does not cover all first-draw work. It also needs a Node3D scene; use the same principle with the correct viewport and 2D canvas for CanvasItem effects.
