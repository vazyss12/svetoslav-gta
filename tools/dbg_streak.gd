extends SceneTree
# Какие вершины образуют розовый стрик на скриншоте прыжка?
# Считаем скиннинг в позе прыжка, проецируем на экран камеры превью
# (2.2,0.9,0) -> (0,0.7,0) и собираем вершины, попавшие в регион стрика.

func _init() -> void:
	var p = preload("res://scripts/player_character.gd").new()
	root.add_child(p)
	p.apply_skin("default")
	for i in 8:
		await process_frame
	p.visible = true
	for i in 30:
		p._animate_skeleton(0.016, false, true)
		await process_frame

	var cam := Camera3D.new()
	cam.current = true
	root.add_child(cam)
	cam.global_position = Vector3(2.2, 0.9, 0)
	cam.look_at(Vector3(0, 0.7, 0))
	await process_frame
	print("STRIKE: viewport=", root.size,
		" unproject(0,0.7,0)=", cam.unproject_position(Vector3(0, 0.7, 0)))

	# альбедо-текстура для проверки цвета по UV
	var raw_img := Image.new()
	raw_img.load("C:/Users/Дмитрий/AppData/Local/Temp/opencode/man_albedo.jpg")
	var tex := ImageTexture.create_from_image(raw_img)

	var skel: Skeleton3D = p._skeleton
	var mi := _find_mesh(p)
	print("STRIKE: поверхностей=", (mi.mesh as ArrayMesh).get_surface_count())
	for s in (mi.mesh as ArrayMesh).get_surface_count():
		var sa: Array = (mi.mesh as ArrayMesh).surface_get_arrays(s)
		print("STRIKE: surface ", s, " verts=", (sa[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(),
			" mat=", mi.get_surface_override_material(s))
	var mat := (mi.mesh as ArrayMesh).surface_get_material(0)
	if mat is StandardMaterial3D:
		var m := mat as StandardMaterial3D
		print("STRIKE: mat tex=", m.albedo_texture, " path=", m.albedo_texture.resource_path if m.albedo_texture else "-",
			" vertex_as_albedo=", m.vertex_color_use_as_albedo,
			" shading=", m.shading_mode, " cull=", m.cull_mode,
			" uv1scale=", m.uv1_scale, " uv1off=", m.uv1_offset)
	elif mat is ShaderMaterial:
		print("STRIKE: ShaderMaterial ", (mat as ShaderMaterial).shader)
	else:
		print("STRIKE: mat=", mat)
	var arr: Array = (mi.mesh as ArrayMesh).surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var wts: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]

	var G: Array = []
	var Rest: Array = []
	for i in skel.get_bone_count():
		G.append(skel.get_bone_global_pose(i))
		var par := skel.get_bone_parent(i)
		var lr: Transform3D = skel.get_bone_rest(i)
		if par >= 0:
			Rest.append((Rest[par] as Transform3D) * lr)
		else:
			Rest.append(lr)

	# конкретные координаты розовых пикселей со скриншота (пиксели1152x648)
	var pink_pts := [
		Vector2(644, 286), Vector2(648, 288), Vector2(658, 292), Vector2(664, 292),
		Vector2(656, 306), Vector2(664, 306), Vector2(652, 310), Vector2(636, 310),
		Vector2(630, 312), Vector2(626, 316), Vector2(618, 318), Vector2(614, 320),
		Vector2(610, 322), Vector2(606, 324), Vector2(612, 326), Vector2(608, 328),
		Vector2(604, 330), Vector2(602, 332), Vector2(598, 334), Vector2(594, 336),
		Vector2(606, 340), Vector2(588, 342), Vector2(602, 342), Vector2(596, 346),
		Vector2(574, 348), Vector2(590, 350), Vector2(588, 352),
	]
	var hit := 0
	var rest_min := Vector3(1e9, 1e9, 1e9)
	var rest_max := Vector3(-1e9, -1e9, -1e9)
	var bone_hist := {}
	var examples: Array = []
	for vi in verts.size():
		var v := verts[vi]
		var wp := Vector3.ZERO
		for k in 4:
			var w := wts[vi * 4 + k]
			if w <= 0.0:
				continue
			var bi := bones[vi * 4 + k]
			var g: Transform3D = G[bi]
			var r0: Transform3D = Rest[bi]
			wp += w * (g.origin + g.basis * (v - r0.origin))
		var sp := cam.unproject_position(wp)
		var near := false
		for pp in pink_pts:
			if sp.distance_to(pp) < 5.0:
				near = true
				break
		if near:
			hit += 1
			rest_min = rest_min.min(v)
			rest_max = rest_max.max(v)
			var top_bi := bones[vi * 4]
			var top_w := wts[vi * 4]
			for k in range(1, 4):
				if wts[vi * 4 + k] > top_w:
					top_w = wts[vi * 4 + k]
					top_bi = bones[vi * 4 + k]
			var bn: String = skel.get_bone_name(top_bi)
			bone_hist[bn] = bone_hist.get(bn, 0) + 1
			if examples.size() < 10:
				var ws: Array = []
				for k in 4:
					if wts[vi * 4 + k] > 0.01:
						ws.append(str(skel.get_bone_name(bones[vi * 4 + k])) + "=" + str(snappedf(wts[vi * 4 + k], 0.01)))
				var uv: Vector2 = uvs[vi]
				var t1 := tex.get_image().get_pixel(
					clampi(int(uv.x * 512), 0, 511), clampi(int((1.0 - uv.y) * 512), 0, 511))
				var t2 := tex.get_image().get_pixel(
					clampi(int(uv.x * 512), 0, 511), clampi(int(uv.y * 512), 0, 511))
				examples.append([snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001), ws,
					[snappedf(uv.x, 0.02), snappedf(uv.y, 0.02)],
					[int(t1.r * 255), int(t1.g * 255), int(t1.b * 255)],
					[int(t2.r * 255), int(t2.g * 255), int(t2.b * 255)]])
	print("STRIKE: вершин в регионе стрика = ", hit)
	if hit > 0:
		print("STRIKE: rest bbox x=", snappedf(rest_min.x, 0.001), "..", snappedf(rest_max.x, 0.001),
			" y=", snappedf(rest_min.y, 0.001), "..", snappedf(rest_max.y, 0.001),
			" z=", snappedf(rest_min.z, 0.001), "..", snappedf(rest_max.z, 0.001))
		print("STRIKE: кости (top weight) = ", bone_hist)
	# гистограмма цвета текстуры у вершин стрика
	var hist := {}
	var hist_pink := 0
	for vi in verts.size():
		var v := verts[vi]
		var wp := Vector3.ZERO
		for k in 4:
			var w := wts[vi * 4 + k]
			if w <= 0.0:
				continue
			var bi := bones[vi * 4 + k]
			var g: Transform3D = G[bi]
			var r0: Transform3D = Rest[bi]
			wp += w * (g.origin + g.basis * (v - r0.origin))
		var sp := cam.unproject_position(wp)
		var near := false
		for pp in pink_pts:
			if sp.distance_to(pp) < 5.0:
				near = true
				break
		if not near:
			continue
		var uv: Vector2 = uvs[vi]
		var tx := tex.get_image().get_pixel(
			clampi(int(uv.x * 512), 0, 511), clampi(int((1.0 - uv.y) * 512), 0, 511))
		var key := str(int(tx.r * 8)) + "," + str(int(tx.g * 8)) + "," + str(int(tx.b * 8))
		hist[key] = hist.get(key, 0) + 1
		if tx.r > 0.55 and (tx.r - tx.g) > 0.1 and (tx.r - tx.b) > 0.1:
			hist_pink += 1
	var keys: Array = hist.keys()
	keys.sort_custom(func(a, b): return hist[a] > hist[b])
	print("STRIKE: розовых в текстуре (точных): ", hist_pink, " из ", 5956)
	for i in min(8, keys.size()):
		print("  tex ~", keys[i], " x", hist[keys[i]])
		for e in examples:
			print("  rest=(", e[0], ",", e[1], ",", e[2], ") ", e[3], " uv=", e[4], " flip=", e[5], " noflip=", e[6])
	quit(0)

func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r != null:
			return r
	return null
