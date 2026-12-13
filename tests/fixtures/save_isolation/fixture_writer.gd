extends "res://tests/sandboxed_test.gd"
## A test-shaped script for tests/test_save_isolation.gd: it overwrites the
## same saves the seed wrote, counts its runs in user://, and exits 1 when
## given `--fail`, so a failing launch writes too.

const SaveIsolationFiles := preload("res://tests/fixtures/save_isolation/save_isolation_files.gd")


func _init() -> void:
	var runs := SaveIsolationFiles.count_run()
	SaveIsolationFiles.write_all("writer")
	print("WRITER_RUNS=%d" % runs)
	print("WRITER_USER_DIR=" + OS.get_user_data_dir())
	quit(1 if OS.get_cmdline_user_args().has("--fail") else 0)
