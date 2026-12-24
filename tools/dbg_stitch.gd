extends SceneTree
# Стыковые треугольники рука↔нога в богдане: сколько, какая площадь, где.
# Запуск: Godot --headless --path <проект> -s res://tools/dbg_stitch.gd

func _init() -> void:
	var sc := (load("res://assets/bogdan_rigged.scn") as PackedScene).instantiate()
	root.add_child(sc)
	var mi := _find_mesh(sc)
	var arrays: Array = (mi.mesh as ArrayMesh).surface_get_arrays(0)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var wts: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	if idx.is_empty():
		for i3 in range(0, v.size() * 3, 3):
			idx.append(i3 / 3)

	# семейство вершины: по доминирующей кости (0=корпус,1=рука,2=нога)
	var fam := PackedInt32Array()
	fam.resize(v.size())
	var mixed := 0
	for i in v.size():
		var bb := 0
		var bw := -1.0
		for s in 4:
			if wts[i * 4 + s] > bw:
				bw = wts[i * 4 + s]
				bb = bones[i * 4 + s]
		var f := 0
		if bb > 4: f = 1
		if bb > 10: f = 2
		fam[i] = f
		# вершина со значительными весами двух семейств
		var w0 := 0.0
		var w1 := 0.0
		var w2 := 0.0
		for s in 4:
			var b := bones[i * 4 + s]
			var w := wts[i * 4 + s]
			if b <= 4: w0 += w
			elif b <= 10: w1 += w
			else: w2 += w
		if (w0 > 0.15 and w1 > 0.15) or (w0 > 0.15 and w2 > 0.15) or (w1 > 0.15 and w2 > 0.15):
			mixed += 1
	print("вершин со смешанными весами (>0.15 в двух семействах): ", mixed, " / ", v.size())

	var counts := {"111": 0, "КР": 0, "КН": 0, "РН": 0, "ВСЕ": 0}
	var area_stitch := 0.0
	var area_all := 0.0
	var bbox_rn := AABB()
	var first_rn := true
	for t in idx.size() / 3:
		var a := idx[t * 3]
		var b := idx[t * 3 + 1]
		var c := idx[t * 3 + 2]
		var fa := fam[a]
		var fb := fam[b]
		var fc := fam[c]
		var s0 := fa + fb + fc
		var area := _area(v[a], v[b], v[c])
		area_all += area
		var key := ""
		if fa == fb and fb == fc:
			key = "111"
		elif s0 == 1:
			key = "КР" if (fa == 1 or fb == 1 or fc == 1) else "КН"
			if (fa == 1 and fb == 1 and fc == 1): key = "111"
		elif s0 == 2:
			key = "КН"
		elif s0 == 3:
			key = "КР" if ((fa == 0 and fb == 1) or (fa == 0 and fc == 1) or (fb == 0 and fc == 1)) else "РН"
		else:
			key = "ВСЕ"
		# классификация строже: собрать множество семейств
		var m := {}
		m[fa] = true
		m[fb] = true
		m[fc] = true
		if m.size() == 1:
			counts["111"] += 1
		elif m.has(1) and m.has(2) and not m.has(0):
			counts["РН"] += 1
			area_stitch += area
			var bb2 := AABB(v[a], Vector3.ZERO)
			bb2 = bb2.expand(v[b])
			bb2 = bb2.expand(v[c])
			if first_rn:
				bbox_rn = bb2
				first_rn = false
			else:
				bbox_rn = bbox_rn.merge(bb2)
		elif m.has(1) and m.has(2) and m.has(0):
			counts["ВСЕ"] += 1
		elif m.has(1) and m.has(0):
			counts["КР"] += 1
		elif m.has(2) and m.has(0):
			counts["КН"] += 1
	print("треугольники: однородные=", counts["111"], " корпус+рука=", counts["КР"],
		" корпус+нога=", counts["КН"], " РУКА+НОГА=", counts["РН"], " все три=", counts["ВСЕ"])
	print("площадь рука+нога: ", "%.4f" % area_stitch, " м² из ", "%.4f" % area_all,
		" (", "%.2f" % (100.0 * area_stitch / area_all), "%)")
	print("bbox шва РН: ", bbox_rn)
	quit(0)

func _area(a: Vector3, b: Vector3, c: Vector3) -> float:
	return (b - a).cross(c - a).length() * 0.5

func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r != null:
			return r
	return null
