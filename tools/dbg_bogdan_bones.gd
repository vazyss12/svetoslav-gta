extends SceneTree
# Отладка весов Богдана: красит вершины по доминирующей кости и снимает
# покой/ходьбу. Оконный режим: Godot --path <проект> -s res://tools/dbg_bogdan_bones.gd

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
	print("DBG до apply_skin: _model=", p._model.get_path() if p._model else "null")
	p.apply_skin("bogdan")
	print("DBG после apply_skin: _model=", p._model.get_path() if p._model else "null")

	var cam := Camera3D.new()
	cam.current = true
	root.add_child(cam)

	for i in 8:
		await process_frame
	p.visible = true

	var kids: Array[Node] = []
	_collect(p, kids)
	for c in kids:
		if c is Node3D and c.get_parent() == p:
			print("DBG прямой ребёнок p: ", c.get_class(), " name=", c.name, " path=", c.get_path())
	print("DBG p._model=", p._model.get_path() if p._model else "null")

	var bone_names := [
		"Hips", "Spine", "Chest", "Neck", "Head",
		"L.UpperArm", "L.ForeArm", "L.Hand",
		"R.UpperArm", "R.ForeArm", "R.Hand",
		"L.UpLeg", "L.Leg", "L.Foot",
		"R.UpLeg", "R.Leg", "R.Foot",
	]

	# тест 1: сплошной красный — если останутся чёрные регионы,
	# значит их рисует НЕ этот материал (второй рендерер)
	_red_test(p)
	await process_frame
	var mi_probe := _find_first_mesh(p._model)
	if mi_probe != null:
		print("REDTEST перед снимком: override=", mi_probe.material_override,
			" class=", mi_probe.material_override.get_class() if mi_probe.material_override else "null")
	await _shot(cam, Vector3(0, 0.7, 0), Vector3(1.4, 0.75, 0.3), "dbg_red_test")

	_colorize(p, bone_names)

	var target := Vector3(0, 0.7, 0)

	# покой
	for i in 40:
		p._animate_skeleton(0.016, false, false)
		await process_frame
	await _shot(cam, Vector3(0, 0.7, 0), Vector3(1.4, 0.75, 0.3), "dbg_bones_rest_side")

	# ходьба
	p._swing = 1.0
	p._walk_phase = PI / 2.0
	p._animate_skeleton(0.016, true, false)
	await _shot(cam, Vector3(0, 0.7, 0), Vector3(1.4, 0.75, 0.3), "dbg_bones_walk_side")
	p._walk_phase = PI * 0.8
	p._animate_skeleton(0.016, true, false)
	await _shot(cam, Vector3(0, 0.7, 0), Vector3(0.9, 0.75, -1.1), "dbg_bones_walk_back")

	# прыжок («план» у руки)
	for i in 10:
		p._animate_skeleton(0.016, false, true)
		await process_frame
	await _shot(cam, Vector3(0, 0.7, 0), Vector3(1.4, 0.75, 0.3), "dbg_bones_jump_side")
	await _shot(cam, Vector3(0, 0.7, 0), Vector3(0.4, 0.75, 1.5), "dbg_bones_jump_front")

	print("SHOTS DONE")
	quit(0)

func _find_first_mesh(root: Node) -> MeshInstance3D:
	var stack: Array[Node] = [root]
	while stack.size() > 0:
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			return cur
		for c in cur.get_children():
			stack.append(c)
	return null

func _red_test(p: Node) -> void:
	var all: Array[Node] = []
	_collect(p, all)
	var cnt := 0
	for cur in all:
		if cur is MeshInstance3D:
			cnt += 1
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(1, 0, 0)
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			(cur as MeshInstance3D).material_override = m
			print("REDTEST mesh=", cur.name, " path=", cur.get_path(),
				" surfaces=", (cur as MeshInstance3D).mesh.get_surface_count())
	print("REDTEST всего MeshInstance в дереве=", cnt)

func _collect(n: Node, out: Array[Node]) -> void:
	out.append(n)
	for c in n.get_children():
		_collect(c, out)

func _colorize(p: Node, bone_names: Array) -> void:
	var stack: Array[Node] = [p._model]
	var mi: MeshInstance3D = null
	while stack.size() > 0:
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			mi = cur
			break
		for c in cur.get_children():
			stack.append(c)
	if mi == null or not (mi.mesh is ArrayMesh):
		print("DBG FAIL: mesh не найден")
		return
	var am := mi.mesh as ArrayMesh
	var arrays: Array = am.surface_get_arrays(0)
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var wts: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var n: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var colors := PackedColorArray()
	colors.resize(n)
	var hist := {}
	for i in n:
		var bb := 0
		var bw := -1.0
		for s in 4:
			if wts[i * 4 + s] > bw:
				bw = wts[i * 4 + s]
				bb = bones[i * 4 + s]
		colors[i] = Color.from_hsv(float(bb) / 17.0, 0.85, 1.0)
		hist[bb] = hist.get(bb, 0) + 1
	arrays[Mesh.ARRAY_COLOR] = colors
	var newmesh := ArrayMesh.new()
	newmesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mi.mesh = newmesh
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color.WHITE
	mat.roughness = 0.9
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	print("DBG: покраска готова, surfaces=", am.get_surface_count(),
		" c0=", colors[0], " c5000=", colors[mini(5000, n - 1)], " n=", n)
	for b in bone_names.size():
		if hist.has(b):
			print("  ", bone_names[b], "=", hist[b])

func _shot(cam: Camera3D, target: Vector3, pos: Vector3, shot_name: String) -> void:
	cam.global_position = pos
	cam.look_at(target)
	await RenderingServer.frame_post_draw
	var img := cam.get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://tools/shots/%s.png" % shot_name))
	var cx := img.get_width() / 2
	var cy := img.get_height() / 2
	var samples := []
	for yy in range(150, 600, 45):
		samples.append("y%d=%s" % [yy, str(img.get_pixel(cx, yy))])
	print("SHOT ", shot_name, " колонка: ", ", ".join(samples))
