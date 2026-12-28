extends RefCounted
## What a saved touch layout is: where the player put each on-screen button and
## how big it is. The rules live here; `GameSettings` stores a layout and both
## sets of touch buttons place themselves from it.
##
## A place is measured from the nearest corner of the safe area, in units that
## grow and shrink with the screen, so neighbours keep their distance on any
## screen. "size" is the diameter in the same units.

## The places `TouchControlsHUD` uses without a saved layout, and where setup starts.
const STANDARD := {
	"jump": {"corner": "bottom_right", "x": -85.0, "y": -85.0, "size": 110.0},
	"slide": {"corner": "bottom_right", "x": -214.0, "y": -79.0, "size": 92.0},
	"grip": {"corner": "bottom_right", "x": -326.0, "y": -79.0, "size": 86.0},
	"pickup": {"corner": "bottom_right", "x": -78.0, "y": -206.0, "size": 90.0},
	"pause": {"corner": "top_right", "x": -56.0, "y": 52.0, "size": 72.0},
	"expressions": {"corner": "top_right", "x": -56.0, "y": 136.0, "size": 64.0},
}
const MIN_SIZE := 64.0
const MAX_SIZE := 160.0
## Clear space setup keeps between buttons. Half of it belongs to each button's touch area.
const GAP := 12.0

const _CORNERS := {
	"top_left": Vector2(0, 0), "top_right": Vector2(1, 0),
	"bottom_left": Vector2(0, 1), "bottom_right": Vector2(1, 1),
}
const _FARTHEST := 4000.0


## A saved layout with every button in it, or nothing when any part is unusable.
static func clean(value: Variant) -> Dictionary:
	if not value is Dictionary:
		return {}
	var result := {}
	for control: String in STANDARD:
		var place: Variant = (value as Dictionary).get(control)
		if not place is Dictionary or not _CORNERS.has(place.get("corner")):
			return {}
		for key: String in ["x", "y", "size"]:
			var number: Variant = place.get(key)
			if not (number is float or number is int) or not is_finite(float(number)) or absf(number) > _FARTHEST:
				return {}
		if place["size"] < MIN_SIZE or place["size"] > MAX_SIZE:
			return {}
		result[control] = {"corner": place["corner"], "x": float(place["x"]), "y": float(place["y"]), "size": float(place["size"])}
	return result


## How big one unit is inside `bounds`.
static func unit(bounds: Rect2) -> float:
	return clampf(minf(bounds.size.x / 520.0, bounds.size.y / 450.0), 0.55, 1.0)


## Where each button of a layout is inside `bounds`.
static func rects(layout: Dictionary, bounds: Rect2) -> Dictionary[String, Rect2]:
	var result: Dictionary[String, Rect2] = {}
	for control: String in layout:
		var place: Dictionary = layout[control]
		var corner: Vector2 = bounds.position + bounds.size * (_CORNERS[place["corner"]] as Vector2)
		result[control] = circle_rect(corner + Vector2(place["x"], place["y"]) * unit(bounds), place["size"] * unit(bounds))
	return result


## The places to use for a saved layout. Nothing when there is none, or when
## this screen is too small for it, so the standard places are used instead.
static func resolve(layout: Dictionary, bounds: Rect2) -> Dictionary[String, Rect2]:
	var result := rects(layout, bounds)
	for control in result:
		result[control] = keep_inside(result[control], bounds)
	for control in result:
		if not neighbour(control, result[control], result, 0.0).is_empty():
			return {}
	return result


## The saved form of a button at `rect`.
static func place_at(rect: Rect2, bounds: Rect2) -> Dictionary:
	var center := rect.get_center()
	var middle := bounds.get_center()
	var corner := ("top_" if center.y < middle.y else "bottom_") + ("left" if center.x < middle.x else "right")
	var offset := (center - bounds.position - bounds.size * (_CORNERS[corner] as Vector2)) / unit(bounds)
	return {"corner": corner, "x": offset.x, "y": offset.y, "size": rect.size.x / unit(bounds)}


## The first other button closer to `rect` than `gap`, or "".
static func neighbour(control: String, rect: Rect2, others: Dictionary[String, Rect2], gap: float) -> String:
	for other in others:
		if other != control and rect.get_center().distance_to(others[other].get_center()) \
				< (rect.size.x + others[other].size.x) * 0.5 + gap - 0.01:
			return other
	return ""


static func keep_inside(rect: Rect2, bounds: Rect2) -> Rect2:
	var last := (bounds.end - rect.size).max(bounds.position)
	return Rect2(rect.position.clamp(bounds.position, last), rect.size)


static func circle_rect(center: Vector2, diameter: float) -> Rect2:
	return Rect2(center - Vector2.ONE * diameter * 0.5, Vector2.ONE * diameter)
