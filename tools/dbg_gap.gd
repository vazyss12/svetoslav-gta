extends SceneTree
# Дырки прыжка И треугольники вокруг них — в одном прогоне:
# снимаем кадр, ищем закрытые малиновые пиксели (заливка с краёв),
# затем для каждой дырки ищем ближайшие треугольники CPU-позы.
# Оконный режим: Godot --path <проект> -s res://tools/dbg_gap.gd

func _init() -> void:
	root.size = Vector2i(900, 900)

	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(1.0, 0.0, 1.0)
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
	for i in 8:
		await process_frame

	var cam := Camera3D.new()
	cam.current = true
	root.add_child(cam)
	cam.global_position = Vector3(2.2, 0.9, 0)
	cam.look_at(Vector3(0, 0.7, 0))
	await process_frame

	# та же последовательность И паузы, что в dbg_holes (await между фазами)
	p._animate_skeleton(0.016, false, false)
	await process_frame
	await process_frame
	for i in 12:
		p._animate_skeleton(0.016, true, false)
	await process_frame
	await process_frame
	for i in 10:
		p._animate_skeleton(0.016, false, false)
	for i in 10:
		p._animate_skeleton(0.016, true, true)
	await process_frame
	await RenderingServer.frame_post_draw

	# --- 1) дырки на ТОМ ЖЕ кадре ---
	var img := root.get_texture().get_image()
	var holes := _find_holes(img)
	print("ДЫРОК: ", holes.size())
	var clusters := _cluster(holes)
	for cl in clusters:
		print("  кластер: пикселей=", cl.size(), " первый=", cl[0])

	# --- 2) CPU-поза и треугольники ---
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
			acc += (sk.get_bone_pose(b) * sk.get_bone_global_rest(b).inverse()) * verts[i] * wv
			wsum += wv
		posed[i] = acc / maxf(wsum, 0.0001)

	var vp := cam.get_viewport().get_visible_rect().size
	# контроль: bbox проекции должен совпадать с силуэтом на кадре
	var bx0 := 1e9; var bx1 := -1e9; var by0 := 1e9; var by1 := -1e9
	for i in posed.size():
		var sp := cam.unproject_position(xf * posed[i])
		bx0 = minf(bx0, sp.x); bx1 = maxf(bx1, sp.x)
		by0 = minf(by0, sp.y); by1 = maxf(by1, sp.y)
	print("проекция bbox x=", snappedf(bx0, 1), "-", snappedf(bx1, 1),
		" y=", snappedf(by0, 1), "-", snappedf(by1, 1))

	# --- 3) треугольники рядом с каждой дыркой ---
	for cl in clusters:
		if cl.size() == 0:
			continue
		var cx := 0.0
		var cy := 0.0
		for pt in cl:
			cx += (pt as Vector2).x
			cy += (pt as Vector2).y
		var center := Vector2(cx / cl.size(), cy / cl.size())
		print("=== дырка центр=", center, " px=", cl.size())
		var best := 1e9
		var best_tri := -1
		for t in idx.size() / 3:
			var a := idx[t * 3]
			var b := idx[t * 3 + 1]
			var c := idx[t * 3 + 2]
			var d := _dist_tri(center,
				cam.unproject_position(xf * posed[a]),
				cam.unproject_position(xf * posed[b]),
				cam.unproject_position(xf * posed[c]))
			if d < best:
				best = d
				best_tri = t
		print("  ближайший tri=", best_tri, " d=", snappedf(best, 1), " px")
		if best_tri >= 0 and best < 8.0:
			var a := idx[best_tri * 3]
			var b := idx[best_tri * 3 + 1]
			var c := idx[best_tri * 3 + 2]
			print("  вершины %d,%d,%d семейства %s,%s,%s" % [
				a, b, c, _fam_s(_topfam(wts, a, bones)),
				_fam_s(_topfam(wts, b, bones)), _fam_s(_topfam(wts, c, bones))])
	print("DONE")
	quit(0)

func _topfam(wts: PackedFloat32Array, i: int, bones: PackedInt32Array) -> int:
	var bw := -1.0
	var bb := -1
	for s in 4:
		if wts[i * 4 + s] > bw:
			bw = wts[i * 4 + s]
			bb = bones[i * 4 + s]
	return bb

func _fam_s(b: int) -> String:
	if b <= 0 or b > 16:
		return "?"
	if b <= 4:
		return "КОРПУС"
	if b <= 10:
		return "РУКА"
	return "НОГА"

# закрытые малиновые пиксели (заливка 4-связности с краёв)
func _find_holes(img: Image) -> Array:
	var w := img.get_width()
	var h := img.get_height()
	var n := w * h
	var ismg := PackedByteArray()
	ismg.resize(n)
	for y in h:
		for x in w:
			var c := img.get_pixel(x, y)
			if c.r > 0.86 and c.b > 0.86 and c.g < 0.35:
				ismg[y * w + x] = 1
	var ext := PackedByteArray()
	ext.resize(n)
	var q := []
	for x in w:
		if ismg[x] == 1 and ext[x] == 0:
			ext[x] = 1; q.append(Vector3i(x, 0, 0))
		var i2 := (h - 1) * w + x
		if ismg[i2] == 1 and ext[i2] == 0:
			ext[i2] = 1; q.append(Vector3i(x, h - 1, 0))
	for y in h:
		var i3 := y * w
		if ismg[i3] == 1 and ext[i3] == 0:
			ext[i3] = 1; q.append(Vector3i(0, y, 0))
		var i4 := y * w + w - 1
		if ismg[i4] == 1 and ext[i4] == 0:
			ext[i4] = 1; q.append(Vector3i(w - 1, y, 0))
	var head := 0
	while head < q.size():
		var cur: Vector3i = q[head]
		head += 1
		var x: int = cur.x
		var y: int = cur.y
		var nb := [Vector2i(x - 1, y), Vector2i(x + 1, y), Vector2i(x, y - 1), Vector2i(x, y + 1)]
		for v in nb:
			if v.x < 0 or v.y < 0 or v.x >= w or v.y >= h:
				continue
			var i5: int = v.y * w + v.x
			if ext[i5] == 0 and ismg[i5] == 1:
				ext[i5] = 1
				q.append(Vector3i(v.x, v.y, 0))
	var holes := []
	for y in h:
		for x in w:
			var i6 := y * w + x
			if ext[i6] == 0 and ismg[i6] == 1:
				holes.append(Vector2(x, y))
	return holes

# кластеризация дырок (4-связность)
func _cluster(holes: Array) -> Array:
	var used := {}
	var clusters := []
	for start in holes.size():
		if used.has(start):
			continue
		var comp := []
		var stack := [start]
		used[start] = true
		while stack.size() > 0:
			var ci: int = stack.pop_back()
			var p: Vector2 = holes[ci]
			comp.append(p)
			for j in holes.size():
				if used.has(j):
					continue
				var q: Vector2 = holes[j]
				if absf(q.x - p.x) + absf(q.y - p.y) <= 1.0:
					used[j] = true
					stack.append(j)
		clusters.append(comp)
	return clusters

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
