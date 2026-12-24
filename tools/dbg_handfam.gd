extends SceneTree
# Вершины семейства «рука»: где они лежат и почему выигрывают min-d.
# Смотрим на пояс (y меша ≈ 0.05..0.25) — оттуда лоскуты в прыжке.
# Запуск: Godot --headless --path <проект> -s res://tools/dbg_handfam.gd

func _init() -> void:
	var sc := (load("res://assets/bogdan_rigged.scn") as PackedScene).instantiate()
	root.add_child(sc)
	var mi := _find_mesh(sc)
	var arrays: Array = (mi.mesh as ArrayMesh).surface_get_arrays(0)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var wts: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var n := v.size()

	# семейство по доминанту весов + вклад руки
	var on_hand := 0
	var waist_hand := 0
	var waist_samples := []
	for i in n:
		var bb := 0
		var bw := -1.0
		for s in 4:
			if wts[i * 4 + s] > bw:
				bw = wts[i * 4 + s]
				bb = bones[i * 4 + s]
		var wr := 0.0
		for s in 4:
			var b := bones[i * 4 + s]
			if b >= 5 and b <= 10:
				wr += wts[i * 4 + s]
		if bb >= 5 and bb <= 10:
			on_hand += 1
			# пояс: уровень талии в координатах меша (1.0*1.085-0.952 ≈ 0.13)
			if v[i].y > 0.05 and v[i].y < 0.25:
				waist_hand += 1
				if waist_samples.size() < 25:
					waist_samples.append([v[i], wr, bb])
	print("вершин семейства рука: ", on_hand, " из ", n)
	print("из них на уровне пояса (y 0.05..0.25): ", waist_hand)
	# распределение вклада руки у вершин пояса: улетают (≈1.0) или тянутся
	var hist := [0, 0, 0, 0, 0, 0]
	var waist_all := 0
	for i in n:
		var wr := 0.0
		for s in 4:
			var b := bones[i * 4 + s]
			if b >= 5 and b <= 10:
				wr += wts[i * 4 + s]
		if wr <= 0.0:
			continue
		if v[i].y > 0.05 and v[i].y < 0.25:
			waist_all += 1
			hist[int(clampf(wr * 5.999, 0, 5))] += 1
	print("вершин пояса с хоть каким весом руки: ", waist_all,
		" (вклад руки: <0.17=", hist[0], " 0.17-0.33=", hist[1], " 0.33-0.5=", hist[2],
		" 0.5-0.67=", hist[3], " 0.67-0.83=", hist[4], " 0.83-1.0=", hist[5], ")")
	for s in waist_samples:
		print("  pos=", s[0], " вклад_руки=", "%.2f" % s[1], " кость=", s[2])
	quit(0)

func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r != null:
			return r
	return null
