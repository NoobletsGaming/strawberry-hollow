extends SceneTree
## Authoring tool. Use a rendered Godot instance with an isolated profile.
## Writes one cylindrical data texture. No imported sky photographs.
const CLOUDS := preload("res://tools/hollow/cloud_volume.gdshader")
const OUTPUT := "res://features/hollow/art/cumulus.res"

func _initialize() -> void:
	call_deferred("_bake")

func _bake() -> void:
	if DisplayServer.get_name()=="headless":
		push_error("Cloud shading requires a rendering device.")
		quit(1)
		return
	var v := SubViewport.new()
	v.size = Vector2i(512,768)
	v.disable_3d = true
	v.render_target_update_mode = SubViewport.UPDATE_ONCE
	root.add_child(v)
	var sky := ColorRect.new()
	var mat := ShaderMaterial.new()
	mat.shader = CLOUDS
	sky.material = mat
	sky.size = v.size
	v.add_child(sky)
	var img := Image.create(4096,768,false,Image.FORMAT_RGBA8)
	for i in 8:
		await process_frame
		mat.set_shader_parameter("longitude",float(i)*.125)
		v.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		var tile := v.get_texture().get_image()
		tile.convert(Image.FORMAT_RGBA8)
		img.blit_rect(tile,Rect2i(0,0,512,768),Vector2i(512*i,0))
	var peak := 0.
	var total := 0.0
	for i in range(0,4096,16):
		for j in range(0,768,16):
			var value := img.get_pixel(i,j).r
			peak = maxf(peak,value)
			total += value
	var cover := total / (256. * 48.)
	print("Cloud volume ",img.get_size()," coverage ",cover," peak ",peak)
	if cover < .04 or cover > .74 or peak < .85:
		push_error("Clouds were not drawn.")
		quit(2)
		return
	img.convert(Image.FORMAT_RGB8)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	var err := ResourceSaver.save(tex, OUTPUT, ResourceSaver.FLAG_COMPRESS)
	v.queue_free()
	await process_frame
	print("Baked a sky. ", error_string(err))
	quit(err)
