extends SceneTree
# Пересчёт весов вершин для man_rigged.scn (Светослав).
# Схема:
#  1) чистые евклидовыевеса (без жёсткого порога |x|=0.19), плавное правило
#     стороны (smoothstep ±0.06 вместо жёсткого ±0.03) — убирает рваные срезы;
#  2) меш разбит на плитки (связные компоненты) — рука, жакет, ботинок живут
#     в разных плитках; по каждой плитке голосуем семейство {корпус, рука, нога}
#     и обнуляем веса чужих семейств (кисть больше не тянет таз в "флаг");
#  3) швы между плитками с разными семействами сглаживаются (по парам близких
#     вершин с непротивоположными нормалями), чтобы не появлялись трещины;
#  4) результат пишется обратно в man_rigged.scn.
# Запуск: Godot --headless --path <проект> -s res://tools/rerig_weights.gd

const PATH := "res://assets/man_rigged.scn"
const BASE_H := 1.75
const SIDE_W := 0.06      # ширина плавного правила стороны (м)
const SEAM_DIST := 0.0015 # радиус поиска близнецов на шве (м)
const SEAM_NDOT := 0.3    # нормали не должны быть противоположны (это контакт)
const SMOOTH_K := 0       # проходов сглаживания
const SMOOTH_A := 0.45    # доля соседа при сглаживании
const NB := 17            # костей

# [имя, родитель, позиция (м при росте 1.75), R — радиус влияния, сторона]
var BONE_DEF := [
	["Hips", -1, Vector3(0, 0.93, 0), 0.30, 0],
	["Spine", 0, Vector3(0, 1.10, 0), 0.30, 0],
	["Chest", 1, Vector3(0, 1.29, 0), 0.30, 0],
	["Neck", 2, Vector3(0, 1.46, 0), 0.30, 0],
	["Head", 3, Vector3(0, 1.55, 0), 0.22, 0],
	["LeftUpperArm", 2, Vector3(0.165, 1.43, 0), 0.15, 1],
	["LeftForeArm", 5, Vector3(0.23, 1.13, 0), 0.15, 1],
	["LeftHand", 6, Vector3(0.26, 0.88, 0), 0.13, 1],
	["RightUpperArm", 2, Vector3(-0.165, 1.43, 0), 0.15, -1],
	["RightForeArm", 8, Vector3(-0.23, 1.13, 0), 0.15, -1],
	["RightHand", 9, Vector3(-0.26, 0.88, 0), 0.13, -1],
	["LeftUpLeg", 0, Vector3(0.09, 0.90, 0), 0.16, 1],
	["LeftLeg", 11, Vector3(0.09, 0.50, 0), 0.16, 1],
	["LeftFoot", 12, Vector3(0.09, 0.07, 0), 0.16, 1],
	["RightUpLeg", 0, Vector3(-0.09, 0.90, 0), 0.16, -1],
	["RightLeg", 14, Vector3(-0.09, 0.50, 0), 0.16, -1],
	["RightFoot", 15, Vector3(-0.09, 0.07, 0), 0.16, -1],
]

# [bone_idx, точка A, точка B]
var SEG_DEF := [
	[0, Vector3(0, 0.78, 0), Vector3(0, 0.93, 0)],
	[1, Vector3(0, 0.93, 0), Vector3(0, 1.10, 0)],
	[2, Vector3(0, 1.10, 0), Vector3(0, 1.29, 0)],
	[3, Vector3(0, 1.29, 0), Vector3(0, 1.46, 0)],
	[4, Vector3(0, 1.46, 0), Vector3(0, 1.75, 0)],
	[5, Vector3(0.165, 1.43, 0), Vector3(0.23, 1.13, 0)],
	[6, Vector3(0.23, 1.13, 0), Vector3(0.26, 0.88, 0)],
	[7, Vector3(0.26, 0.88, 0), Vector3(0.27, 0.74, 0)],
	[8, Vector3(-0.165, 1.43, 0), Vector3(-0.23, 1.13, 0)],
	[9, Vector3(-0.23, 1.13, 0), Vector3(-0.26, 0.88, 0)],
	[10, Vector3(-0.26, 0.88, 0), Vector3(-0.27, 0.74, 0)],
	[11, Vector3(0.09, 0.90, 0), Vector3(0.09, 0.50, 0)],
	[12, Vector3(0.09, 0.50, 0), Vector3(0.09, 0.07, 0)],
	[13, Vector3(0.09, 0.07, 0), Vector3(0.09, 0.02, 0.13)],
	[13, Vector3(0.09, 0.07, 0), Vector3(0.09, 0.02, -0.13)],
	[14, Vector3(-0.09, 0.90, 0), Vector3(-0.09, 0.50, 0)],
	[15, Vector3(-0.09, 0.50, 0), Vector3(-0.09, 0.07, 0)],
	[16, Vector3(-0.09, 0.07, 0), Vector3(-0.09, 0.02, 0.13)],
	[16, Vector3(-0.09, 0.07, 0), Vector3(-0.09, 0.02, -0.13)],
]

func _fam(b: int) -> int:
	if b <= 4:
		return 0   # корпус
	if b <= 10:
		return 1   # рука
	return 2        # нога

func _side(b: int) -> int:
	if b <= 4:
		return 0    # центральные кости (Hips..Head)
	if b <= 7:
		return 1    # левая рука
	if b <= 10:
		return -1   # правая рука
	if b <= 13:
		return 1    # левая нога
	return -1       # правая нога

func _init() -> void:
	var t0 := Time.get_ticks_msec()
	var packed := load(PATH) as PackedScene
	if packed == null:
		print("RERIG FAIL: не загрузить ", PATH)
		quit(1)
		return
	var inst := packed.instantiate()
	root.add_child(inst)
	var mi := _find_mesh(inst)
	var skel := _find_skeleton(inst)
	if mi == null or skel == null or not (mi.mesh is ArrayMesh):
		print("RERIG FAIL: меш/скелет не найдены")
		quit(1)
		return
	var mesh := mi.mesh as ArrayMesh
	var arrays: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var n := verts.size()
	var has_norms := norms.size() == n
	if not has_norms:
		print("RERIG WARN: нет нормалей — тест швов по нормалям отключён")
	var ymin := 1e9
	var ymax := -1e9
	for v in verts:
		if v.y < ymin: ymin = v.y
		if v.y > ymax: ymax = v.y
	var k := (ymax - ymin) / BASE_H
	print("RERIG: вершин=", n, " костей=", skel.get_bone_count(), " k=", snappedf(k, 0.001))

	# --- смежность (по треугольникам) ---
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

	# --- плитки (связные компоненты) ---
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
	print("RERIG: плиток=", comps.size(), " [", (Time.get_ticks_msec() - t0) / 1000.0, " сек]")

	# --- сегменты с масштабом ---
	var seg := PackedFloat32Array()
	var seg_bone := PackedInt32Array()
	var seg_sph := PackedFloat32Array()
	for s in SEG_DEF:
		var b: int = s[0]
		var a: Vector3 = s[1] * k
		var c: Vector3 = s[2] * k
		seg.append_array([a.x, a.y, a.z, c.x, c.y, c.z])
		seg_bone.append(b)
		var mid := (a + c) * 0.5
		var rr := (a - c).length() * 0.5 + float(BONE_DEF[b][3]) * k
		seg_sph.append_array([mid.x, mid.y, mid.z, rr])
	var nseg := seg_bone.size()
	var side_w := SIDE_W * k

	# --- 1) чистые евклидовыевеса ---
	var w := PackedFloat32Array()
	w.resize(n * NB)
	var gate_fails := 0
	for i in n:
		var px := verts[i].x
		var py := verts[i].y
		var pz := verts[i].z
		var base := i * NB
		for si in nseg:
			var b := seg_bone[si]
			# отсечение сферой (sfera целиком вне капсулы -> вес и так 0)
			var dx := px - seg_sph[si * 4]
			var dy := py - seg_sph[si * 4 + 1]
			var dz := pz - seg_sph[si * 4 + 2]
			var rr2 := seg_sph[si * 4 + 3]
			if dx * dx + dy * dy + dz * dz > rr2 * rr2:
				continue
			# плавное правило стороны
			var sf := 1.0
			var side := int(BONE_DEF[b][4])
			if side == 1:
				sf = smoothstep(-side_w, side_w, px)
			elif side == -1:
				sf = smoothstep(-side_w, side_w, -px)
			if sf <= 0.0:
				continue
			# расстояние до отрезка
			var ax := seg[si * 6]
			var ay := seg[si * 6 + 1]
			var az := seg[si * 6 + 2]
			var bx := seg[si * 6 + 3] - ax
			var by := seg[si * 6 + 4] - ay
			var bz := seg[si * 6 + 5] - az
			var l2 := bx * bx + by * by + bz * bz
			var t := 0.0
			if l2 > 0.000001:
				t = ((px - ax) * bx + (py - ay) * by + (pz - az) * bz) / l2
				t = clampf(t, 0.0, 1.0)
			var qx := px - (ax + t * bx)
			var qy := py - (ay + t * by)
			var qz := pz - (az + t * bz)
			var d := sqrt(qx * qx + qy * qy + qz * qz)
			var R := float(BONE_DEF[b][3]) * k
			if d >= R:
				continue
			var wg := 1.0 - d / R
			wg = wg * wg * sf
			if wg > w[base + b]:
				w[base + b] = wg
	print("RERIG: евклидовы веса [", (Time.get_ticks_msec() - t0) / 1000.0, " сек]")

	# --- 2) голосование по плиткам ---
	var tile_fam := PackedInt32Array()
	tile_fam.resize(comps.size())
	var factor := PackedFloat32Array()
	factor.resize(comps.size() * 3)
	var empty_tiles := 0
	for cid in comps.size():
		var m: Array = comps[cid]
		var step := maxi(1, m.size() / 300)
		var sums := [0.0, 0.0, 0.0]
		var i := 0
		while i < m.size():
			var base: int = m[i] * NB
			for b in NB:
				var wb: float = w[base + b]
				if wb > 0.0:
					var f := _fam(b)
					sums[f] = sums[f] + wb
			i += step
		var best := 0
		for f in range(1, 3):
			if sums[f] > sums[best]:
				best = f
		if sums[0] + sums[1] + sums[2] <= 0.0:
			empty_tiles += 1
		tile_fam[cid] = best
		for f in 3:
			factor[cid * 3 + f] = 1.0 if f == best else 0.0
	var fam_cnt := [0, 0, 0]
	for cid in comps.size():
		fam_cnt[tile_fam[cid]] += 1
	print("RERIG: голосование: корпус=", fam_cnt[0], " рука=", fam_cnt[1],
		" нога=", fam_cnt[2], " пустых=", empty_tiles)

	# --- 3) гейт: чужие семейства обнуляются ---
	var gated := 0
	for i in n:
		var cid := comp[i]
		var base := i * NB
		var tot := 0.0
		for b in NB:
			if factor[cid * 3 + _fam(b)] <= 0.0:
				w[base + b] = 0.0
			else:
				tot += w[base + b]
		if tot <= 0.0:
			gated += 1
			# fallback: тот же охват, но только семейство плитки (шире — 1.5R)
			var best_b := -1
			var best_w := 0.0
			for si in nseg:
				var b := seg_bone[si]
				if _fam(b) != tile_fam[cid]:
					continue
				var ax := seg[si * 6]
				var ay := seg[si * 6 + 1]
				var az := seg[si * 6 + 2]
				var bx := seg[si * 6 + 3] - ax
				var by := seg[si * 6 + 4] - ay
				var bz := seg[si * 6 + 5] - az
				var l2 := bx * bx + by * by + bz * bz
				var t := 0.0
				if l2 > 0.000001:
					t = clampf(((verts[i].x - ax) * bx + (verts[i].y - ay) * by
						+ (verts[i].z - az) * bz) / l2, 0.0, 1.0)
				var qx := verts[i].x - (ax + t * bx)
				var qy := verts[i].y - (ay + t * by)
				var qz := verts[i].z - (az + t * bz)
				var d := sqrt(qx * qx + qy * qy + qz * qz)
				var Rw := float(BONE_DEF[b][3]) * k * 1.5
				if d >= Rw:
					continue
				var wg := 1.0 - d / Rw
				wg = wg * wg
				var sf := 1.0
				var side := int(BONE_DEF[b][4])
				if side == 1:
					sf = smoothstep(-side_w, side_w, verts[i].x)
				elif side == -1:
					sf = smoothstep(-side_w, side_w, -verts[i].x)
				wg *= sf
				if wg > best_w:
					best_w = wg
					best_b = b
			if best_b < 0:
				# ближайший сегмент семейства
				var bd := 1e9
				for si in nseg:
					var b := seg_bone[si]
					if _fam(b) != tile_fam[cid]:
						continue
					var ax := seg[si * 6]
					var ay := seg[si * 6 + 1]
					var az := seg[si * 6 + 2]
					var bx := seg[si * 6 + 3] - ax
					var by := seg[si * 6 + 4] - ay
					var bz := seg[si * 6 + 5] - az
					var l2 := bx * bx + by * by + bz * bz
					var t := 0.0
					if l2 > 0.000001:
						t = clampf(((verts[i].x - ax) * bx + (verts[i].y - ay) * by
							+ (verts[i].z - az) * bz) / l2, 0.0, 1.0)
					var qx := verts[i].x - (ax + t * bx)
					var qy := verts[i].y - (ay + t * by)
					var qz := verts[i].z - (az + t * bz)
					var d := sqrt(qx * qx + qy * qy + qz * qz)
					if d < bd:
						bd = d
						best_b = b
				best_w = 1.0
			w[base + best_b] = best_w
	print("RERIG: гейт, fallback-вершин=", gated, " [", (Time.get_ticks_msec() - t0) / 1000.0, " сек]")

	# --- 4) швы: пары близких вершин из РАЗНЫХ плиток с разными голосами ---
	var cell := 0.004
	var hash := {}
	for i in n:
		var key := Vector3i(int(floor(verts[i].x / cell)),
			int(floor(verts[i].y / cell)), int(floor(verts[i].z / cell)))
		if not hash.has(key):
			hash[key] = []
		(hash[key] as Array).append(i)
	var seam := {}
	var seam_cnt := 0
	for i in n:
		var k0 := Vector3i(int(floor(verts[i].x / cell)),
			int(floor(verts[i].y / cell)), int(floor(verts[i].z / cell)))
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				for dz in range(-1, 2):
					var key := Vector3i(k0.x + dx, k0.y + dy, k0.z + dz)
					if not hash.has(key):
						continue
					for j in hash[key]:
						if j <= i:
							continue
						if comp[j] == comp[i]:
							continue
						if tile_fam[comp[i]] == tile_fam[comp[j]]:
							continue
						var dvx := verts[i].x - verts[j].x
						var dvy := verts[i].y - verts[j].y
						var dvz := verts[i].z - verts[j].z
						if dvx * dvx + dvy * dvy + dvz * dvz > SEAM_DIST * SEAM_DIST:
							continue
						if has_norms and norms[i].dot(norms[j]) < SEAM_NDOT:
							continue   # это контакт (кисть-таз, нога-нога), не шов
						if not seam.has(i): seam[i] = []
						if not seam.has(j): seam[j] = []
						(seam[i] as Array).append(j)
						(seam[j] as Array).append(i)
						seam_cnt += 1
	print("RERIG: швов (пар)=", seam_cnt, " вершин на шве=", seam.size())

	# --- 5) сглаживание весов вдоль швов (K колец) ---
	var in_set := PackedByteArray()
	in_set.resize(n)
	var smooth_list: Array = []
	for v in seam:
		if in_set[v] == 0:
			in_set[v] = 1
			smooth_list.append(v)
	var ring := smooth_list.duplicate()
	for r in SMOOTH_K:
		var nxt: Array = []
		for v in ring:
			var nb_all: Array = []
			nb_all.append_array(adj.get(v, []))
			if seam.has(v):
				nb_all.append_array(seam[v])
			for u in nb_all:
				if in_set[u] == 0:
					in_set[u] = 1
					nxt.append(u)
		for u in nxt:
			smooth_list.append(u)
		ring = nxt
		if ring.is_empty():
			break
	print("RERIG: сглаживаем вершин=", smooth_list.size(), " колец=", SMOOTH_K)
	var w2 := w.duplicate()
	var acc := PackedFloat32Array()
	acc.resize(NB)
	for _pass in SMOOTH_K:
		for v in smooth_list:
			var base: int = v * NB
			acc.fill(0.0)
			var cnt := 0
			for u in adj.get(v, []):
				var ub: int = u * NB
				for b in NB:
					acc[b] += w[ub + b]
				cnt += 1
			if seam.has(v):
				for u in seam[v]:
					var ub: int = u * NB
					for b in NB:
						acc[b] += w[ub + b]
					cnt += 1
			if cnt == 0:
				continue
			var inv := 1.0 / float(cnt)
			for b in NB:
				w2[base + b] = (1.0 - SMOOTH_A) * w[base + b] + SMOOTH_A * acc[b] * inv
		for v in smooth_list:
			var base: int = v * NB
			for b in NB:
				w[base + b] = w2[base + b]
	print("RERIG: сглаживание готово [", (Time.get_ticks_msec() - t0) / 1000.0, " сек]")

	# --- 5.5) запирание стороны по плиткам: внутри семейства "нога"/"рука"
	# каждая плитка целиком принадлежит одной стороне. Считаем массу левой и
	# правой стороны по всей плитке и обнуляем проигравшую — смешение
	# LeftFoot/RightFoot внутри подошвы (растяжение при разведении ног)
	# становится невозможным в принципе.
	var locked_tiles := 0
	for cid in comps.size():
		var m: Array = comps[cid]
		var mass_l := 0.0
		var mass_r := 0.0
		for i in m:
			var base: int = i * NB
			for b in NB:
				var s := _side(b)
				if s > 0:
					mass_l += w[base + b]
				elif s < 0:
					mass_r += w[base + b]
		var zero_s := 0
		if mass_l > mass_r * 1.1:
			zero_s = -1        # оставляем левую сторону, правую обнуляем
		elif mass_r > mass_l * 1.1:
			zero_s = 1         # оставляем правую сторону, левую обнуляем
		else:
			# массы почти равны (внутренняя кромка ботинка у центра) —
			# решаем по среднему x плитки: какая нога там геометрически
			var sx := 0.0
			for i in m:
				var vi: int = i
				sx += verts[vi].x
			sx /= float(m.size())
			if sx > 0.003:
				zero_s = -1     # плитка левее центра (x>0) → оставляем левую
			elif sx < -0.003:
				zero_s = 1      # плитка правее центра → оставляем правую
			else:
				continue        # по-настоящему центральная плитка — не трогаем
		var touched := false
		for i in m:
			var base: int = i * NB
			for b in NB:
				if _side(b) == zero_s and w[base + b] != 0.0:
					w[base + b] = 0.0
					touched = true
		if touched:
			locked_tiles += 1
	print("RERIG: сторона заперта: плиток=", locked_tiles)

	# --- 6) топ-4 + нормировка ---
	var out_b := PackedInt32Array()
	var out_w := PackedFloat32Array()
	out_b.resize(n * 4)
	out_w.resize(n * 4)
	var zero_tot := 0
	for i in n:
		var base := i * NB
		var best_b := [-1, -1, -1, -1]
		var best_w := [0.0, 0.0, 0.0, 0.0]
		for b in NB:
			var wg: float = w[base + b]
			if wg <= 0.0:
				continue
			for slot in 4:
				if wg > best_w[slot]:
					for move in range(3, slot, -1):
						best_w[move] = best_w[move - 1]
						best_b[move] = best_b[move - 1]
					best_w[slot] = wg
					best_b[slot] = b
					break
		var total: float = best_w[0] + best_w[1] + best_w[2] + best_w[3]
		if total <= 0.0:
			zero_tot += 1
			best_b[0] = 0
			best_w[0] = 1.0
			best_w[1] = 0.0; best_w[2] = 0.0; best_w[3] = 0.0
			total = 1.0
		for s in 4:
			out_b[i * 4 + s] = max(best_b[s], 0)
			out_w[i * 4 + s] = best_w[s] / total
	print("RERIG: топ-4 готово, пустых сумм=", zero_tot)

	# --- 7) запись в сцену ---
	arrays[Mesh.ARRAY_BONES] = out_b
	arrays[Mesh.ARRAY_WEIGHTS] = out_w
	var newmesh := ArrayMesh.new()
	newmesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var smat := mesh.surface_get_material(0)
	if smat != null:
		newmesh.surface_set_material(0, smat)
	mi.mesh = newmesh
	var p2 := PackedScene.new()
	var err := p2.pack(inst)
	if err != OK:
		print("RERIG FAIL: pack err=", err)
		quit(1)
		return
	var out_abs := ProjectSettings.globalize_path(PATH)
	err = ResourceSaver.save(p2, out_abs)
	if err != OK:
		print("RERIG FAIL: ResourceSaver err=", err)
		quit(1)
		return
	# проверка перечитывания
	var re := load(PATH) as PackedScene
	var inst2 := re.instantiate()
	root.add_child(inst2)
	var mi2 := _find_mesh(inst2)
	var sk2 := _find_skeleton(inst2)
	var arr2: Array = (mi2.mesh as ArrayMesh).surface_get_arrays(0)
	var ok := sk2 != null and sk2.get_bone_count() == NB \
		and (arr2[Mesh.ARRAY_BONES] as PackedInt32Array).size() == n * 4
	print("RERIG ", "OK" if ok else "FAIL", ": костей=", sk2.get_bone_count() if sk2 else -1,
		" весов=", (arr2[Mesh.ARRAY_BONES] as PackedInt32Array).size(),
		" время=", (Time.get_ticks_msec() - t0) / 1000.0, " сек -> ", PATH)
	quit(0 if ok else 1)

func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r != null:
			return r
	return null

func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var r := _find_skeleton(c)
		if r != null:
			return r
	return null
