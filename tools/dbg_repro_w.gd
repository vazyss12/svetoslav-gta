extends SceneTree
# Воспроизведение евклидовых весов rig_bogdan для конкретной вершины-«плана»:
# печатает вклад каждого сегмента SEG_DEF (с k, yoff, боковым сглаживанием).
# Запуск: Godot --headless --path <проект> -s res://tools/dbg_repro_w.gd

const BASE_H := 1.75
const SIDE_W := 0.06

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

func _init() -> void:
	var rig := (load("res://assets/bogdan_rigged.scn") as PackedScene).instantiate()
	root.add_child(rig)
	var mi := _find_mesh(rig)
	var arr: Array = (mi.mesh as ArrayMesh).surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var k := 1.085
	var yoff := -0.952
	var side_w := SIDE_W * k

	# ищем проблемную вершину (близко к (-0.239, -0.250, 0.046))
	var target := Vector3(-0.239434, -0.250142, 0.046344)
	var best := -1
	var bd := 1e9
	for i in v.size():
		var d := v[i].distance_to(target)
		if d < bd:
			bd = d
			best = i
	print("вершина=", best, " pos=", v[best], " dist=", bd)
	_repro(v[best], k, yoff, side_w)

	# и ещё 5 вершин штанины с x<-0.15, y<-0.15 (левая штанина/бока)
	var cnt := 0
	for i in v.size():
		if cnt >= 5:
			break
		if v[i].x < -0.18 and v[i].y < -0.15 and v[i].y > -0.35:
			print("---")
			_repro(v[i], k, yoff, side_w)
			cnt += 1
	quit(0)

func _repro(p: Vector3, k: float, yoff: float, side_w: float) -> void:
	print("  pos=", p)
	var sums := [0.0, 0.0, 0.0]
	var lines: Array = []
	for si in SEG_DEF.size():
		var s: Array = SEG_DEF[si]
		var b: int = s[0]
		var a: Vector3 = s[1] * k + Vector3(0, yoff, 0)
		var c: Vector3 = s[2] * k + Vector3(0, yoff, 0)
		var rr := (a - c).length() * 0.5 + float(BONE_DEF[b][3]) * k
		var mid := (a + c) * 0.5
		if p.distance_to(mid) > rr:
			continue
		var sf := 1.0
		var side := int(BONE_DEF[b][4])
		if side == 1:
			sf = smoothstep(-side_w, side_w, p.x)
		elif side == -1:
			sf = smoothstep(-side_w, side_w, -p.x)
		if sf <= 0.0:
			continue
		var bx := c.x - a.x
		var by := c.y - a.y
		var bz := c.z - a.z
		var l2 := bx * bx + by * by + bz * bz
		var t := 0.0
		if l2 > 0.000001:
			t = clampf(((p.x - a.x) * bx + (p.y - a.y) * by + (p.z - a.z) * bz) / l2, 0.0, 1.0)
		var q := p - (a + Vector3(bx, by, bz) * t)
		var d := q.length()
		var R := float(BONE_DEF[b][3]) * k
		if d >= R:
			continue
		var wg := 1.0 - d / R
		wg = wg * wg * sf
		var fam := 0
		if b > 4: fam = 1
		if b > 10: fam = 2
		sums[fam] += wg
		lines.append("    %s (сег %d): d=%.3f R=%.3f sf=%.2f wg=%.4f" % [BONE_DEF[b][0], si, d, R, sf, wg])
	for l in lines:
		print(l)
	print("  суммы: К=%.4f Р=%.4f Н=%.4f -> семейство=%d" % [sums[0], sums[1], sums[2],
		2 if sums[2] > maxf(sums[0], sums[1]) else (1 if sums[1] > sums[0] else 0)])

func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r != null:
			return r
	return null
