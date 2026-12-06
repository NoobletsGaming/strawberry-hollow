class_name AdaptiveSafeAreaInset
extends Node

## Expert Safe Area handler for modern mobile notches and punch-holes.
## Converts DisplayServer screen-space safe area to stretched viewport-space margins.

## Assign a full-rect Control on the root viewport.
@export var target_control: Control

func _ready() -> void:
	get_viewport().size_changed.connect(_update_safe_area)
	_update_safe_area()

func _update_safe_area() -> void:
	if not target_control: return
	
	var safe_screen := Rect2(DisplayServer.get_display_safe_area())
	if not safe_screen.has_area():
		return
	var viewport := target_control.get_viewport()
	var screen_to_viewport := viewport.get_screen_transform().affine_inverse()
	var window_origin := Vector2(DisplayServer.window_get_position())
	var safe_viewport := Rect2(
		screen_to_viewport * (safe_screen.position - window_origin),
		screen_to_viewport.basis_xform(safe_screen.size)
	)
	var visible := viewport.get_visible_rect()
	safe_viewport = visible.intersection(safe_viewport)
	if not safe_viewport.has_area():
		return
	target_control.offset_left = safe_viewport.position.x - visible.position.x
	target_control.offset_top = safe_viewport.position.y - visible.position.y
	target_control.offset_right = safe_viewport.end.x - visible.end.x
	target_control.offset_bottom = safe_viewport.end.y - visible.end.y

## Rule: Always use safe-area insets for critical gameplay UI (Health, Menu buttons).
# =============================================================================
# GDSkills research links (agents) — does not affect runtime
# Official docs:
# - https://docs.godotengine.org/en/stable/classes/class_displayserver.html
# - https://docs.godotengine.org/en/stable/tutorials/rendering/multiple_resolutions.html
# - https://docs.godotengine.org/en/stable/tutorials/ui/gui_containers.html
# Related skills:
# - https://github.com/thedivergentai/gd-agentic-skills/blob/main/skills/godot-ui-containers/SKILL.md — MarginContainer / offset contracts for insets
# - https://github.com/thedivergentai/gd-agentic-skills/blob/main/skills/godot-adapt-desktop-to-mobile/SKILL.md — safe-area margin pairing on ports
# Parent skill: https://github.com/thedivergentai/gd-agentic-skills/blob/main/skills/godot-platform-mobile/SKILL.md
# =============================================================================
