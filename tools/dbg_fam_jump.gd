extends SceneTree
# Покраска по СЕМЕЙСТВАМ (корпус=красный, рука=зелёный, нога=синий)
# в позе прыжка — показывает, чьим семейством тянется «план» у руки.
# Оконный режим: Godot --path <проект> -s res://tools/dbg_fam_jump.gd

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

	_colorize_families(p)

	# --- замер: какие вершины в прыжке отъезжают от покоя дальше всего ---
	# (скелетная деформация на GPU, поэтому считаем вручную по костям)
	var mi_m := _find_mesh(p._model)
	var sk_m := mi_m.get_node(mi_m.skeleton) as Skeleton3D
	for i in 40:
		p._animate_skeleton(0.016, false, false)
		await process_frame
	var rest_bones: Array[Transform3D] = []
	for b in sk_m.get_bone_count():
		rest_bones.append(sk_m.get_bone_global_pose(b))
	var rest_src: PackedVector3Array = (mi_m.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var bones_m: PackedInt32Array = (mi_m.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_BONES]
	var wts_m: PackedFloat32Array = (mi_m.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_WEIGHTS]

	for i in 10:
		p._animate_skeleton(0.016, false, true)
		await process_frame
	var jump_bones: Array[Transform3D] = []
	for b in sk_m.get_bone_count():
		jump_bones.append(sk_m.get_bone_global_pose(b))

	var moved: Array = []
	for i in rest_src.size():
		var p0 := _skin(rest_src[i], i, bones_m, wts_m, rest_bones, sk_m)
		var p1 := _skin(rest_src[i], i, bones_m, wts_m, jump_bones, sk_m)
		var d := p0.distance_to(p1)
		if d > 0.12:
			moved.append([d, i, p0, p1])
	moved.sort_custom(func(a, b): return a[0] > b[0])
	print("СМЕСТИЛИСЬ >0.12м: ", moved.size())
	for j in mini(20, moved.size()):
		var i: int = moved[j][1]
		var bb := 0
		var bw := -1.0
		for s in 4:
			if wts_m[i * 4 + s] > bw:
				bw = wts_m[i * 4 + s]
				bb = bones_m[i * 4 + s]
		var fam := "К"
		if bb > 4: fam = "Р"
		if bb > 10: fam = "Н"
		print("  d=", "%.3f" % moved[j][0], " rest=", moved[j][2], " jump=", moved[j][3],
			" кость=", bb, "(", fam, ") вес=", "%.2f" % bw)

	# снимки поз
	for i in 10:
		p._animate_skeleton(0.016, false, true)
		await process_frame
	await _shot(cam, Vector3(0, 0.7, 0), Vector3(1.4, 0.75, 0.3), "dbg_fam_jump_side")
	await _shot(cam, Vector3(0, 0.7, 0), Vector3(0.5, 0.75, 1.4), "dbg_fam_jump_front")

	for i in 40:
		p._animate_skeleton(0.016, false, false)
		await process_frame
	await _shot(cam, Vector3(0, 0.7, 0), Vector3(1.4, 0.75, 0.3), "dbg_fam_rest_side")

	print("SHOTS DONE")
	quit(0)

func _skin(v: Vector3, i: int, bones: PackedInt32Array, wts: PackedFloat32Array,
		poses: Array[Transform3D], sk: Skeleton3D) -> Vector3:
	var acc := Vector3.ZERO
	for s in 4:
		var w: float = wts[i * 4 + s]
		if w <= 0.0:
			continue
		var b: int = bones[i * 4 + s]
		var xf: Transform3D = poses[b] * sk.get_bone_rest(b).inverse()
		acc += w * (xf * v)
	return acc

func _colorize_families(p: Node) -> void:
	var mi := _find_mesh(p._model)
	if mi == null or not (mi.mesh is ArrayMesh):
		print("FAIL: mesh")
		return
	var am := mi.mesh as ArrayMesh
	var arrays: Array = am.surface_get_arrays(0)
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var wts: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var n: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var colors := PackedColorArray()
	colors.resize(n)
	var hist := [0, 0, 0]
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
		hist[fam] += 1
		# корпус=красный, рука=зелёный, нога=синий; внутри — яркость по кости
		var c: Color = [Color(1, 0.15, 0.15), Color(0.15, 1, 0.15), Color(0.2, 0.4, 1)][fam]
		colors[i] = c
	arrays[Mesh.ARRAY_COLOR] = colors
	var newmesh := ArrayMesh.new()
	newmesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mi.mesh = newmesh
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	print("FAM: корпус=", hist[0], " рука=", hist[1], " нога=", hist[2])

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
