class_name CoinPickup
extends Area3D

signal collected(value: int)

@export var value := 1
@export var spin_speed := 3.0   # рад/сек вокруг своей вертикальной оси
@export var bob_height := 0.12

# Общие ресурсы на все монетки (экономим память и draw calls)
static var _body_mesh: CylinderMesh
static var _emboss_mesh: CylinderMesh
static var _gold_mat: StandardMaterial3D
static var _light_mat: StandardMaterial3D
static var _shape: SphereShape3D

var _pivot: Node3D
var _taken := false
var _t := 0.0

static func _ensure_shared() -> void:
	if _body_mesh != null:
		return
	_gold_mat = StandardMaterial3D.new()
	_gold_mat.albedo_color = Color(1.0, 0.78, 0.15)
	_gold_mat.metallic = 0.85
	_gold_mat.roughness = 0.28
	_gold_mat.emission_enabled = true
	_gold_mat.emission = Color(1.0, 0.7, 0.1)
	_gold_mat.emission_energy_multiplier = 0.35

	_light_mat = StandardMaterial3D.new()
	_light_mat.albedo_color = Color(1.0, 0.88, 0.4)
	_light_mat.metallic = 0.8
	_light_mat.roughness = 0.2
	_light_mat.emission_enabled = true
	_light_mat.emission = Color(1.0, 0.8, 0.25)
	_light_mat.emission_energy_multiplier = 0.5

	_body_mesh = CylinderMesh.new()
	_body_mesh.top_radius = 0.45
	_body_mesh.bottom_radius = 0.45
	_body_mesh.height = 0.09
	_body_mesh.radial_segments = 20
	_body_mesh.rings = 1
	_body_mesh.material = _gold_mat

	_emboss_mesh = CylinderMesh.new()
	_emboss_mesh.top_radius = 0.31
	_emboss_mesh.bottom_radius = 0.31
	_emboss_mesh.height = 0.115
	_emboss_mesh.radial_segments = 20
	_emboss_mesh.rings = 1
	_emboss_mesh.material = _light_mat

	_shape = SphereShape3D.new()
	_shape.radius = 0.9

func _ready() -> void:
	_ensure_shared()
	add_to_group("coins")

	# Монетка никого не толкает, только "чувствует" тела на слое 1 (игрок, машина)
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	monitorable = false

	var cs := CollisionShape3D.new()
	cs.shape = _shape
	add_child(cs)

	# Pivot вращается вокруг вертикальной оси, диск внутри повёрнут "на ребро"
	_pivot = Node3D.new()
	add_child(_pivot)

	var disc := MeshInstance3D.new()
	disc.mesh = _body_mesh
	disc.rotation.x = PI * 0.5
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pivot.add_child(disc)

	var emboss := MeshInstance3D.new()
	emboss.mesh = _emboss_mesh
	emboss.rotation.x = PI * 0.5
	emboss.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pivot.add_child(emboss)

	_t = randf() * TAU
	_pivot.rotation.y = randf() * TAU
	body_entered.connect(_on_body_entered)

func _process(delta: float) -> void:
	if _taken:
		return
	_t += delta
	_pivot.rotation.y += spin_speed * delta
	_pivot.position.y = sin(_t * 2.0) * bob_height

func _on_body_entered(body: Node3D) -> void:
	if _taken:
		return
	if not (body.is_in_group("player") or body.is_in_group("car")):
		return
	_taken = true
	set_deferred("monitoring", false)
	collected.emit(value)   # счётчик обновляется сразу

	# Короткая анимация исчезновения
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_pivot, "scale", Vector3.ZERO, 0.15)
	tw.tween_property(_pivot, "position:y", _pivot.position.y + 0.6, 0.15)
	tw.chain().tween_callback(queue_free)
