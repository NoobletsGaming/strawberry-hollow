extends MarginContainer
class_name UISafeAreaMargins

## Expert Mobile Notch Avoidance
## On iPhone and Android, screens have physical cutouts (notches, hole punches).
## Instead of guessing, we use the OS safe area Rect2 to apply Margins accurately.

func _ready() -> void:
    get_viewport().size_changed.connect(_apply_safe_area)
    _apply_safe_area()

func _apply_safe_area() -> void:
    if not OS.has_feature("mobile"):
        return
        
    var safe_screen := Rect2(DisplayServer.get_display_safe_area())
    if not safe_screen.has_area():
        return
    var viewport := get_viewport()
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
    var left_margin := ceili(safe_viewport.position.x - visible.position.x)
    var top_margin := ceili(safe_viewport.position.y - visible.position.y)
    var right_margin := ceili(visible.end.x - safe_viewport.end.x)
    var bottom_margin := ceili(visible.end.y - safe_viewport.end.y)
    
    add_theme_constant_override("margin_left", left_margin)
    add_theme_constant_override("margin_top", top_margin)
    add_theme_constant_override("margin_right", right_margin)
    add_theme_constant_override("margin_bottom", bottom_margin)
# =============================================================================
# GDSkills research links (agents) — does not affect runtime
# Official docs:
# - https://docs.godotengine.org/en/stable/classes/class_displayserver.html
# - https://docs.godotengine.org/en/stable/tutorials/ui/gui_containers.html
# - https://docs.godotengine.org/en/stable/tutorials/rendering/multiple_resolutions.html
# Related skills:
# - https://github.com/thedivergentai/gd-agentic-skills/blob/main/skills/godot-ui-containers/SKILL.md — MarginContainer theme/separation
# - https://github.com/thedivergentai/gd-agentic-skills/blob/main/skills/godot-platform-mobile/SKILL.md — notch/cutout device testing
# Parent skill: https://github.com/thedivergentai/gd-agentic-skills/blob/main/skills/godot-adapt-desktop-to-mobile/SKILL.md
# =============================================================================
