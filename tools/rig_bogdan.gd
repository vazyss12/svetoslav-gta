extends SceneTree
# Авто-риг модели Богдан (bogdan.glb): строит скелет, считает веса вершин
# (евклидовы веса + семейства {корпус, рука, нога} по плиткам связности)
# и сохраняет нативный PackedScene bogdan_rigged.scn (грузится без импорта).
# Основа: rig_static.gd (скелет/веса) + rerig_weights.gd (семейства/швы).
# Запуск: Godot --headless --path <проект> -s res://tools/rig_bogdan.gd

const IN_PATH := "res://assets/bogdan.glb"
const OUT_PATH := "res://assets/bogdan_rigged.scn"
const BASE_H := 1.75   # позы/пропорции костей рассчитаны для роста 1.75 м
const SIDE_W := 0.06   # ширина плавного правила стороны (м при росте 1.75)
const HAND_RATIO := 0.6  # кость руки игнорируется на вершине, если она не ближе
# других тел хотя бы в это соотношение (кисть в покое висит у бедра штанов)
const SEAM_DIST := 0.0015
const SEAM_NDOT := 0.3
const SMOOTH_K := 2    # колец сглаживания вокруг границ семейств
const SMOOTH_A := 0.45
const NB := 17         # костей
const GIANT_FRAC := 0.25  # (зарезервировано) порог "большой плитки"
const HEAD_TILT := 0.40   # рад, насколько опускаем взгляд модели (смотрит в небо)
const NECK_PIVOT_Y := 1.30  # точка поворота головы (основание шеи, доля роста 1.75)
const NECK_BLEND_LO := 1.22 # ниже — геометрию не трогаем
const NECK_BLEND_HI := 1.34 # выше — полный наклон (лицо целиком в зоне)

# albedo-текстура для классификации шва рука↔нога (загружается в _init)
var _alb: Image = null

# кости, обязательные для скелетной анимации игрока (player_character._ANIM_BONES)
const ANIM_BONES := [
	"Hips", "Spine", "Chest",
	"LeftUpperArm", "LeftForeArm", "RightUpperArm", "RightForeArm",
	"LeftUpLeg", "LeftLeg", "RightUpLeg", "RightLeg",
]

# [имя, родитель, позиция сустава (м при росте 1.75), R — радиус влияния, сторона]
# сторона: 0 = обе, 1 = левая (+X), -1 = правая (-X)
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

# [bone_idx, точка A, точка B] — отрезки, к которым считаются расстояния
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
		return 0
	if b <= 7:
		return 1
	if b <= 10:
		return -1
	if b <= 13:
		return 1
	return -1

func _init() -> void:
	var t0 := Time.get_ticks_msec()
	var ps := load(IN_PATH) as PackedScene
	if ps == null:
		print("BRIG FAIL: не удалось загрузить ", IN_PATH)
		quit(1)
		return
	var inst := ps.instantiate()
	root.add_child(inst)
	var mi := _find_mesh(inst)
	if mi == null or not (mi.mesh is ArrayMesh):
		print("BRIG FAIL: ArrayMesh не найден")
		quit(1)
		return
	var orig_mesh := mi.mesh as ArrayMesh
	var surf_count := orig_mesh.get_surface_count()
	print("BRIG: поверхностей=", surf_count)

	# albedo для шага 5.4 (ткань штанов vs кожа на шве рука↔нога)
	_alb = Image.load_from_file(ProjectSettings.globalize_path("res://assets/bogdan_0.png"))
	print("BRIG: albedo загружен=", _alb != null,
		" ", _alb.get_size() if _alb != null else Vector2i.ZERO)

	# --- масштаб и смещение по фактической геометрии ---
	var arrays0: Array = orig_mesh.surface_get_arrays(0)
	var verts0: PackedVector3Array = arrays0[Mesh.ARRAY_VERTEX]
	var ymin := 1e9
	var ymax := -1e9
	for v in verts0:
		if v.y < ymin: ymin = v.y
		if v.y < ymin: ymin = v.y
		if v.y > ymax: ymax = v.y
	var h := ymax - ymin
	var k := h / BASE_H
	var yoff := ymin   # у Богдана ноги на ymin (модель центрирована по Y)
	print("BRIG: рост=", snappedf(h, 0.001), " k=", snappedf(k, 0.001),
		" yoff=", snappedf(yoff, 0.001))

	# --- правка: модель смотрит в небо — наклоняем геометрию головы вниз.
	# Поворот плавный по высоте (шея не трогается, макушка — полностью) ---
	var pivot := Vector3(0, NECK_PIVOT_Y * k + yoff, 0)
	var blend_lo := NECK_BLEND_LO * k + yoff
	var blend_hi := NECK_BLEND_HI * k + yoff
	var baked := ArrayMesh.new()
	for s in surf_count:
		var barr: Array = orig_mesh.surface_get_arrays(s)
		var bverts: PackedVector3Array = barr[Mesh.ARRAY_VERTEX]
		for i in bverts.size():
			var bt := smoothstep(blend_lo, blend_hi, bverts[i].y)
			if bt > 0.0:
				bverts[i] = pivot + Basis(Vector3.RIGHT, HEAD_TILT * bt) * (bverts[i] - pivot)
		barr[Mesh.ARRAY_VERTEX] = bverts
		baked.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, barr)
		var bmat := orig_mesh.surface_get_material(s)
		if bmat != null:
			baked.surface_set_material(s, bmat)
	orig_mesh = baked
	print("BRIG: взгляд опущен на ", HEAD_TILT, " рад (запечено в геометрию)")

	# --- скелет (позиции костей в координатах меша: def*k + yoff по Y) ---
	var skel := Skeleton3D.new()
	skel.name = "Skeleton3D"
	var nb := BONE_DEF.size()
	for i in nb:
		skel.add_bone(BONE_DEF[i][0])
	for i in nb:
		var par: int = BONE_DEF[i][1]
		if par >= 0:
			skel.set_bone_parent(i, par)
	for i in nb:
		var wpos: Vector3 = BONE_DEF[i][2] * k + Vector3(0, yoff, 0)
		var local := wpos
		var par: int = BONE_DEF[i][1]
		if par >= 0:
			var pw: Vector3 = BONE_DEF[par][2] * k + Vector3(0, yoff, 0)
			local = wpos - pw
		skel.set_bone_rest(i, Transform3D(Basis.IDENTITY, local))
		skel.set_bone_pose_position(i, local)

	var pose_ok := true
	for i in nb:
		var g := skel.get_bone_global_pose(i).origin
		var expect: Vector3 = BONE_DEF[i][2] * k + Vector3(0, yoff, 0)
		if g.distance_to(expect) > 0.002:
			pose_ok = false
			print("BRIG WARN: кость ", BONE_DEF[i][0], " global=", g, " ожидалось ", expect)
	print("BRIG: глобальные позы костей ", "OK" if pose_ok else "ПОПРАВИТЬ")

	# --- веса по поверхностям ---
	var bones_all: Array = []
	var weights_all: Array = []
	for s in surf_count:
		var arr: Array = orig_mesh.surface_get_arrays(s)
		var res := _compute_weights(arr, k, yoff, t0)
		bones_all.append(res[0])
		weights_all.append(res[1])

	# --- новый меш ---
	# Разрыв шва «рука↔нога»: автор приклеил пальцы к бедру штанов (одна
	# плитка связности), поэтому стыковые треугольники при разнонаправленном
	# движении руки и ноги тянутся листом («план» в прыжке). Шов узкий
	# (4 зоны контакта по ~4 см, ~0.5% площади) — такие треугольники удаляем,
	# в покое дырки под ними закрывает сама кисть, лежащая на бедре.
	print("BRIG: строим меш...")
	var newmesh := ArrayMesh.new()
	var cut_total := 0
	for s in surf_count:
		var arrays: Array = orig_mesh.surface_get_arrays(s)
		var nv := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var bs: PackedInt32Array = bones_all[s]
		var ws: PackedFloat32Array = weights_all[s]
		var vf := PackedInt32Array()
		vf.resize(nv)
		for i in nv:
			var bb := 0
			var bw := -1.0
			for slot in 4:
				if ws[i * 4 + slot] > bw:
					bw = ws[i * 4 + slot]
					bb = bs[i * 4 + slot]
			vf[i] = _fam(bb)
		var old_idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if old_idx.is_empty():
			old_idx.resize(nv)
			for i in nv:
				old_idx[i] = i
		var new_idx := PackedInt32Array()
		var cut := 0
		for t in old_idx.size() / 3:
			var i0 := old_idx[t * 3]
			var i1 := old_idx[t * 3 + 1]
			var i2 := old_idx[t * 3 + 2]
			var has_hand := vf[i0] == 1 or vf[i1] == 1 or vf[i2] == 1
			var has_leg := vf[i0] == 2 or vf[i1] == 2 or vf[i2] == 2
			if has_hand and has_leg:
				cut += 1
				continue
			new_idx.append(i0)
			new_idx.append(i1)
			new_idx.append(i2)
		if cut > 0:
			arrays[Mesh.ARRAY_INDEX] = new_idx
			cut_total += cut
		arrays[Mesh.ARRAY_BONES] = bones_all[s]
		arrays[Mesh.ARRAY_WEIGHTS] = weights_all[s]
		newmesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var smat := orig_mesh.surface_get_material(s)
		if smat != null:
			newmesh.surface_set_material(s, smat)
	print("BRIG: разрыв шва рука↔нога: удалено треугольников=", cut_total)
	if mi.material_override != null:
		newmesh.surface_set_material(0, mi.material_override)

	# --- перестройка: out_root -> Skeleton3D -> MeshInstance3D ---
	var out_root := Node3D.new()
	out_root.name = "bogdan_rigged"
	root.add_child(out_root)
	mi.get_parent().remove_child(mi)
	mi.owner = null
	out_root.add_child(skel)
	skel.owner = out_root
	mi.skeleton = NodePath("..")
	mi.mesh = newmesh
	mi.material_override = null
	skel.add_child(mi)
	mi.owner = out_root
	var skin_res := skel.create_skin_from_rest_transforms()
	if skin_res == null or skin_res.get_bind_count() == 0:
		print("BRIG FAIL: create_skin_from_rest_transforms пуст")
		quit(1)
		return
	mi.skin = skin_res
	print("BRIG: skin binds=", skin_res.get_bind_count())
	inst.queue_free()

	# --- сохраняем нативный PackedScene ---
	var packed := PackedScene.new()
	var err := packed.pack(out_root)
	if err != OK:
		print("BRIG FAIL: pack err=", err)
		quit(1)
		return
	var out_abs := ProjectSettings.globalize_path(OUT_PATH)
	err = ResourceSaver.save(packed, out_abs)
	if err != OK:
		print("BRIG FAIL: ResourceSaver err=", err)
		quit(1)
		return

	# --- проверка: грузим обратно ---
	var reloaded := load(OUT_PATH) as PackedScene
	if reloaded == null:
		print("BRIG FAIL: load(", OUT_PATH, ") = null")
		quit(1)
		return
	var check := reloaded.instantiate()
	root.add_child(check)
	var sk2 := _find_skeleton(check)
	var mi2 := _find_mesh(check)
	if sk2 == null or mi2 == null or not (mi2.mesh is ArrayMesh):
		print("BRIG FAIL: в .scn нет скелета/меша")
		quit(1)
		return
	var arr2: Array = (mi2.mesh as ArrayMesh).surface_get_arrays(0)
	var bones2: PackedInt32Array = arr2[Mesh.ARRAY_BONES]
	var wts2: PackedFloat32Array = arr2[Mesh.ARRAY_WEIGHTS]
	var names_ok := true
	for bn in ANIM_BONES:
		if sk2.find_bone(bn) < 0:
			names_ok = false
			print("BRIG FAIL: нет кости ", bn)
	var range_ok := true
	var bad_idx := 0
	for bi in bones2:
		if bi < 0 or bi >= sk2.get_bone_count():
			range_ok = false
			bad_idx += 1
	var sum_ok := true
	for i in wts2.size() / 4:
		var ssum: float = wts2[i * 4] + wts2[i * 4 + 1] + wts2[i * 4 + 2] + wts2[i * 4 + 3]
		if absf(ssum - 1.0) > 0.01:
			sum_ok = false
			break
	var ok := sk2.get_bone_count() == nb and bones2.size() > 0 \
		and names_ok and range_ok and sum_ok and bad_idx == 0
	print("BRIG ", "OK" if ok else "FAIL", ": костей=", sk2.get_bone_count(),
		" весов=", bones2.size() / 4, " диапазон=", range_ok, " суммы=", sum_ok,
		" -> ", OUT_PATH)
	print("BRIG: время=", (Time.get_ticks_msec() - t0) / 1000.0, " сек")
	quit(0 if ok else 1)

# Возвращает [PackedInt32Array (4/вершину), PackedFloat32Array (4/вершину)]
# Яркость albedo в UV-точке; чёрная подложка атласа → ищем ближайший
# непустой пиксель (спиралью до 24 px). -1.0 — не классифицировано.
func _uv_lum(uv: Vector2) -> float:
	if _alb == null:
		return -1.0
	var tw := _alb.get_width()
	var th := _alb.get_height()
	var cx := clampi(int(uv.x * tw), 0, tw - 1)
	var cy := clampi(int((1.0 - uv.y) * th), 0, th - 1)
	var c := _alb.get_pixel(cx, cy)
	var lum := 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
	if lum >= 0.02:
		return lum
	for rad in range(1, 25):
		for dx in range(-rad, rad + 1):
			for dy in range(-rad, rad + 1):
				if absi(dx) != rad and absi(dy) != rad:
					continue
				var x := cx + dx
				var y := cy + dy
				if x < 0 or y < 0 or x >= tw or y >= th:
					continue
				var c2 := _alb.get_pixel(x, y)
				var l2 := 0.299 * c2.r + 0.587 * c2.g + 0.114 * c2.b
				if l2 >= 0.02:
					return l2
	return -1.0

func _compute_weights(arrays: Array, k: float, yoff: float, t0: int) -> Array:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var n := verts.size()
	var has_norms := norms.size() == n
	if idx.is_empty():
		idx.resize(n)
		for i in n:
			idx[i] = i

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
	print("BRIG: вершин=", n, " плиток=", comps.size(),
		" [", (Time.get_ticks_msec() - t0) / 1000.0, " сек]")

	# --- сегменты с масштабом и смещением по Y ---
	var seg := PackedFloat32Array()
	var seg_bone := PackedInt32Array()
	var seg_sph := PackedFloat32Array()
	for s in SEG_DEF:
		var b: int = s[0]
		var a: Vector3 = s[1] * k + Vector3(0, yoff, 0)
		var c: Vector3 = s[2] * k + Vector3(0, yoff, 0)
		seg.append_array([a.x, a.y, a.z, c.x, c.y, c.z])
		seg_bone.append(b)
		var mid := (a + c) * 0.5
		var rr := (a - c).length() * 0.5 + float(BONE_DEF[b][3]) * k
		seg_sph.append_array([mid.x, mid.y, mid.z, rr])
	var nseg := seg_bone.size()
	var side_w := SIDE_W * k

	# --- 0) ближайшие расстояния до тел каждого семейства ---
	# Семейство выбирается по БЛИЖАЙШЕМУ ТЕЛУ, а не по сумме весов:
	# Hips с большим R выигрывал весами у ног на бедре штанов (семейство
	# «корпус» → штанина едет с тазом), а кисть висит у бедра вплотную.
	var dmin := PackedFloat32Array()
	dmin.resize(n * 3)
	dmin.fill(1e9)
	for i in n:
		var px := verts[i].x
		var py := verts[i].y
		var pz := verts[i].z
		for si in nseg:
			var b := seg_bone[si]
			var side := int(BONE_DEF[b][4])
			if side == 1 and smoothstep(-side_w, side_w, px) <= 0.0:
				continue
			if side == -1 and smoothstep(-side_w, side_w, -px) <= 0.0:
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
				t = ((px - ax) * bx + (py - ay) * by + (pz - az) * bz) / l2
				t = clampf(t, 0.0, 1.0)
			var qx := px - (ax + t * bx)
			var qy := py - (ay + t * by)
			var qz := pz - (az + t * bz)
			var d := sqrt(qx * qx + qy * qy + qz * qz)
			var j := i * 3 + _fam(b)
			if d < dmin[j]:
				dmin[j] = d

	# --- 1) евклидовы веса (сфера отсечения + плавная сторона) ---
	var w := PackedFloat32Array()
	w.resize(n * NB)
	for i in n:
		var px := verts[i].x
		var py := verts[i].y
		var pz := verts[i].z
		var base := i * NB
		for si in nseg:
			var b := seg_bone[si]
			var dx := px - seg_sph[si * 4]
			var dy := py - seg_sph[si * 4 + 1]
			var dz := pz - seg_sph[si * 4 + 2]
			var rr2 := seg_sph[si * 4 + 3]
			if dx * dx + dy * dy + dz * dz > rr2 * rr2:
				continue
			var sf := 1.0
			var side := int(BONE_DEF[b][4])
			if side == 1:
				sf = smoothstep(-side_w, side_w, px)
			elif side == -1:
				sf = smoothstep(-side_w, side_w, -px)
			if sf <= 0.0:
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
				t = ((px - ax) * bx + (py - ay) * by + (pz - az) * bz) / l2
				t = clampf(t, 0.0, 1.0)
			var qx := px - (ax + t * bx)
			var qy := py - (ay + t * by)
			var qz := pz - (az + t * bz)
			var d := sqrt(qx * qx + qy * qy + qz * qz)
			# фильтр руки: кисть в покое висит у бедра штанов — не даём
			# руке владеть геометрией тела, если рука не ближе других тел
			if _fam(b) == 1 and d >= HAND_RATIO * minf(dmin[i * 3], dmin[i * 3 + 2]):
				continue
			var R := float(BONE_DEF[b][3]) * k
			if d >= R:
				continue
			var wg := 1.0 - d / R
			wg = wg * wg * sf
			if wg > w[base + b]:
				w[base + b] = wg
	print("BRIG: евклидовы веса [", (Time.get_ticks_msec() - t0) / 1000.0, " сек]")

	# --- 2) семейства по ВЕРШИНЕ + сглаживание большинством соседей ---
	# Решение по вершине, а не по плитке: куртка и штанина могут срастись
	# в одну плитку (соприкосновение), но им нужно РАЗНОЕ семейство —
	# иначе штанина едет с корпусом и тянется хвостом при ходьбе.
	var vfam := PackedInt32Array()
	vfam.resize(n)
	for i in n:
		# семейство = БЛИЖАЙШЕЕ тело (а не максимум весов: веса искажены
		# разными радиусами костей — Hips R=0.30 выигрывал у ног на бедре)
		var base3 := i * 3
		var dm := [dmin[base3], dmin[base3 + 1], dmin[base3 + 2]]
		if dm[1] >= HAND_RATIO * minf(dm[0], dm[2]):
			dm[1] = 1e9   # рука не ближе других тел — ей не владеть вершиной
		var best := 0
		for f in range(1, 3):
			if dm[f] < dm[best]:
				best = f
		vfam[i] = best
	var finfam := vfam.duplicate()
	for _pass in SMOOTH_K:
		var snap := finfam.duplicate()
		var changed := 0
		for i in n:
			var arr: Array = adj.get(i, [])
			if arr.is_empty():
				continue
			var cnt := [0, 0, 0]
			for u in arr:
				cnt[snap[u]] = cnt[snap[u]] + 1
			var mine := snap[i]
			var best := 0
			for f in range(1, 3):
				if cnt[f] > cnt[best]:
					best = f
			if best != mine and cnt[best] >= cnt[mine] + 2:
				finfam[i] = best
				changed += 1
		if changed == 0:
			break
	var fam_cnt := [0, 0, 0]
	for i in n:
		fam_cnt[finfam[i]] += 1
	print("BRIG: семейства: корпус=", fam_cnt[0], " рука=", fam_cnt[1], " нога=", fam_cnt[2])

	# --- 3) гейт: чужие семейства обнуляются ---
	var gated := 0
	for i in n:
		var base := i * NB
		var tot := 0.0
		for b in NB:
			if _fam(b) != finfam[i]:
				w[base + b] = 0.0
			else:
				tot += w[base + b]
		if tot <= 0.0:
			gated += 1
			# fallback: лучший вес в своём семействе с расширенным охватом (1.5R)
			var best_b := -1
			var best_w := 0.0
			for si in nseg:
				var b := seg_bone[si]
				if _fam(b) != finfam[i]:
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
				# ближайший сегмент своего семейства
				var bd := 1e9
				for si in nseg:
					var b := seg_bone[si]
					if _fam(b) != finfam[i]:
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
	print("BRIG: гейт, fallback-вершин=", gated,
		" [", (Time.get_ticks_msec() - t0) / 1000.0, " сек]")

	# --- 4) границы семейств: соседние вершины с разными семействами ---
	# и пары близких вершин из разных плиток с разными семействами ---
	var boundary := {}
	for i in n:
		for u in adj.get(i, []):
			if finfam[u] != finfam[i]:
				if not boundary.has(i): boundary[i] = []
				(boundary[i] as Array).append(u)
	var cell := 0.004
	var hash := {}
	for i in n:
		var key := Vector3i(int(floor(verts[i].x / cell)),
			int(floor(verts[i].y / cell)), int(floor(verts[i].z / cell)))
		if not hash.has(key):
			hash[key] = []
		(hash[key] as Array).append(i)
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
						if finfam[j] == finfam[i]:
							continue
						var dvx := verts[i].x - verts[j].x
						var dvy := verts[i].y - verts[j].y
						var dvz := verts[i].z - verts[j].z
						if dvx * dvx + dvy * dvy + dvz * dvz > SEAM_DIST * SEAM_DIST:
							continue
						if has_norms and norms[i].dot(norms[j]) < SEAM_NDOT:
							continue   # контакт (кисть-таз), не шов
						if not boundary.has(i): boundary[i] = []
						if not boundary.has(j): boundary[j] = []
						(boundary[i] as Array).append(j)
						(boundary[j] as Array).append(i)
						seam_cnt += 1
	print("BRIG: границ семейств (вершин)=", boundary.size(), " швов (пар)=", seam_cnt)

	# --- 5) сглаживание весов вокруг границ (SMOOTH_K колец) ---
	var in_set := PackedByteArray()
	in_set.resize(n)
	var smooth_list: Array = []
	for v in boundary:
		if in_set[v] == 0:
			in_set[v] = 1
			smooth_list.append(v)
	var ring := smooth_list.duplicate()
	for r in SMOOTH_K:
		var nxt: Array = []
		for v in ring:
			for u in adj.get(v, []):
				if in_set[u] == 0:
					in_set[u] = 1
					nxt.append(u)
		for u in nxt:
			smooth_list.append(u)
		ring = nxt
		if ring.is_empty():
			break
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
			if cnt == 0:
				continue
			var inv := 1.0 / float(cnt)
			for b in NB:
				w2[base + b] = (1.0 - SMOOTH_A) * w[base + b] + SMOOTH_A * acc[b] * inv
		for v in smooth_list:
			var base: int = v * NB
			for b in NB:
				w[base + b] = w2[base + b]
	print("BRIG: сглаживание: вершин=", smooth_list.size())

	# --- 5.4) шов рука↔нога по текстуре: ладонь лежит на бедре штанов ---
	# Сглаживание вернуло штанине веса руки → в прыжке ткань улетает листом.
	# Решаем по albedo: тёмная ткань → только нога, светлая кожа → только рука.
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	if _alb != null and not uvs.is_empty():
		var seam_fixed := 0
		for i in n:
			var base := i * NB
			var has_hand := false
			var has_leg := false
			for b in NB:
				if w[base + b] <= 0.0:
					continue
				var f := _fam(b)
				if f == 1:
					has_hand = true
				elif f == 2:
					has_leg = true
			if not (has_hand and has_leg):
				continue
			var lum := _uv_lum(uvs[i])
			if lum < 0.0:
				continue  # не классифицировано — не трогаем
			for b in NB:
				if w[base + b] <= 0.0:
					continue
				var f := _fam(b)
				if lum < 0.35 and f == 1:
					w[base + b] = 0.0  # ткань → убираем руку
				elif lum >= 0.35 and f == 2:
					w[base + b] = 0.0  # кожа → убираем ногу
			seam_fixed += 1
		print("BRIG: шов по текстуре: вершин=", seam_fixed)

	# --- 5.5) запирание стороны по плиткам: семейство плитки = мода её вершин.
	# Внутри семейств "нога"/"рука" плитка целиком принадлежит одной стороне ---
	var tile_fam := PackedInt32Array()
	tile_fam.resize(comps.size())
	for cid in comps.size():
		var mem: Array = comps[cid]
		var fcnt := [0, 0, 0]
		var fstep := maxi(1, mem.size() / 300)
		var fj := 0
		while fj < mem.size():
			fcnt[finfam[mem[fj]]] = fcnt[finfam[mem[fj]]] + 1
			fj += fstep
		var fbest := 0
		for f in range(1, 3):
			if fcnt[f] > fcnt[fbest]:
				fbest = f
		tile_fam[cid] = fbest
	var locked_tiles := 0
	for cid in comps.size():
		if tile_fam[cid] < 1:
			continue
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
			zero_s = -1
		elif mass_r > mass_l * 1.1:
			zero_s = 1
		else:
			var sx := 0.0
			for i in m:
				sx += verts[i].x
			sx /= float(m.size())
			if sx > 0.003:
				zero_s = -1
			elif sx < -0.003:
				zero_s = 1
			else:
				continue
		var touched := false
		for i in m:
			var base: int = i * NB
			for b in NB:
				if _side(b) == zero_s and w[base + b] != 0.0:
					w[base + b] = 0.0
					touched = true
		if touched:
			locked_tiles += 1
	print("BRIG: сторона заперта: плиток=", locked_tiles)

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
	print("BRIG: топ-4 готово, пустых сумм=", zero_tot,
		" [", (Time.get_ticks_msec() - t0) / 1000.0, " сек]")
	return [out_b, out_w]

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
