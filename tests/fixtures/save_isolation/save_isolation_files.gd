extends RefCounted
## The saves tests/test_save_isolation.gd seeds and then tries to overwrite:
## the app records, a world's sim record and backup, a local authored
## revision and the LAN identity, at the paths the game uses.

const PATHS := [
	"user://app/world_clock.json",
	"user://app/settings.json",
	"user://worlds/rooftop_gym/sim.json",
	"user://worlds/rooftop_gym/sim.json.bak",
	"user://authored_worlds/local/meadow/revision.json",
	"user://colony_lan_identity.bin",
]
const COUNT_PATH := "user://save_isolation_runs.txt"


static func write_all(tag: String) -> void:
	for path: String in PATHS:
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify({"written_by": tag, "path": path, "at": Time.get_ticks_usec()}))
		file.close()


## Adds one to the run count kept in user:// and returns it.
static func count_run() -> int:
	var runs := 1
	if FileAccess.file_exists(COUNT_PATH):
		runs = int(FileAccess.get_file_as_string(COUNT_PATH)) + 1
	var file := FileAccess.open(COUNT_PATH, FileAccess.WRITE)
	file.store_string(str(runs))
	file.close()
	return runs
