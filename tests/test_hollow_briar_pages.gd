extends "res://tests/test_hollow_album.gd"
## Exercise the journey's optional Briar memory without mounting the scene.
## Each page is a real album snapshot in this test's private save folder.

func _cycle() -> bool:
	_open()
	if not check(s.album.owns() and s.phase == &"ride", "A fresh local adventure"):
		return false
	if not check(s.trip.briar_nest().is_empty() and not s.trip.remember_briar_nest(
			{"last_day": 1, "response": "roof"}), "No answer before the morning"):
		return false
	# The same short established-home fixture used by test_hollow_album.
	var home := {"stage":"home", "chibi_id":s.trip._chibi, "home_adventure_id":s.trip._home,
		"took_dipper":false, "returned_with":0, "beads":[[1.76,.6552,.036],[2.21,.55,.026]],
		"gestures":{"climbed":true,"balanced":true,"swung":true,"stood_beside":true,"heard_elders":true},
		"deferred":true, "gathered":2, "spent":2, "seams":2, "helped":true, "delegated":true}
	if not check(s.trip._store(home) and s.trip.sleep_to_morning(), "Wake at the first morning") \
			or not await _reopen(&"hollow"):
		return false
	s.advance(.25)
	var today := floori(clock.world_minutes / 1440.)
	if not check(s.hollow.route.day.awake and today == clock.day and s.trip.briar_nest().is_empty()
			and not s.trip.read().has("briar_nest"), "An older journey has no Briar answer"):
		return false
	if not _save(1,"Before the roof"):
		return false
	var original := FileAccess.get_file_as_string(s.album.slots.path(1))
	var bad_choices := [{}, {"last_day":today}, {"last_day":today,"response":"maybe"},
		{"last_day":today,"response":false}, {"last_day":float(today),"response":"roof"},
		{"last_day":today-1,"response":"roof"}, {"last_day":today+1,"response":"roof"},
		{"last_day":today,"response":"roof","extra":true}]
	for choice: Dictionary in bad_choices:
		if not check(not s.trip.remember_briar_nest(choice), "Reject invalid answer %s" % choice):
			return false
	if not check(s.trip.briar_nest().is_empty() and not s.trip.read().has("briar_nest"),
			"Rejected answers leave the old journey alone"):
		return false
	var roof := {"last_day":today,"response":"roof"}
	if not check(s.trip.remember_briar_nest(roof), "Remember the roof joke"):
		return false
	# The write is durable before an album capture or scene teardown.
	var saved: Dictionary = SaveFile.parse(s.trip.scope().path_of(s.trip))
	# Godot decodes JSON numbers as floats. The loader normalises them when
	# opening a journey. Check the raw value and the field types separately.
	var disk: Dictionary = saved.data.get("briar_nest", {})
	if not check(disk.size() == 2 and disk.get("response") == "roof" and disk.get("last_day") == today,
			"The answer is already on disk %s" % disk):
		return false
	roof.response = "listen"
	var copy: Dictionary = s.trip.briar_nest()
	copy.response = "listen"
	if not check(s.trip.briar_nest() == {"last_day":today,"response":"roof"},
			"Input and returned dictionaries cannot alter the answer") or not await _reopen(&"hollow"):
		return false
	s.advance(.25)
	if not check(s.trip.briar_nest() == {"last_day":today,"response":"roof"}
			and not s.trip.remember_briar_nest({"last_day":today,"response":"listen"}),
			"Reopening retains the answer and rejects a second one today") or not _save(2,"Blame the roof"):
		return false
	var roof_page := FileAccess.get_file_as_string(s.album.slots.path(2))
	var book = s.album.slots
	var doc: Dictionary = SaveFile.parse(book.path(2))
	if not check(book._check(doc).is_empty(), "The genuine page validates"):
		return false
	var forged := doc.duplicate(true)
	forged.records.hollow_journey.data.briar_nest.last_day = today + 1
	if not check(not book._check(forged).is_empty(), "A page from a future conversation is refused"):
		return false
	if not check(s.trip.sleep_to_morning(true), "Sleep to another morning") or not await _reopen(&"hollow"):
		return false
	s.advance(.25)
	var tomorrow := floori(clock.world_minutes / 1440.)
	if not check(tomorrow > today and s.trip.briar_nest().response == "roof"
			and not s.trip.remember_briar_nest({"last_day":today,"response":"listen"}),
			"Sleep preserves the answer and a stale day cannot overwrite it"):
		return false
	if not check(s.trip.remember_briar_nest({"last_day":tomorrow,"response":"listen"}),
			"Listen together on a later day") or not _save(3,"Listen together"):
		return false
	var listen_page := FileAccess.get_file_as_string(s.album.slots.path(3))
	if not await _reopen(&"hollow",1):
		return false
	s.advance(.25)
	if not check(s.trip.briar_nest().is_empty() and not s.trip.read().has("briar_nest"),
			"The earlier page has no future answer") or not await _reopen(&"hollow",2):
		return false
	s.advance(.25)
	if not check(s.trip.briar_nest() == {"last_day":today,"response":"roof"},
			"The roof page restores its own day and response") or not await _reopen(&"hollow",3):
		return false
	s.advance(.25)
	return check(s.trip.briar_nest() == {"last_day":tomorrow,"response":"listen"}
		and FileAccess.get_file_as_string(s.album.slots.path(1)) == original
		and FileAccess.get_file_as_string(s.album.slots.path(2)) == roof_page
		and FileAccess.get_file_as_string(s.album.slots.path(3)) == listen_page,
		"The later page restores its answer without rewriting any manual page")
