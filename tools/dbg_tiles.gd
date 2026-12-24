extends SceneTree
# Срослась ли кисть с штаниной в bogdan.glb (одна плитка связности)?
# Проблемные вершины «плана» против настоящих пальцев и штанины.
# Запуск: Godot --headless --path <проект> -s res://tools/dbg_tiles.gd

func _init() -> void:
	var raw := (load("res://assets/bogdan.glb") as PackedScene).instantiate()
	root.add_child(raw)
	var mi := _find_mesh(raw)
	var arrays: Array = (mi.mesh as ArrayMesh).surface_get_arrays(0)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if idx.is_empty():
		for i3 in range(0, v.size() * 3, 3):
			idx.append(i3 / 3)

	# компоненты связности
	var adj := {}
	for t in idx.size() / 3:
		var a := idx[t * 3]
		var b := idx[t * 3 + 1]
		var c := idx[t * 3 + 2]
		if not adj.has(a): adj[a] = []
		if not adj.has(b): adj[b] = []
		if not adj.has(c): adj[c] = []
		(adj[a] as Array).append(b); (adj[a] as Array).append(c)
		(adj[b] as Array).append(a); (adj[b] as Array).append(c)
		(adj[c] as Array).append(a); (adj[c] as Array).append(b)
	var comp := PackedInt32Array()
	comp.resize(v.size())
	comp.fill(-1)
	var cid := 0
	for s in v.size():
		if comp[s] != -1: continue
		var stack := [s]
		comp[s] = cid
		while stack.size() > 0:
			var cur: int = stack.pop_back()
			for u in adj.get(cur, []):
				if comp[u] == -1:
					comp[u] = cid
					stack.append(u)
		cid += 1
	print("плиток=", cid)

	# точки для проверки (координаты из диагностики весов)
	var probes := [
		["кончик пальцев (y=-0.205)", Vector3(-0.237924, -0.204819, 0.023697)],
		["низ пальцев (y=-0.17)", Vector3(-0.235107, -0.171232, 0.036017)],
		["середина пальцев (y=-0.19)", Vector3(-0.23785, -0.187866, 0.045881)],
		["бок бедра (x=-0.21,y=-0.22)", Vector3(-0.202589, -0.221221, 0.109325)],
		["штанина ниже (y=-0.34)", Vector3(-0.251372, -0.342991, -0.005026)],
		["пах (x=0,y=-0.20)", Vector3(0.001356, -0.202037, 0.049987)],
		["запястье (y=-0.05)", Vector3(-0.25, -0.05, 0.03)],
	]
	for pr in probes:
		var best := -1
		var bd := 1e9
		for i in v.size():
			var d := v[i].distance_to(pr[1])
			if d < bd:
				bd = d
				best = i
		print(pr[0], " -> вершина ", best, " pos=", v[best], " dist=", bd,
			" плитка=", comp[best])
	quit(0)

func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r != null:
			return r
	return null
