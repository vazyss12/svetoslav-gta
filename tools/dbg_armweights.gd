extends SceneTree
# Вершины кисти/предплечья, у которых есть вес туловища/ног (>0.05) —
# именно они растягиваются в "флаг". Печатаем их позиции и веса.

func _init() -> void:
	var sc: PackedScene = load("res://assets/man_rigged.scn")
	var inst := sc.instantiate()
	root.add_child(inst)
	await process_frame

	var skel := _find_skeleton(inst)
	var mi := _find_mesh(inst)
	var arr: Array = (mi.mesh as ArrayMesh).surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var wts: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]

	# сегменты рук (как в rig_static): idx 5-10
	var arm_segs := [
		[5, Vector3(0.165, 1.43, 0), Vector3(0.23, 1.13, 0)],
		[6, Vector3(0.23, 1.13, 0), Vector3(0.26, 0.88, 0)],
		[7, Vector3(0.26, 0.88, 0), Vector3(0.27, 0.74, 0)],
		[8, Vector3(-0.165, 1.43, 0), Vector3(-0.23, 1.13, 0)],
		[9, Vector3(-0.23, 1.13, 0), Vector3(-0.26, 0.88, 0)],
		[10, Vector3(-0.26, 0.88, 0), Vector3(-0.27, 0.74, 0)],
	]

	var bad := 0
	var samples: Array = []
	var xmin := 9.9
	var xmax := -9.9
	var ymin := 9.9
	var ymax := -9.9
	for vi in verts.size():
		var v := verts[vi]
		# ближайший сегмент руки
		var dmin := 9.9
		for s in arm_segs:
			var a: Vector3 = s[1]
			var b: Vector3 = s[2]
			var ab := b - a
			var t := clampf((v - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
			dmin = minf(dmin, (v - (a + ab * t)).length())
		if dmin > 0.13:
			continue  # не рука
		# есть ли вес туловища/ног?
		var torso_w := 0.0
		var torso_bones: Array = []
		for k in 4:
			var bi := bones[vi * 4 + k]
			var w := wts[vi * 4 + k]
			if w > 0.0 and (bi <= 4 or bi >= 11):
				torso_w += w
				torso_bones.append([skel.get_bone_name(bi), snappedf(w, 0.01)])
		if torso_w > 0.05:
			bad += 1
			xmin = minf(xmin, v.x); xmax = maxf(xmax, v.x)
			ymin = minf(ymin, v.y); ymax = maxf(ymax, v.y)
			if samples.size() < 15:
				samples.append([snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001), torso_w, torso_bones])
	print("BAD: кисть/предплечье с весом туловища/ног >0.05: ", bad)
	if bad > 0:
		print("BAD: bbox x=", snappedf(xmin, 0.001), "..", snappedf(xmax, 0.001),
			" y=", snappedf(ymin, 0.001), "..", snappedf(ymax, 0.001))
	for s in samples:
		print("  v=(", s[0], ",", s[1], ",", s[2], ") torso_w=", s[3], " ", s[4])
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
