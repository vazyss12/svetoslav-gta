extends SceneTree
# Скриншоты сырой модели bogdan.glb — вид спереди и сбоку (оконный режим).
# Запуск: Godot --path <проект> -s res://tools/shot_bogdan.gd

func _init() -> void:
	var dir := ProjectSettings.globalize_path("res://tools/shots")
	DirAccess.make_dir_recursive_absolute(dir)
	root.size = Vector2i(900, 900)

	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.64, 0.72)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.6, 0.65)
	we.environment = env
	root.add_child(we)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45, -25, 0)
	light.light_energy = 1.2
	root.add_child(light)

	var ps := load("res://assets/bogdan.glb") as PackedScene
	if ps == null:
		print("SHOT FAIL: bogdan.glb not found")
		quit(1)
		return
	var inst := ps.instantiate()
	root.add_child(inst)

	var cam := Camera3D.new()
	cam.current = true
	root.add_child(cam)

	for i in 10:
		await process_frame

	print("SHOTDBG model pos=", inst.position, " scale=", inst.scale)
	_dump(inst, 1)

	# вид спереди (камера с +Z), сбоку (с +X)
	await _shot(cam, Vector3(0, 0, 3.2), Vector3.ZERO, "bogdan_front")
	await _shot(cam, Vector3(3.2, 0, 0), Vector3.ZERO, "bogdan_side")
	print("SHOTS DONE")
	quit(0)

func _shot(cam: Camera3D, cam_pos: Vector3, target: Vector3, shot_name: String) -> void:
	cam.global_position = cam_pos
	cam.look_at(target, Vector3.UP)
	await RenderingServer.frame_post_draw
	var img: Image = cam.get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://tools/shots/%s.png" % shot_name))
	print("SHOT ", shot_name)

func _dump(n: Node, depth: int) -> void:
	var info := ""
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		var m := mi.mesh
		if m != null:
			info = " surfaces=%d" % m.get_surface_count()
			for s in m.get_surface_count():
				var a: Array = m.surface_get_arrays(s)
				info += " v%d" % (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
				var mat := m.surface_get_material(s)
				info += " mat=%s" % (mat.name if mat else "null")
	print("  ".repeat(depth), n.get_class(), " ", n.name, info)
	for c in n.get_children():
		_dump(c, depth + 1)
