extends SceneTree
# Почему фронтальный кадр пустой? Снимаем с 4 сторон и проверяем цвет пикселя в центре.

func _init() -> void:
	root.size = Vector2i(1280, 720)

	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.64, 0.72)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.5, 0.55)
	we.environment = env
	root.add_child(we)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45, -25, 0)
	light.light_energy = 1.2
	root.add_child(light)

	var p = preload("res://scripts/player_character.gd").new()
	root.add_child(p)
	p.apply_skin("default")

	var cam := Camera3D.new()
	cam.current = true
	root.add_child(cam)

	for i in 8:
		await process_frame
	p.visible = true
	for i in 40:
		p._animate_skeleton(0.016, false, false)
		await process_frame

	var target := Vector3(0, 0.7, 0)
	var bg := Color(0.55, 0.64, 0.72)
	var views := [
		["front_pz", Vector3(0, 0.9, 2.2)],
		["back_nz", Vector3(0, 0.9, -2.2)],
		["diag", Vector3(1.5, 0.9, 1.5)],
		["front_pz2", Vector3(0, 0.9, 2.2)],
	]
	for v in views:
		cam.global_position = v[1]
		cam.look_at(target)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := cam.get_viewport().get_texture().get_image()
		var c := img.get_pixel(img.get_width() / 2, img.get_height() / 2)
		print("VIEW ", v[0], " center=", c, " bg?", c.is_equal_approx(bg))
		img.save_png(ProjectSettings.globalize_path("res://tools/shots/dbg_%s.png" % v[0]))
	print("DONE")
	quit(0)
