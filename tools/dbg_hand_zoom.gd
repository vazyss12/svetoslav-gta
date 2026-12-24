extends SceneTree
# Крупные кадры зоны «кисть лежит на бедре» (y≈-0.17, x≈-0.24):
# raw меш и rigged в покое — видно, где палец, где штанина и что между ними.
# Оконный режим: Godot --path <проект> -s res://tools/dbg_hand_zoom.gd

func _init() -> void:
	var dir := ProjectSettings.globalize_path("res://tools/shots")
	DirAccess.make_dir_recursive_absolute(dir)
	root.size = Vector2i(900, 900)

	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.75, 0.78, 0.82)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.8, 0.8)
	we.environment = env
	root.add_child(we)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45, -25, 0)
	light.light_energy = 1.5
	root.add_child(light)

	var cam := Camera3D.new()
	cam.current = true
	root.add_child(cam)

	var target := Vector3(-0.24, -0.16, 0.03)   # зона соприкосновения кисти и бедра

	# 1) raw
	var raw := (load("res://assets/bogdan.glb") as PackedScene).instantiate()
	root.add_child(raw)
	for i in 6:
		await process_frame
	await _shot(cam, target, Vector3(-0.9, -0.14, 0.35), "dbg_hand_raw_side")
	await _shot(cam, target, Vector3(-0.45, -0.14, 0.75), "dbg_hand_raw_front")
	raw.queue_free()

	# 2) rigged напрямую (те же координаты, что у raw — без игрока/масштаба)
	var rig := (load("res://assets/bogdan_rigged.scn") as PackedScene).instantiate()
	root.add_child(rig)
	for i in 6:
		await process_frame
	await _shot(cam, target, Vector3(-0.9, -0.14, 0.35), "dbg_hand_rig_side")
	await _shot(cam, target, Vector3(-0.45, -0.14, 0.75), "dbg_hand_rig_front")

	print("SHOTS DONE")
	quit(0)

func _shot(cam: Camera3D, target: Vector3, pos: Vector3, shot_name: String) -> void:
	cam.global_position = pos
	cam.look_at(target)
	await RenderingServer.frame_post_draw
	var img := cam.get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://tools/shots/%s.png" % shot_name))
	print("SHOT ", shot_name)
