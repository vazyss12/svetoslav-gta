extends SceneTree
# Скриншоты поз скина "bogdan" (оконный режим, НЕ headless).
# Запуск: Godot --path <проект> -s res://tools/shot_bogdan_poses.gd
# Скриншоты: res://tools/shots/bogdan_*.png

func _init() -> void:
	var dir := ProjectSettings.globalize_path("res://tools/shots")
	DirAccess.make_dir_recursive_absolute(dir)
	root.size = Vector2i(900, 900)

	# --- окружение ---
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

	# --- игрок скином Богдан ---
	var p = preload("res://scripts/player_character.gd").new()
	root.add_child(p)
	p.apply_skin("bogdan")

	# --- камера ---
	var cam := Camera3D.new()
	cam.current = true
	root.add_child(cam)

	for i in 8:
		await process_frame
	p.visible = true

	print("DEBUG bogdan model=", p._model != null)
	if p._model != null:
		_dump(p._model, 1)
	print("DEBUG skeleton=", p.get("_skeleton") != null, " bones=", (p.get("_bone_idx") as Dictionary).size())

	var target := Vector3(0, 0.7, 0)

	# ПОКОЙ (сглаживание ~40 кадров)
	for i in 40:
		p._animate_skeleton(0.016, false, false)
		await process_frame
	await _shot(cam, target, Vector3(0, 0.9, 2.2), "bogdan_idle_front")
	await _shot(cam, target, Vector3(2.2, 0.9, 0), "bogdan_idle_side")

	# ХОДЬБА
	p._swing = 1.0
	p._walk_phase = PI / 2.0
	p._animate_skeleton(0.016, true, false)
	await _shot(cam, target, Vector3(2.2, 0.9, 0), "bogdan_walk_side")
	p._walk_phase = PI * 0.8
	p._animate_skeleton(0.016, true, false)
	await _shot(cam, target, Vector3(0, 0.9, 2.2), "bogdan_walk_front")

	# ПРЫЖОК
	for i in 30:
		p._animate_skeleton(0.016, false, true)
		await process_frame
	await _shot(cam, target, Vector3(2.2, 0.9, 0), "bogdan_jump_side")

	print("SHOTS DONE")
	quit(0)

func _shot(cam: Camera3D, target: Vector3, pos: Vector3, shot_name: String) -> void:
	cam.global_position = pos
	cam.look_at(target)
	await RenderingServer.frame_post_draw
	var img := cam.get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://tools/shots/%s.png" % shot_name))
	print("SHOT ", shot_name)

func _dump(n: Node, depth: int) -> void:
	var info := ""
	if n is Node3D:
		var n3 := n as Node3D
		info = " pos=" + str(n3.position) + " scale=" + str(n3.scale) + " vis=" + str(n3.visible)
	print("  ".repeat(depth), n.get_class(), " ", n.name, info)
	for c in n.get_children():
		_dump(c, depth + 1)
