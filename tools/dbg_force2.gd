extends SceneTree
# После idle40+jump10 (рендер залип): A shot, B force_update_all_bone_transforms + shot,
# C переприсвоение mi.mesh + shot, D прямая установка + shot.
# Оконный режим: Godot --path <проект> -s res://tools/dbg_force2.gd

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

	for i in 40:
		p._animate_skeleton(0.016, false, false)
		await process_frame
	for i in 10:
		p._animate_skeleton(0.016, false, true)
		await process_frame

	await _shot(cam, sk, idx, "f2_a_stuck")

	sk.force_update_all_bone_transforms()
	await _shot(cam, sk, idx, "f2_b_force")

	var mi := _find_mesh(p._model)
	var oldmesh: Mesh = mi.mesh
	mi.mesh = null
	mi.mesh = oldmesh
	await _shot(cam, sk, idx, "f2_c_remesh")

	sk.set_bone_pose_rotation(idx, Quaternion(Vector3.RIGHT, -1.5))
	await _shot(cam, sk, idx, "f2_d_direct")

	print("DONE")
	quit(0)

func _find_mesh(root: Node) -> MeshInstance3D:
	var stack: Array[Node] = [root]
	while stack.size() > 0:
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			return cur
		for c in cur.get_children():
			stack.append(c)
	return null

func _shot(cam: Camera3D, sk: Skeleton3D, idx: int, shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := cam.get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://tools/shots/%s.png" % shot_name))
	print("SHOT ", shot_name, " [f", Engine.get_process_frames(),
		"] поза=", sk.get_bone_pose_rotation(idx).get_euler().x)
