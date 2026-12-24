extends SceneTree
# Ширина жакета vs рук: гистограмма |x| по поясам y, чтобы выбрать порог
# отсечения влияния туловища на руки.

func _init() -> void:
	var ps := load("res://assets/man.glb") as PackedScene
	var inst := ps.instantiate()
	root.add_child(inst)
	var mi := _find_mesh(inst)
	var verts: PackedVector3Array = (mi.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]

	var bands := [
		["пояс 0.75-0.95 (запястья/бёдра)", 0.75, 0.95],
		["пояс 0.95-1.10 (предплечья/талия)", 0.95, 1.10],
		["пояс 1.10-1.30 (грудь/локти)", 1.10, 1.30],
		["пояс 1.30-1.45 (плечи)", 1.30, 1.45],
	]
	for b in bands:
		var hist := {}
		for v in verts:
			if v.y >= b[1] and v.y < b[2]:
				var ax := int(absf(v.x) * 50.0) / 50.0  # бакеты 0.02
				hist[ax] = hist.get(ax, 0) + 1
		var keys: Array = hist.keys()
		keys.sort()
		var line: String = str(b[0]) + ": "
		for k in keys:
			if k >= 0.10:
				line += str(k) + "=" + str(hist[k]) + " "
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
