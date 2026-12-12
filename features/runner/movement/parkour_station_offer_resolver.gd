class_name ParkourStationOfferResolver
extends Node

## Resolves offers sampled after the runner's physics callback, in the same tick.

var offer_consumer: Callable


func _ready() -> void:
	process_physics_priority = 2
	set_physics_process(true)


func _physics_process(_delta: float) -> void:
	if offer_consumer.is_valid():
		offer_consumer.call()
