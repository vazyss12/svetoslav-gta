class_name PlayerCharacter
extends CharacterBody3D

@export var walk_speed := 3.2
@export var run_speed := 5.2        # Shift
@export var jump_velocity := 7.5
@export var gravity := 22.0
@export var acceleration := 45.0
@export var target_height := 1.35

# Направление камеры (yaw) — выставляется из world.gd
var cam_yaw := 0.0
var active := false

var _model: Node3D
var _model_base_y := 0.0
var _collision: CollisionShape3D
var _arm_l: Node3D
var _arm_r: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _glb_leg_l: Node3D
var _glb_leg_r: Node3D
var _glb_leg_l_base: Vector3
var _glb_leg_r_base: Vector3
var _walk_phase := 0.0
var _swing := 0.0
var _target_yaw := 0.0
var current_skin := "default"

# Скелетная анимация (для GLB со скинингом, например ya.glb)
var _skeleton: Skeleton3D
var _bone_idx := {}     # имя кости -> индекс
var _bone_base := {}    # имя кости -> исходный Quaternion позы
# Запасные имена: Godot может переименовать кость (например LeftLeg -> LeftLeg_2)
const _ANIM_BONES := {
	"Hips": ["Hips"],
	"Spine": ["Spine"],
	"Chest": ["Chest"],
	"LeftUpperArm": ["LeftUpperArm"],
	"LeftForeArm": ["LeftForeArm"],
	"RightUpperArm": ["RightUpperArm"],
	"RightForeArm": ["RightForeArm"],
	"LeftUpLeg": ["LeftUpLeg"],
	"LeftLeg": ["LeftLeg", "LeftLeg_2"],
	"RightUpLeg": ["RightUpLeg"],
	"RightLeg": ["RightLeg", "RightLeg_2"],
}

func get_skin_name() -> String:
	return current_skin

func get_skin_path() -> String:
	match current_skin:
		"bogdan":
			return "res://assets/bogdan_rigged.scn"
		"ya":
			return "res://assets/ya.glb"
		_:
			return "res://assets/man_rigged.scn"

func apply_skin(skin_name: String) -> void:
	current_skin = skin_name
	# remove old model
	if _model:
		_model.queue_free()
		_model = null
	_arm_l = null
	_arm_r = null
	_leg_l = null
	_leg_r = null
	_glb_leg_l = null
	_glb_leg_r = null
	_walk_phase = 0.0
	_swing = 0.0
	_skeleton = null
	_bone_idx.clear()
	_bone_base.clear()
	_bone_target.clear()
	_build_model()
	# keep facing
	if _model:
		_model.rotation.y = _target_yaw

func _ready() -> void:
	add_to_group("player")
	floor_snap_length = 0.3

	_collision = CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.4
	_collision.shape = capsule
	_collision.position = Vector3(0, 0.7, 0)
	add_child(_collision)

	_build_model()
	set_active(false)

func set_active(value: bool) -> void:
	active = value
	visible = value
	set_physics_process(value)
	_collision.set_deferred("disabled", not value)
	if not value:
		velocity = Vector3.ZERO

# Повернуть модель лицом в направлении dir
func face_direction(dir: Vector3) -> void:
	dir.y = 0.0
	if dir.length() < 0.001:
		return
	_target_yaw = atan2(-dir.x, -dir.z)
	if _model:
		_model.rotation.y = _target_yaw

func _physics_process(delta: float) -> void:
	if not active:
		return

	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, cam_yaw)
	var speed := run_speed if Input.is_physical_key_pressed(KEY_SHIFT) else walk_speed

	if dir.length() > 0.01:
		dir = dir.normalized()
		_target_yaw = atan2(-dir.x, -dir.z)
		velocity.x = move_toward(velocity.x, dir.x * speed, acceleration * delta)
		velocity.z = move_toward(velocity.z, dir.z * speed, acceleration * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, acceleration * delta)
		velocity.z = move_toward(velocity.z, 0.0, acceleration * delta)

	if not is_on_floor():
		velocity.y -= gravity * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity

	move_and_slide()

	if _model:
		_model.rotation.y = lerp_angle(_model.rotation.y, _target_yaw, 1.0 - exp(-14.0 * delta))
	_animate(delta)

func _animate(delta: float) -> void:
	if _model == null:
		return

	var flat_speed := Vector2(velocity.x, velocity.z).length()
	var moving := is_on_floor() and flat_speed > 0.2

	if moving:
		_walk_phase += delta * (6.0 + flat_speed * 0.8)
		_swing = lerpf(_swing, clampf(flat_speed / walk_speed, 0.4, 1.2), 1.0 - exp(-8.0 * delta))
	else:
		_swing = lerpf(_swing, 0.0, 1.0 - exp(-10.0 * delta))

	# Если есть процедурные конечности — анимируем их
	if _leg_l != null and _leg_r != null and _arm_l != null and _arm_r != null:
		var s := sin(_walk_phase) * _swing * 0.7
		_leg_l.rotation.x = s
		_leg_r.rotation.x = -s
		_arm_l.rotation.x = -s
		_arm_r.rotation.x = s
		if not is_on_floor():
			_arm_l.rotation.x = -0.9
			_arm_r.rotation.x = -0.9
		_model.position.y = _model_base_y + absf(sin(_walk_phase)) * 0.03 * _swing
		_model.rotation.z = sin(_walk_phase) * 0.03 * _swing
		_model.rotation.x = lerpf(_model.rotation.x, 0.0, 1.0 - exp(-8.0 * delta))
		return

	# Скелетная анимация (вращение костей): ходьба, прыжок, покой
	if _skeleton != null and not _bone_idx.is_empty():
		_animate_skeleton(delta, moving, not is_on_floor())

	# Для GLB-модели: заметная походка (покачивание/шаги телом)
	var bob := 0.0
	var pitch := 0.0
	var step := 0.0
	if moving:
		step = sin(_walk_phase)
		bob = absf(step) * 0.045 * _swing
		pitch = deg_to_rad(-2.0) * _swing
	elif not is_on_floor():
		pitch = -0.08
		bob = 0.0

	_model.position.y = lerpf(_model.position.y, _model_base_y + bob, 1.0 - exp(-12.0 * delta))
	_model.rotation.z = lerpf(_model.rotation.z, 0.0, 1.0 - exp(-10.0 * delta))
	_model.rotation.x = lerpf(_model.rotation.x, pitch, 1.0 - exp(-10.0 * delta))

	if _glb_leg_l:
		_glb_leg_l.rotation.x = _glb_leg_l_base.x + step * 0.8 * _swing
	if _glb_leg_r:
		_glb_leg_r.rotation.x = _glb_leg_r_base.x - step * 0.8 * _swing
# ---------- Модель ----------
func _build_model() -> void:
	# Старую модель освобождаем здесь, а не только в apply_skin:
	# если apply_skin вызван до _ready(), _ready построил бы вторую
	# модель и первая осталась бы висеть в дереве (двойной рендер).
	if _model != null and is_instance_valid(_model):
		_model.queue_free()
	_model = Node3D.new()
	add_child(_model)

	# Загружаем выбранный скин
	var scene: PackedScene = load(get_skin_path()) as PackedScene
	if scene != null:
		var inst = scene.instantiate()
		if inst is Node3D:
			var man := inst as Node3D
			_model.add_child(man)
			_fit_glb_model.call_deferred(man)
			return
		else:
			inst.queue_free()

	# Fallback: простая процедурная модель
	_build_procedural_model()

func _fit_glb_model(man: Node3D) -> void:
	# Сбрасываем трансформ
	man.position = Vector3.ZERO
	man.rotation = Vector3.ZERO
	man.scale = Vector3.ONE
	# Ждём один кадр, чтобы global_transform точно обновился
	if is_inside_tree():
		await get_tree().process_frame
	if not is_instance_valid(man) or not is_instance_valid(_model):
		return

	var aabb := _collect_aabb(man)
	if aabb.size == Vector3.ZERO:
		man.scale = Vector3.ONE * 0.45
		man.position = Vector3(0, 0, 0)
	else:
		# Масштабируем по высоте (чуть ниже машины)
		var height := aabb.size.y
		var s := 1.0
		if height > 0.001:
			s = target_height / height
		man.scale = Vector3.ONE * s

		# Центруем по XZ и ставим ноги на землю (y=0)
		var center := aabb.get_center()
		var bottom_y := aabb.position.y
		man.position.x = -center.x * s
		man.position.z = -center.z * s
		man.position.y = -bottom_y * s

	# Модель смотрит назад при движении вперёд — разворачиваем
	man.rotation.y = PI
	_model_base_y = _model.position.y
	# Цвета у ya.glb записаны в вершинах (COLOR_0), у остальных тоже может быть
	_enable_vertex_colors(man)
	# Если у модели есть скелет с нужными костями — включаем скелетную анимацию
	_setup_skeleton(man)
	if _bone_idx.is_empty():
		_find_glb_limbs(man)


func _enable_vertex_colors(root: Node) -> void:
	var stack: Array[Node] = [root]
	while stack.size() > 0:
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			var mat: Material = mi.material_override
			if mat == null:
				mat = mi.get_active_material(0)
			if mat is StandardMaterial3D:
				var sm := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				sm.vertex_color_use_as_albedo = true
				sm.albedo_color = Color(1, 1, 1, 1)
				sm.cull_mode = BaseMaterial3D.CULL_DISABLED
				mi.material_override = sm
			else:
				var sm2 := StandardMaterial3D.new()
				sm2.vertex_color_use_as_albedo = true
				sm2.albedo_color = Color(1, 1, 1, 1)
				sm2.roughness = 0.9
				sm2.cull_mode = BaseMaterial3D.CULL_DISABLED
				mi.material_override = sm2
		for child in cur.get_children():
			stack.append(child)

func _paint_model_by_height(root: Node3D) -> void:
	# Fallback coloring (especially for "ya" skin): paint vertices by Y height.
	var meshes: Array[MeshInstance3D] = []
	var stack: Array[Node] = [root]
	while stack.size() > 0:
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			meshes.append(cur as MeshInstance3D)
		for child in cur.get_children():
			stack.append(child)
	if meshes.is_empty():
		return

	# compute global Y bounds
	var has := false
	var min_y := 0.0
	var max_y := 0.0
	for mi in meshes:
		var mesh := mi.mesh
		if mesh == null:
			continue
		for si in range(mesh.get_surface_count()):
			var arrays := mesh.surface_get_arrays(si)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for v in verts:
				var wy := (mi.global_transform * v).y
				if not has:
					min_y = wy; max_y = wy; has = true
				else:
					min_y = minf(min_y, wy)
					max_y = maxf(max_y, wy)
	if not has:
		return
	var h := maxf(0.001, max_y - min_y)

	for mi in meshes:
		var mesh := mi.mesh
		if mesh == null:
			continue
		var new_mesh := ArrayMesh.new()
		for si in range(mesh.get_surface_count()):
			var arrays := mesh.surface_get_arrays(si)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var colors := PackedColorArray()
			colors.resize(verts.size())
			for i in range(verts.size()):
				var t := clampf(((mi.global_transform * verts[i]).y - min_y) / h, 0.0, 1.0)
				# natural human-like coloring
				var c := Color(0.93, 0.80, 0.67, 1.0) # skin default
				if t < 0.06:
					c = Color(0.12, 0.12, 0.12, 1.0) # shoes
				elif t < 0.45:
					c = Color(0.16, 0.18, 0.24, 1.0) # pants
				elif t < 0.70:
					c = Color(0.18, 0.18, 0.20, 1.0) # shirt/hoodie
				elif t < 0.90:
					c = Color(0.93, 0.80, 0.67, 1.0) # face/neck/skin
				else:
					c = Color(0.18, 0.12, 0.08, 1.0) # hair
				colors[i] = c
			arrays[Mesh.ARRAY_COLOR] = colors
			new_mesh.add_surface_from_arrays(mesh.surface_get_primitive_type(si), arrays)
		mi.mesh = new_mesh
		var sm := StandardMaterial3D.new()
		sm.vertex_color_use_as_albedo = true
		sm.albedo_color = Color(1, 1, 1, 1)
		sm.roughness = 0.9
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = sm
func _find_glb_limbs(root: Node) -> void:
	_glb_leg_l = null
	_glb_leg_r = null
	var candidates_l: Array[Node3D] = []
	var candidates_r: Array[Node3D] = []
	var stack: Array[Node] = [root]
	while stack.size() > 0:
		var cur: Node = stack.pop_back()
		if cur is Node3D:
			var n := String(cur.name).to_lower()
			var is_leg := ("leg" in n) or ("thigh" in n) or ("calf" in n) or ("foot" in n) or ("shin" in n) or ("upleg" in n) or ("upperleg" in n)
			if is_leg:
				var is_left := ("left" in n) or n.ends_with("_l") or (" l" in n) or (".l" in n) or ("_l_" in n) or ("mixamorig:left" in n)
				var is_right := ("right" in n) or n.ends_with("_r") or (" r" in n) or (".r" in n) or ("_r_" in n) or ("mixamorig:right" in n)
				if is_left:
					candidates_l.append(cur as Node3D)
				elif is_right:
					candidates_r.append(cur as Node3D)
		for child in cur.get_children():
			stack.append(child)
	# Prefer upper-leg nodes if multiple
	_glb_leg_l = _pick_best_leg(candidates_l)
	_glb_leg_r = _pick_best_leg(candidates_r)
	if _glb_leg_l:
		_glb_leg_l_base = _glb_leg_l.rotation
	if _glb_leg_r:
		_glb_leg_r_base = _glb_leg_r.rotation

func _pick_best_leg(arr: Array[Node3D]) -> Node3D:
	if arr.is_empty():
		return null
	var best: Node3D = arr[0]
	for n in arr:
		var nm := String(n.name).to_lower()
		if "upleg" in nm or "upperleg" in nm or "thigh" in nm:
			best = n
			break
	# avoid foot if thigh exists not found but keep first
	return best

# ---------- Скелетная анимация (вращение костей) ----------

func _setup_skeleton(root: Node) -> void:
	_skeleton = null
	_bone_idx.clear()
	_bone_base.clear()
	var stack: Array[Node] = [root]
	while stack.size() > 0:
		var cur: Node = stack.pop_back()
		if cur is Skeleton3D:
			var sk := cur as Skeleton3D
			var mapping := {}
			var found := true
			for bn in _ANIM_BONES:
				var idx := -1
				for cand in _ANIM_BONES[bn]:
					idx = sk.find_bone(cand)
					if idx >= 0:
						break
				if idx < 0:
					found = false
					break
				mapping[bn] = idx
			if found:
				_skeleton = sk
				_bone_idx = mapping
				for bn in _bone_idx:
					_bone_base[bn] = sk.get_bone_pose_rotation(_bone_idx[bn])
				return
		for child in cur.get_children():
			stack.append(child)

# Угол вокруг X (вперёд/назад) для кости — базовый поворот + dx
func _set_bone_x(bone: String, dx: float) -> void:
	if _skeleton == null or not _bone_idx.has(bone):
		return
	var i: int = _bone_idx[bone]
	var base: Quaternion = _bone_base[bone]
	var local := Quaternion(Vector3.RIGHT, dx)
	_skeleton.set_bone_pose_rotation(i, base * local)
	_bone_target[bone] = dx

func _reset_bones() -> void:
	for bn in _bone_idx:
		_skeleton.set_bone_pose_rotation(_bone_idx[bn], _bone_base[bn])

# moving — идём, in_air — в прыжке. delta — для сглаживания
func _animate_skeleton(delta: float, moving: bool, in_air: bool) -> void:
	if _skeleton == null:
		return
	if in_air:
		# Прыжок: руки чуть вверх, ноги поджаты
		_smooth_bone("LeftUpperArm", -0.7, delta)
		_smooth_bone("RightUpperArm", -0.7, delta)
		_smooth_bone("LeftForeArm", -0.5, delta)
		_smooth_bone("RightForeArm", -0.5, delta)
		_smooth_bone("LeftUpLeg", -0.5, delta)
		_smooth_bone("RightUpLeg", 0.3, delta)
		_smooth_bone("LeftLeg", 0.9, delta)
		_smooth_bone("RightLeg", 0.4, delta)
		_smooth_bone("Spine", 0.05, delta)
		return
	if not moving:
		# Покой: расслабленная поза, руки внизу
		_smooth_bone("LeftUpperArm", -0.05, delta)
		_smooth_bone("RightUpperArm", -0.05, delta)
		_smooth_bone("LeftForeArm", -0.15, delta)
		_smooth_bone("RightForeArm", -0.15, delta)
		_smooth_bone("LeftUpLeg", 0.0, delta)
		_smooth_bone("RightUpLeg", 0.0, delta)
		_smooth_bone("LeftLeg", 0.05, delta)
		_smooth_bone("RightLeg", 0.05, delta)
		_smooth_bone("Spine", 0.0, delta)
		_smooth_bone("Chest", 0.0, delta)
		return
	# Ходьба: фаза уже накоплена в _walk_phase
	var ph := _walk_phase
	var sw := _swing  # 0..1
	# Ноги: бедро вперёд/назад, колено сгибается только при подъёме ноги
	var leg_l := sin(ph) * 0.55 * sw
	var leg_r := sin(ph + PI) * 0.55 * sw
	var knee_l := maxf(0.0, -sin(ph + PI * 0.35)) * 0.9 * sw  # колено левой сгибается, когда она позади/поднимается
	var knee_r := maxf(0.0, -sin(ph + PI + PI * 0.35)) * 0.9 * sw
	_set_bone_x("LeftUpLeg", leg_l)
	_set_bone_x("RightUpLeg", leg_r)
	_set_bone_x("LeftLeg", knee_l)
	_set_bone_x("RightLeg", knee_r)
	# Руки: в противофазе ногам, слегка согнуты в локте, НЕ поднимаются высоко
	var arm_l := -sin(ph) * 0.4 * sw
	var arm_r := sin(ph) * 0.4 * sw
	_set_bone_x("LeftUpperArm", arm_l - 0.05)
	_set_bone_x("RightUpperArm", arm_r - 0.05)
	_set_bone_x("LeftForeArm", -0.25 - maxf(0.0, arm_l) * 0.3)
	_set_bone_x("RightForeArm", -0.25 - maxf(0.0, arm_r) * 0.3)
	# Корпус: лёгое покачивание и наклон
	_set_bone_x("Spine", 0.04 * sw + sin(ph * 2.0) * 0.02 * sw)
	_set_bone_x("Chest", sin(ph * 2.0) * 0.03 * sw)

# Плавный переход к целевому углу (для покоя и прыжка)
var _bone_target := {}

func _smooth_bone(bone: String, target: float, delta: float) -> void:
	if _skeleton == null or not _bone_idx.has(bone):
		return
	var cur: float = _bone_target.get(bone, 0.0)
	var nx := lerpf(cur, target, 1.0 - exp(-10.0 * delta))
	_bone_target[bone] = nx
	_set_bone_x(bone, nx)

func _collect_aabb(root: Node3D) -> AABB:
	var found := false
	var result := AABB()
	var stack: Array[Node] = [root]
	while stack.size() > 0:
		var current: Node = stack.pop_back()
		if current is MeshInstance3D:
			var mi := current as MeshInstance3D
			var aabb := mi.get_aabb()
			# Трансформ mesh относительно root
			var xf: Transform3D = root.global_transform.affine_inverse() * mi.global_transform
			for i in range(8):
				var corner := Vector3(
					aabb.position.x + aabb.size.x * float(i & 1),
					aabb.position.y + aabb.size.y * float((i >> 1) & 1),
					aabb.position.z + aabb.size.z * float((i >> 2) & 1)
				)
				var p: Vector3 = xf * corner
				if not found:
					result = AABB(p, Vector3.ZERO)
					found = true
				else:
					result = result.expand(p)
		for child in current.get_children():
			stack.append(child)
	return result

func _build_procedural_model() -> void:
	var skin := _mat(Color(0.95, 0.8, 0.66))
	var shirt := _mat(Color(0.2, 0.45, 0.85))
	var pants := _mat(Color(0.18, 0.2, 0.32))
	var shoes := _mat(Color(0.1, 0.1, 0.12))
	var hair := _mat(Color(0.22, 0.14, 0.08))
	var eye := _mat(Color(0.05, 0.05, 0.05))

	_add_box(_model, Vector3(0.56, 0.68, 0.3), Vector3(0, 1.14, 0), shirt)
	_add_sphere(_model, 0.22, Vector3(0, 1.68, 0), skin)
	_add_sphere(_model, 0.235, Vector3(0, 1.76, 0.02), hair, Vector3(1.0, 0.7, 1.0))
	_add_sphere(_model, 0.035, Vector3(-0.08, 1.70, -0.2), eye)
	_add_sphere(_model, 0.035, Vector3(0.08, 1.70, -0.2), eye)

	_leg_l = _make_limb(Vector3(-0.14, 0.78, 0), Vector3(0.22, 0.78, 0.24), pants)
	_leg_r = _make_limb(Vector3(0.14, 0.78, 0), Vector3(0.22, 0.78, 0.24), pants)
	_add_box(_leg_l, Vector3(0.24, 0.1, 0.34), Vector3(0, -0.76, -0.04), shoes)
	_add_box(_leg_r, Vector3(0.24, 0.1, 0.34), Vector3(0, -0.76, -0.04), shoes)

	_arm_l = _make_limb(Vector3(-0.38, 1.43, 0), Vector3(0.14, 0.6, 0.16), shirt)
	_arm_r = _make_limb(Vector3(0.38, 1.43, 0), Vector3(0.14, 0.6, 0.16), shirt)
	_add_sphere(_arm_l, 0.09, Vector3(0, -0.64, 0), skin)
	_add_sphere(_arm_r, 0.09, Vector3(0, -0.64, 0), skin)

# Сустав: pivot в точке, меш смещён вниз
func _make_limb(joint_pos: Vector3, size: Vector3, mat: StandardMaterial3D) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = joint_pos
	_model.add_child(pivot)
	_add_box(pivot, size, Vector3(0, -size.y * 0.5, 0), mat)
	return pivot

func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.85
	return m

func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: StandardMaterial3D) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)

func _add_sphere(parent: Node3D, radius: float, pos: Vector3, mat: StandardMaterial3D, scale_v: Vector3 = Vector3.ONE) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 12
	sm.rings = 6
	mi.mesh = sm
	mi.material_override = mat
	mi.position = pos
	mi.scale = scale_v
	parent.add_child(mi)
