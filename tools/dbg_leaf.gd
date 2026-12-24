extends SceneTree
# «Лист» в прыжке: вершины, которые в покое были на поясе (y меша 0.05..0.25),
# а в прыжке сместились >0.15 м. Печатаем веса/кости — что тянется.
# Запуск: Godot --headless --path <проект> -s res://tools/dbg_leaf.gd

func _init() -> void:
	var p = preload("res://scripts/player_character.gd").new()
	root.add_child(p)
	p.apply_skin("bogdan")
	for i in 8:
		await process_frame

	var mi := _find_mesh(p._model)
	var sk := mi.get_node(mi.skeleton) as Skeleton3D
	var arrays: Array = (mi.mesh as ArrayMesh).surface_get_arrays(0)
	var src: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var wts: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var n := src.size()

	for i in 40:
		p._animate_skeleton(0.016, false, false)
	var rest_b: Array[Transform3D] = []
	for b in sk.get_bone_count():
		rest_b.append(sk.get_bone_global_pose(b))

	for i in 10:
		p._animate_skeleton(0.016, false, true)
	var jump_b: Array[Transform3D] = []
	for b in sk.get_bone_count():
		jump_b.append(sk.get_bone_global_pose(b))

	var found := 0
	var printed := 0
	for i in n:
		var p0 := _skin(src[i], i, bones, wts, rest_b, sk)
		var p1 := _skin(src[i], i, bones, wts, jump_b, sk)
		# зона «листа»: в прыжке впереди персонажа (z < -0.15) на уровне пояса
		if not (p1.y > 0.3 and p1.y < 0.6 and p1.z < -0.15):
			continue
		var d := p0.distance_to(p1)
		found += 1
		if printed < 30 and d > 0.05:
			printed += 1
			var bb := 0
			var bw := -1.0
			var wsum := 0.0
			for s in 4:
				if wts[i * 4 + s] > bw:
					bw = wts[i * 4 + s]
					bb = bones[i * 4 + s]
				if bones[i * 4 + s] >= 5 and bones[i * 4 + s] <= 10:
					wsum += wts[i * 4 + s]
			print("  d=", "%.3f" % d, " rest=", p0, " jump=", p1,
				" кость=", bb, " вес_руки=", "%.2f" % wsum, " top_вес=", "%.2f" % bw)
	print("ВЕРШИН В ЗОНЕ ЛИСТА (jump y 0..0.35, z<-0.15): ", found, " из ", n)
	quit(0)

func _skin(v: Vector3, i: int, bones: PackedInt32Array, wts: PackedFloat32Array,
		poses: Array[Transform3D], sk: Skeleton3D) -> Vector3:
	var acc := Vector3.ZERO
	for s in 4:
		var w: float = wts[i * 4 + s]
		if w <= 0.0:
			continue
		var b: int = bones[i * 4 + s]
		var xf: Transform3D = poses[b] * sk.get_bone_global_rest(b).inverse()
		acc += w * (xf * v)
	return acc

func _find_mesh(root: Node) -> MeshInstance3D:
	var stack: Array[Node] = [root]
	while stack.size() > 0:
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			return cur
		for c in cur.get_children():
			stack.append(c)
	return null
