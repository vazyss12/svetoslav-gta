extends SceneTree
# Один кадр прыжка (старт из покоя) тремя способами: текстура, кости, семейства.
# Чтобы понять, из чего состоит «лист» между поясом и рукой.
# Оконный режим: Godot --path <проект> -s res://tools/dbg_jump_x2.gd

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

	var p = preload("res://scripts/player_character.gd").new()
	root.add_child(p)
	p.apply_skin("bogdan")

	var cam := Camera3D.new()
	cam.current = true
	root.add_child(cam)

	for i in 8:
		await process_frame
	p.visible = true
	# старт из покоя, затем прыжок — как в shot_bogdan_poses
	for i in 40:
		p._animate_skeleton(0.016, false, false)
		await process_frame
	for i in 10:
		p._animate_skeleton(0.016, false, true)
		await process_frame
	await _shot(cam, Vector3(0, 0.7, 0), Vector3(2.2, 0.9, 0), "x2_jump_tex")
	# тот же кадр без направленного света — тень исчезнет, геометрия останется
	light.light_energy = 0.0
	await _shot(cam, Vector3(0, 0.7, 0), Vector3(2.2, 0.9, 0), "x2_jump_tex_nolight")
	light.light_energy = 1.2

	var mi := _find_mesh(p._model)
	_paint_bones(mi)
	await _shot(cam, Vector3(0, 0.7, 0), Vector3(2.2, 0.9, 0), "x2_jump_bones")

	var mi2 := _find_mesh(p._model)
	_paint_fam(mi2)
	await _shot(cam, Vector3(0, 0.7, 0), Vector3(2.2, 0.9, 0), "x2_jump_fam")

	var mi3 := _find_mesh(p._model)
	_paint_sides(mi3)
	await _shot(cam, Vector3(0, 0.7, 0), Vector3(2.2, 0.9, 0), "x2_jump_sides")

	print("SHOTS DONE")
	quit(0)

func _paint_sides(mi: MeshInstance3D) -> void:
	var am := mi.mesh as ArrayMesh
	var arrays: Array = am.surface_get_arrays(0)
	var n: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var wts: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var colors := PackedColorArray()
	colors.resize(n)
	for i in n:
		var bb := 0
		var bw := -1.0
		for s in 4:
			if wts[i * 4 + s] > bw:
				bw = wts[i * 4 + s]
				bb = bones[i * 4 + s]
		# левая рука/нога = красный, правая = синий, корпус = белый
		var c := Color(1, 1, 1)
		if bb >= 5 and bb <= 7:
			c = Color(1, 0.2, 0.2)
		elif bb >= 8 and bb <= 10:
			c = Color(0.2, 0.4, 1)
		elif bb >= 11 and bb <= 13:
			c = Color(1, 0.6, 0.1)
		elif bb >= 14:
			c = Color(0.1, 0.8, 0.8)
		colors[i] = c
	arrays[Mesh.ARRAY_COLOR] = colors
	var newmesh := ArrayMesh.new()
	newmesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mi.mesh = newmesh
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat

func _paint_bones(mi: MeshInstance3D) -> void:
	var am := mi.mesh as ArrayMesh
	var arrays: Array = am.surface_get_arrays(0)
	var n: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var wts: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var palette := [
		Color(0.1, 0.9, 0.9), Color(0.3, 0.3, 1), Color(0.2, 1, 0.4), Color(0.6, 0.3, 1),
		Color(0.2, 0.6, 1), Color(0.9, 0.3, 1), Color(0.1, 1, 0.7), Color(1, 0.4, 0.7),
		Color(0.4, 1, 0.9), Color(1, 0.2, 0.5), Color(0.2, 1, 0.2), Color(0.9, 0.9, 0.2),
		Color(0.5, 0.5, 1), Color(1, 0.5, 0.3), Color(0.8, 0.2, 1), Color(0.2, 1, 0.9),
		Color(1, 0.3, 0.3),
	]
	var colors := PackedColorArray()
	colors.resize(n)
	for i in n:
		var bb := 0
		var bw := -1.0
		for s in 4:
			if wts[i * 4 + s] > bw:
				bw = wts[i * 4 + s]
				bb = bones[i * 4 + s]
		colors[i] = palette[bb]
	arrays[Mesh.ARRAY_COLOR] = colors
	var newmesh := ArrayMesh.new()
	newmesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mi.mesh = newmesh
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat

func _paint_fam(mi: MeshInstance3D) -> void:
	var am := mi.mesh as ArrayMesh
	var arrays: Array = am.surface_get_arrays(0)
	var n: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var wts: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var colors := PackedColorArray()
	colors.resize(n)
	for i in n:
		var bb := 0
		var bw := -1.0
		for s in 4:
			if wts[i * 4 + s] > bw:
				bw = wts[i * 4 + s]
				bb = bones[i * 4 + s]
		var fam := 0
		if bb > 4: fam = 1
		if bb > 10: fam = 2
		colors[i] = [Color(1, 0.15, 0.15), Color(0.15, 1, 0.15), Color(0.2, 0.4, 1)][fam]
	arrays[Mesh.ARRAY_COLOR] = colors
	var newmesh := ArrayMesh.new()
	newmesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mi.mesh = newmesh
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat

func _find_mesh(root: Node) -> MeshInstance3D:
	var stack: Array[Node] = [root]
	while stack.size() > 0:
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			return cur
		for c in cur.get_children():
			stack.append(c)
	return null

func _shot(cam: Camera3D, target: Vector3, pos: Vector3, shot_name: String) -> void:
	cam.global_position = pos
	cam.look_at(target)
	await RenderingServer.frame_post_draw
	var img := cam.get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://tools/shots/%s.png" % shot_name))
	print("SHOT ", shot_name)
