extends SceneTree
# Авто-риг статичной модели: строит скелет, считает веса вершин (по расстоянию
# до отрезков костей), экспортирует rigged GLB.
# Запуск: Godot --headless --path <проект> -s res://tools/rig_static.gd

const IN_PATH := "res://assets/man.glb"
const OUT_PATH := "res://assets/man_rigged.glb"
const BASE_H := 1.75  # позы рассчитаны для роста 1.75 м (масштабируется по факту)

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
	[0, Vector3(0, 0.78, 0), Vector3(0, 0.93, 0)],       # Hips: крестец-таз
	[1, Vector3(0, 0.93, 0), Vector3(0, 1.10, 0)],       # Spine
	[2, Vector3(0, 1.10, 0), Vector3(0, 1.29, 0)],       # Chest
	[3, Vector3(0, 1.29, 0), Vector3(0, 1.46, 0)],       # Neck
	[4, Vector3(0, 1.46, 0), Vector3(0, 1.75, 0)],       # Head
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
	var t0 := Time.get_ticks_msec()
	var ps := load(IN_PATH) as PackedScene
	if ps == null:
		print("RIG FAIL: не удалось загрузить ", IN_PATH)
		quit(1)
		return
	var inst := ps.instantiate()
	root.add_child(inst)
	var mi := _find_mesh(inst)
	if mi == null or not (mi.mesh is ArrayMesh):
		print("RIG FAIL: MeshInstance3D не найден")
		quit(1)
		return
	var orig_mesh := mi.mesh as ArrayMesh
	var surf_count := orig_mesh.get_surface_count()
	print("RIG: поверхностей=", surf_count)

	# --- масштаб по фактическому росту ---
	var verts0: PackedVector3Array = orig_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var ymin := 1e9
	var ymax := -1e9
	for v in verts0:
		if v.y < ymin: ymin = v.y
		if v.y > ymax: ymax = v.y
	var h := ymax - ymin
	var k := h / BASE_H
	print("RIG: рост=", snappedf(h, 0.001), " масштаб k=", snappedf(k, 0.001))

	# --- скелет ---
	var skel := Skeleton3D.new()
	skel.name = "Skeleton3D"
	root.add_child(skel)
	var nb := BONE_DEF.size()
	for i in nb:
		skel.add_bone(BONE_DEF[i][0])
	for i in nb:
		var par: int = BONE_DEF[i][1]
		if par >= 0:
			skel.set_bone_parent(i, par)
	for i in nb:
		var wpos: Vector3 = BONE_DEF[i][2] * k
		var local := wpos
		var par: int = BONE_DEF[i][1]
		if par >= 0:
			var pw: Vector3 = BONE_DEF[par][2] * k
			local = wpos - pw
		skel.set_bone_rest(i, Transform3D(Basis.IDENTITY, local))
		skel.set_bone_pose_position(i, local)

	# проверка: глобальные позы костей == ожидаемые позы
	var pose_ok := true
	for i in nb:
		var g := skel.get_bone_global_pose(i).origin
		var expect: Vector3 = BONE_DEF[i][2] * k
		if g.distance_to(expect) > 0.002:
			pose_ok = false
			print("RIG WARN: кость ", BONE_DEF[i][0], " global=", g, " ожидалось ", expect)
	print("RIG: глобальные позы костей ", "OK" if pose_ok else "ПОПРАВИТЬ")

	# --- веса ---
	var bones_arr := PackedInt32Array()
	var weights_arr := PackedFloat32Array()
	var wres := _compute_weights(orig_mesh, k)
	bones_arr = wres[0]
	weights_arr = wres[1]

	# --- новый меш ---
	print("RIG: строим меш...")
	var newmesh := ArrayMesh.new()
	for s in surf_count:
		var arrays := orig_mesh.surface_get_arrays(s)
		if s == 0:
			arrays[Mesh.ARRAY_BONES] = bones_arr
			arrays[Mesh.ARRAY_WEIGHTS] = weights_arr
		else:
			print("RIG WARN: поверхность ", s, " без весов (скелет не покроет)")
		newmesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var smat := orig_mesh.surface_get_material(s)
		if smat != null:
			newmesh.surface_set_material(s, smat)
	if mi.material_override != null:
		newmesh.surface_set_material(0, mi.material_override)

	# --- перестройка сцены: root -> Skeleton3D -> MeshInstance3D ---
	var out_root := Node3D.new()
	out_root.name = "man_rigged"
	root.add_child(out_root)
	mi.get_parent().remove_child(mi)
	if skel.get_parent() != null:
		skel.get_parent().remove_child(skel)  # сначала отвязываем от root
	mi.owner = null  # иначе предупреждение об owner из старой сцены
	out_root.add_child(skel)
	mi.mesh = newmesh
	mi.material_override = null
	skel.add_child(mi)
	mi.skin = skel.create_skin_from_rest_transforms()
	inst.queue_free()

	# --- экспорт GLB (в Godot 4.8 нет write_to_file — пишем буфер сами) ---
	print("RIG: экспортируем GLB...")
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(out_root, state)
	if err != OK:
		print("RIG FAIL: append_from_scene err=", err)
		quit(1)
		return
	var buf := doc.generate_buffer(state)
	if buf.is_empty():
		print("RIG FAIL: generate_buffer пуст")
		quit(1)
		return
	var out_abs := ProjectSettings.globalize_path(OUT_PATH)
	var f := FileAccess.open(out_abs, FileAccess.WRITE)
	if f == null:
		print("RIG FAIL: не открыть файл для записи: ", out_abs)
		quit(1)
		return
	f.store_buffer(buf)
	f.close()

	# --- проверка: перечитываем через GLTF напрямую (без импорта, без await) ---
	print("RIG: проверка файла...")
	var doc2 := GLTFDocument.new()
	var state2 := GLTFState.new()
	var err2 := doc2.append_from_file(out_abs, state2)
	if err2 != OK:
		print("RIG FAIL: перечитать файл err=", err2)
		quit(1)
		return
	var check := doc2.generate_scene(state2)
	root.add_child(check)
	var sk2 := _find_skeleton(check)
	if sk2 == null:
		print("RIG FAIL: в экспортированном файле нет скелета")
		quit(1)
		return
	var names := []
	for i in sk2.get_bone_count():
		names.append(sk2.get_bone_name(i))
	print("RIG OK: костей=", sk2.get_bone_count(), " ", names)
	print("RIG: время=", (Time.get_ticks_msec() - t0) / 1000.0, " сек -> ", OUT_PATH)
	quit(0)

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

# Возвращает [PackedInt32Array (4/вершину), PackedFloat32Array (4/вершину)]
func _compute_weights(orig_mesh: ArrayMesh, k: float) -> Array:
	var arrays := orig_mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n := verts.size()

	# размеченные данные костей
	var nb := BONE_DEF.size()
	var bone_R := PackedFloat32Array()
	var bone_side := PackedInt32Array()
	for i in nb:
		bone_R.append(float(BONE_DEF[i][3]) * k)
		bone_side.append(int(BONE_DEF[i][4]))

	# сегменты: ax..bz + сфера отсечения (центр, радиус)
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
		var rr := (a - c).length() * 0.5 + bone_R[b]
		seg_sph.append_array([mid.x, mid.y, mid.z, rr])
	var nseg := seg_bone.size()

	var out_bones := PackedInt32Array()
	var out_w := PackedFloat32Array()
	out_bones.resize(n * 4)
	out_w.resize(n * 4)

	var bonew := PackedFloat32Array()
	bonew.resize(nb)
	var best_b := [0, 0, 0, 0]
	var best_w := [0.0, 0.0, 0.0, 0.0]
	var assigned := 0

	for i in n:
		var px := verts[i].x
		var py := verts[i].y
		var pz := verts[i].z
		for bi in nb:
			bonew[bi] = 0.0
		# ближайшая кость для fallback
		var fb_b := 0
		var fb_d := 1e9

		for si in nseg:
			var b := seg_bone[si]
			# зональные правила: кости туловища/ног (0-4, 11-16) не влияют на
			# руки (|x|>0.19 — там кисть/предплечье), кости рук (5-10) не влияют
			# на туловище/ноги (|x|<0.19 — там жакет/брюки). Иначе кисть
			# привязывается к тазу и при взмахе руки растягивается в "флаг".
			if (b <= 4 or b >= 11) and absf(px) > 0.19 * k:
				continue
			if b >= 5 and b <= 10 and absf(px) < 0.19 * k:
				continue
			# отсечение сферой
			var dx := px - seg_sph[si * 4]
			var dy := py - seg_sph[si * 4 + 1]
			var dz := pz - seg_sph[si * 4 + 2]
			var rr := seg_sph[si * 4 + 3]
			if dx * dx + dy * dy + dz * dz > rr * rr:
				continue
			# сторона
			var side := bone_side[b]
			if side == 1 and px < -0.03 * k:
				continue
			if side == -1 and px > 0.03 * k:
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
			if d < fb_d:
				fb_d = d
				fb_b = b
			var R := bone_R[b]
			if d >= R:
				continue
			var w := 1.0 - d / R
			w = w * w
			if w > bonew[b]:
				bonew[b] = w

		# топ-4
		best_b[0] = -1; best_b[1] = -1; best_b[2] = -1; best_b[3] = -1
		best_w[0] = 0.0; best_w[1] = 0.0; best_w[2] = 0.0; best_w[3] = 0.0
		for bi in nb:
			var w: float = bonew[bi]
			if w <= 0.0:
				continue
			# вставить в отсортированную четвёрку
			for slot in 4:
				if w > best_w[slot]:
					for move in range(3, slot, -1):
						best_w[move] = best_w[move - 1]
						best_b[move] = best_b[move - 1]
					best_w[slot] = w
					best_b[slot] = bi
					break
		var total: float = best_w[0] + best_w[1] + best_w[2] + best_w[3]
		if total <= 0.0:
			# fallback: ближайшая кость целиком
			best_b[0] = fb_b
			best_w[0] = 1.0
			best_w[1] = 0.0; best_w[2] = 0.0; best_w[3] = 0.0
			total = 1.0
		out_bones[i * 4] = max(best_b[0], 0)
		out_bones[i * 4 + 1] = max(best_b[1], 0)
		out_bones[i * 4 + 2] = max(best_b[2], 0)
		out_bones[i * 4 + 3] = max(best_b[3], 0)
		out_w[i * 4] = best_w[0] / total
		out_w[i * 4 + 1] = best_w[1] / total
		out_w[i * 4 + 2] = best_w[2] / total
		out_w[i * 4 + 3] = best_w[3] / total
		assigned += 1
		if assigned % 50000 == 0:
			print("RIG: веса ", assigned, "/", n)
	return [out_bones, out_w]
