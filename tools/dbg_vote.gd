extends SceneTree
# Голосование по плиткам: какое семейство костей у каждой крупной плитки
# по чистым евклидовым весам (без зональных правил). Печатает таблицу
# топ-30 плиток и список неоднородных (макс. доля семейства < 0.7).

const MAX_SAMPLE := 400

# как в rig_static (сегменты + радиусы)
var SEG := [
	[0, Vector3(0, 0.78, 0), Vector3(0, 0.93, 0), 0.30],
	[1, Vector3(0, 0.93, 0), Vector3(0, 1.10, 0), 0.30],
	[2, Vector3(0, 1.10, 0), Vector3(0, 1.29, 0), 0.30],
	[3, Vector3(0, 1.29, 0), Vector3(0, 1.46, 0), 0.30],
	[4, Vector3(0, 1.46, 0), Vector3(0, 1.75, 0), 0.22],
	[5, Vector3(0.165, 1.43, 0), Vector3(0.23, 1.13, 0), 0.15],
	[6, Vector3(0.23, 1.13, 0), Vector3(0.26, 0.88, 0), 0.15],
	[7, Vector3(0.26, 0.88, 0), Vector3(0.27, 0.74, 0), 0.13],
	[8, Vector3(-0.165, 1.43, 0), Vector3(-0.23, 1.13, 0), 0.15],
	[9, Vector3(-0.23, 1.13, 0), Vector3(-0.26, 0.88, 0), 0.15],
	[10, Vector3(-0.26, 0.88, 0), Vector3(-0.27, 0.74, 0), 0.13],
	[11, Vector3(0.09, 0.90, 0), Vector3(0.09, 0.50, 0), 0.16],
	[12, Vector3(0.09, 0.50, 0), Vector3(0.09, 0.07, 0), 0.16],
	[13, Vector3(0.09, 0.07, 0), Vector3(0.09, 0.02, 0.13), 0.16],
	[13, Vector3(0.09, 0.07, 0), Vector3(0.09, 0.02, -0.13), 0.16],
	[14, Vector3(-0.09, 0.90, 0), Vector3(-0.09, 0.50, 0), 0.16],
	[15, Vector3(-0.09, 0.50, 0), Vector3(-0.09, 0.07, 0), 0.16],
	[16, Vector3(-0.09, 0.07, 0), Vector3(-0.09, 0.02, 0.13), 0.16],
	[16, Vector3(-0.09, 0.07, 0), Vector3(-0.09, 0.02, -0.13), 0.16],
]

func _fam(b: int) -> int:
	if b <= 4: return 0      # torso
	if b <= 7: return 1      # Larm
	if b <= 10: return 2     # Rarm
	if b <= 13: return 3     # Lleg
	return 4                 # Rleg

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
		if comp[s] != -1: continue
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

	var FAM := ["torso", "Larm", "Rarm", "Lleg", "Rleg"]
	var rows: Array = []   # [cid, size, frac[5], mn, mx]
	var ambiguous: Array = []
	for cid in comps.size():
		var m: Array = comps[cid]
		var step := maxi(1, m.size() / MAX_SAMPLE)
		var sum := [0.0, 0.0, 0.0, 0.0, 0.0]
		var tot := 0.0
		var mn := Vector3(1e9, 1e9, 1e9)
		var mx := Vector3(-1e9, -1e9, -1e9)
		var i := 0
		while i < m.size():
			var v: Vector3 = verts[m[i]]
			mn = mn.min(v); mx = mx.max(v)
			for s in SEG:
				var b: int = s[0]
				var a2: Vector3 = s[1]
				var c2: Vector3 = s[2]
				var ab := c2 - a2
				var l2 := ab.length_squared()
				var tt := 0.0
				if l2 > 0.000001:
					tt = clampf((v - a2).dot(ab) / l2, 0.0, 1.0)
				var d := (v - (a2 + ab * tt)).length()
				var R: float = s[3]
				if d >= R: continue
				var w := 1.0 - d / R
				w = w * w
				var f := _fam(b)
				sum[f] = sum[f] + w
			i += step
		for f in 5:
			tot += sum[f]
		if tot <= 0.0: continue
		var frac: Array = []
		for f in 5:
			frac.append(sum[f] / tot)
		rows.append([cid, m.size(), frac, mn, mx])
		var mx_frac: float = 0.0
		for f in 5:
			mx_frac = maxf(mx_frac, frac[f])
		if m.size() >= 200 and mx_frac < 0.70:
			ambiguous.append([cid, m.size(), frac, mn, mx])

	rows.sort_custom(func(a, b): return int(a[1]) > int(b[1]))
	print("VOTE: плиток=", comps.size(), " неоднородных(>=200v, макс.доля<0.70)=", ambiguous.size())
	for i in min(30, rows.size()):
		var r: Array = rows[i]
		var fr: Array = r[2]
		var line := "  #" + str(r[0]) + " v=" + str(r[1]) + " x=" + str(snappedf(r[3].x, 0.02)) + ".." + str(snappedf(r[4].x, 0.02)) \
			+ " y=" + str(snappedf(r[3].y, 0.02)) + ".." + str(snappedf(r[4].y, 0.02)) \
			+ " z=" + str(snappedf(r[3].z, 0.02)) + ".." + str(snappedf(r[4].z, 0.02)) + " | "
		for f in 5:
			if fr[f] > 0.04:
				line += FAM[f] + "=" + str(snappedf(fr[f], 0.01)) + " "
		print(line)
	print("VOTE: --- неоднородные плитки ---")
	ambiguous.sort_custom(func(a, b): return int(a[1]) > int(b[1]))
	for i in min(30, ambiguous.size()):
		var r: Array = ambiguous[i]
		var fr: Array = r[2]
		var line := "  AMB #" + str(r[0]) + " v=" + str(r[1]) + " x=" + str(snappedf(r[3].x, 0.02)) + ".." + str(snappedf(r[4].x, 0.02)) \
			+ " y=" + str(snappedf(r[3].y, 0.02)) + ".." + str(snappedf(r[4].y, 0.02)) \
			+ " z=" + str(snappedf(r[3].z, 0.02)) + ".." + str(snappedf(r[4].z, 0.02)) + " | "
		for f in 5:
			if fr[f] > 0.04:
				line += FAM[f] + "=" + str(snappedf(fr[f], 0.01)) + " "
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
