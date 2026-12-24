class_name CarController
extends RigidBody3D

@export var max_speed := 18.0
@export var accel := 24.0
@export var turn_speed := 2.8
@export var model_y_offset := 0.1

@onready var model_pivot: Node3D = $ModelPivot

# true = player controls car
var controlled := true

const MAX_HP := 20
var hp := MAX_HP
var broken := false
var speed_multiplier := 1.0

# --- топливо ---
const MAX_FUEL := 20                  # максимум 20 единиц
const FUEL_PER_METERS := 50.0         # 1 единица топлива на каждые 50 метров (бак = 1000 м)
var fuel: int = MAX_FUEL
var _fuel_dist := 0.0                 # накопленный пробег до следующей единицы
var _fuel_last_pos := Vector3.ZERO    # позиция прошлого кадра (для подсчёта пробега)

func _ready():
	mass = 50.0
	linear_damp = 0.8
	angular_damp = 2.0
	can_sleep = false
	contact_monitor = true
	max_contacts_reported = 8
	add_to_group("car")
	_fuel_last_pos = global_position
	_load_car_model()

func set_controlled(value: bool) -> void:
	controlled = value
	linear_damp = 0.8 if value else 3.5
	angular_damp = 2.0 if value else 4.0

func apply_damage(amount: int) -> void:
	if hp <= 0:
		return
	hp = max(0, hp - amount)
	_update_damage_state()

func repair_hp(amount: int) -> void:
	hp = clamp(hp + amount, 0, MAX_HP)
	_update_damage_state()

func refuel(amount: int) -> int:
	# Добавляет топливо (не больше MAX_FUEL), возвращает фактически добавленное
	var before: int = fuel
	fuel = clampi(fuel + amount, 0, MAX_FUEL)
	return fuel - before

func reset_fuel_tracking() -> void:
	# Сброс накопителя пробега (после эвакуации/телепорта машины)
	_fuel_last_pos = global_position
	_fuel_dist = 0.0

func _update_fuel_consumption() -> void:
	var step := Vector3(global_position.x - _fuel_last_pos.x, 0.0, global_position.z - _fuel_last_pos.z)
	_fuel_last_pos = global_position
	var d := step.length()
	if d > 6.0:
		# похоже на телепорт (эвакуация) — пробег не считаем
		_fuel_dist = 0.0
		return
	if fuel <= 0:
		fuel = 0
		return
	_fuel_dist += d
	while _fuel_dist >= FUEL_PER_METERS and fuel > 0:
		_fuel_dist -= FUEL_PER_METERS
		fuel -= 1

func _update_damage_state() -> void:
	broken = hp <= 0
	# speed gets worse as HP drops
	speed_multiplier = clampf(float(hp) / float(MAX_HP), 0.25, 1.0)
	if broken:
		speed_multiplier = 0.0

func _load_car_model():
	var model_path: String = GameState.CAR_MODELS.get(GameState.current_car, "res://assets/car.glb")
	var scene: PackedScene = load(model_path) as PackedScene
	if scene == null:
		push_warning("car model not found: " + model_path)
		return
	var car: Node3D = scene.instantiate() as Node3D
	if car == null:
		return

	car.position = Vector3.ZERO
	car.rotation = Vector3(0, PI, 0) # повернуть модель лицом вперёд
	car.scale = Vector3.ONE
	model_pivot.add_child(car)

	var aabb: AABB = _collect_aabb_result(car)
	if aabb.size != Vector3.ZERO:
		var target_length: float = 4.4
		var longest: float = maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
		if longest > 0.001:
			var s: float = target_length / longest
			car.scale = Vector3.ONE * s
			aabb = _collect_aabb_result(car)

		var center: Vector3 = aabb.get_center()
		var bottom_y: float = aabb.position.y
		var local_center_bottom: Vector3 = model_pivot.to_local(Vector3(center.x, bottom_y, center.z))
		car.position -= local_center_bottom

	car.position.y += model_y_offset

# Сменить модель машины на лету (старая удаляется, новая подгружается)
func reload_car_model() -> void:
	for c in model_pivot.get_children():
		model_pivot.remove_child(c)
		c.queue_free()
	_load_car_model()

func _collect_aabb_result(node: Node) -> AABB:
	var found := false
	var result := AABB()
	var stack: Array[Node] = [node]
	while stack.size() > 0:
		var current: Node = stack.pop_back()
		if current is MeshInstance3D:
			var mi: MeshInstance3D = current as MeshInstance3D
			var aabb: AABB = mi.get_aabb()
			var xf: Transform3D = mi.global_transform
			for i in range(8):
				var corner := Vector3(
					aabb.position.x + aabb.size.x * float(i & 1),
					aabb.position.y + aabb.size.y * float((i >> 1) & 1),
					aabb.position.z + aabb.size.z * float((i >> 2) & 1)
				)
				var world_corner: Vector3 = xf * corner
				if not found:
					result = AABB(world_corner, Vector3.ZERO)
					found = true
				else:
					result = result.expand(world_corner)
		for child in current.get_children():
			stack.append(child)
	return result

func _physics_process(_delta: float) -> void:
	_update_fuel_consumption()

	var accel_input: float = 0.0
	var turn_input: float = 0.0
	if controlled and not broken and fuel > 0:
		accel_input = Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
		turn_input = Input.get_action_strength("move_left") - Input.get_action_strength("move_right")

	var forward: Vector3 = -global_transform.basis.z
	forward.y = 0.0
	if forward.length() > 0.001:
		forward = forward.normalized()

	var current_max_speed := max_speed * speed_multiplier
	var flat_vel := Vector3(linear_velocity.x, 0.0, linear_velocity.z)

	# Drive
	if absf(accel_input) > 0.01:
		var drive_force := accel
		# help start from low speed / climb tiny curbs
		if flat_vel.length() < 2.5:
			drive_force *= 1.6
		apply_central_force(forward * accel_input * drive_force * mass)
		# small curb assist
		if absf(linear_velocity.y) < 0.3 and flat_vel.length() < 3.0:
			apply_central_force(Vector3.UP * 1.5 * mass)
	if flat_vel.length() > current_max_speed:
		flat_vel = flat_vel.normalized() * current_max_speed
		linear_velocity.x = flat_vel.x
		linear_velocity.z = flat_vel.z
	if broken:
		linear_velocity.x = move_toward(linear_velocity.x, 0.0, 0.8)
		linear_velocity.z = move_toward(linear_velocity.z, 0.0, 0.8)
		angular_velocity.y = move_toward(angular_velocity.y, 0.0, 0.2)

	var speed_factor: float = clampf(flat_vel.length() / max(max_speed * speed_multiplier, 0.001), 0.0, 1.0)
	var dir_sign: float = 1.0
	if flat_vel.dot(forward) < -0.2:
		dir_sign = -1.0

	var can_turn := speed_factor > 0.02
	if can_turn and absf(turn_input) > 0.01:
		var turn_strength := turn_speed * (0.5 + speed_factor * 0.8)
		var target_yaw := turn_input * turn_strength * dir_sign
		angular_velocity.y = lerpf(angular_velocity.y, target_yaw, 0.2)
	else:
		angular_velocity.y = lerpf(angular_velocity.y, 0.0, 0.16)

	# Небольшое "сцепление": скорость мягко выравнивается по направлению машины
	if flat_vel.length() > 0.8:
		var moving_sign := 1.0
		if flat_vel.dot(forward) < 0.0:
			moving_sign = -1.0
		var desired_vel := forward * flat_vel.length() * moving_sign
		var grip := 0.03
		linear_velocity.x = lerpf(linear_velocity.x, desired_vel.x, grip)
		linear_velocity.z = lerpf(linear_velocity.z, desired_vel.z, grip)

	# Стабилизация (не даём легко перевернуться)
	var up: Vector3 = global_transform.basis.y
	var tilt_axis: Vector3 = up.cross(Vector3.UP)
	if tilt_axis.length() > 0.0001:
		apply_torque(tilt_axis * 20.0 * mass)
