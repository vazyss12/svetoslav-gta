extends SceneTree
# Численная диагностика весов Богдана: доминирующие кости по зонам тела
# и проверка запечённого наклона головы (raw vs rigged).
# Запуск: Godot --headless --path <проект> -s res://tools/dbg_bogdan_bands.gd

const BONE_NAMES := [
	"Hips", "Spine", "Chest", "Neck", "Head",
	"L.UpArm", "L.ForeArm", "L.Hand",
	"R.UpArm", "R.ForeArm", "R.Hand",
	"L.UpLeg", "L.Leg", "L.Foot",
	"R.UpLeg", "R.Leg", "R.Foot",
]

func _init() -> void:
	# --- 1) наклон головы: raw vs rigged ---
	var raw := (load("res://assets/bogdan.glb") as PackedScene).instantiate()
	root.add_child(raw)
	var mi_raw := _find_mesh(raw)
	var rv: PackedVector3Array = (mi_raw.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	print("RAW  head-top: ", _top(rv), "  face-verts max z@y>0.5: ", _face(rv))

	var rig := (load("res://assets/bogdan_rigged.scn") as PackedScene).instantiate()
	root.add_child(rig)
	var mi := _find_mesh(rig)
	var arr: Array = (mi.mesh as ArrayMesh).surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var wts: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	print("RIGG head-top: ", _top(v), "  face-verts max z@y>0.5: ", _face(v))

	# --- 2) зоны тела: доминирующие кости ---
	var zones := [
		["голова-шея  (y>0.46)", func(y: float, x: float) -> bool: return y > 0.46],
		["грудь       (0.16..0.46)", func(y: float, x: float) -> bool: return y > 0.16 and y <= 0.46],
		["пояс-бёдра  (-0.05..0.16)", func(y: float, x: float) -> bool: return y > -0.05 and y <= 0.16],
		["колени      (-0.5..-0.05)", func(y: float, x: float) -> bool: return y > -0.5 and y <= -0.05],
		["голени-ступни (y<-0.5)", func(y: float, x: float) -> bool: return y <= -0.5],
		["кисти       (|x|>0.20)", func(y: float, x: float) -> bool: return absf(x) > 0.20 and y > -0.15 and y <= 0.15],
	]
	for z in zones:
		var hist := {}
		var tot := 0
		for i in v.size():
			if not (z[1] as Callable).call(v[i].y, v[i].x):
				continue
			var bb := 0
			var bw := -1.0
			for s in 4:
				if wts[i * 4 + s] > bw:
					bw = wts[i * 4 + s]
					bb = bones[i * 4 + s]
			hist[bb] = hist.get(bb, 0) + 1
			tot += 1
		var keys := hist.keys()
		keys.sort_custom(func(a, b): return hist[a] > hist[b])
		var parts: Array = []
		for j in mini(5, keys.size()):
			parts.append("%s=%d" % [BONE_NAMES[keys[j]], hist[keys[j]]])
		print("ZONE ", z[0], " tot=", tot, " -> ", ", ".join(parts))
	quit(0)

func _top(v: PackedVector3Array) -> Vector3:
	var best := Vector3(0, -1e9, 0)
	for p in v:
		if p.y > best.y:
			best = p
	return best

func _face(v: PackedVector3Array) -> Vector3:
	# самая передняя (max z) вершина в районе головы
	var best := Vector3(0, 0, -1e9)
	for p in v:
		if p.y > 0.5 and p.z > best.z:
			best = p
	return best

func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r != null:
			return r
	return null
