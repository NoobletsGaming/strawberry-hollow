extends "res://tests/sandboxed_test.gd"
## Loading includes the nested scripts used only after shaping either lip.
## Log each name separately so a failed dependency can be found on its own.
const FILES := ["seep", "grain", "spray", "print_ink", "sill_book", "sill_play", "margins",
	"reach", "marks", "book", "ink", "work", "play", "hollow"]

func _initialize() -> void:
	call_deferred("_verify")

func _verify() -> void:
	var errors := 0
	for part: String in FILES:
		var code := ResourceLoader.load("res://features/hollow/glen/rain/"+part+".gd") as GDScript
		if code==null or not code.can_instantiate():
			printerr("FAIL: Could not load ",part)
			errors += 1
		else:
			print("PASS: ",part)
	for part: String in ["rain_pockets","rain_seed_touch","rain_diary"]:
		var walk := ResourceLoader.load("res://tests/test_glen_"+part+".gd") as GDScript
		if walk==null or not walk.can_instantiate():
			printerr("FAIL: Could not load ",part)
			errors += 1
		else:
			print("PASS: ",part)
	quit(1 if errors else 0)
