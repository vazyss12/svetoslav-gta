extends SceneTree
# Какая геометрия улетает при вращении рук? Считаем скиннинг на CPU,
# находим вершины, сдвинувшиеся >0.15 м, и их веса.

func _init() -> void:
	var sc: PackedScene = load("res://assets/man_rigged.scn")
	var inst := sc.instantiate()
	root.add_child(inst)
	await process_frame
	await process_frame

	var skel := _find_skeleton(inst)
	var mi := _find_mesh(inst)
	var bidx := {}
	for i in skel.get_bone_count():
		bidx[skel.get_bone_name(i)] = i

	# поза: обе руки вперёд/назад на 0.6
	skel.set_bone_pose_rotation(bidx["LeftUpperArm"], Quaternion(Vector3.RIGHT, 0.6))
	skel.set_bone_pose_rotation(bidx["RightUpperArm"], Quaternion(Vector3.RIGHT, 0.6))
	skel.set_bone_pose_rotation(bidx["LeftForeArm"], Quaternion(Vector3.RIGHT, 0.4))
	skel.set_bone_pose_rotation(bidx["RightForeArm"], Quaternion(Vector3.RIGHT, 0.4))
	await process_frame

	var arr: Array = (mi.mesh as ArrayMesh).surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var wts: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]

	# глобальные позы и ГЛОБАЛЬНЫЕ rest позы (get_bone_rest локальный!)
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

	var moved := 0
	var bbox_min := Vector3(1e9, 1e9, 1e9)
	var bbox_max := Vector3(-1e9, -1e9, -1e9)
	var bone_moves := {}
	var examples: Array = []
	for vi in verts.size():
		var v := verts[vi]
		var p := Vector3.ZERO
		for k in 4:
			var w := wts[vi * 4 + k]
			if w <= 0.0:
				continue
			var bi := bones[vi * 4 + k]
			var g: Transform3D = G[bi]
			var r: Transform3D = Rest[bi]
			p += w * (g.origin + g.basis * (v - r.origin))
		var d := p.distance_to(v)
		if d > 0.15:
			moved += 1
			bbox_min = bbox_min.min(v)
			bbox_max = bbox_max.max(v)
			# какая кость даёт больше всего движения
			var top_bi := bones[vi * 4]
			var top_w := wts[vi * 4]
			for k in range(1, 4):
				if wts[vi * 4 + k] > top_w:
					top_w = wts[vi * 4 + k]
					top_bi = bones[vi * 4 + k]
			var bn: String = skel.get_bone_name(top_bi)
			bone_moves[bn] = bone_moves.get(bn, 0) + 1
			if examples.size() < 12:
				examples.append([v, p, d, bn, top_w])

	print("MOVE: вершин>0.15м = ", moved, " из ", verts.size())
	print("MOVE: bbox покоя = ", bbox_min, " .. ", bbox_max)
	print("MOVE: по костям (top weight) = ", bone_moves)
	for e in examples:
		print("  ex rest=", e[0], " -> ", e[1], " d=", snappedf(e[2], 0.01),
			" bone=", e[3], " w=", snappedf(e[4], 0.01))
	quit(0)

func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r != null:
			return r
	return null

func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var r := _find_skeleton(c)
		if r != null:
			return r
	return null
