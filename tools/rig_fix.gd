extends SceneTree
# Конвертация man_rigged.glb (веса в меше есть, <skin> не записан) в
# нативный PackedScene man_rigged.scn со скелетом. Загружается без импорта.
# Запуск: Godot --headless --path <проект> -s res://tools/rig_fix.gd

const IN_PATH := "res://assets/man_rigged.glb"
const OUT_PATH := "res://assets/man_rigged.scn"
const BASE_H := 1.75

# как в rig_static.gd: имя, родитель, позиция (м при росте 1.75)
var BONE_DEF := [
	["Hips", -1, Vector3(0, 0.93, 0)],
	["Spine", 0, Vector3(0, 1.10, 0)],
	["Chest", 1, Vector3(0, 1.29, 0)],
	["Neck", 2, Vector3(0, 1.46, 0)],
	["Head", 3, Vector3(0, 1.55, 0)],
	["LeftUpperArm", 2, Vector3(0.165, 1.43, 0)],
	["LeftForeArm", 5, Vector3(0.23, 1.13, 0)],
	["LeftHand", 6, Vector3(0.26, 0.88, 0)],
	["RightUpperArm", 2, Vector3(-0.165, 1.43, 0)],
	["RightForeArm", 8, Vector3(-0.23, 1.13, 0)],
	["RightHand", 9, Vector3(-0.26, 0.88, 0)],
	["LeftUpLeg", 0, Vector3(0.09, 0.90, 0)],
	["LeftLeg", 11, Vector3(0.09, 0.50, 0)],
	["LeftFoot", 12, Vector3(0.09, 0.07, 0)],
	["RightUpLeg", 0, Vector3(-0.09, 0.90, 0)],
	["RightLeg", 14, Vector3(-0.09, 0.50, 0)],
	["RightFoot", 15, Vector3(-0.09, 0.07, 0)],
]

func _init() -> void:
	# 1. читаем GLB напрямую (без импорта)
	var in_abs := ProjectSettings.globalize_path(IN_PATH)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(in_abs, state)
	if err != OK:
		print("FIX FAIL: append_from_file err=", err)
		quit(1)
		return
	var scene := doc.generate_scene(state)
	root.add_child(scene)

	# 2. меш с весами?
	var mi := _find_mesh(scene)
	if mi == null or not (mi.mesh is ArrayMesh):
		print("FIX FAIL: меш не найден")
		quit(1)
		return
	var arrays: Array = (mi.mesh as ArrayMesh).surface_get_arrays(0)
	var bones_arr: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var w_arr: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	print("FIX: вершин=", (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(),
		" bones_arr=", bones_arr.size(), " weights=", w_arr.size())
	if bones_arr.is_empty() or w_arr.is_empty():
		print("FIX FAIL: в меше нет ARRAY_BONES/ARRAY_WEIGHTS — нужен полный пересчет")
		quit(1)
		return

	# 3. масштаб по росту
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var ymin := 1e9
	var ymax := -1e9
	for v in verts:
		if v.y < ymin: ymin = v.y
		if v.y > ymax: ymax = v.y
	var k := (ymax - ymin) / BASE_H
	print("FIX: рост=", snappedf(ymax - ymin, 0.001), " k=", snappedf(k, 0.001))

	# 4. скелет
	var skel := Skeleton3D.new()
	skel.name = "Skeleton3D"
	for i in BONE_DEF.size():
		skel.add_bone(BONE_DEF[i][0])
	for i in BONE_DEF.size():
		var par: int = BONE_DEF[i][1]
		if par >= 0:
			skel.set_bone_parent(i, par)
	for i in BONE_DEF.size():
		var wpos: Vector3 = BONE_DEF[i][2] * k
		var local := wpos
		var par: int = BONE_DEF[i][1]
		if par >= 0:
			local = wpos - BONE_DEF[par][2] * k
		skel.set_bone_rest(i, Transform3D(Basis.IDENTITY, local))
		skel.set_bone_pose_position(i, local)

	# 5. новая сцена: out_root -> Skeleton3D -> MeshInstance3D
	var out_root := Node3D.new()
	out_root.name = "man_rigged"
	root.add_child(out_root)
	mi.get_parent().remove_child(mi)
	mi.owner = null
	out_root.add_child(skel)
	skel.owner = out_root
	mi.skeleton = NodePath("..")
	skel.add_child(mi)
	mi.owner = out_root
	var skin_res := skel.create_skin_from_rest_transforms()
	if skin_res == null or skin_res.get_bind_count() == 0:
		print("FIX FAIL: create_skin_from_rest_transforms пуст (bind_count)")
		quit(1)
		return
	mi.skin = skin_res
	print("FIX: skin binds=", skin_res.get_bind_count())

	# проверка поз
	var pose_ok := true
	for i in BONE_DEF.size():
		var g := skel.get_bone_global_pose(i).origin
		var expect: Vector3 = BONE_DEF[i][2] * k
		if g.distance_to(expect) > 0.002:
			pose_ok = false
			print("FIX WARN: ", BONE_DEF[i][0], " global=", g, " ожидалось ", expect)
	print("FIX: позы костей ", "OK" if pose_ok else "ПОПРАВИТЬ")

	# 6. сохраняем нативный PackedScene (.scn — грузится без импорта)
	var packed := PackedScene.new()
	err = packed.pack(out_root)
	if err != OK:
		print("FIX FAIL: pack err=", err)
		quit(1)
		return
	var out_abs := ProjectSettings.globalize_path(OUT_PATH)
	err = ResourceSaver.save(packed, out_abs)
	if err != OK:
		print("FIX FAIL: ResourceSaver err=", err)
		quit(1)
		return

	# 7. проверка: грузим обратно
	var reloaded := load(OUT_PATH) as PackedScene
	if reloaded == null:
		print("FIX FAIL: load(", OUT_PATH, ") = null")
		quit(1)
		return
	var check := reloaded.instantiate()
	root.add_child(check)
	var sk2 := _find_skeleton(check)
	if sk2 == null:
		print("FIX FAIL: в .scn нет скелета")
		quit(1)
		return
	var mi2 := _find_mesh(check)
	var arr2: Array = (mi2.mesh as ArrayMesh).surface_get_arrays(0)
	var ok := sk2.get_bone_count() == BONE_DEF.size() and not (arr2[Mesh.ARRAY_BONES] as PackedInt32Array).is_empty()
	print("FIX ", "OK" if ok else "FAIL", ": костей=", sk2.get_bone_count(),
		" веса=", (arr2[Mesh.ARRAY_BONES] as PackedInt32Array).size(), " -> ", OUT_PATH)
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
