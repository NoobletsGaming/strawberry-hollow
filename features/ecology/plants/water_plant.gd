class_name WaterPlant
extends SimCommand

## The `water` command: raise a plant's moisture, at most to full. The player
## and fairies send the same command through the same checks; `actor` says who
## asked. Watering a plant that is already full is allowed and changes nothing.

var target := 0
## How much to add, as a fraction of full.
var amount := 1.0


func _init(target_id: int, water_amount := 1.0, who := "") -> void:
	target = target_id
	amount = water_amount
	actor = who


func check(world: SimWorld) -> String:
	if not world.is_alive(target):
		return "target is gone"
	if not world.has_component(target, PlantRules.MOISTURE):
		return "target cannot be watered"
	if not amount > 0.0:
		return "no water"
	return ""


func apply(world: SimWorld) -> void:
	var level: float = world.get_field(target, PlantRules.MOISTURE, &"level", 0.0)
	world.set_field(target, PlantRules.MOISTURE, &"level", minf(1.0, level + amount))


func describe() -> String:
	return "water"
