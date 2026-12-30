extends "res://tests/sandboxed_test.gd"
## Full labels and their real press targets stay together across input modes.
const CHOICE := preload("res://features/hollow/moss/choices.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", what)

func _run() -> void:
	var leaf := CHOICE.new()
	root.add_child(leaf)
	await process_frame
	leaf.show()
	var prompts := ["Watch the stream", "Weave a seat", "Slide the shuttle", "Take a packet",
		"Sit at the table", "Stay until dusk", "Keep this plan", "Take the dipper", "Pull up a stool",
		"A moment by the water", "See the other side", "Return to the flower bed"]
	for mode: StringName in [&"keys", &"touch", &"pad", &"mouse"]:
		leaf._mode = mode
		for span: Vector2 in [Vector2(1280,720), Vector2(923,426), Vector2(568,320)]:
			leaf._paper.size = span
			for words: String in prompts:
				leaf.first = words
				leaf.second = "Maybe later"
				leaf._layout()
				var a: Rect2 = leaf._take.get_global_rect()
				var b: Rect2 = leaf._back.get_global_rect()
				var desc := "%s on %s %s" % [words, span, mode]
				_check(a.end.x <= b.position.x - 10 and a.position.x >= 16 and b.end.x <= span.x - 16, desc)
				_check(leaf.target_at(a.get_center()) == &"take" and leaf.target_at(b.get_center()) == &"back", desc)
				for button: Button in [leaf._take, leaf._back]:
					var text := button.accessibility_name
					var face := leaf._title_face(text, button.size.x)
					var rows: PackedStringArray = face.lines
					_check(" ".join(rows) == text and face.points >= 18 and rows.size() <= 2, "Readable " + desc)
					for row in rows:
						_check(leaf._measure(row, face.points) <= button.size.x - leaf.LEAF_MARGIN, "Fits " + desc)
				leaf.second = ""
				leaf._layout()
				_check(leaf._take.get_global_rect().get_center().x == span.x / 2 and leaf.target_at(leaf._take.get_global_rect().get_center()) == &"take", desc)
	leaf.queue_free()
	await process_frame
	print("HOLLOW ACTION LABELS ", "PASS" if failures == 0 else "FAIL", " checks=", checks, " failures=", failures)
	quit(0 if failures == 0 else 1)
