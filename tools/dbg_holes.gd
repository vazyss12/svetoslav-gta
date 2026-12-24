extends SceneTree
# Позы Богдана на малиновом фоне: дырки после разрыва шва видно сразу.
# Оконный режим: Godot --path <проект> -s res://tools/dbg_holes.gd

func _init() -> void:
	var dir := ProjectSettings.globalize_path("res://tools/shots")
	DirAccess.make_dir_recursive_absolute(dir)
	root.size = Vector2i(900, 900)

	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(1.0, 0.0, 1.0)  # малиновый = дыра
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.8, 0.8)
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

	# покой
	p._animate_skeleton(0.016, false, false)
	await _shot(cam, "hole_idle")

	# ходьба (несколько кадров)
	for i in 12:
		p._animate_skeleton(0.016, true, false)
	await _shot(cam, "hole_walk")

	# прыжок (старт из покоя)
	for i in 10:
		p._animate_skeleton(0.016, false, false)
	for i in 10:
		p._animate_skeleton(0.016, true, true)
	await _shot(cam, "hole_jump")

	# --- анализ дырок на ТОМ ЖЕ кадре ---
	await _analyze(p, cam)

	print("SHOTS DONE")
	quit(0)

func _analyze(p, cam: Camera3D) -> void:
	var img := root.get_texture().get_image()
	var w := img.get_width()
	var h := img.get_height()
	# малиновые пиксели
	var ismg := PackedByteArray()
	ismg.resize(w * h)
	for y in h:
		for x in w:
			var c := img.get_pixel(x, y)
			if c.r > 0.86 and c.b > 0.86 and c.g < 0.35:
				ismg[y * w + x] = 1
	# заливка с краёв
	var ext := PackedByteArray()
	ext.resize(w * h)
	var q: Array[Vector2i] = []
	for x in w:
		if ismg[x] == 1: ext[x] = 1; q.append(Vector2i(x, 0))
		var i2 := (h - 1) * w + x
		if ismg[i2] == 1: ext[i2] = 1; q.append(Vector2i(x, h - 1))
	for y in h:
		var i3 := y * w
		if ismg[i3] == 1: ext[i3] = 1; q.append(Vector2i(0, y))
		var i4 := y * w + w - 1
		if ismg[i4] == 1: ext[i4] = 1; q.append(Vector2i(w - 1, y))
	var head := 0
	while head < q.size():
		var cur := q[head]
		head += 1
		for nb in [Vector2i(cur.x - 1, cur.y), Vector2i(cur.x + 1, cur.y),
				Vector2i(cur.x, cur.y - 1), Vector2i(cur.x, cur.y + 1)]:
			if nb.x < 0 or nb.y < 0 or nb.x >= w or nb.y >= h:
				continue
			var ii: int = nb.y * w + nb.x
			if ext[ii] == 0 and ismg[ii] == 1:
				ext[ii] = 1
				q.append(nb)
	var holes: Array[Vector2i] = []
	for y in h:
		for x in w:
			var i6 := y * w + x
			if ext[i6] == 0 and ismg[i6] == 1:
				holes.append(Vector2i(x, y))
	print("ДЫРОК: ", holes.size())
	if holes.is_empty():
		return
	# кластеры (4-связность, жадный)
	var clusters: Array = []
	var assigned := PackedByteArray()
	assigned.resize(holes.size())
	for s in holes.size():
		if assigned[s] == 1:
			continue
		var comp: Array[Vector2i] = []
		var stack: Array[int] = [s]
		assigned[s] = 1
		while stack.size() > 0:
			var ci: int = stack.pop_back()
			var pp := holes[ci]
			comp.append(pp)
			for j in holes.size():
				if assigned[j] == 1:
					continue
				var qq := holes[j]
				if absi(qq.x - pp.x) + absi(qq.y - pp.y) <= 1:
					assigned[j] = 1
					stack.append(j)
		clusters.append(comp)
	# CPU-поза
	var sk: Skeleton3D = p._skeleton
	var mi := _find_mesh(p._model)
	var am := mi.mesh as ArrayMesh
	var arrays: Array = am.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var wts: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var xf: Transform3D = mi.global_transform
	var posed := PackedVector3Array()
	posed.resize(verts.size())
	for i in verts.size():
		var acc := Vector3.ZERO
		var wsum := 0.0
		for s in 4:
			var wv := wts[i * 4 + s]
			if wv <= 0.0:
				continue
			var b := bones[i * 4 + s]
			acc += (sk.get_bone_global_pose(b) * sk.get_bone_global_rest(b).inverse()) * verts[i] * wv
			wsum += wv
		posed[i] = acc / maxf(wsum, 0.0001)
	var tris: Array = []  # [Vector2 a,b,c]
	var bx0 := 1e9; var bx1 := -1e9; var by0 := 1e9; var by1 := -1e9
	for t in idx.size() / 3:
		var a := idx[t * 3]
		var b := idx[t * 3 + 1]
		var c := idx[t * 3 + 2]
		var pa := cam.unproject_position(xf * posed[a])
		var pb := cam.unproject_position(xf * posed[b])
		var pc := cam.unproject_position(xf * posed[c])
		tris.append([pa, pb, pc])
		for v in [pa, pb, pc]:
			bx0 = minf(bx0, v.x); bx1 = maxf(bx1, v.x)
			by0 = minf(by0, v.y); by1 = maxf(by1, v.y)
	print("проекция bbox x=", snappedf(bx0, 1), "-", snappedf(bx1, 1),
		" y=", snappedf(by0, 1), "-", snappedf(by1, 1))
	for cl in clusters:
		var cx := 0.0
		var cy := 0.0
		for pt in cl:
			cx += (pt as Vector2i).x
			cy += (pt as Vector2i).y
		var center := Vector2(cx / cl.size(), cy / cl.size())
		var best := 1e9
		var best_i := -1
		for ti in tris.size():
			var tri: Array = tris[ti]
			var d := _dist_tri(center, tri[0], tri[1], tri[2])
			if d < best:
				best = d
				best_i = ti
		print("=== кластер пикс=", cl.size(), " центр=", center,
			" ближайший tri=", best_i, " d=", snappedf(best, 1))
		# гистограмма семейств треугольников в радиусе 8px
		var hist := {}
		var fam_near := {"РУКА": 0, "НОГА": 0, "КОРПУС": 0, "СМЕШ": 0}
		for ti in tris.size():
			var tri: Array = tris[ti]
			if _dist_tri(center, tri[0], tri[1], tri[2]) >= 8.0:
				continue
			var fa := _fam_s(_topfam(wts, idx[ti * 3], bones))
			var fb := _fam_s(_topfam(wts, idx[ti * 3 + 1], bones))
			var fc := _fam_s(_topfam(wts, idx[ti * 3 + 2], bones))
			var key := "СМЕШ"
			if fa == fb and fb == fc:
				key = fa
			fam_near[key] = int(fam_near[key]) + 1
		print("  треугольников в радиусе 8px по семействам: ", fam_near)
		if best_i >= 0 and best < 8.0:
			var a2 := idx[best_i * 3]
			var b2 := idx[best_i * 3 + 1]
			var c2 := idx[best_i * 3 + 2]
			print("  вершины %d,%d,%d семейства %s,%s,%s" % [
				a2, b2, c2, _fam_s(_topfam(wts, a2, bones)),
				_fam_s(_topfam(wts, b2, bones)), _fam_s(_topfam(wts, c2, bones))])

func _topfam(wts: PackedFloat32Array, i: int, bones: PackedInt32Array) -> int:
	var bw := -1.0
	var bb := -1
	for s in 4:
		if wts[i * 4 + s] > bw:
			bw = wts[i * 4 + s]
			bb = bones[i * 4 + s]
	return bb

func _fam_s(b: int) -> String:
	if b <= 4:
		return "КОРПУС"
	if b <= 10:
		return "РУКА"
	return "НОГА"

func _dist_tri(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> float:
	if _inside(p, a, b, c):
		return 0.0
	return minf(minf(_seg(p, a, b), _seg(p, b, c)), _seg(p, c, a))

func _inside(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	var d1 := _sign(p, a, b)
	var d2 := _sign(p, b, c)
	var d3 := _sign(p, c, a)
	var neg := (d1 < 0.0) or (d2 < 0.0) or (d3 < 0.0)
	var pos := (d1 > 0.0) or (d2 > 0.0) or (d3 > 0.0)
	return not (neg and pos)

func _sign(p1: Vector2, p2: Vector2, p3: Vector2) -> float:
	return (p1.x - p3.x) * (p2.y - p3.y) - (p2.x - p3.x) * (p1.y - p3.y)

func _seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return (a + ab * t).distance_to(p)

func _find_mesh(root: Node) -> MeshInstance3D:
	var stack: Array[Node] = [root]
	while stack.size() > 0:
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			return cur
		for c in cur.get_children():
			stack.append(c)
	return null

func _shot(cam: Camera3D, name: String) -> void:
	cam.global_position = Vector3(2.2, 0.9, 0)
	cam.look_at(Vector3(0, 0.7, 0))
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://tools/shots/%s.png" % name))
	print("SHOT ", name)
