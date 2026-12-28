extends SceneTree
## Render the shared visual for review with the isolated launcher and a renderer.
## godot --headless --path . --script res://tools/launch.gd -- -- --rendering-method mobile --resolution 420x520 --script res://tools/wardrobe/render_atlas_portraits.gd -- --output=/absolute/review/folder
## Existing atlas art is never updated by this tool.

const Thumbnail := preload("res://ui/menu/character/chibi_thumbnail.gd")


func _initialize() -> void:
	call_deferred("_render")


func _render() -> void:
	var output := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
		else:
			printerr("Legacy wardrobe options are retired.")
			quit(2)
			return
	var project := ProjectSettings.globalize_path("res://").simplify_path().trim_suffix("/")
	var folder := output.simplify_path().trim_suffix("/")
	if (not folder.is_absolute_path() or folder.begins_with("res://")
			or folder.begins_with("user://") or folder.to_lower() == project.to_lower()
			or folder.to_lower().begins_with(project.to_lower() + "/")):
		printerr("Pass --output=/absolute/path outside the game project.")
		quit(2)
		return
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		printerr("Could not create review folder: ", folder)
		quit(1)
		return
	# Review the exact same pose, framing and lighting that the Atlas uses.
	var target := TextureRect.new()
	root.add_child(target)
	for view in ["standing", "portrait"]:
		var path := folder.path_join("chibi-" + view + ".png")
		if FileAccess.file_exists(path):
			printerr("Choose a new review folder to keep the existing image: ", path)
			quit(1)
			return
		await Thumbnail.load_into(target, {}, view == "portrait")
		if target.texture == null or target.texture.get_image().save_png(path) != OK:
			printerr("Could not save review image. Use a graphical renderer.")
			quit(1)
			return
	quit(0)
