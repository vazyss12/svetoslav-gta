extends SceneTree
# Локализация артефактов Богдана:
# 1) вершины со смешанными весами ЛЕВОЙ и ПРАВОЙ ноги (рвёт пах в ходьбе)
# 2) вершины с весом РУКИ, далёкие от костей руки («план» в прыжке)
# Запуск: Godot --headless --path <проект> -s res://tools/dbg_bogdan_artifacts.gd

const BONE_NAMES := [
	"Hips", "Spine", "Chest", "Neck", "Head",
	"L.UpArm", "L.ForeArm", "L.Hand",
	"R.UpArm", "R.ForeArm", "R.Hand",
	"L.UpLeg", "L.Leg", "L.Foot",
	"R.UpLeg", "R.Leg", "R.Foot",
]
const L_LEG := [11, 12, 13]
const R_LEG := [14, 15, 16]
const ARM := [5, 6, 7, 8, 9, 10]

func _init() -> void:
	var rig := (load("res://assets/bogdan_rigged.scn") as PackedScene).instantiate()
	root.add_child(rig)
	var mi := _find_mesh(rig)
	var sk := mi.get_node(mi.skeleton) as Skeleton3D
	var arr: Array = (mi.mesh as ArrayMesh).surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var wts: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var n := v.size()

	# сегменты костей в локальных координатах меша (mesh -> skeleton -> global)
	var seg := PackedFloat32Array()  # ax,ay,az,bx,by,bz на кость
	for b in sk.get_bone_count():
		var rest := sk.get_bone_rest(b)
		var base: Transform3D = sk.get_bone_global_pose(sk.get_bone_parent(b)) if sk.get_bone_parent(b) >= 0 else Transform3D.IDENTITY
		var head := (base * rest).origin
		# хвост = голова дочерней кости (первая дочерняя) либо +0.15 вверх
		var tail := head + Vector3(0, 0.15, 0)
		for c in sk.get_bone_children(b):
			tail = (base * rest * sk.get_bone_rest(c)).origin
			break
		seg.append_array(PackedFloat32Array([head.x, head.y, head.z, tail.x, tail.y, tail.z]))

	# --- 1) смешение ног ---
	var mixed := 0
	var worst: Array = []  # [delta, idx]
	for i in n:
		var lsum := 0.0
		var rsum := 0.0
		for s in 4:
			var wb: float = wts[i * 4 + s]
			var bidx: int = bones[i * 4 + s]
			if bidx in L_LEG:
				lsum += wb
			elif bidx in R_LEG:
				rsum += wb
		if lsum > 0.15 and rsum > 0.15:
			mixed += 1
			var d: float = absf(lsum - rsum)
			worst.append([d, i])
	worst.sort_custom(func(a, b): return a[0] < b[0])
	print("MIXED-LR ног: ", mixed, " из ", n)
	for j in mini(12, worst.size()):
		var i: int = worst[j][1]
		print("   вершина ", i, " pos=", v[i], " lsum=", _sum(wts, i, bones, L_LEG),
			" rsum=", _sum(wts, i, bones, R_LEG))

	# --- 2) вес руки далеко от костей руки ---
	var far: Array = []  # [dist, idx]
	for i in n:
		var asum := _sum(wts, i, bones, ARM)
		if asum < 0.5:
			continue
		var bd := 1e9
		for si in ARM:
			var d := _dist_seg(v[i], seg, si)
			if d < bd:
				bd = d
		far.append([bd, i])
	far.sort_custom(func(a, b): return a[0] > b[0])
	print("ВЕРШИН с весом руки>0.5: ", far.size())
	for j in mini(8, far.size()):
		var i: int = far[j][1]
		var dom := _dom(wts, i, bones)
		print("   dist=", "%.3f" % far[j][0], " pos=", v[i], " домин=", BONE_NAMES[dom],
			" вес=", "%.2f" % _wb(wts, i, dom, bones),
			" сем=", _fam_str(i, wts, bones),
			" distН=", "%.2f" % _mind(v[i], seg, [11, 12, 13, 14, 15, 16]),
			" distТ=", "%.2f" % _mind(v[i], seg, [0, 1, 2]))

	# --- 3) вершины коленей с доминантой Hips ---
	var hips_knee: Array = []
	for i in n:
		if v[i].y > -0.5 and v[i].y <= -0.05 and _dom(wts, i, bones) == 0:
			hips_knee.append(i)
	print("КОЛЕНИ с доминантой Hips: ", hips_knee.size())
	for j in mini(8, hips_knee.size()):
		var i: int = hips_knee[j]
		print("   pos=", v[i], " сем=", _fam_str(i, wts, bones),
			" distН=", "%.2f" % _mind(v[i], seg, [11, 12, 13, 14, 15, 16]),
			" distТ=", "%.2f" % _mind(v[i], seg, [0, 1, 2]),
			" весHips=", "%.2f" % _wb(wts, i, 0, bones))
	# --- 4) где реально геометрия рук (по весам) ---
	var hand_min := 1e9
	var hand_max := -1e9
	var hand_cnt := 0
	var fore_cnt := 0
	var fore_min := 1e9
	for i in n:
		if _wb(wts, i, 7, bones) > 0.5 or _wb(wts, i, 10, bones) > 0.5:
			hand_cnt += 1
			hand_min = minf(hand_min, v[i].y)
			hand_max = maxf(hand_max, v[i].y)
		if _wb(wts, i, 6, bones) > 0.5 or _wb(wts, i, 9, bones) > 0.5:
			fore_cnt += 1
			fore_min = minf(fore_min, v[i].y)
	print("КИСТЬ(вес>0.5): n=", hand_cnt, " y от ", hand_min, " до ", hand_max)
	print("ПРЕДПЛЕЧЬЕ(вес>0.5): n=", fore_cnt, " minY=", fore_min)

	# --- 5) проблемные вершины бедра: соседи — палец или штанина? ---
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	if idx.is_empty():
		for i3 in range(0, v.size() * 3, 3):
			idx.append(i3 / 3)
	var adj2 := {}
	for t in idx.size() / 3:
		var a := idx[t * 3]
		var b2 := idx[t * 3 + 1]
		var c2 := idx[t * 3 + 2]
		if not adj2.has(a): adj2[a] = []
		if not adj2.has(b2): adj2[b2] = []
		if not adj2.has(c2): adj2[c2] = []
		(adj2[a] as Array).append(b2); (adj2[a] as Array).append(c2)
		(adj2[b2] as Array).append(a); (adj2[b2] as Array).append(c2)
		(adj2[c2] as Array).append(a); (adj2[c2] as Array).append(b2)
	var checked := 0
	for i in n:
		if checked >= 6:
			break
		if v[i].y < -0.16 and v[i].y > -0.21 and absf(v[i].x) > 0.21 \
				and maxf(_wb(wts, i, 7, bones), _wb(wts, i, 10, bones)) > 0.5:
			var nb: Array = adj2.get(i, [])
			var same := 0
			for u in nb:
				if maxf(_wb(wts, u, 7, bones), _wb(wts, u, 10, bones)) > 0.3:
					same += 1
			print("  проблемная ", i, " pos=", v[i], " соседей=", nb.size(),
				" с руки=", same, "/", nb.size())
			checked += 1
	quit(0)

func _fam_str(i: int, wts: PackedFloat32Array, bones: PackedInt32Array) -> String:
	var sums := [0.0, 0.0, 0.0]
	for t in 4:
		var b: int = bones[i * 4 + t]
		var wb: float = wts[i * 4 + t]
		if wb > 0.0:
			sums[_fam(b)] += wb
	return "К=%.2f Р=%.2f Н=%.2f" % [sums[0], sums[1], sums[2]]

func _fam(b: int) -> int:
	if b <= 4:
		return 0
	if b <= 10:
		return 1
	return 2

func _mind(p: Vector3, seg: PackedFloat32Array, list: Array) -> float:
	var bd := 1e9
	for si in list:
		var d := _dist_seg(p, seg, si)
		if d < bd:
			bd = d
	return bd

func _sum(wts: PackedFloat32Array, i: int, bones: PackedInt32Array, set: Array) -> float:
	var s := 0.0
	for t in 4:
		var b: int = bones[i * 4 + t]
		if b in set:
			s += wts[i * 4 + t]
	return s

func _dom(wts: PackedFloat32Array, i: int, bones: PackedInt32Array) -> int:
	var bb := 0
	var bw := -1.0
	for t in 4:
		if wts[i * 4 + t] > bw:
			bw = wts[i * 4 + t]
			bb = bones[i * 4 + t]
	return bb

func _wb(wts: PackedFloat32Array, i: int, bone: int, bones: PackedInt32Array) -> float:
	for t in 4:
		if bones[i * 4 + t] == bone:
			return wts[i * 4 + t]
	return 0.0

func _dist_seg(p: Vector3, seg: PackedFloat32Array, si: int) -> float:
	var ax := seg[si * 6]
	var ay := seg[si * 6 + 1]
	var az := seg[si * 6 + 2]
	var bx := seg[si * 6 + 3] - ax
	var by := seg[si * 6 + 4] - ay
	var bz := seg[si * 6 + 5] - az
	var l2 := bx * bx + by * by + bz * bz
	var t := 0.0
	if l2 > 0.000001:
		t = clampf(((p.x - ax) * bx + (p.y - ay) * by + (p.z - az) * bz) / l2, 0.0, 1.0)
	var qx := p.x - (ax + t * bx)
	var qy := p.y - (ay + t * by)
	var qz := p.z - (az + t * bz)
	return sqrt(qx * qx + qy * qy + qz * qz)

func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r != null:
			return r
	return null
