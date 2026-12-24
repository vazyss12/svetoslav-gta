extends SceneTree
# Тонкая гистограмма x (0.005) для y-полос: ищем зазор между корпусом и рукой.

func _init() -> void:
	var ps := load("res://assets/man.glb") as PackedScene
	var inst := ps.instantiate()
	root.add_child(inst)
	var mi := _find_mesh(inst)
	var arr: Array = (mi.mesh as ArrayMesh).surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]

	var bands := [[0.70, 0.76], [0.78, 0.84], [0.95, 1.01], [1.10, 1.16], [1.25, 1.31], [1.38, 1.44]]
	for b in bands:
		var y0: float = b[0]
		var y1: float = b[1]
		var bins := {}
		var n := 0
		for v in verts:
			if v.y >= y0 and v.y < y1 and v.x > 0.12 and v.x < 0.32:
				var bi := int(v.x / 0.005)
				bins[bi] = bins.get(bi, 0) + 1
				n += 1
		var keys: Array = bins.keys()
		keys.sort()
		var line := "Y " + str(y0) + "-" + str(y1) + " (n=" + str(n) + "): "
		var prev := -1
		for k in keys:
			if prev >= 0 and int(k) - prev > 1:
				line += "| "
			line += str(snappedf(int(k) * 0.005, 0.005)) + ":" + str(bins[k]) + " "
			prev = int(k)
		print(line)
	quit(0)

func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r != null:
			return r
	return null
