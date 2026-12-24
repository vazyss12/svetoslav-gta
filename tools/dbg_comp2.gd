extends SceneTree
# Топ компонент связности меша: размер и bbox. Если рука — отдельная
# компонент, граница рукав/жакет задана самим мешем.

func _init() -> void:
	var ps := load("res://assets/man.glb") as PackedScene
	var inst := ps.instantiate()
	root.add_child(inst)
	var mi := _find_mesh(inst)
	var arr: Array = (mi.mesh as ArrayMesh).surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var n := verts.size()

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
			for w in adj.get(v, []):
				if comp[w] == -1:
					comp[w] = cid
					stack.append(w)
		comps.append(members)
	print("COMP: компонент=", comps.size())
	# топ-12 по размеру
	var order: Array = []
	for cid in comps.size():
		order.append(cid)
	order.sort_custom(func(a, b): return (comps[a] as Array).size() > (comps[b] as Array).size())
	for i in min(12, order.size()):
		var cid: int = order[i]
		var m: Array = comps[cid]
		var mn := Vector3(1e9, 1e9, 1e9)
		var mx := Vector3(-1e9, -1e9, -1e9)
		for vi in m:
			mn = mn.min(verts[vi])
			mx = mx.max(verts[vi])
		print("  #", cid, " вершин=", m.size(),
			" bbox x=", str(snappedf(mn.x, 0.02)), "..", str(snappedf(mx.x, 0.02)),
			" y=", str(snappedf(mn.y, 0.02)), "..", str(snappedf(mx.y, 0.02)),
			" z=", str(snappedf(mn.z, 0.02)), "..", str(snappedf(mx.z, 0.02)))
	# компоненты ключевых вершин
	var probes := [
		["бок жакета y=1.0", Vector3(0.19, 1.0, 0.06)],
		["бок жакета y=0.75", Vector3(0.19, 0.75, 0.05)],
		["кисть у бедра", Vector3(-0.19, 0.716, 0.04)],
		["подошва", Vector3(-0.03, 0.001, -0.10)],
		["внешняя рука", Vector3(0.25, 1.0, 0.0)],
	]
	for p in probes:
		var src := -1
		var bd := 1e9
		for i in n:
			var d: float = (verts[i] - p[1]).length_squared()
			if d < bd:
				bd = d
				src = i
		print("  probe ", p[0], " -> comp=", comp[src], " size=", (comps[comp[src]] as Array).size(),
			" v=", str(verts[src]))
	quit(0)

func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r != null:
			return r
	return null
