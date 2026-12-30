extends "res://tests/sandboxed_test.gd"
## A photograph may trail the garden, never lead it. Exercise each durable
## discovery on its own so an unrelated missing flag cannot mask a mismatch.
const BOOK := preload("res://features/hollow/album/bookmarks.gd")
var _count := 0
var _faults := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	_count += 1
	if not ok:
		_faults += 1
		printerr("FAIL ",label)

func _leaf(memories: Array) -> Dictionary:
	return {"notes":{"memories":memories},"place":{"part":"opening"}}

func _run() -> void:
	var home := _leaf([])
	_check(BOOK.garden_matches(home,{}),"A first day can predate Glen")
	var values := {
		"breakfast":{"outing":{"meal":0}},
		"glen":{"seen":true}, "glen_cross":{"seen":true},
		"glen_daisy":{"tickled":0}, "glen_pool":{"restoration":3},
		"glen_kept_cress":{"river":{"met":0}},
		"glen_kept_living":{"river":{"living":3}},
		"glen_kept_timber":{"river":{"timber":4}},
		"glen_kept_ferry":{"ferry":{"flight":0}},
		"glen_kept_oak":{"hazel":{"opened":127}},
		"glen_kept_swatch":{"dyes":{"made":{"lilac":128}}},
		"glen_kept_rain":{"rain":{"sketch":[0,"1111",0,""]}}
	}
	for kind: String in BOOK.GLEN.GARDEN.KEPT.KEYS:
		var saved := {}
		saved[kind] = {"day":0,"line":"1111"}
		values["glen_kept_" + kind] = {"memories":saved}
	for id: String in values:
		var page := _leaf([id])
		var proof: Dictionary = values[id]
		_check(BOOK.garden_matches(page,proof),"Proof for "+id)
		_check(not BOOK.garden_matches(page,{}),"Missing "+id)
		_check(BOOK.garden_matches(home,proof),"Garden ahead of "+id)
	var garden := {"rain":{"sketch":[0,"1111",0,""]},
		"rain_garden":{"prints":[{"line":"1111","at":122},{"line":"0000","at":133}]}}
	var printed := _leaf(["glen_kept_rain_garden"])
	_check(BOOK.garden_matches(printed,garden),"A legacy pair loads")
	printed.rain_pair = BOOK.rain_pair(garden)
	var round_trip: Dictionary = JSON.parse_string(JSON.stringify(printed))
	_check(BOOK.valid_pair(round_trip.rain_pair,133.) and BOOK.garden_matches(round_trip,garden),
			"JSON numbers preserve paired identity")
	garden.rain_garden.prints[1].at += 1
	_check(not BOOK.garden_matches(round_trip,garden),"Same flowers from a different morning")
	_check(not BOOK.valid_pair(round_trip.rain_pair,132.),"Future print")
	for broken in [false, [], ["1111","0000"], [["1212",41],["xxxx",42]], [["1122",0],["0231",2.4]]]:
		_check(not BOOK.valid_pair(broken,1440.),"Malformed pair")
	print("GARDEN EVIDENCE ", _count, " checks, failures=", _faults)
	quit(1 if _faults else 0)
