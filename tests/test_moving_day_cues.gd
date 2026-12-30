extends "res://tests/sandboxed_test.gd"
## Dialogue remains legible with the temporary wordless sound score muted.

const RIDE := preload("res://features/act_opening/ride.gd")
const RIDE_SOUND := preload("res://features/act_opening/ride_sound.gd")
const LUNCH := preload("res://features/act_opening/lunch.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _run() -> void:
	# The score's caption controller is independent of audio playback.
	var ride := RIDE.new()
	ride._caption = PanelContainer.new()
	ride.add_child(ride._caption)
	ride._caption_text = Label.new()
	ride._caption.add_child(ride._caption_text)
	for line: Array in RIDE_SOUND.SPEECH:
		ride.elapsed = float(line[0])
		ride._update_caption()
		_check(ride._caption.visible and ride._caption_text.text == str(line[2]),
			"The ride shows the speaker and line at its cue")
		ride.elapsed = float(line[1])
		ride._update_caption()
		_check(not ride._caption.visible, "The ride caption clears between lines")
	ride.free()
	var host := Node3D.new()
	root.add_child(host)
	var lunch := LUNCH.new()
	host.add_child(lunch)
	lunch._build_captions()
	for cue: Array in [[7.72, "Chibi", "child"], [10.85, "Dad", "dad"],
			[14.1, "Mum", "mum"], [25.1, "Dad", "dad"], [29.3, "Mum", "mum"]]:
		lunch._update_captions(float(cue[0]) + 0.02)
		_check(lunch._caption_panel.visible and lunch._caption_text.text.begins_with(str(cue[1])),
			"The lunch shows the current speaker")
		var i := LUNCH.CUE_TIMES.find(cue[0])
		_check(i >= 0 and LUNCH.CUE_KINDS[i] == cue[2], "The voice cue matches the speaker")
	lunch._update_captions(18.0)
	_check(not lunch._caption_panel.visible, "The lunch caption clears during the drawing")
	host.queue_free()
	await host.tree_exited
	print("MOVING_DAY_CUES ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(1 if failures else 0)
