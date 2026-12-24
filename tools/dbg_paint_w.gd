extends SceneTree
# Прыжок, покраска по ВКЛАДУ веса руки (0..1): зелёный = чистая рука,
# красный = нет руки, жёлтый = смешанные веса (растяжение).
# Оконный режим: Godot --path <проект> -s res://tools/dbg_paint_w.gd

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
	for i in 40:
		p._animate_skeleton(0.016, false, false)
		await process_frame
	for i in 10:
		p._animate_skeleton(0.016, false, true)
		await process_frame
	if p._skeleton != null and p._skeleton.has_method("force_update_all_bone_global_transform"):
		p._skeleton.call("force_update_all_bone_global_transform")
		print("force_update ВЫЗВАН")
	elif p._skeleton != null:
		print("force_update МЕТОДА НЕТ")
	# принудительный пересчёт глобальных поз всех костей (триггер синка рендера?)
	if p._skeleton != null:
		for b in p._skeleton.get_bone_count():
			p._skeleton.get_bone_global_pose(b)

	print("ДО СЪЁМКИ: скелет=", p._skeleton != null, " карты=", p._bone_idx.size(),
		" target=", p._bone_target)
	if p._skeleton != null and p._bone_idx.has("LeftUpperArm"):
		var li: int = p._bone_idx["LeftUpperArm"]
		print("  LeftUpArm rot.x=", p._skeleton.get_bone_pose_rotation(li).get_euler().x)
	await _shot(cam, Vector3(0, 0.7, 0), Vector3(2.2, 0.9, 0), "wl_tex")
	# --- диагностика в момент съёмки ---
	var mi_s := _find_mesh(p._model)
	var n_mesh := 0
	var n_skel := 0
	var stack: Array[Node] = [p]
	while stack.size() > 0:
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			n_mesh += 1
		if cur is Skeleton3D:
			n_skel += 1
		for c in cur.get_children():
			stack.append(c)
	print("ДИАГ: моделей_в_p=", p.get_child_count(), " мешей=", n_mesh,
		" скелетов=", n_skel)
	if mi_s != null:
		var res := mi_s.get_node_or_null(mi_s.skeleton)
		print("  mi.skeleton=", mi_s.skeleton, " resolved=", res,
			" ==p._skeleton: ", res == p._skeleton,
			" mi в дереве: ", mi_s.is_inside_tree(), " видимость p=", p.visible)
		if res is Skeleton3D and p._bone_idx.has("LeftUpperArm"):
			var li3: int = p._bone_idx["LeftUpperArm"]
			if (res as Skeleton3D).get_bone_count() > li3:
				print("  поза СКЕЛЕТА МЕША LeftUpArm=",
					(res as Skeleton3D).get_bone_pose_rotation(li3).get_euler().x)
			else:
				print("  скелет меша мал: ", (res as Skeleton3D).get_bone_count())
	if p._skeleton != null and p._bone_idx.has("LeftUpperArm"):
		var li2: int = p._bone_idx["LeftUpperArm"]
		print("ПОСЛЕ СЪЁМКИ: скелет_ path=", p._skeleton.get_path(),
			" валиден=", is_instance_valid(p._skeleton),
			" LeftUpArm rot.x=", p._skeleton.get_bone_pose_rotation(li2).get_euler().x,
			" global=", p._skeleton.get_bone_global_pose(li2).basis.get_euler().x)
	else:
		print("ПОСЛЕ СЪЁМКИ: скелета/кости нет!")
	var mi := _find_mesh(p._model)
	_paint(mi)
	await _shot(cam, Vector3(0, 0.7, 0), Vector3(2.2, 0.9, 0), "wl_jump")
	print("SHOTS DONE")
	quit(0)

func _paint(mi: MeshInstance3D) -> void:
	var am := mi.mesh as ArrayMesh
	var arrays: Array = am.surface_get_arrays(0)
	var n: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var wts: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var colors := PackedColorArray()
	colors.resize(n)
	var hist := [0, 0, 0, 0, 0]
	for i in n:
		var wr := 0.0
		var wl := 0.0
		for s in 4:
			var b := bones[i * 4 + s]
			if b >= 5 and b <= 10:
				wr += wts[i * 4 + s]
			if b >= 11:
				wl += wts[i * 4 + s]
		hist[int(clampf(wl * 4.999, 0, 4))] += 1
		# вклад НОГИ: красный (нет) -> жёлтый (50%) -> зелёный (нога целиком);
		# синий канал = вклад руки (видно смешение рука+нога)
		colors[i] = Color(1.0 - wl, wl, wr)
	arrays[Mesh.ARRAY_COLOR] = colors
	var newmesh := ArrayMesh.new()
	newmesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mi.mesh = newmesh
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	print("гистограмма вклада ноги: 0-0.2=", hist[0], " 0.2-0.4=", hist[1],
		" 0.4-0.6=", hist[2], " 0.6-0.8=", hist[3], " 0.8-1.0=", hist[4])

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
	print("SHOT ", shot_name, " [f", Engine.get_process_frames(), "]")
