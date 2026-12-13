extends SceneTree
## Seeds a disposable parent save folder for tests/test_save_isolation.gd.
## Started directly, without the runner, on purpose: the parent home it runs
## in is a temporary folder that test made. Never start it any other way.

const SaveIsolationFiles := preload("res://tests/fixtures/save_isolation/save_isolation_files.gd")


func _init() -> void:
	SaveIsolationFiles.write_all("seed")
	print("USER_DIR=" + OS.get_user_data_dir())
	quit()
