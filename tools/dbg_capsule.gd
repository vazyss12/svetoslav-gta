extends SceneTree
# Гистограммы расстояний до сегментов рук: «свои» вершины (текущий вес = эта кость)
# vs «чужие» (вес туловища/ног). Нужно выбрать радиус капсулы, который
# включает всю руку и не захватывает жакет.

func _init() -> void:
	var sc: PackedScene = load("res://assets/man_rigged.scn")
	var inst := sc.instantiate()
	root.add_child(inst)
	await process_frame
	var skel := _find_skel(inst)
	var mi := _find_mesh(inst)
	var arr: Array = (mi.mesh as ArrayMesh).surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var wts: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]

	# сегменты рук (как в rig_static), кисть продлена до кончиков пальцев
	var arm_segs := [
		[5, Vector3(0.165, 1.43, 0), Vector3(0.23, 1.13, 0), "LeftUpperArm"],
		[6, Vector3(0.23, 1.13, 0), Vector3(0.26, 0.88, 0), "LeftForeArm"],
		[7, Vector3(0.26, 0.88, 0), Vector3(0.27, 0.64, 0), "LeftHand(продлён)"],
		[8, Vector3(-0.165, 1.43, 0), Vector3(-0.23, 1.13, 0), "RightUpperArm"],
		[9, Vector3(-0.23, 1.13, 0), Vector3(-0.26, 0.88, 0), "RightForeArm"],
		[10, Vector3(-0.26, 0.88, 0), Vector3(-0.27, 0.64, 0), "RightHand(продлён)"],
	]
	for s in arm_segs:
		var b: int = s[0]
		var a: Vector3 = s[1]
		var c: Vector3 = s[2]
		var ab := c - a
		var l2 := ab.length_squared()
		var own := {}      # гистограмма «своих»
		var foreign := {}  # гистограмма «чужих»
		var own_max := 0.0
		var frn_min := 9.9
		var frn_near: Array = []
		for vi in verts.size():
			var v := verts[vi]
			var t := clampf((v - a).dot(ab) / l2, 0.0, 1.0)
			var d := (v - (a + ab * t)).length()
			# текущая верхняя кость
			var top_bi := bones[vi * 4]
			var top_w := wts[vi * 4]
			for k in range(1, 4):
				if wts[vi * 4 + k] > top_w:
					top_w = wts[vi * 4 + k]
					top_bi = bones[vi * 4 + k]
			var bucket := int(d / 0.01)  # бакеты по 1 см
			if top_bi == b:
				own[bucket] = own.get(bucket, 0) + 1
				own_max = maxf(own_max, d)
			elif top_bi <= 4 or top_bi >= 11:
				foreign[bucket] = foreign.get(bucket, 0) + 1
				if d < frn_min:
					frn_min = d
				if d < 0.11 and frn_near.size() < 6:
					frn_near.append([str(v), skel.get_bone_name(top_bi), snappedf(d, 0.003)])
		var line: String = str(s[3]) + ": своя(вес=эта кость) max_d=" + str(snappedf(own_max, 0.003)) \
			+ " | чужая(туловище/нога) min_d=" + str(snappedf(frn_min, 0.003))
		print(line)
		print("   своя:  ", _hist_str(own))
		print("   чужая: ", _hist_str(foreign))
		for f in frn_near:
			print("   близкая чужая: v=", f[0], " кость=", f[1], " d=", f[2])
	quit(0)

func _hist_str(h: Dictionary) -> String:
	var keys: Array = h.keys()
	keys.sort()
	var out := ""
	for k in keys:
		if int(k) <= 14:
			out += str(int(k) * 1) + "см=" + str(h[k]) + " "
	return out

func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r != null:
			return r
	return null

func _find_skel(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var r := _find_skel(c)
		if r != null:
			return r
	return null
