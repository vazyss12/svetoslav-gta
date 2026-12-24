extends SceneTree
# Измерение задержки рендера: в застрявшем состоянии каждую кадр ставим
# УНИКАЛЬНЫЙ угол LeftUpperArm и снимаем. Какой угол виден на кадре N —
# столько кадров отстаёт рендер.
# Углы: 0, -0.3, -0.6, -0.9, -1.2, -1.5 (по кадрам).
# Оконный режим: Godot --path <проект> -s res://tools/dbg_lag.gd

func _init() -> void:
	var dir := ProjectSettings.globalize_path("res://tools/shots")
	DirAccess.make_dir_recursive_absolute(dir)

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

	var p = preload("res://scripts/player_character.gd").new()
	root.add_child(p)
	p.apply_skin("bogdan")
	for i in 8:
		await process_frame
	p.visible = true
	cam.global_position = Vector3(2.2, 0.9, 0)
	cam.look_at(Vector3(0, 0.7, 0))
	var sk: Skeleton3D = p._skeleton
	var idx: int = p._bone_idx["LeftUpperArm"]

	# воспроизводим застревание
	for i in 40:
		p._animate_skeleton(0.016, false, false)
		await process_frame
	for i in 10:
		p._animate_skeleton(0.016, false, true)
		await process_frame

	var angles := [0.0, -0.3, -0.6, -0.9, -1.2, -1.5]
	for i in angles.size():
		sk.set_bone_pose_rotation(idx, Quaternion(Vector3.RIGHT, angles[i]))
		await _shot(cam, "lag%d" % i, angles[i])

	print("DONE")
	quit(0)

func _shot(cam: Camera3D, shot_name: String, ang: float) -> void:
	await RenderingServer.frame_post_draw
	var img := cam.get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://tools/shots/%s.png" % shot_name))
	print("SHOT ", shot_name, " жгл=", ang, " [f", Engine.get_process_frames(), "]")
