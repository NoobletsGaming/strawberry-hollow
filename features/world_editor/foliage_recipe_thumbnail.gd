class_name FoliageRecipeThumbnail
extends Control
## Small shared canvas thumbnail; recipe cards do not keep live 3D viewports.

const PETALS: Array[Color] = [
	Color("#e8899d"), Color("#b99ae8"), Color("#f1d46e"), Color("#f6f0dc"),
]

var recipe: Dictionary = {}


func set_recipe(value: Dictionary) -> void:
	recipe = value.duplicate(true)
	queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, Color("#f9edcf"), true)
	draw_rect(rect, Color("#dbb37d"), false, 1.0)
	var ground_y := size.y * 0.82
	draw_line(Vector2(5.0, ground_y), Vector2(size.x - 5.0, ground_y),
		Color("#9e7442"), 2.0, true)
	var species: Array = recipe.get("species", [])
	var total := 0
	for entry_value: Variant in species:
		if entry_value is Dictionary:
			total += maxi(0, int(entry_value.get("share", 0)))
	if total <= 0:
		draw_circle(Vector2(size.x * 0.5, ground_y - 9.0), 6.0, Color("#aac35c"))
		return
	var plant_count := mini(12, maxi(3, total / 8))
	for index in plant_count:
		var roll := float(index) / float(maxi(1, plant_count - 1))
		var entry := _entry_for_roll(species, roll)
		var asset_id := str(entry.get("asset_id", ""))
		var x := 10.0 + float(index) / float(maxi(1, plant_count - 1)) * (size.x - 20.0)
		var height := 12.0 + float(abs(hash(asset_id)) % 12)
		var stem_base := Vector2(x, ground_y)
		var bloom := Vector2(x + sin(float(index) * 1.7) * 3.0, ground_y - height)
		draw_line(stem_base, bloom, Color("#65833b"), 1.6, true)
		draw_line(Vector2(x - 2.0, ground_y - height * 0.38),
			Vector2(x + 2.0, ground_y - height * 0.55), Color("#91aa48"), 1.2, true)
		var species_color := PETALS[abs(hash(asset_id)) % PETALS.size()]
		if asset_id.contains("moss") or asset_id.contains("clover") \
				or asset_id.contains("grass"):
			draw_circle(bloom, 3.0, Color("#a1ba54"))
		else:
			for petal in 5:
				var angle := TAU * float(petal) / 5.0
				draw_circle(bloom + Vector2(cos(angle), sin(angle)) * 3.0,
					2.0, species_color)
			draw_circle(bloom, 1.7, Color("#f1ce5c"))


func _entry_for_roll(species: Array, roll: float) -> Dictionary:
	var share_total := 0.0
	for entry_value: Variant in species:
		if entry_value is Dictionary:
			share_total += maxf(0.0, float(entry_value.get("share", 0)))
	if share_total <= 0.0:
		return {}
	var target := roll * share_total
	var running := 0.0
	for entry_value: Variant in species:
		if not entry_value is Dictionary:
			continue
		var entry: Dictionary = entry_value
		running += maxf(0.0, float(entry.get("share", 0)))
		if target <= running:
			return entry
	return species.back() as Dictionary
