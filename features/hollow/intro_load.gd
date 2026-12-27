extends RefCounted
## Intro's nested resources are loaded serially on a single worker.
## Only the main thread samples the cache, takes the result or joins on exit.
const INTRO := "res://levels/act_i/opening.tscn"
const CHECKPOINTS := [
	"res://features/act_opening/home_discovery.gd",
	"res://features/act_opening/adaptive_actor.gd",
	"res://features/act_opening/bank_recovery.gd",
	"res://features/hollow/adventure.gd",
	"res://levels/act_i/opening.gd",
	"res://levels/act_i/terrain.tscn",
	"res://levels/act_i/layout/survey.tscn",
	"res://levels/act_i/layout/woodland.tscn",
]

var _thread: Thread
var _seen := 0

func start() -> Error:
	if _thread != null:
		return ERR_BUSY
	_seen = 0
	_thread = Thread.new()
	var result := _thread.start(_read)
	if result != OK:
		_thread = null
	return result

func _read() -> Resource:
	return ResourceLoader.load(INTRO, "PackedScene")

func running() -> bool:
	return _thread != null and _thread.is_alive()

func progress() -> float:
	# Equal milestones including already warm resources. The ninth is
	# earned only when the caller receives a valid PackedScene.
	var loaded := 0
	for path: String in CHECKPOINTS:
		if ResourceLoader.has_cached(path):
			loaded += 1
	_seen = maxi(_seen, loaded)
	return float(_seen) / (CHECKPOINTS.size() + 1)

func finish() -> PackedScene:
	if _thread == null:
		return null
	var result := _thread.wait_to_finish() as PackedScene
	_thread = null
	return result
