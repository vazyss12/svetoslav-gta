extends SceneTree
# Поиск вершин «листа» БЕЗ рендера: CPU-скиннинг + проекция через камеру.
# Поза прыжка воспроизводится вызовами _animate_skeleton (без await).
# Вершины, попавшие в экранный bbox листа, печатаются с весами/семействами.
# Запуск: Godot --path <проект> -s res://tools/dbg_leafcpu.gd (оконный)

const BBOX_X0 := 620.0
const BBOX_X1 := 700.0
const BBOX_Y0 := 285.0
const BBOX_Y1 := 355.0

func _init() -> void:
	var p = preload("res://scripts/player_character.gd").new()
	root.add_child(p)
	p.apply_skin("bogdan")
	for i in 8:
		await process_frame

	# та же последовательность, что в скриншотных скриптах
	for i in 40:
		p._animate_skeleton(0.016, false, false)
	for i in 10:
		p._animate_skeleton(0.016, true, true)

	var cam := Camera3D.new()
	cam.current = true
	root.add_child(cam)
	cam.global_position = Vector3(2.2, 0.9, 0)
	cam.look_at(Vector3(0, 0.7, 0))
	await process_frame
	print("viewport=", cam.get_viewport().get_visible_rect().size)

	var sk: Skeleton3D = p._skeleton
	var mi := _find_mesh(p._model)
	var am := mi.mesh as ArrayMesh
	var arrays: Array = am.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var wts: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var idxs: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var n := verts.size()
	print("вершин=", n, " треугольников=", idxs.size() / 3)

	# глобальные позы и rest для скиннинга
	var nb := sk.get_bone_count()
	var xforms: Array[Transform3D] = []
	xforms.resize(nb)
	for b in nb:
		xforms[b] = sk.get_bone_global_pose(b) * sk.get_bone_global_rest(b).inverse()

	var xf_model: Transform3D = mi.global_transform
	var found: Array = []
	var vcount := 0
	for i in n:
		var v := verts[i]
		var acc := Vector3.ZERO
		for s in 4:
			var w := wts[i * 4 + s]
			if w <= 0.0:
				continue
			var b := bones[i * 4 + s]
			if b >= 0 and b < nb:
				acc += xforms[b] * v * w
		var g: Vector3 = xf_model * acc
		var sp: Vector2 = cam.unproject_position(g)
		if sp.x >= BBOX_X0 and sp.x <= BBOX_X1 and sp.y >= BBOX_Y0 and sp.y <= BBOX_Y1:
			vcount += 1
			var wline := ""
			for s in 4:
				var b2 := bones[i * 4 + s]
				var w2 := wts[i * 4 + s]
				if w2 > 0.001:
					wline += "%s=%.2f " % [sk.get_bone_name(b2), w2]
			found.append([i, sp, g, wline])
	print("ВЕРШИН В BBOX: ", vcount)
	for f in found:
		print("  v%d экран=(%.0f,%.0f) мир=(%.2f,%.2f,%.2f) веса: %s" %
			[f[0], f[1].x, f[1].y, f[2].x, f[2].y, f[2].z, f[3]])

	# какие треугольники целиком в зоне
	var inzone := {}
	for f in found:
		inzone[f[0]] = true
	var tris_in := 0
	var tri_list := []
	for t in idxs.size() / 3:
		var a := idxs[t * 3]
		var b := idxs[t * 3 + 1]
		var c := idxs[t * 3 + 2]
		if inzone.has(a) or inzone.has(b) or inzone.has(c):
			tris_in += 1
			tri_list.append([a, b, c])
	print("ТРЕУГОЛЬНИКОВ с вершиной в зоне: ", tris_in)
	for tl in tri_list:
		print("  tri ", tl)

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
