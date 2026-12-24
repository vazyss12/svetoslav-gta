extends SceneTree
# Где лежат стыковые треугольники рука↔нога: кластеры по позиции.
# Запуск: Godot --headless --path <проект> -s res://tools/dbg_stitch2.gd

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

	var fam := PackedInt32Array()
	fam.resize(v.size())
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

	var clusters := {}
	for t in idx.size() / 3:
		var a := idx[t * 3]
		var b := idx[t * 3 + 1]
		var c := idx[t * 3 + 2]
		var m := {}
		m[fam[a]] = true
		m[fam[b]] = true
		m[fam[c]] = true
		if m.size() == 2 and m.has(1) and m.has(2):
			var ctr := (v[a] + v[b] + v[c]) / 3.0
			var key := "%s|y=%.2f" % ["лево" if ctr.x < 0 else "право", floorf(ctr.y * 5.0) / 5.0]
			if not clusters.has(key):
				clusters[key] = [0, 0.0, Vector3.ZERO]
			var arr: Array = clusters[key]
			arr[0] += 1
			arr[1] += 1.0 / 3.0 * (v[b] - v[a]).cross(v[c] - v[a]).length() * 0.5
			arr[2] += ctr / float(arr[0]) if arr[0] > 1 else Vector3.ZERO
			clusters[key] = arr
	var keys := clusters.keys()
	keys.sort()
	for key in keys:
		var arr: Array = clusters[key]
		print(key, ": n=", arr[0], " площадь=", "%.4f" % arr[1], " м² центр=", arr[2])
	quit(0)

func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r != null:
			return r
	return null
