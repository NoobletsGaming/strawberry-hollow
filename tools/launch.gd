extends SceneTree
## Starts Chibi, a scene or a probe script in a Godot process whose `user://`
## folder is not the player's real one, so saves, settings, the world clock and
## authored revisions stay untouched. Use it for playtests and probes; tests go
## through res://tests/run_all.gd.
##
## godot --headless --path . --script res://tools/launch.gd -- [options] [-- <godot args>]
##
## Options:
##   --save-profile <name>  Keep this run's saves in a named profile and reuse
##                          them next time. Without it the profile is
##                          throwaway: a temporary folder, deleted afterwards.
##   --profile-dir <path>   Use this folder as the profile and keep it.
##   --keep                 Keep the throwaway profile and print where it is.
##
## Everything after the second `--` goes to the new Godot process; with nothing
## there the game opens in a window from its main scene. `--path` to this
## project is added unless given. Examples:
##
##   ... launch.gd                                     play in a throwaway profile
##   ... launch.gd -- --save-profile meadow            play, keep the saves
##   ... launch.gd -- -- res://levels/rooftop_gym/rooftop_parkour_gym.tscn
##   ... launch.gd -- -- --headless --script res://tools/capture_intro_home_sky.gd
##
## The launcher sets HOME (macOS), APPDATA and LOCALAPPDATA (Windows) and
## XDG_* (Linux) for the new process, so `user://` is inside the profile from
## its first frame, and CHIBI_TEST_SANDBOX to the profile, so a test script
## also runs here. It shows the process's output as it comes and exits with
## its exit code.
##
## Named profiles live next to the real save folder, not inside it:
## <platform data folder>/Godot/app_userdata/<project name>-save-profiles/<name>/.

const UserDirSandbox := preload("res://tools/sandbox/user_dir_sandbox.gd")
const POLL_MSEC := 20
const READ_CHUNK := 65536

var _profile_name := ""
var _profile_dir := ""
var _keep := false
var _godot_args := PackedStringArray()


func _init() -> void:
	quit(_run())


func _run() -> int:
	if not _parse_args():
		return 2
	var throwaway := _profile_name == "" and _profile_dir == ""
	var home := _profile_home()
	if home == "":
		return 2
	if DirAccess.make_dir_recursive_absolute(home) != OK:
		printerr("launch: could not create the profile folder %s" % home)
		return 1
	print("launch: %s profile at %s" % ["throwaway" if throwaway else "saved", home])

	var saved := UserDirSandbox.save_env()
	UserDirSandbox.point_at(home)
	var pipe := OS.execute_with_pipe(OS.get_executable_path(), _child_args(), false)
	UserDirSandbox.restore(saved)
	if pipe.is_empty():
		printerr("launch: could not start Godot")
		return 1

	var pid: int = pipe.pid
	var streams: Array[FileAccess] = [pipe.stdio, pipe.stderr]
	while OS.is_process_running(pid):
		_drain(streams)
		OS.delay_msec(POLL_MSEC)
	_drain(streams)
	var code := OS.get_process_exit_code(pid)

	if throwaway and not _keep:
		UserDirSandbox.remove_tree(home)
	elif throwaway:
		print("launch: kept the throwaway profile at %s" % home)
	return code


func _parse_args() -> bool:
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		match args[i]:
			"--save-profile":
				i += 1
				_profile_name = args[i] if i < args.size() else ""
				if not _profile_name.is_valid_filename() or _profile_name.strip_edges() == "" \
						or _profile_name.begins_with("."):
					printerr("launch: --save-profile needs a plain folder name")
					return false
			"--profile-dir":
				i += 1
				_profile_dir = args[i] if i < args.size() else ""
				if _profile_dir == "":
					printerr("launch: --profile-dir needs a folder")
					return false
			"--keep":
				_keep = true
			"--":
				_godot_args = args.slice(i + 1)
				return true
			_:
				printerr("launch: unknown option %s (put Godot's arguments after a second --)" % args[i])
				return false
		i += 1
	return true


func _profile_home() -> String:
	if _profile_dir != "":
		return ProjectSettings.globalize_path(_profile_dir) if _profile_dir.contains("://") \
			else _profile_dir
	if _profile_name != "":
		var project := str(ProjectSettings.get_setting("application/config/name", "godot"))
		return OS.get_user_data_dir().get_base_dir().path_join(
			"%s-save-profiles" % project).path_join(_profile_name)
	return OS.get_temp_dir().path_join("chibi-launch-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])


func _child_args() -> PackedStringArray:
	var args := PackedStringArray()
	if not _godot_args.has("--path"):
		args.append_array(["--path", ProjectSettings.globalize_path("res://")])
	args.append_array(_godot_args)
	return args


## Copies the child's output to this console as it arrives, so a full pipe
## never blocks it.
func _drain(streams: Array[FileAccess]) -> void:
	for index in streams.size():
		var chunk := streams[index].get_buffer(READ_CHUNK)
		while not chunk.is_empty():
			var text := chunk.get_string_from_utf8()
			if index == 0:
				printraw(text)
			else:
				printerr(text.trim_suffix("\n"))
			chunk = streams[index].get_buffer(READ_CHUNK)
