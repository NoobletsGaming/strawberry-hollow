extends RefCounted


static func view_bounds(viewport: Viewport) -> Rect2:
	var visible := viewport.get_visible_rect()
	if not OS.has_feature("mobile"):
		return visible
	var safe_pixels := Rect2(DisplayServer.get_display_safe_area())
	if not safe_pixels.has_area():
		return visible
	# Mobile reports insets in the activity's window coordinates.
	var from_window := viewport.get_screen_transform().affine_inverse()
	var safe := visible.intersection(from_window * safe_pixels)
	return safe if safe.has_area() else visible


static func watch(owner: Node, on_change: Callable) -> void:
	if not OS.has_feature("mobile"):
		return
	var viewport := owner.get_viewport()
	var previous: Array[Rect2] = [view_bounds(viewport)]
	# Android can update the insets without changing the viewport size.
	var timer := Timer.new()
	timer.wait_time = 0.25
	timer.process_mode = Node.PROCESS_MODE_ALWAYS
	owner.add_child(timer)
	timer.timeout.connect(func() -> void:
		var safe := view_bounds(viewport)
		if safe != previous[0]:
			previous[0] = safe
			on_change.call()
	)
	timer.start()
