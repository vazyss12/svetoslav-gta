extends SceneTree
# Связные компоненты («оболочки») меша: размер, bbox, распределение семейств
# костей (рука 5-10 vs туловище/ноги). Если кисть — отдельная оболочка,
# веса можно чинить по оболочкам, а не по |x|-порогу.

func _init() -> void:
	var ps := load("res://assets/man.glb") as PackedScene
	var inst := ps.instantiate()
	root.add_child(inst)
	var mi := _find_mesh(inst)
	var arr: Array = (mi.mesh as ArrayMesh).surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var n := verts.size()

	# смежность по рёбрам треугольников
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
	comp.resize(n)
	comp.fill(-1)
	var comps: Array = []
	for s in n:
		if comp[s] != -1:
			continue
		var cid := comps.size()
		var stack := [s]
		comp[s] = cid
		var members: Array = []
		while stack.size() > 0:
			var v: int = stack.pop_back()
			members.append(v)
			for w2 in adj.get(v, []):
				if comp[w2] == -1:
					comp[w2] = cid
					stack.append(w2)
		comps.append(members)

	print("COMP: оболочек=", comps.size())
	# сортируем по размеру
	var order := []
	for i in comps.size():
		order.append(i)
	order.sort_custom(func(a, b): return (comps[a] as Array).size() > (comps[b] as Array).size())
	for i in min(12, order.size()):
		var cid: int = order[i]
		var m: Array = comps[cid]
		var mn := Vector3(1e9, 1e9, 1e9)
		var mx := Vector3(-1e9, -1e9, -1e9)
		for v in m:
			mn = mn.min(verts[v]); mx = mx.max(verts[v])
		print("  оболочка#", cid, " v=", m.size(),
			" bbox=", snappedf(mn.x, 0.01), "..", snappedf(mx.x, 0.01),
			" y=", snappedf(mn.y, 0.01), "..", snappedf(mx.y, 0.01),
			" z=", snappedf(mn.z, 0.01), "..", snappedf(mx.z, 0.01))
	quit(0)

func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r != null:
			return r
	return null
