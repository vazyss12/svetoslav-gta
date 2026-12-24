extends SceneTree
# Геодезические (по поверхности меша) расстояния от проблемных вершин до ключевых
# частей тела. Если рука и жакет соединены только через плечо — разделение
# по геодезии отделит кисть от таза.

func _init() -> void:
	var ps := load("res://assets/man.glb") as PackedScene
	var inst := ps.instantiate()
	root.add_child(inst)
	var mi := _find_mesh(inst)
	var arr: Array = (mi.mesh as ArrayMesh).surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var n := verts.size()

	# смежность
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
	print("GEO: вершин=", n, " рёбер-смежности=", (adj.size() as int))

	var probes := [
		["бок жакета y=1.0", Vector3(0.19, 1.0, 0.06)],
		["бок жакета y=0.75 (у бедра)", Vector3(0.19, 0.75, 0.05)],
		["кисть у бедра", Vector3(-0.19, 0.716, 0.04)],
		["подошва правого ботинка", Vector3(-0.03, 0.001, -0.10)],
	]
	var sets := [
		["внешняя рука(x>0.22,y0.9-1.2)", func(v: Vector3): return v.x > 0.22 and v.y > 0.9 and v.y < 1.2],
		["перед жакета(x<0.14,y0.95-1.15)", func(v: Vector3): return v.x < 0.14 and v.y > 0.95 and v.y < 1.15],
		["кисть(|x|>0.24,y0.74-0.9)", func(v: Vector3): return absf(v.x) > 0.24 and v.y > 0.74 and v.y < 0.9],
		["таз спереди(|x|<0.12,y<0.85,z>0.05)", func(v: Vector3): return absf(v.x) < 0.12 and v.y < 0.85 and v.z > 0.05],
		["голень(y<0.4)", func(v: Vector3): return v.y < 0.4],
		["внешн.ботинок(x>0.17,y<0.3)", func(v: Vector3): return v.x > 0.17 and v.y < 0.3],
		["верх таза(y0.85-0.95,|x|<0.15)", func(v: Vector3): return v.y > 0.85 and v.y < 0.95 and absf(v.x) < 0.15],
	]

	for p in probes:
		# ближайшая вершина к точке
		var src := -1
		var bd := 1e9
		for i in n:
			var d: float = (verts[i] - p[1]).length_squared()
			if d < bd:
				bd = d
				src = i
		var dist := _dijkstra(src, verts, adj)
		var line: String = "GEO от [" + str(p[0]) + "] v=" + str(src) + " " + str(verts[src]) + ": "
		for s in sets:
			var best := 1e9
			for i in n:
				if (s[1] as Callable).call(verts[i]) and dist[i] < best:
					best = dist[i]
			line += s[0] + "=" + (str(snappedf(best, 0.01)) if best < 1e8 else "нет") + "  "
		print(line)
	quit(0)

func _dijkstra(src: int, verts: PackedVector3Array, adj: Dictionary) -> PackedFloat32Array:
	var n := verts.size()
	var dist := PackedFloat32Array()
	dist.resize(n)
	dist.fill(1e9)
	var bw := 0.01
	var buckets: Array = [[]]
	dist[src] = 0.0
	(buckets[0] as Array).append(src)
	var ptr := 0
	while ptr < buckets.size():
		var bucket: Array = buckets[ptr]
		ptr += 1
		var lo := (ptr - 1) * bw
		for vi in bucket:
			var dv: float = dist[vi]
			if dv < lo - 0.000001 or dv >= lo + bw:
				continue
			for w in adj.get(vi, []):
				var nd: float = dv + (verts[vi] - verts[w]).length()
				if nd < dist[w] - 0.000000001:
					dist[w] = nd
					var bi := int(nd / bw)
					while buckets.size() <= bi:
						buckets.append([])
					(buckets[bi] as Array).append(w)
	return dist

func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r != null:
			return r
	return null
