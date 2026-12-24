extends SceneTree
# Пробник оставшейся смеси Left/Right у щиколоток: плитки, массы сторон,
# веса конкретных вершин. Запуск: Godot --headless --path <проект> -s res:///tools/dbg_sidetile.gd

func _side(b: int) -> int:
	if b <= 4:
		return 0
	if b <= 7:
		return 1
	if b <= 10:
		return -1
	if b <= 13:
		return 1
	return -1

func _init() -> void:
	var p = preload("res://scripts/player_character.gd").new()
	root.add_child(p)
	p.apply_skin("default")
	for i in 8:
		await process_frame
	p.visible = true
	await process_frame

	var mi := _find_mesh(p)
	var arr: Array = (mi.mesh as ArrayMesh).surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var wts: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var n := verts.size()

	# --- плитки (как в rerig) ---
	var adj := {}
	for t in idx.size() / 3:
		var a: int = idx[t * 3]
		var b: int = idx[t * 3 + 1]
		var c: int = idx[t * 3 + 2]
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
			for u in adj.get(v, []):
				if comp[u] == -1:
					comp[u] = cid
					stack.append(u)
		comps.append(members)

	# --- вершины с весами на ОБЕИХ ногах ---
	var mixed := 0
	var mixed_tiles := {}
	for i in n:
		var base := i * 4
		var wl := 0.0
		var wr := 0.0
		for s in 4:
			var b: int = bones[base + s]
			var wv: float = wts[base + s]
			if _side(b) > 0 and b >= 11:
				wl += wv
			elif _side(b) < 0 and b >= 14:
				wr += wv
		if wl > 0.01 and wr > 0.01:
			mixed += 1
			var cid: int = comp[i]
			if not mixed_tiles.has(cid):
				mixed_tiles[cid] = 0
			mixed_tiles[cid] = int(mixed_tiles[cid]) + 1
	print("SIDE: вершин с весами на обеих ногах = ", mixed,
		" в плитках = ", mixed_tiles.size())

	# --- статистика по смешанным плиткам ---
	for cid in mixed_tiles:
		var m: Array = comps[cid]
		var mass_l := 0.0
		var mass_r := 0.0
		var sx := 0.0
		var x0 := 1e9
		var x1 := -1e9
		for i in m:
			var vi: int = i
			sx += verts[vi].x
			if verts[vi].x < x0: x0 = verts[vi].x
			if verts[vi].x > x1: x1 = verts[vi].x
			var base: int = vi * 4
			for s in 4:
				var b: int = bones[base + s]
				var wv: float = wts[base + s]
				if _side(b) > 0 and b >= 11:
					mass_l += wv
				elif _side(b) < 0 and b >= 14:
					mass_r += wv
		sx /= float(m.size())
		print("  плитка#", cid, " вершин=", m.size(),
			" mixed=", mixed_tiles[cid],
			" x=[", snappedf(x0, 0.001), "..", snappedf(x1, 0.001), "]",
			" mean_x=", snappedf(sx, 0.001),
			" mass_l=", snappedf(mass_l, 0.01),
			" mass_r=", snappedf(mass_r, 0.01))
		# геометрия плитки: y/z-габарит, счёт вершин по знаку x, примеры
		var y0 := 1e9
		var y1 := -1e9
		var z0 := 1e9
		var z1 := -1e9
		var cnt_pos := 0
		var cnt_neg := 0
		var cnt_zero := 0
		var samples: Array = []
		for i in m:
			var vi2: int = i
			if verts[vi2].y < y0: y0 = verts[vi2].y
			if verts[vi2].y > y1: y1 = verts[vi2].y
			if verts[vi2].z < z0: z0 = verts[vi2].z
			if verts[vi2].z > z1: z1 = verts[vi2].z
			if verts[vi2].x > 0.001:
				cnt_pos += 1
			elif verts[vi2].x < -0.001:
				cnt_neg += 1
			else:
				cnt_zero += 1
			samples.append(vi2)
		samples.sort_custom(func(a, b): return verts[a].x < verts[b].x)
		print("    y=[", snappedf(y0, 0.001), "..", snappedf(y1, 0.001),
			"] z=[", snappedf(z0, 0.001), "..", snappedf(z1, 0.001),
			"] x>0:", cnt_pos, " x<0:", cnt_neg, " x~0:", cnt_zero)
		# доминирование стороны: по всем плитке и по половинам x
		var dom := [0, 0]      # [left_dom, right_dom]
		var dom_pos := [0, 0]  # x>0
		var dom_neg := [0, 0]  # x<0
		for i in m:
			var vi4: int = i
			var base4 := vi4 * 4
			var wl4 := 0.0
			var wr4 := 0.0
			for s4 in 4:
				var b4: int = bones[base4 + s4]
				var w4: float = wts[base4 + s4]
				if _side(b4) > 0 and b4 >= 11:
					wl4 += w4
				elif _side(b4) < 0 and b4 >= 14:
					wr4 += w4
			var d := 0
			if wl4 > wr4:
				d = 0
			else:
				d = 1
			dom[d] += 1
			if verts[vi4].x > 0.001:
				dom_pos[d] += 1
			elif verts[vi4].x < -0.001:
				dom_neg[d] += 1
		print("    домин: L=", dom[0], " R=", dom[1],
			" | x>0: L=", dom_pos[0], " R=", dom_pos[1],
			" | x<0: L=", dom_neg[0], " R=", dom_neg[1])
		for si in range(0, mini(10, samples.size()), 2):
			var vi3: int = samples[si]
			var base3 := vi3 * 4
			var parts: Array = []
			for s3 in 4:
				var b3: int = bones[base3 + s3]
				var w3: float = wts[base3 + s3]
				if w3 > 0.001:
					parts.append(str(b3) + "@" + str(snappedf(w3, 0.01)))
			print("    ex x=", snappedf(verts[vi3].x, 0.001),
				" y=", snappedf(verts[vi3].y, 0.001),
				" z=", snappedf(verts[vi3].z, 0.001), " ", parts)
		# правая кромка (x>0)
		for si in range(maxi(0, samples.size() - 5), samples.size(), 2):
			var vi5: int = samples[si]
			var base5 := vi5 * 4
			var parts2: Array = []
			for s5 in 4:
				var b5: int = bones[base5 + s5]
				var w5: float = wts[base5 + s5]
				if w5 > 0.001:
					parts2.append(str(b5) + "@" + str(snappedf(w5, 0.01)))
			print("    exR x=", snappedf(verts[vi5].x, 0.001),
				" y=", snappedf(verts[vi5].y, 0.001),
				" z=", snappedf(verts[vi5].z, 0.001), " ", parts2)

	# --- веса 12 худших вершин зоны щиколотки (y<0.12, |x|<0.03) ---
	var shown := 0
	for i in n:
		var vi: int = i
		if verts[vi].y > 0.12 or absf(verts[vi].x) > 0.03:
			continue
		var base := i * 4
		var parts := []
		for s in 4:
			var b: int = bones[base + s]
			var wv: float = wts[base + s]
			if wv > 0.001:
				parts.append(str(b) + "@" + str(snappedf(wv, 0.01)))
		if parts.is_empty():
			continue
		print("  V#", vi, " pos=", verts[vi], " tile=", comp[vi], " веса=", parts)
		shown += 1
		if shown >= 14:
			break
	quit(0)

func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r != null:
			return r
	return null
