extends SceneTree
# Сравнение прыжка: bogdan против default (Светослав) — текстурный кадр side.
# Если рука-«полоса» есть и у Светослава — это нормальная анимация, не дефект.
# Оконный режим: Godot --path <проект> -s res://tools/dbg_cmp_jump.gd

func _init() -> void:
	var dir := ProjectSettings.globalize_path("res://tools/shots")
	DirAccess.make_dir_recursive_absolute(dir)
	root.size = Vector2i(900, 900)

	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.75, 0.78, 0.82)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.7, 0.7)
	we.environment = env
	root.add_child(we)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45, -25, 0)
	light.light_energy = 1.2
	root.add_child(light)

	var cam := Camera3D.new()
	cam.current = true
	root.add_child(cam)

	for skin in ["default", "bogdan"]:
		var p = preload("res://scripts/player_character.gd").new()
		root.add_child(p)
		p.apply_skin(skin)
		for i in 8:
			await process_frame
		p.visible = true
		for i in 40:
			p._animate_skeleton(0.016, false, false)
			await process_frame
		for i in 10:
			p._animate_skeleton(0.016, false, true)
			await process_frame
		await _shot(cam, Vector3(0, 0.7, 0), Vector3(2.2, 0.9, 0), "cmp_jump_" + skin)
		p.queue_free()
		for i in 4:
			await process_frame

	print("SHOTS DONE")
	quit(0)

func _shot(cam: Camera3D, target: Vector3, pos: Vector3, shot_name: String) -> void:
	cam.global_position = pos
	cam.look_at(target)
	await RenderingServer.frame_post_draw
	var img := cam.get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://tools/shots/%s.png" % shot_name))
	print("SHOT ", shot_name)
