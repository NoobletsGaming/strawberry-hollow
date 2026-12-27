extends SceneTree
## Convert the staged copy's raw woodland maps before preparing its export.
## Run through tools/launch.gd with STAGED_GAME_PATH set to the stage root.

const ROOT := "res://levels/act_i/sunlit_hollow/"
const MAPS := [
	"moss/Velvet.png",
	"surfaces/bark_B.png", "surfaces/bark_ORM.png",
	"surfaces/litter_B.png", "surfaces/litter_N.png", "surfaces/litter_ORM.png",
	"surfaces/moss_B.png", "surfaces/moss_N.png", "surfaces/moss_ORM.png",
	"surfaces/stone_B.png", "surfaces/stone_N.png",
	"surfaces/trail_B.png", "surfaces/trail_N.png", "surfaces/trail_ORM.png",
]


func _init() -> void:
	quit(_convert())


func _normalized(path: String) -> String:
	var result := path.replace("\\", "/").simplify_path().trim_suffix("/")
	return result.to_lower() if OS.get_name() == "Windows" else result


func _convert() -> int:
	var stage := OS.get_environment("STAGED_GAME_PATH")
	var project := ProjectSettings.globalize_path("res://")
	if stage.is_empty() or not stage.is_absolute_path() \
			or _normalized(stage) != _normalized(project) \
			or not FileAccess.file_exists("res://.compact-stage"):
		printerr("compact: expected a marked staged project matching STAGED_GAME_PATH")
		return 1
	var root := DirAccess.open("res://")
	if root == null or root.is_link(".compact-stage"):
		printerr("compact: invalid staged project")
		return 1
	for map in MAPS:
		var png: String = ROOT + map
		var webp := png.get_basename() + ".webp"
		# Refuse links in the staged paths before writing any output.
		var relative := webp.trim_prefix("res://")
		var current := ""
		for part in relative.split("/"):
			current = current.path_join(part)
			if root.is_link(current) or root.is_link(current + ".import"):
				printerr("compact: refusing linked path " + current)
				return 1
		var image := Image.new()
		if image.load(png) != OK:
			printerr("compact: cannot load " + png)
			return 1
		var bytes := image.save_webp_to_buffer(false, 1.0)
		var decoded := Image.new()
		if bytes.is_empty() or decoded.load_webp_from_buffer(bytes) != OK:
			printerr("compact: cannot encode " + png)
			return 1
		if image.get_format() != decoded.get_format() \
				or image.has_mipmaps() != decoded.has_mipmaps() \
				or image.get_mipmap_count() != decoded.get_mipmap_count() \
				or image.get_data() != decoded.get_data():
			printerr("compact: decoded pixels or format differ for " + png)
			return 1
		if image.generate_mipmaps() != OK or decoded.generate_mipmaps() != OK \
				or image.get_mipmap_count() != decoded.get_mipmap_count() \
				or image.get_data() != decoded.get_data():
			printerr("compact: generated mipmaps differ for " + png)
			return 1
		var output := FileAccess.open(webp, FileAccess.WRITE)
		if output == null:
			printerr("compact: cannot write " + webp)
			return 1
		output.store_buffer(bytes)
		output.close()
		var import_file := FileAccess.open(webp + ".import", FileAccess.WRITE)
		if import_file == null:
			printerr("compact: cannot write import settings for " + webp)
			return 1
		import_file.store_string("[remap]\n\nimporter=\"keep\"\n")
		import_file.close()
		print("compact: converted ", png)
	return 0
