@tool
extends Node3D

const UIStyle = preload("res://scripts/ui_style.gd")

const INTERACT_DISTANCE := 5.0   # на каком расстоянии от машины можно сесть
const COIN_VALUE := 1

@onready var car: CarController = $Car
@onready var camera: Camera3D = $Camera3D
@onready var nick_label: Label = $UI/NickLabel
@onready var ui_layer: CanvasLayer = $UI
@onready var mobile_controls = $MobileControls

@export var camera_distance := 8.5
@export var camera_height := 1.5
@export var follow_speed := 6.0
@export var mouse_sensitivity := 0.005

var cam_yaw := 0.0
var cam_pitch := 0.35

var pedestrians: Array = []
var traffic_cars: Array = []
var rng := RandomNumberGenerator.new()

# --- игрок / монеты / HUD ---
var player: PlayerCharacter
var in_car := true
var coins := 0
# --- телепорт машины (защита от отката физики Jolt) ---
var _car_teleport_target := Transform3D.IDENTITY
var _car_teleport_frames := 0
var coin_label: Label
var hint_label: Label
var interact_button: Button
var coins_root: Node3D
var shop_pos := Vector3.ZERO
var shop_panel: PanelContainer
var shop_coins_label: Label
var shop_car_box: VBoxContainer
var menu_button: Button
var admin_button: Button
var fp_button: Button
var first_person := false   # вид от первого лица
var menu_panel: PanelContainer
var skin_panel: PanelContainer
var admin_panel: PanelContainer
var skin_status_label: Label
const SHOP_DISTANCE := 4.5
const SERVICE_DISTANCE := 5.0
const GAS_DISTANCE := 5.0        # на каком расстоянии от заправки можно заправиться
const FUEL_PRICE := 2            # 1 единица топлива = 2 монеты
var car_hit_cooldown := 0.0
var service_pos := Vector3.ZERO
var service_panel: PanelContainer
var service_label: Label
var hp_label: Label
var gas_pos := Vector3.ZERO
var gas_panel: PanelContainer
var gas_label: Label
var fuel_label: Label

# --- данные города (нужны, чтобы расставлять детали и не ставить их на дороги/дома) ---
var road_rects: Array[Rect2] = []
var building_rects: Array[Rect2] = []
var _mat_cache := {}
var _building_material: ShaderMaterial

var _marking_xf: Array[Transform3D] = []
var _marking_col: Array[Color] = []

var _trunk_xf: Array[Transform3D] = []
var _trunk_col: Array[Color] = []
var _ball_xf: Array[Transform3D] = []
var _ball_col: Array[Color] = []
var _cone_xf: Array[Transform3D] = []
var _cone_col: Array[Color] = []
var _tree_points: Array[Vector2] = []

const BUILDING_SHADER := """
shader_type spatial;

instance uniform vec4 wall_color : source_color = vec4(0.5, 0.5, 0.55, 1.0);
instance uniform vec4 glass_color : source_color = vec4(0.14, 0.24, 0.34, 1.0);

varying vec3 wpos;
varying vec3 wnormal;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 col = wall_color.rgb;
	float rough = 0.85;
	float metal = 0.0;
	if (abs(wnormal.y) < 0.5) {
		float u = abs(wnormal.x) > 0.5 ? wpos.z : wpos.x;
		vec2 cell = vec2(u / 3.0, wpos.y / 3.2);
		vec2 f = fract(cell);
		float win = step(0.18, f.x) * step(f.x, 0.82) * step(0.28, f.y) * step(f.y, 0.78) * step(2.4, wpos.y);
		col = mix(col, glass_color.rgb, win);
		rough = mix(0.85, 0.18, win);
		metal = mix(0.0, 0.35, win);
		// тёмная полоска между этажами
		col *= 1.0 - 0.12 * step(f.y, 0.05);
	} else if (wnormal.y > 0.5) {
		col *= 0.75;
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
}
"""

func _ready():
	if Engine.is_editor_hint():
		_editor_rebuild()
		return
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_hide_editor_markers()
	nick_label.text = "Ник: " + GameState.player_name
	rng.seed = 12345
	_setup_input_actions()
	_setup_environment()
	_setup_ground()
	_build_city()
	_apply_mobile_perf()
	_spawn_player()
	_build_hud()
	_spawn_coins()
	_spawn_pedestrians()
	_spawn_traffic_cars()
	_build_shop()
	_build_service()
	_build_gas_station()
	_style_all_panels()
	_update_interact_ui()
	car.body_entered.connect(_on_car_body_entered)

# --- единый стиль всех игровых окон (фон + золото + неон) ---
func _style_all_panels() -> void:
	for p in [shop_panel, menu_panel, skin_panel, service_panel, gas_panel, admin_panel]:
		if p != null:
			UIStyle.style_tree(p, true)
	UIStyle.apply_button(menu_button)
	UIStyle.apply_button(admin_button)
	if fp_button != null:
		UIStyle.apply_button(fp_button)
	if interact_button != null:
		UIStyle.apply_button(interact_button)

# ------------------------------------------------------------------
#  Ввод
# ------------------------------------------------------------------
func _setup_input_actions() -> void:
	# Действие "interact" (клавиша E) создаём из кода — project.godot менять не нужно
	if not InputMap.has_action("interact"):
		InputMap.add_action("interact")
		var ev := InputEventKey.new()
		ev.physical_keycode = KEY_E
		InputMap.action_add_event("interact", ev)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact") and not event.is_echo():
		_on_interact_pressed()

	# V — переключение вида от первого лица
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_V:
			_toggle_first_person()

	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			var any_open := (shop_panel != null and shop_panel.visible) or (service_panel != null and service_panel.visible) or (gas_panel != null and gas_panel.visible) or (menu_panel != null and menu_panel.visible) or (skin_panel != null and skin_panel.visible) or (admin_panel != null and admin_panel.visible)
			if not any_open:
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera_distance = clamp(camera_distance - 0.8, 4.0, 20.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera_distance = clamp(camera_distance + 0.8, 4.0, 20.0)

	if event.is_action_pressed("ui_cancel"):
		var any_open2 := (shop_panel != null and shop_panel.visible) or (service_panel != null and service_panel.visible) or (gas_panel != null and gas_panel.visible) or (menu_panel != null and menu_panel.visible) or (skin_panel != null and skin_panel.visible) or (admin_panel != null and admin_panel.visible)
		if any_open2:
			_close_all_menus()
		else:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		cam_yaw -= event.relative.x * mouse_sensitivity
		cam_pitch += event.relative.y * mouse_sensitivity
		cam_pitch = clamp(cam_pitch, -0.6, 1.2)

	# Управление камерой пальцем на телефоне
	if event is InputEventScreenDrag:
		cam_yaw -= event.relative.x * mouse_sensitivity
		cam_pitch += event.relative.y * mouse_sensitivity
		cam_pitch = clamp(cam_pitch, -0.6, 1.2)

# ------------------------------------------------------------------
#  Камера (следит за машиной или за персонажем)
# ------------------------------------------------------------------
func _physics_process(delta: float) -> void:
	if car == null:
		return

	_reassert_car_teleport()

	var target: Node3D = car
	if not in_car:
		target = player
	var focus_height := 1.0 if in_car else 1.4
	if not in_car:
		player.cam_yaw = cam_yaw

	# --- вид от первого лица: камера в голове (в кабине машины) ---
	if first_person:
		var eye_height := 1.15 if in_car else 1.6
		var eye: Vector3 = target.global_position + Vector3.UP * eye_height
		if in_car:
			eye += target.global_transform.basis.z * -0.3   # чуть правее центра — место водителя
		camera.global_position = eye
		var look_dir := Vector3.FORWARD
		look_dir = look_dir.rotated(Vector3.RIGHT, cam_pitch)
		look_dir = look_dir.rotated(Vector3.UP, cam_yaw)
		camera.look_at(eye + look_dir, Vector3.UP)
		return

	var look_target: Vector3 = target.global_position + Vector3.UP * focus_height
	var offset := Vector3(0, 0, camera_distance)
	offset = offset.rotated(Vector3.RIGHT, cam_pitch)
	offset = offset.rotated(Vector3.UP, cam_yaw)
	var desired_pos: Vector3 = target.global_position + offset

	# Не даём камере уходить под землю
	if desired_pos.y < 1.0:
		desired_pos.y = 1.0

	# Коллизия камеры с миром (здания/земля) через raycast
	var space_state = get_world_3d().direct_space_state
	var query = PhysicsRayQueryParameters3D.create(look_target, desired_pos)
	var exclude: Array[RID] = []
	if car != null:
		exclude.append(car.get_rid())
	if player != null:
		exclude.append(player.get_rid())
	query.exclude = exclude
	var result = space_state.intersect_ray(query)
	if not result.is_empty():
		var hit_pos: Vector3 = result.position
		var normal: Vector3 = result.normal
		desired_pos = hit_pos + normal * 0.4
		if desired_pos.y < 1.0:
			desired_pos.y = 1.0

	camera.global_position = camera.global_position.lerp(desired_pos, minf(1.0, follow_speed * delta))
	camera.look_at(look_target, Vector3.UP)

func _process(delta: float) -> void:
	if car_hit_cooldown > 0.0:
		car_hit_cooldown -= delta
	_update_interact_ui()
	_update_pedestrians(delta)
	_update_traffic_cars(delta)

# ------------------------------------------------------------------
#  Выйти из машины / сесть в машину
# ------------------------------------------------------------------
func _spawn_player() -> void:
	player = PlayerCharacter.new()
	player.name = "Player"
	add_child(player)
	player.global_position = car.global_position
	player.set_active(false)

func _on_interact_pressed() -> void:
	if shop_panel != null and shop_panel.visible:
		_close_shop()
		return
	if service_panel != null and service_panel.visible:
		_close_service()
		return
	if gas_panel != null and gas_panel.visible:
		_close_gas()
		return
	if in_car:
		if car.broken:
			_tow_to_service()
		elif car.fuel <= 0:
			_tow_to_gas()
		else:
			_exit_car()
	elif _player_near_service():
		_open_service()
	elif _player_near_shop():
		_open_shop()
	elif car.broken:
		_tow_to_service()
	elif car.fuel <= 0:
		_tow_to_gas()
	elif _player_near_gas():
		_open_gas()
	elif _player_near_car():
		_enter_car()

func _exit_car() -> void:
	car.set_controlled(false)
	player.global_position = _find_exit_position()
	player.velocity = Vector3.ZERO
	player.cam_yaw = cam_yaw
	player.face_direction(-car.global_transform.basis.z)
	player.set_active(true)
	in_car = false
	mobile_controls.set_on_foot(true)
	_update_interact_ui()

func _enter_car() -> void:
	_close_shop()
	player.set_active(false)
	player.global_position = car.global_position   # ??????? ????? ?? ??????
	car.set_controlled(true)
	in_car = true
	mobile_controls.set_on_foot(false)
	_update_interact_ui()

func _player_near_car() -> bool:
	var d := player.global_position - car.global_position
	d.y = 0.0
	return d.length() <= INTERACT_DISTANCE

func _player_near_shop() -> bool:
	if player == null:
		return false
	var d := player.global_position - shop_pos
	d.y = 0.0
	return d.length() <= SHOP_DISTANCE

# --- Shop ---
func _build_shop() -> void:
	# Shop position: editable manually via ShopPoint marker in world.tscn
	var p := get_node_or_null("ShopPoint") as Node3D
	if p:
		shop_pos = p.global_position
	else:
		var base := car.global_position
		shop_pos = base + Vector3(10.0, 0.0, -8.0)

	# ???????? ????? ?????????
	_make_box(Vector3(shop_pos.x, 0.01, shop_pos.z), Vector3(10, 0.12, 8), Color(0.42, 0.42, 0.44), true)

	# ??? ??????? (?? ????????? ??????, ?????? ?????? + ????????? ????????)
	var shop_size := Vector3(6.0, 3.2, 4.0)
	var shop_base := Vector3(shop_pos.x, 0.0, shop_pos.z - 2.5)
	_make_building(shop_base, shop_size, Color(0.55, 0.45, 0.62))

	# ?????/???????
	_add_visual_box(Vector3(shop_pos.x, 2.6, shop_pos.z - 0.2), Vector3(4.8, 0.2, 1.8), _get_mat(Color(0.2, 0.55, 0.85), 0.6))
	var sign := Label3D.new()
	sign.text = "SHOP"
	sign.position = Vector3(shop_pos.x, 2.1, shop_pos.z + 0.75)
	sign.font_size = 48
	sign.modulate = Color(1.0, 0.95, 0.4)
	sign.outline_modulate = Color(0, 0, 0, 1)
	sign.outline_size = 8
	add_child(sign)

	# ?????? ? ?????
	var marker := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.7
	cm.bottom_radius = 0.7
	cm.height = 0.06
	marker.mesh = cm
	var mm := StandardMaterial3D.new()
	mm.albedo_color = Color(0.2, 0.8, 0.9, 0.35)
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.emission_enabled = true
	mm.emission = Color(0.2, 0.8, 0.9)
	mm.emission_energy_multiplier = 0.8
	marker.material_override = mm
	marker.position = Vector3(shop_pos.x, 0.06, shop_pos.z + 1.2)
	add_child(marker)

	_build_shop_ui()

func _build_shop_ui() -> void:
	shop_panel = PanelContainer.new()
	shop_panel.name = "ShopPanel"
	shop_panel.visible = false
	shop_panel.anchor_left = 0.5
	shop_panel.anchor_top = 0.5
	shop_panel.anchor_right = 0.5
	shop_panel.anchor_bottom = 0.5
	shop_panel.offset_left = -200
	shop_panel.offset_top = -190
	shop_panel.offset_right = 200
	shop_panel.offset_bottom = 190
	ui_layer.add_child(shop_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	shop_panel.add_child(vb)

	var title := Label.new()
	title.text = "SHOP"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	vb.add_child(title)

	shop_coins_label = Label.new()
	shop_coins_label.text = "Coins: %d" % coins
	shop_coins_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shop_coins_label.add_theme_font_size_override("font_size", 22)
	vb.add_child(shop_coins_label)

	shop_car_box = VBoxContainer.new()
	shop_car_box.name = "CarBox"
	shop_car_box.add_theme_constant_override("separation", 8)
	vb.add_child(shop_car_box)

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.pressed.connect(_close_shop)
	vb.add_child(close_btn)

	_refresh_shop_cars()

# --- магазин машин: список строк с кнопкой Купить / Заспавнить ---
func _refresh_shop_cars() -> void:
	if shop_car_box == null:
		return
	for c in shop_car_box.get_children():
		shop_car_box.remove_child(c)
		c.queue_free()

	for car_id in GameState.CAR_MODELS:
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		shop_car_box.add_child(row)

		var owned: bool = GameState.owns_car(car_id)
		var is_current: bool = GameState.current_car == car_id
		var price: int = int(GameState.CAR_PRICES.get(car_id, 0))

		var name_lbl := Label.new()
		name_lbl.text = "%s — %s" % [GameState.CAR_NAMES.get(car_id, car_id),
			("куплено" if owned else "%d coins" % price)]
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.add_theme_font_size_override("font_size", 20)
		row.add_child(name_lbl)

		var btn := Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(0, 38)
		if is_current:
			btn.text = "Активна"
			btn.disabled = true
		elif not owned:
			btn.text = "Купить"
			btn.pressed.connect(_on_buy_car.bind(car_id))
		else:
			btn.text = "Заспавнить"
			btn.pressed.connect(_on_spawn_car.bind(car_id))
		row.add_child(btn)

func _on_buy_car(car_id: String) -> void:
	var price: int = int(GameState.CAR_PRICES.get(car_id, 0))
	if coins < price:
		shop_coins_label.text = "Coins: %d (не хватает!)" % coins
		return
	coins -= price
	coin_label.text = "Coins: %d" % coins
	GameState.buy_car(car_id)
	_spawn_car_effect(car_id)
	_refresh_shop_cars()

func _on_spawn_car(car_id: String) -> void:
	GameState.set_current_car(car_id)
	if car != null:
		car.reload_car_model()
	_spawn_car_effect(car_id)
	_refresh_shop_cars()

# Визуальный отклик смены машины (звёздочки в чате не нужны — просто обновляем UI)
func _spawn_car_effect(car_id: String) -> void:
	shop_coins_label.text = "Coins: %d" % coins
	if hint_label != null:
		hint_label.text = "Машина: %s" % GameState.CAR_NAMES.get(car_id, car_id)

func _open_shop() -> void:
	if shop_panel == null:
		return
	shop_coins_label.text = "Coins: %d" % coins
	_refresh_shop_cars()
	shop_panel.visible = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_update_interact_ui()

func _close_shop() -> void:
	if shop_panel:
		shop_panel.visible = false
	_update_menu_mouse_mode()

func _build_main_menu_ui() -> void:
	menu_panel = PanelContainer.new()
	menu_panel.name = "MenuPanel"
	menu_panel.visible = false
	menu_panel.anchor_left = 0.5
	menu_panel.anchor_top = 0.5
	menu_panel.anchor_right = 0.5
	menu_panel.anchor_bottom = 0.5
	menu_panel.offset_left = -180
	menu_panel.offset_top = -130
	menu_panel.offset_right = 180
	menu_panel.offset_bottom = 130
	ui_layer.add_child(menu_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	menu_panel.add_child(vb)

	var title := Label.new()
	title.text = "Меню"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	vb.add_child(title)

	var skin_btn := Button.new()
	skin_btn.text = "Сменить скин"
	skin_btn.custom_minimum_size = Vector2(0, 42)
	skin_btn.pressed.connect(_open_skin_menu)
	vb.add_child(skin_btn)

	var close_btn := Button.new()
	close_btn.text = "Закрыть"
	close_btn.custom_minimum_size = Vector2(0, 38)
	close_btn.pressed.connect(_close_main_menu)
	vb.add_child(close_btn)

func _build_skin_menu_ui() -> void:
	skin_panel = PanelContainer.new()
	skin_panel.name = "SkinPanel"
	skin_panel.visible = false
	skin_panel.anchor_left = 0.5
	skin_panel.anchor_top = 0.5
	skin_panel.anchor_right = 0.5
	skin_panel.anchor_bottom = 0.5
	skin_panel.offset_left = -200
	skin_panel.offset_top = -150
	skin_panel.offset_right = 200
	skin_panel.offset_bottom = 150
	ui_layer.add_child(skin_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	skin_panel.add_child(vb)

	var title := Label.new()
	title.text = "Выбор скина"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	vb.add_child(title)

	skin_status_label = Label.new()
	skin_status_label.text = "Текущий: Светослав"
	skin_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	skin_status_label.add_theme_font_size_override("font_size", 18)
	vb.add_child(skin_status_label)

	var def_btn := Button.new()
	def_btn.text = "Светослав"
	def_btn.custom_minimum_size = Vector2(0, 42)
	def_btn.pressed.connect(func(): _select_skin("default"))
	vb.add_child(def_btn)

	var bogdan_btn := Button.new()
	bogdan_btn.text = "Богдан"
	bogdan_btn.custom_minimum_size = Vector2(0, 42)
	bogdan_btn.pressed.connect(func(): _select_skin("bogdan"))
	vb.add_child(bogdan_btn)

	var ya_btn := Button.new()
	ya_btn.text = "Я"
	ya_btn.custom_minimum_size = Vector2(0, 42)
	ya_btn.pressed.connect(func(): _select_skin("ya"))
	vb.add_child(ya_btn)

	var back_btn := Button.new()
	back_btn.text = "Назад"
	back_btn.custom_minimum_size = Vector2(0, 38)
	back_btn.pressed.connect(_back_from_skin_menu)
	vb.add_child(back_btn)

func _open_main_menu() -> void:
	_close_shop()
	if service_panel:
		service_panel.visible = false
	if gas_panel:
		gas_panel.visible = false
	if skin_panel:
		skin_panel.visible = false
	if menu_panel:
		menu_panel.visible = true
	_update_menu_mouse_mode()

func _close_main_menu() -> void:
	if menu_panel:
		menu_panel.visible = false
	_update_menu_mouse_mode()

func _open_skin_menu() -> void:
	if menu_panel:
		menu_panel.visible = false
	if skin_panel:
		_update_skin_status()
		skin_panel.visible = true
	_update_menu_mouse_mode()

func _back_from_skin_menu() -> void:
	if skin_panel:
		skin_panel.visible = false
	if menu_panel:
		menu_panel.visible = true
	_update_menu_mouse_mode()

func _select_skin(skin_name: String) -> void:
	if player and player.has_method("apply_skin"):
		player.apply_skin(skin_name)
	_update_skin_status()

func _update_skin_status() -> void:
	if skin_status_label == null or player == null:
		return
	var n := "Светослав"
	if player.has_method("get_skin_name"):
		var sn = player.get_skin_name()
		if sn == "bogdan":
			n = "Богдан"
		elif sn == "ya":
			n = "Я"
	skin_status_label.text = "Текущий: " + n

func _close_all_menus() -> void:
	_close_shop()
	if service_panel:
		service_panel.visible = false
	if gas_panel:
		gas_panel.visible = false
	if menu_panel:
		menu_panel.visible = false
	if skin_panel:
		skin_panel.visible = false
	if admin_panel:
		admin_panel.visible = false
	_update_menu_mouse_mode()

func _update_menu_mouse_mode() -> void:
	var any_open := (shop_panel and shop_panel.visible) or (service_panel and service_panel.visible) or (gas_panel and gas_panel.visible) or (menu_panel and menu_panel.visible) or (skin_panel and skin_panel.visible) or (admin_panel and admin_panel.visible)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if any_open else Input.MOUSE_MODE_CAPTURED
	_update_interact_ui()

func _toggle_first_person() -> void:
	first_person = not first_person
	if fp_button != null:
		fp_button.text = "Вид: 1-е лицо" if first_person else "Вид: 3-е лицо"
	_update_interact_ui()

func _on_car_body_entered(body: Node) -> void:
	if car_hit_cooldown > 0.0:
		return
	var is_traffic := false
	if body is Node and body.is_in_group("traffic"):
		is_traffic = true
	# also check parent (safety)
	if not is_traffic and body != null and body.get_parent() != null and body.get_parent().is_in_group("traffic"):
		is_traffic = true
	if not is_traffic:
		return

	car_hit_cooldown = 1.0
	_spawn_explosion(car.global_position + Vector3(0, 0.8, 0))

	# push car away
	var body_pos := car.global_position + car.global_transform.basis.z
	if body is Node3D:
		body_pos = (body as Node3D).global_position
	var away := car.global_position - body_pos
	away.y = 0.0
	if away.length() < 0.1:
		away = -car.global_transform.basis.z
	away = away.normalized()
	car.apply_impulse(away * 120.0 + Vector3.UP * 35.0)

	# damage
	car.apply_damage(5)
	_update_hp_label()
	_update_interact_ui()

func _spawn_explosion(pos: Vector3) -> void:
	# Simple explosion effect (no external assets)
	var root := Node3D.new()
	root.position = pos
	add_child(root)

	for i in range(10):
		var p := MeshInstance3D.new()
		var s := SphereMesh.new()
		var size := randf_range(0.25, 0.7)
		s.radius = size * 0.5
		s.height = size
		p.mesh = s
		var m := StandardMaterial3D.new()
		var colors: Array[Color] = [Color(1.0, 0.6, 0.1), Color(1.0, 0.3, 0.1), Color(1.0, 0.9, 0.2), Color(0.4, 0.4, 0.4)]
		var c: Color = colors[i % 4]
		m.albedo_color = c
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 2.0
		p.material_override = m
		p.position = Vector3(randf_range(-0.8,0.8), randf_range(0.0,1.2), randf_range(-0.8,0.8))
		root.add_child(p)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.2)
	light.light_energy = 2.5
	light.omni_range = 8.0
	root.add_child(light)

	var t := get_tree().create_timer(0.6)
	t.timeout.connect(func():
		if is_instance_valid(root):
			root.queue_free()
	)

func _build_service() -> void:
	# Service position: editable manually via ServicePoint marker in world.tscn
	var p := get_node_or_null("ServicePoint") as Node3D
	if p:
		service_pos = p.global_position
	else:
		var base := car.global_position
		service_pos = base + Vector3(-12.0, 0.0, -8.0)

	_make_box(Vector3(service_pos.x, 0.01, service_pos.z), Vector3(12, 0.12, 9), Color(0.35, 0.36, 0.38), true)
	var svc_size := Vector3(7.0, 3.5, 5.0)
	_make_building(Vector3(service_pos.x, 0.0, service_pos.z - 2.5), svc_size, Color(0.45, 0.52, 0.6))

	_add_visual_box(Vector3(service_pos.x, 2.8, service_pos.z - 0.2), Vector3(5.2, 0.2, 2.0), _get_mat(Color(0.9, 0.35, 0.2), 0.6))
	var sign := Label3D.new()
	sign.text = "AUTO SERVICE"
	sign.position = Vector3(service_pos.x, 2.2, service_pos.z + 0.85)
	sign.font_size = 40
	sign.modulate = Color(1.0, 0.9, 0.3)
	sign.outline_modulate = Color(0, 0, 0, 1)
	sign.outline_size = 8
	add_child(sign)

	var marker := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.9
	cm.bottom_radius = 0.9
	cm.height = 0.06
	marker.mesh = cm
	var mm := StandardMaterial3D.new()
	mm.albedo_color = Color(1.0, 0.5, 0.2, 0.35)
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.emission_enabled = true
	mm.emission = Color(1.0, 0.45, 0.15)
	mm.emission_energy_multiplier = 0.8
	marker.material_override = mm
	marker.position = Vector3(service_pos.x, 0.06, service_pos.z + 1.5)
	add_child(marker)

	_build_service_ui()

func _build_service_ui() -> void:
	service_panel = PanelContainer.new()
	service_panel.name = "ServicePanel"
	service_panel.visible = false
	service_panel.anchor_left = 0.5
	service_panel.anchor_top = 0.5
	service_panel.anchor_right = 0.5
	service_panel.anchor_bottom = 0.5
	service_panel.offset_left = -210
	service_panel.offset_top = -140
	service_panel.offset_right = 210
	service_panel.offset_bottom = 140
	ui_layer.add_child(service_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	service_panel.add_child(vb)

	var title := Label.new()
	title.text = "AUTO SERVICE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	vb.add_child(title)

	service_label = Label.new()
	service_label.text = ""
	service_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	service_label.add_theme_font_size_override("font_size", 18)
	vb.add_child(service_label)

	var repair1 := Button.new()
	repair1.text = "Repair +1 HP (5 coins)"
	repair1.focus_mode = Control.FOCUS_NONE
	repair1.pressed.connect(func(): _repair_car(1))
	vb.add_child(repair1)

	var repair5 := Button.new()
	repair5.text = "Repair +5 HP (25 coins)"
	repair5.focus_mode = Control.FOCUS_NONE
	repair5.pressed.connect(func(): _repair_car(5))
	vb.add_child(repair5)

	var repair_full := Button.new()
	repair_full.text = "Repair FULL"
	repair_full.focus_mode = Control.FOCUS_NONE
	repair_full.pressed.connect(func(): _repair_car(car.MAX_HP))
	vb.add_child(repair_full)

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.pressed.connect(_close_service)
	vb.add_child(close_btn)

func _open_service() -> void:
	if service_panel == null:
		return
	_refresh_service_ui()
	service_panel.visible = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_update_interact_ui()

func _close_service() -> void:
	if service_panel:
		service_panel.visible = false
	_update_interact_ui()

func _refresh_service_ui() -> void:
	if service_label:
		service_label.text = "Car HP: %d/%d | Coins: %d\n1 HP = 5 coins" % [car.hp, car.MAX_HP, coins]

func _repair_car(hp_amount: int) -> void:
	if car == null:
		return
	var need: int = int(clamp(hp_amount, 0, car.MAX_HP - car.hp))
	if need <= 0:
		_refresh_service_ui()
		return
	var cost := need * 5
	if coins < cost:
		# repair as much as affordable
		need = int(floor(float(coins) / 5.0))
		cost = need * 5
		if need <= 0:
			_refresh_service_ui()
			return
	coins -= cost
	car.repair_hp(need)
	coin_label.text = "Coins: %d" % coins
	_refresh_service_ui()
	_update_hp_label()

func _teleport_car(pos: Vector3, rot: Vector3) -> void:
	# Телепорт машины: ставим трансформ через узел И напрямую в физсервер (Jolt),
	# затем ещё несколько кадров подтверждаем — если физика откатит позицию, возвращаем.
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	_car_teleport_target = Transform3D(Basis.from_euler(rot), pos)
	car.global_transform = _car_teleport_target
	PhysicsServer3D.body_set_state(car.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, _car_teleport_target)
	car.reset_fuel_tracking()
	_car_teleport_frames = 5

func _reassert_car_teleport() -> void:
	# Вызывается каждый кадр: если физика откатила телепорт — применяем повторно
	if _car_teleport_frames <= 0:
		return
	_car_teleport_frames -= 1
	if car == null:
		return
	if car.global_position.distance_to(_car_teleport_target.origin) > 0.5:
		car.linear_velocity = Vector3.ZERO
		car.angular_velocity = Vector3.ZERO
		car.global_transform = _car_teleport_target
		PhysicsServer3D.body_set_state(car.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, _car_teleport_target)

func _tow_to_service() -> void:
	# Teleport broken car to service and let player repair
	_teleport_car(service_pos + Vector3(0, 0.5, 3.5), Vector3.ZERO)
	if in_car:
		_exit_car()
	else:
		# place player near service too
		player.global_position = service_pos + Vector3(0, 0.15, 5.0)
	_open_service()
	_update_interact_ui()

# ------------------------------------------------------------------
#  Заправка (центр карты)
# ------------------------------------------------------------------
func _build_gas_station() -> void:
	# Заправка стоит в центре карты (Plaza_Center).
	# Позицию можно задать маркером GasPoint в world.tscn, иначе — (0,0,0)
	var p := get_node_or_null("GasPoint") as Node3D
	if p:
		gas_pos = p.global_position
	else:
		gas_pos = Vector3.ZERO

	# Бетонный островок (с коллизией, бортик как у настоящей АЗС)
	_make_box(Vector3(gas_pos.x, 0.08, gas_pos.z), Vector3(4.4, 0.2, 4.4), Color(0.78, 0.78, 0.8), true)

	# Две топливные колонки (с коллизией)
	for px in [-1.05, 1.05]:
		_make_box(Vector3(gas_pos.x + float(px), 1.08, gas_pos.z), Vector3(0.8, 1.8, 0.9), Color(0.85, 0.22, 0.18), true)

	# Светящиеся экраны на колонках
	var screen_mat := StandardMaterial3D.new()
	screen_mat.albedo_color = Color(0.1, 0.9, 0.5)
	screen_mat.emission_enabled = true
	screen_mat.emission = Color(0.1, 0.9, 0.5)
	screen_mat.emission_energy_multiplier = 1.6
	for px in [-1.05, 1.05]:
		_add_visual_box(Vector3(gas_pos.x + float(px), 1.4, gas_pos.z + 0.47), Vector3(0.5, 0.45, 0.05), screen_mat)

	# Опоры и крыша навеса (с коллизией — чтобы камера не проходила сквозь)
	for sx in [-1.9, 1.9]:
		for sz in [-1.9, 1.9]:
			_make_box(Vector3(gas_pos.x + float(sx), 1.83, gas_pos.z + float(sz)), Vector3(0.16, 3.3, 0.16), Color(0.85, 0.85, 0.88), true)
	_make_box(Vector3(gas_pos.x, 3.5, gas_pos.z), Vector3(4.8, 0.25, 4.8), Color(0.2, 0.68, 0.35), true)

	# Вывеска
	var sign := Label3D.new()
	sign.text = "FUEL"
	sign.position = Vector3(gas_pos.x, 4.15, gas_pos.z + 2.5)
	sign.font_size = 52
	sign.modulate = Color(0.4, 1.0, 0.55)
	sign.outline_modulate = Color(0, 0, 0, 1)
	sign.outline_size = 8
	add_child(sign)

	# Зелёный маркер-круг (как у магазина и сервиса)
	var marker := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 2.0
	cm.bottom_radius = 2.0
	cm.height = 0.06
	marker.mesh = cm
	var mm := StandardMaterial3D.new()
	mm.albedo_color = Color(0.25, 0.9, 0.4, 0.45)
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.emission_enabled = true
	mm.emission = Color(0.25, 0.9, 0.4)
	mm.emission_energy_multiplier = 1.2
	marker.material_override = mm
	marker.position = Vector3(gas_pos.x, 0.24, gas_pos.z)
	add_child(marker)

	_build_gas_ui()

func _build_gas_ui() -> void:
	gas_panel = PanelContainer.new()
	gas_panel.name = "GasPanel"
	gas_panel.visible = false
	gas_panel.anchor_left = 0.5
	gas_panel.anchor_top = 0.5
	gas_panel.anchor_right = 0.5
	gas_panel.anchor_bottom = 0.5
	gas_panel.offset_left = -220
	gas_panel.offset_top = -165
	gas_panel.offset_right = 220
	gas_panel.offset_bottom = 165
	ui_layer.add_child(gas_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	gas_panel.add_child(vb)

	var title := Label.new()
	title.text = "GAS STATION"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	vb.add_child(title)

	gas_label = Label.new()
	gas_label.text = ""
	gas_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gas_label.add_theme_font_size_override("font_size", 18)
	vb.add_child(gas_label)

	var ref1 := Button.new()
	ref1.text = "Refuel +1 (%d coins)" % FUEL_PRICE
	ref1.focus_mode = Control.FOCUS_NONE
	ref1.pressed.connect(func(): _refuel_car(1))
	vb.add_child(ref1)

	var ref5 := Button.new()
	ref5.text = "Refuel +5 (%d coins)" % (5 * FUEL_PRICE)
	ref5.focus_mode = Control.FOCUS_NONE
	ref5.pressed.connect(func(): _refuel_car(5))
	vb.add_child(ref5)

	var ref_full := Button.new()
	ref_full.text = "Refuel FULL (%d coins)" % (car.MAX_FUEL * FUEL_PRICE)
	ref_full.focus_mode = Control.FOCUS_NONE
	ref_full.pressed.connect(func(): _refuel_car(car.MAX_FUEL))
	vb.add_child(ref_full)

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.pressed.connect(_close_gas)
	vb.add_child(close_btn)

func _open_gas() -> void:
	if gas_panel == null:
		return
	_refresh_gas_ui()
	gas_panel.visible = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_update_interact_ui()

func _close_gas() -> void:
	if gas_panel:
		gas_panel.visible = false
	_update_menu_mouse_mode()

func _refresh_gas_ui() -> void:
	if gas_label and car:
		gas_label.text = "Fuel: %d/%d | Coins: %d\n1 fuel = 2 coins" % [car.fuel, car.MAX_FUEL, coins]

func _refuel_car(fuel_amount: int) -> void:
	if car == null:
		return
	var need: int = int(clamp(fuel_amount, 0, car.MAX_FUEL - car.fuel))
	if need <= 0:
		_refresh_gas_ui()
		return
	var cost := need * FUEL_PRICE
	if coins < cost:
		# заправляемся ровно столько, на сколько хватает монет
		need = int(floor(float(coins) / float(FUEL_PRICE)))
		cost = need * FUEL_PRICE
		if need <= 0:
			_refresh_gas_ui()
			return
	coins -= cost
	car.refuel(need)
	coin_label.text = "Coins: %d" % coins
	if shop_coins_label and shop_panel and shop_panel.visible:
		shop_coins_label.text = "Coins: %d" % coins
	_refresh_gas_ui()
	_update_fuel_label()

func _tow_to_gas() -> void:
	# Пустой бак: эвакуация к заправке (по аналогии с ремонтом при 0 HP)
	_teleport_car(gas_pos + Vector3(0, 0.5, 6.5), Vector3(0, -PI / 2.0, 0))  # боком между полосами — не мешает трафику
	if in_car:
		_exit_car()
	else:
		# place player near gas too
		player.global_position = gas_pos + Vector3(0, 0.15, 9.2)
	_open_gas()
	_update_interact_ui()

func _find_exit_position() -> Vector3:
	var b := car.global_transform.basis
	var right := Vector3(b.x.x, 0.0, b.x.z).normalized()
	var back := Vector3(b.z.x, 0.0, b.z.z).normalized()
	var dirs: Array[Vector3] = [right, -right, back, -back]
	var space := get_world_3d().direct_space_state
	var sphere := SphereShape3D.new()
	sphere.radius = 0.45
	for d in dirs:
		var p: Vector3 = car.global_position + d * 2.7
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = sphere
		q.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, 1.0, p.z))
		q.exclude = [car.get_rid()]
		if space.intersect_shape(q, 1).is_empty():
			return Vector3(p.x, 0.15, p.z)
	var fallback: Vector3 = car.global_position + right * 2.7
	return Vector3(fallback.x, 0.15, fallback.z)

func _build_hud() -> void:
	coin_label = Label.new()
	coin_label.text = "Coins: 0"
	coin_label.position = Vector2(20, 52)
	coin_label.add_theme_font_size_override("font_size", 26)
	coin_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25))
	coin_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	coin_label.add_theme_constant_override("outline_size", 6)
	ui_layer.add_child(coin_label)

	hp_label = Label.new()
	hp_label.text = "Car HP: 20/20"
	hp_label.position = Vector2(20, 84)
	hp_label.add_theme_font_size_override("font_size", 22)
	hp_label.add_theme_color_override("font_color", Color(0.4, 1.0, 0.5))
	hp_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	hp_label.add_theme_constant_override("outline_size", 5)
	ui_layer.add_child(hp_label)

	fuel_label = Label.new()
	fuel_label.text = "Fuel: 20/20"
	fuel_label.position = Vector2(20, 116)
	fuel_label.add_theme_font_size_override("font_size", 22)
	fuel_label.add_theme_color_override("font_color", Color(0.4, 0.85, 1.0))
	fuel_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	fuel_label.add_theme_constant_override("outline_size", 5)
	ui_layer.add_child(fuel_label)

	hint_label = Label.new()
	hint_label.text = "WASD - move  |  Space - jump  |  Shift - run  |  E - interact  |  V - вид от 1-го лица  |  Mouse - camera"
	hint_label.position = Vector2(20, 150)
	hint_label.add_theme_font_size_override("font_size", 15)
	hint_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	hint_label.add_theme_constant_override("outline_size", 4)
	ui_layer.add_child(hint_label)

	interact_button = Button.new()
	interact_button.name = "InteractButton"
	interact_button.text = "Enter/Exit (E)"
	interact_button.focus_mode = Control.FOCUS_NONE
	interact_button.add_theme_font_size_override("font_size", 22)
	interact_button.anchor_left = 1.0
	interact_button.anchor_top = 1.0
	interact_button.anchor_right = 1.0
	interact_button.anchor_bottom = 1.0
	interact_button.offset_left = -300.0
	interact_button.offset_top = -330.0
	interact_button.offset_right = -40.0
	interact_button.offset_bottom = -245.0
	interact_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	interact_button.grow_vertical = Control.GROW_DIRECTION_BEGIN
	interact_button.pressed.connect(_on_interact_pressed)
	ui_layer.add_child(interact_button)

	menu_button = Button.new()
	menu_button.name = "MenuButton"
	menu_button.text = "Меню"
	menu_button.focus_mode = Control.FOCUS_NONE
	menu_button.add_theme_font_size_override("font_size", 20)
	menu_button.anchor_left = 1.0
	menu_button.anchor_top = 0.0
	menu_button.anchor_right = 1.0
	menu_button.anchor_bottom = 0.0
	menu_button.offset_left = -140.0
	menu_button.offset_top = 16.0
	menu_button.offset_right = -20.0
	menu_button.offset_bottom = 56.0
	menu_button.pressed.connect(_open_main_menu)
	ui_layer.add_child(menu_button)

	# --- админ-кнопка на экране ---
	admin_button = Button.new()
	admin_button.name = "AdminButton"
	admin_button.text = "Админ"
	admin_button.focus_mode = Control.FOCUS_NONE
	admin_button.add_theme_font_size_override("font_size", 20)
	admin_button.anchor_left = 1.0
	admin_button.anchor_top = 0.0
	admin_button.anchor_right = 1.0
	admin_button.anchor_bottom = 0.0
	admin_button.offset_left = -140.0
	admin_button.offset_top = 64.0
	admin_button.offset_right = -20.0
	admin_button.offset_bottom = 104.0
	admin_button.pressed.connect(_toggle_admin_menu)
	ui_layer.add_child(admin_button)

	# --- кнопка вида от первого лица ---
	fp_button = Button.new()
	fp_button.name = "FPButton"
	fp_button.text = "Вид: 3-е лицо"
	fp_button.focus_mode = Control.FOCUS_NONE
	fp_button.add_theme_font_size_override("font_size", 16)
	fp_button.anchor_left = 1.0
	fp_button.anchor_top = 0.0
	fp_button.anchor_right = 1.0
	fp_button.anchor_bottom = 0.0
	fp_button.offset_left = -140.0
	fp_button.offset_top = 112.0
	fp_button.offset_right = -20.0
	fp_button.offset_bottom = 146.0
	fp_button.pressed.connect(_toggle_first_person)
	ui_layer.add_child(fp_button)

	_build_admin_menu_ui()
	_build_main_menu_ui()
	_build_skin_menu_ui()

# --- админ-меню: бесплатное начисление монет ---
func _build_admin_menu_ui() -> void:
	admin_panel = PanelContainer.new()
	admin_panel.name = "AdminPanel"
	admin_panel.visible = false
	admin_panel.anchor_left = 0.5
	admin_panel.anchor_top = 0.5
	admin_panel.anchor_right = 0.5
	admin_panel.anchor_bottom = 0.5
	admin_panel.offset_left = -150
	admin_panel.offset_top = -140
	admin_panel.offset_right = 150
	admin_panel.offset_bottom = 140
	ui_layer.add_child(admin_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	admin_panel.add_child(vb)

	var title := Label.new()
	title.text = "Админ-меню"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	vb.add_child(title)

	var amounts := [50, 500, 1000, 10000]
	for amount in amounts:
		var btn := Button.new()
		btn.text = "+%d монет" % int(amount)
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(0, 40)
		btn.pressed.connect(_admin_add_coins.bind(int(amount)))
		vb.add_child(btn)

	var close_btn := Button.new()
	close_btn.text = "Закрыть"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.custom_minimum_size = Vector2(0, 38)
	close_btn.pressed.connect(_toggle_admin_menu)
	vb.add_child(close_btn)

func _toggle_admin_menu() -> void:
	if admin_panel == null:
		return
	var opening := not admin_panel.visible
	# закрываем остальные панели, чтобы не наложились
	_close_shop()
	_close_main_menu()
	if skin_panel != null:
		skin_panel.visible = false
	admin_panel.visible = opening
	_update_menu_mouse_mode()

func _admin_add_coins(amount: int) -> void:
	coins += amount
	coin_label.text = "Coins: %d" % coins
	if shop_coins_label != null:
		shop_coins_label.text = "Coins: %d" % coins

func _update_interact_ui() -> void:
	if interact_button == null or player == null:
		return
	if in_car:
		interact_button.visible = true
		if car.broken:
			interact_button.text = "Tow to service (E)"
		elif car.fuel <= 0:
			interact_button.text = "Tow to gas (E)"
		else:
			interact_button.text = "Exit car (E)"
	elif _player_near_service():
		interact_button.visible = true
		interact_button.text = "Repair car (E)"
	elif _player_near_shop():
		interact_button.visible = true
		interact_button.text = "Open shop (E)"
	elif car.broken:
		interact_button.visible = true
		interact_button.text = "Tow to service (E)"
	elif car.fuel <= 0:
		interact_button.visible = true
		interact_button.text = "Tow to gas (E)"
	elif _player_near_gas():
		interact_button.visible = true
		interact_button.text = "Refuel car (E)"
	elif _player_near_car():
		interact_button.visible = true
		interact_button.text = "Enter car (E)"
	else:
		interact_button.visible = false
	_update_hp_label()
	_update_fuel_label()

func _update_hp_label() -> void:
	if hp_label == null or car == null:
		return
	hp_label.text = "Car HP: %d/%d" % [car.hp, car.MAX_HP]
	if car.hp <= 0:
		hp_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
	elif car.hp <= 6:
		hp_label.add_theme_color_override("font_color", Color(1.0, 0.8, 0.2))
	else:
		hp_label.add_theme_color_override("font_color", Color(0.4, 1.0, 0.5))

func _update_fuel_label() -> void:
	if fuel_label == null or car == null:
		return
	fuel_label.text = "Fuel: %d/%d" % [car.fuel, car.MAX_FUEL]
	if car.fuel <= 0:
		fuel_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
	elif car.fuel <= 5:
		fuel_label.add_theme_color_override("font_color", Color(1.0, 0.8, 0.2))
	else:
		fuel_label.add_theme_color_override("font_color", Color(0.4, 0.85, 1.0))

func _player_near_service() -> bool:
	if player == null:
		return false
	var d := player.global_position - service_pos
	d.y = 0.0
	return d.length() <= SERVICE_DISTANCE

func _player_near_gas() -> bool:
	if player == null:
		return false
	var d := player.global_position - gas_pos
	d.y = 0.0
	return d.length() <= GAS_DISTANCE

# ------------------------------------------------------------------
#  Coins
# ------------------------------------------------------------------
func _spawn_coins() -> void:
	coins_root = Node3D.new()
	coins_root.name = "Coins"
	add_child(coins_root)

	var y := 1.1
	# Ряды монет: [старт, направление, количество]
	var rows := [
		[Vector3(4, y, 28), Vector3(0, 0, 1), 4],
		[Vector3(-4, y, -28), Vector3(0, 0, -1), 4],
		[Vector3(28, y, -4), Vector3(1, 0, 0), 4],
		[Vector3(-28, y, 4), Vector3(-1, 0, 0), 4],
		[Vector3(70, y, -22), Vector3(0, 0, 1), 3],
		[Vector3(-70, y, 22), Vector3(0, 0, -1), 3],
	]
	for row in rows:
		for i in range(int(row[2])):
			_add_coin(row[0] + row[1] * float(i) * 4.0)

	var singles := [
		Vector3(6, y, 6), Vector3(-6, y, 6), Vector3(6, y, -6), Vector3(-6, y, -6),
		Vector3(70, y, 0), Vector3(-70, y, 0), Vector3(0, y, 70), Vector3(0, y, -70),
	]
	for p in singles:
		_add_coin(p)

func _add_coin(p: Vector3) -> void:
	for b in building_rects:
		if b.grow(0.6).has_point(Vector2(p.x, p.z)):
			return
	var coin := CoinPickup.new()
	coin.value = COIN_VALUE
	coin.position = p
	coin.collected.connect(_on_coin_collected)
	coins_root.add_child(coin)

func _on_coin_collected(value: int) -> void:
	coins += value
	coin_label.text = "Coins: %d" % coins
	if shop_coins_label and shop_panel and shop_panel.visible:
		shop_coins_label.text = "Coins: %d" % coins

# ------------------------------------------------------------------
#  Небо, свет, атмосфера, земля
# ------------------------------------------------------------------
func _setup_environment() -> void:
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we != null and we.environment != null:
		var env: Environment = we.environment
		if env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
			var sm := env.sky.sky_material as ProceduralSkyMaterial
			sm.sky_top_color = Color(0.20, 0.42, 0.80)
			sm.sky_horizon_color = Color(0.72, 0.84, 0.95)
			sm.sky_curve = 0.2
			sm.ground_horizon_color = Color(0.62, 0.70, 0.72)
			sm.ground_bottom_color = Color(0.25, 0.30, 0.30)
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_energy = 0.9
		env.glow_enabled = false
		env.fog_enabled = false
		env.adjustment_enabled = false

	var sun := get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	if sun != null:
		sun.light_color = Color(1.0, 0.95, 0.84)
		sun.light_energy = 1.2
		sun.shadow_enabled = true
		sun.directional_shadow_max_distance = 60.0
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	var fill := get_node_or_null("FillLight") as DirectionalLight3D
	if fill != null:
		fill.light_color = Color(0.75, 0.85, 1.0)
		fill.light_energy = 0.25
		fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY

func _editor_rebuild() -> void:
	# Show real city in editor (generated), keep scene points visible for manual moving
	var keep := {
		"WorldEnvironment": true, "DirectionalLight3D": true, "FillLight": true,
		"Ground": true, "Car": true, "Camera3D": true, "UI": true, "MobileControls": true,
		"ShopPoint": true, "ServicePoint": true, "CityPoints": true
	}
	for c in get_children():
		if not keep.has(String(c.name)):
			c.free()
	_clear_city_runtime_state()
	rng.seed = 12345
	_setup_environment()
	_setup_ground()
	_build_city()
	_build_shop()
	_build_service()
	_build_gas_station()

func _clear_city_runtime_state() -> void:
	road_rects.clear()
	building_rects.clear()
	_mat_cache.clear()
	_marking_xf.clear()
	_marking_col.clear()
	_trunk_xf.clear()
	_trunk_col.clear()
	_ball_xf.clear()
	_ball_col.clear()
	_cone_xf.clear()
	_cone_col.clear()
	_tree_points.clear()

func _hide_editor_markers() -> void:
	var names := ["ShopPoint", "ServicePoint"]
	for nm in names:
		var n := get_node_or_null(nm) as Node3D
		if n:
			n.visible = false
	var cp := get_node_or_null("CityPoints")
	if cp:
		for c in cp.get_children():
			if c is Node3D:
				(c as Node3D).visible = false

func _apply_mobile_perf() -> void:
	if OS.get_name() == "Android" or OS.get_name() == "iOS":
		var vp := get_viewport()
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = 0.75
		var sun := get_node_or_null("DirectionalLight3D") as DirectionalLight3D
		if sun:
			sun.shadow_enabled = false

func _setup_ground() -> void:
	var mi := get_node_or_null("Ground/MeshInstance3D") as MeshInstance3D
	if mi == null:
		return
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.012
	noise.fractal_octaves = 3
	var grad := Gradient.new()
	grad.set_color(0, Color(0.62, 0.70, 0.58))
	grad.set_color(1, Color(1.0, 1.0, 1.0))
	var tex := NoiseTexture2D.new()
	tex.noise = noise
	tex.seamless = true
	tex.width = 512
	tex.height = 512
	tex.color_ramp = grad

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.36, 0.58, 0.30)
	mat.albedo_texture = tex
	mat.roughness = 1.0
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE * 0.05
	mi.material_override = mat

# ------------------------------------------------------------------
#  Город
# ------------------------------------------------------------------
func _city_pos(marker_name: String, fallback: Vector3) -> Vector3:
	var n := get_node_or_null("CityPoints/" + marker_name) as Node3D
	if n:
		return n.global_position
	return fallback

func _build_city() -> void:
	# Roads (positions editable via CityPoints markers)
	var road_defs: Array[Dictionary] = [
		{"name":"Road_Main_NS","pos":Vector3(0,0.02,0),"size":Vector3(18,0.2,260)},
		{"name":"Road_Main_EW","pos":Vector3(0,0.02,0),"size":Vector3(260,0.2,18)},
		{"name":"Road_West_NS","pos":Vector3(-70,0.02,0),"size":Vector3(14,0.2,220)},
		{"name":"Road_East_NS","pos":Vector3(70,0.02,0),"size":Vector3(14,0.2,220)},
		{"name":"Road_North_EW","pos":Vector3(0,0.02,-70),"size":Vector3(220,0.2,14)},
		{"name":"Road_South_EW","pos":Vector3(0,0.02,70),"size":Vector3(220,0.2,14)},
		{"name":"Road_Fork1","pos":Vector3(-35,0.02,35),"size":Vector3(14,0.2,90)},
		{"name":"Road_Fork2","pos":Vector3(35,0.02,-35),"size":Vector3(14,0.2,90)},
		{"name":"Road_Fork3","pos":Vector3(-35,0.02,-35),"size":Vector3(90,0.2,14)},
		{"name":"Road_Fork4","pos":Vector3(35,0.02,35),"size":Vector3(90,0.2,14)},
		{"name":"Road_Fork5","pos":Vector3(-105,0.02,35),"size":Vector3(70,0.2,12)},
		{"name":"Road_Fork6","pos":Vector3(105,0.02,-35),"size":Vector3(70,0.2,12)},
		{"name":"Road_Fork7","pos":Vector3(-35,0.02,105),"size":Vector3(12,0.2,70)},
		{"name":"Road_Fork8","pos":Vector3(35,0.02,-105),"size":Vector3(12,0.2,70)},
	]
	for r in road_defs:
		var rname := String(r["name"])
		var rpos: Vector3 = r["pos"]
		var rsize: Vector3 = r["size"]
		_make_road(_city_pos(rname, rpos), rsize)

	# Plazas
	var plaza := Color(0.38, 0.38, 0.40)
	var plaza_defs: Array[Dictionary] = [
		{"name":"Plaza_Center","pos":Vector3(0,0.004,0),"size":Vector3(24,0.12,24)},
		{"name":"Plaza_West","pos":Vector3(-70,0.004,0),"size":Vector3(20,0.12,20)},
		{"name":"Plaza_East","pos":Vector3(70,0.004,0),"size":Vector3(20,0.12,20)},
		{"name":"Plaza_North","pos":Vector3(0,0.004,-70),"size":Vector3(20,0.12,20)},
		{"name":"Plaza_South","pos":Vector3(0,0.004,70),"size":Vector3(20,0.12,20)},
	]
	for pd in plaza_defs:
		var pname := String(pd["name"])
		var ppos: Vector3 = pd["pos"]
		var psize: Vector3 = pd["size"]
		_make_box(_city_pos(pname, ppos), psize, plaza, true)

	# Building blocks (move block marker to move whole block)
	var block_defs: Array[Dictionary] = [
		{"name":"Block_1","pos":Vector3(-35,0,-35),"x":3,"z":2,"s":18.0},
		{"name":"Block_2","pos":Vector3(35,0,-35),"x":3,"z":2,"s":18.0},
		{"name":"Block_3","pos":Vector3(-35,0,35),"x":3,"z":2,"s":18.0},
		{"name":"Block_4","pos":Vector3(35,0,35),"x":3,"z":2,"s":18.0},
		{"name":"Block_5","pos":Vector3(-105,0,-70),"x":2,"z":2,"s":18.0},
		{"name":"Block_6","pos":Vector3(105,0,-70),"x":2,"z":2,"s":18.0},
		{"name":"Block_7","pos":Vector3(-105,0,70),"x":2,"z":2,"s":18.0},
		{"name":"Block_8","pos":Vector3(105,0,70),"x":2,"z":2,"s":18.0},
		{"name":"Block_9","pos":Vector3(-105,0,0),"x":2,"z":1,"s":16.0},
		{"name":"Block_10","pos":Vector3(105,0,0),"x":2,"z":1,"s":16.0},
		{"name":"Block_11","pos":Vector3(0,0,-105),"x":1,"z":2,"s":16.0},
		{"name":"Block_12","pos":Vector3(0,0,105),"x":1,"z":2,"s":16.0},
	]
	for b in block_defs:
		var bname := String(b["name"])
		var bpos: Vector3 = b["pos"]
		_place_building_block(_city_pos(bname, bpos), int(b["x"]), int(b["z"]), float(b["s"]))

	# Landmark buildings
	var lm_defs: Array[Dictionary] = [
		{"name":"Landmark_1","pos":Vector3(-18,0,-18),"size":Vector3(10,18,10),"color":Color(0.35,0.42,0.6)},
		{"name":"Landmark_2","pos":Vector3(18,0,-18),"size":Vector3(12,10,12),"color":Color(0.55,0.4,0.35)},
		{"name":"Landmark_3","pos":Vector3(-18,0,18),"size":Vector3(11,14,11),"color":Color(0.4,0.55,0.45)},
		{"name":"Landmark_4","pos":Vector3(18,0,18),"size":Vector3(9,22,9),"color":Color(0.5,0.5,0.6)},
	]
	for lm in lm_defs:
		var lname := String(lm["name"])
		var lpos: Vector3 = lm["pos"]
		var lsize: Vector3 = lm["size"]
		var lcolor: Color = lm["color"]
		_make_building(_city_pos(lname, lpos), lsize, lcolor)

	# Lamps (simple)
	var lamp_defs: Array[Dictionary] = [
		{"name":"Lamp_1","pos":Vector3(-10,0,-20)},
		{"name":"Lamp_2","pos":Vector3(10,0,20)},
		{"name":"Lamp_3","pos":Vector3(-60,0,-10)},
		{"name":"Lamp_4","pos":Vector3(60,0,10)},
		{"name":"Lamp_5","pos":Vector3(-10,0,-60)},
		{"name":"Lamp_6","pos":Vector3(10,0,60)},
	]
	for ld in lamp_defs:
		var lname2 := String(ld["name"])
		var lpos2: Vector3 = ld["pos"]
		_make_lamp(_city_pos(lname2, lpos2))

	_add_road_markings()
	_add_traffic_lights()

	# Props
	_build_sidewalks()
	_build_street_props()
	_scatter_trees()
	_finalize_vegetation()

func _place_building_block(center: Vector3, count_x: int, count_z: int, spacing: float) -> void:
	var start_x = center.x - (count_x - 1) * spacing * 0.5
	var start_z = center.z - (count_z - 1) * spacing * 0.5
	for ix in range(count_x):
		for iz in range(count_z):
			var pos = Vector3(start_x + ix * spacing, 0, start_z + iz * spacing)
			# Skip if too close to main roads
			if abs(pos.x) < 12 or abs(pos.z) < 12:
				continue
			if abs(pos.x - (-70)) < 10 or abs(pos.x - 70) < 10:
				continue
			if abs(pos.z - (-70)) < 10 or abs(pos.z - 70) < 10:
				continue
			var w = rng.randf_range(8.0, 13.0)
			var d = rng.randf_range(8.0, 13.0)
			var h = rng.randf_range(8.0, 26.0)
			var palette := [
				Color(0.80, 0.72, 0.60), Color(0.62, 0.38, 0.32), Color(0.45, 0.52, 0.66),
				Color(0.70, 0.70, 0.72), Color(0.50, 0.60, 0.50), Color(0.82, 0.78, 0.66),
				Color(0.35, 0.40, 0.52), Color(0.72, 0.52, 0.38)
			]
			var color: Color = palette[rng.randi() % palette.size()]
			color = color.lerp(Color(rng.randf(), rng.randf(), rng.randf()), 0.12)
			_make_building(pos, Vector3(w, h, d), color)

func _make_road(pos: Vector3, size: Vector3) -> void:
	# Делаем дорогу плоской и с коллизией, чтобы машина не "проваливалась" в визуал
	var road_size := Vector3(size.x, 0.12, size.z)
	var road_pos := Vector3(pos.x, 0.0, pos.z)
	road_rects.append(Rect2(pos.x - size.x * 0.5, pos.z - size.z * 0.5, size.x, size.z))
	_make_box(road_pos, road_size, Color(0.16, 0.17, 0.2, 1), true)

func _get_mat(color: Color, roughness := 0.9, metallic := 0.0) -> StandardMaterial3D:
	var key := "%s_%s_%s" % [color.to_html(true), roughness, metallic]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	_mat_cache[key] = mat
	return mat

func _make_box(pos: Vector3, size: Vector3, color: Color, with_collision: bool) -> void:
	var mesh_instance := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh_instance.mesh = box_mesh
	mesh_instance.material_override = _get_mat(color, 0.9)
	mesh_instance.position = pos
	add_child(mesh_instance)

	if with_collision:
		var body := StaticBody3D.new()
		body.position = pos
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		body.add_child(col)
		add_child(body)

# ------------------------------------------------------------------
#  Дома (разнообразие: окна-шейдер, двускатные крыши, ступенчатые башни, крыша с деталями)
# ------------------------------------------------------------------
func _get_building_material() -> ShaderMaterial:
	if _building_material == null:
		var sh := Shader.new()
		sh.code = BUILDING_SHADER
		_building_material = ShaderMaterial.new()
		_building_material.shader = sh
	return _building_material

func _make_building_mesh(center: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _get_building_material()
	mi.position = center
	add_child(mi)
	mi.set_instance_shader_parameter("wall_color", color)
	var glass := [Color(0.14, 0.24, 0.34), Color(0.18, 0.30, 0.40), Color(0.10, 0.16, 0.26)]
	mi.set_instance_shader_parameter("glass_color", glass[rng.randi() % glass.size()])
	return mi

func _make_building(pos: Vector3, size: Vector3, color: Color) -> void:
	building_rects.append(Rect2(pos.x - size.x * 0.5, pos.z - size.z * 0.5, size.x, size.z))

	# Visual
	_make_building_mesh(Vector3(pos.x, size.y * 0.5, pos.z), size, color)

	# Collision
	var body := StaticBody3D.new()
	body.position = Vector3(pos.x, size.y * 0.5, pos.z)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	add_child(body)

	# Крыша / верх — выбираем стиль по высоте
	var style := rng.randf()
	if size.y < 14.0 and style < 0.6:
		_add_gable_roof(pos, size)
	elif size.y > 17.0 and style < 0.55:
		var rh := rng.randf_range(3.0, 6.0)
		_add_cornice(pos, size, color)
		_make_building_mesh(Vector3(pos.x, size.y + rh * 0.5, pos.z), Vector3(size.x * 0.68, rh, size.z * 0.68), color.darkened(0.08))
		if rng.randf() < 0.5:
			_add_antenna(Vector3(pos.x, size.y + rh, pos.z))
	else:
		_add_cornice(pos, size, color)
		_add_roof_props(pos, size)

func _add_visual_box(center: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = center
	add_child(mi)

func _add_cornice(pos: Vector3, size: Vector3, color: Color) -> void:
	var c := Color(color.r * 0.65, color.g * 0.65, color.b * 0.65)
	_add_visual_box(Vector3(pos.x, size.y + 0.175, pos.z), Vector3(size.x * 1.04, 0.35, size.z * 1.04), _get_mat(c, 0.9))

func _add_gable_roof(pos: Vector3, size: Vector3) -> void:
	var roof_colors := [Color(0.55, 0.22, 0.18), Color(0.36, 0.30, 0.28), Color(0.20, 0.30, 0.45)]
	var rh := rng.randf_range(2.5, 4.0)
	var along_x := size.x >= size.z
	var prism := PrismMesh.new()
	if along_x:
		prism.size = Vector3(size.z * 1.06, rh, size.x * 1.06)
	else:
		prism.size = Vector3(size.x * 1.06, rh, size.z * 1.06)
	var mi := MeshInstance3D.new()
	mi.mesh = prism
	mi.material_override = _get_mat(roof_colors[rng.randi() % roof_colors.size()], 0.85)
	mi.position = Vector3(pos.x, size.y + rh * 0.5, pos.z)
	if along_x:
		mi.rotation.y = PI * 0.5
	add_child(mi)

func _add_roof_props(pos: Vector3, size: Vector3) -> void:
	var top := size.y + 0.35
	var metal := _get_mat(Color(0.7, 0.72, 0.74), 0.5, 0.3)
	for i in range(rng.randi_range(0, 2)):
		var ox := rng.randf_range(-size.x * 0.28, size.x * 0.28)
		var oz := rng.randf_range(-size.z * 0.28, size.z * 0.28)
		_add_visual_box(Vector3(pos.x + ox, top + 0.4, pos.z + oz), Vector3(1.6, 0.8, 1.1), metal)
	if rng.randf() < 0.3:
		var tank := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.9
		cm.bottom_radius = 0.9
		cm.height = 1.6
		cm.radial_segments = 12
		tank.mesh = cm
		tank.material_override = _get_mat(Color(0.5, 0.35, 0.25), 0.8)
		tank.position = Vector3(pos.x + size.x * 0.2, top + 0.8, pos.z - size.z * 0.2)
		add_child(tank)

func _add_antenna(base: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.04
	cm.bottom_radius = 0.08
	cm.height = 5.0
	cm.radial_segments = 6
	mi.mesh = cm
	mi.material_override = _get_mat(Color(0.75, 0.75, 0.78), 0.5, 0.4)
	mi.position = base + Vector3(0, 2.5, 0)
	add_child(mi)
	var tip := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.12
	sm.height = 0.24
	tip.mesh = sm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1, 0.2, 0.2)
	m.emission_enabled = true
	m.emission = Color(1, 0.1, 0.1)
	m.emission_energy_multiplier = 2.0
	tip.material_override = m
	tip.position = base + Vector3(0, 5.05, 0)
	add_child(tip)

func _make_lamp(pos: Vector3) -> void:
	var pole := MeshInstance3D.new()
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.12
	pole_mesh.bottom_radius = 0.14
	pole_mesh.height = 5.0
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.2, 0.2, 0.22)
	pole_mesh.material = pole_mat
	pole.mesh = pole_mesh
	pole.position = pos + Vector3(0, 2.5, 0)
	add_child(pole)

	var head := MeshInstance3D.new()
	var head_mesh := BoxMesh.new()
	head_mesh.size = Vector3(0.8, 0.25, 0.4)
	var head_mat := StandardMaterial3D.new()
	head_mat.albedo_color = Color(1.0, 0.95, 0.7)
	head_mat.emission_enabled = true
	head_mat.emission = Color(1.0, 0.9, 0.5)
	head_mat.emission_energy_multiplier = 1.2
	head_mesh.material = head_mat
	head.mesh = head_mesh
	head.position = pos + Vector3(0, 5.1, 0)
	add_child(head)

	var light := OmniLight3D.new()
	light.position = pos + Vector3(0, 4.8, 0)
	light.light_color = Color(1.0, 0.92, 0.7)
	light.light_energy = 0.8
	light.omni_range = 12.0
	light.shadow_enabled = false
	add_child(light)

func _spawn_pedestrians() -> void:
	# Walk on sidewalks near main road (safe from buildings)
	var paths = [
		{"a": Vector3(-10.8, 0, -85), "b": Vector3(-10.8, 0, 85)},
		{"a": Vector3(10.8, 0, 85), "b": Vector3(10.8, 0, -85)},
		{"a": Vector3(-85, 0, -10.8), "b": Vector3(85, 0, -10.8)},
		{"a": Vector3(85, 0, 10.8), "b": Vector3(-85, 0, 10.8)},
	]
	var shirt_colors = [
		Color(0.90, 0.28, 0.28), Color(0.20, 0.58, 0.95), Color(0.25, 0.78, 0.45),
		Color(0.95, 0.78, 0.25), Color(0.72, 0.45, 0.92), Color(0.95, 0.55, 0.25),
		Color(0.25, 0.82, 0.78), Color(0.92, 0.42, 0.62)
	]
	var pants_colors = [Color(0.18, 0.2, 0.28), Color(0.25, 0.28, 0.35), Color(0.15, 0.24, 0.35), Color(0.35, 0.27, 0.2)]

	for i in range(paths.size()):
		var p = paths[i]
		var node := Node3D.new()
		node.name = "Pedestrian_%d" % i
		add_child(node)

		var skin_mat := StandardMaterial3D.new()
		skin_mat.albedo_color = Color(0.94, 0.80, 0.67)
		skin_mat.roughness = 0.85

		var shirt_mat := StandardMaterial3D.new()
		shirt_mat.albedo_color = shirt_colors[i % shirt_colors.size()]
		shirt_mat.roughness = 0.85

		var pants_mat := StandardMaterial3D.new()
		pants_mat.albedo_color = pants_colors[i % pants_colors.size()]
		pants_mat.roughness = 0.9

		var shoe_mat := StandardMaterial3D.new()
		shoe_mat.albedo_color = Color(0.12, 0.12, 0.13)
		shoe_mat.roughness = 0.95

		var hair_mat := StandardMaterial3D.new()
		hair_mat.albedo_color = Color(0.15, 0.11, 0.08)
		hair_mat.roughness = 0.95

		# Torso
		var torso := MeshInstance3D.new()
		var torso_mesh := BoxMesh.new()
		torso_mesh.size = Vector3(0.38, 0.45, 0.2)
		torso.mesh = torso_mesh
		torso.material_override = shirt_mat
		torso.position = Vector3(0, 1.05, 0)
		node.add_child(torso)

		# Head
		var head := MeshInstance3D.new()
		var head_mesh := SphereMesh.new()
		head_mesh.radius = 0.18
		head_mesh.height = 0.36
		head.mesh = head_mesh
		head.material_override = skin_mat
		head.position = Vector3(0, 1.45, 0)
		node.add_child(head)

		# Hair
		var hair := MeshInstance3D.new()
		var hair_mesh := SphereMesh.new()
		hair_mesh.radius = 0.185
		hair_mesh.height = 0.2
		hair.mesh = hair_mesh
		hair.material_override = hair_mat
		hair.position = Vector3(0, 1.56, 0)
		hair.scale = Vector3(1.0, 0.7, 1.0)
		node.add_child(hair)

		# Legs (pivots for animation)
		var leg_l := Node3D.new()
		leg_l.position = Vector3(-0.09, 0.82, 0)
		node.add_child(leg_l)
		var leg_l_mesh := MeshInstance3D.new()
		var leg_mesh_l := BoxMesh.new()
		leg_mesh_l.size = Vector3(0.13, 0.5, 0.14)
		leg_l_mesh.mesh = leg_mesh_l
		leg_l_mesh.material_override = pants_mat
		leg_l_mesh.position = Vector3(0, -0.25, 0)
		leg_l.add_child(leg_l_mesh)
		var shoe_l := MeshInstance3D.new()
		var shoe_mesh_l := BoxMesh.new()
		shoe_mesh_l.size = Vector3(0.14, 0.08, 0.24)
		shoe_l.mesh = shoe_mesh_l
		shoe_l.material_override = shoe_mat
		shoe_l.position = Vector3(0, -0.52, 0.03)
		leg_l.add_child(shoe_l)

		var leg_r := Node3D.new()
		leg_r.position = Vector3(0.09, 0.82, 0)
		node.add_child(leg_r)
		var leg_r_mesh := MeshInstance3D.new()
		var leg_mesh_r := BoxMesh.new()
		leg_mesh_r.size = Vector3(0.13, 0.5, 0.14)
		leg_r_mesh.mesh = leg_mesh_r
		leg_r_mesh.material_override = pants_mat
		leg_r_mesh.position = Vector3(0, -0.25, 0)
		leg_r.add_child(leg_r_mesh)
		var shoe_r := MeshInstance3D.new()
		var shoe_mesh_r := BoxMesh.new()
		shoe_mesh_r.size = Vector3(0.14, 0.08, 0.24)
		shoe_r.mesh = shoe_mesh_r
		shoe_r.material_override = shoe_mat
		shoe_r.position = Vector3(0, -0.52, 0.03)
		leg_r.add_child(shoe_r)

		# Arms (pivots)
		var arm_l := Node3D.new()
		arm_l.position = Vector3(-0.25, 1.22, 0)
		node.add_child(arm_l)
		var arm_l_mesh := MeshInstance3D.new()
		var arm_mesh_l := BoxMesh.new()
		arm_mesh_l.size = Vector3(0.1, 0.42, 0.1)
		arm_l_mesh.mesh = arm_mesh_l
		arm_l_mesh.material_override = shirt_mat
		arm_l_mesh.position = Vector3(0, -0.21, 0)
		arm_l.add_child(arm_l_mesh)

		var arm_r := Node3D.new()
		arm_r.position = Vector3(0.25, 1.22, 0)
		node.add_child(arm_r)
		var arm_r_mesh := MeshInstance3D.new()
		var arm_mesh_r := BoxMesh.new()
		arm_mesh_r.size = Vector3(0.1, 0.42, 0.1)
		arm_r_mesh.mesh = arm_mesh_r
		arm_r_mesh.material_override = shirt_mat
		arm_r_mesh.position = Vector3(0, -0.21, 0)
		arm_r.add_child(arm_r_mesh)

		# Смещаем модель вниз, чтобы ноги стояли на земле
		node.position = p["a"]
		pedestrians.append({
			"node": node,
			"a": p["a"],
			"b": p["b"],
			"speed": rng.randf_range(1.2, 2.0),
			"t": rng.randf_range(0.0, 1.0),
			"dir": 1,
			"phase": rng.randf_range(0.0, TAU),
			"leg_l": leg_l,
			"leg_r": leg_r,
			"arm_l": arm_l,
			"arm_r": arm_r,
			"fallen": false,
			"fall_timer": 0.0,
			"hit_awarded": false
		})

func _update_pedestrians(delta: float) -> void:
	for p in pedestrians:
		var node: Node3D = p["node"]
		var a: Vector3 = p["a"]
		var b: Vector3 = p["b"]
		var dist = a.distance_to(b)
		if dist < 0.001:
			continue

		# Hit by car -> fall + reward
		if car != null and not p["fallen"]:
			var d := node.global_position - car.global_position
			d.y = 0.0
			var car_speed := car.linear_velocity.length()
			if d.length() < 2.2 and (in_car or car_speed > 1.5):
				p["fallen"] = true
				p["fall_timer"] = 5.0
				if not p["hit_awarded"]:
					p["hit_awarded"] = true
					coins += 10
					coin_label.text = "Coins: %d" % coins
					if shop_coins_label and shop_panel and shop_panel.visible:
						shop_coins_label.text = "Coins: %d" % coins
				node.rotation.x = -PI * 0.45
				node.rotation.z = 0.2
				node.position.y = 0.15

		if p["fallen"]:
			p["fall_timer"] -= delta
			node.position.y = 0.15
			if p["fall_timer"] <= 0.0:
				p["fallen"] = false
				p["hit_awarded"] = false
				node.rotation.x = 0.0
				node.rotation.z = 0.0
				node.position.y = -0.2
			continue

		p["t"] += (p["speed"] * delta / dist) * p["dir"]
		if p["t"] >= 1.0:
			p["t"] = 1.0
			p["dir"] = -1
		elif p["t"] <= 0.0:
			p["t"] = 0.0
			p["dir"] = 1
		node.position = a.lerp(b, p["t"])
		node.position.y = -0.2

		# Face movement direction
		var look_target = a.lerp(b, p["t"] + (0.01 * p["dir"]))
		if node.position.distance_to(look_target) > 0.001:
			node.look_at(Vector3(look_target.x, node.position.y, look_target.z), Vector3.UP)
			node.rotate_y(PI)

		# Walk animation
		p["phase"] += delta * p["speed"] * 6.0
		var swing = sin(p["phase"]) * 0.65
		var leg_l: Node3D = p.get("leg_l")
		var leg_r: Node3D = p.get("leg_r")
		var arm_l: Node3D = p.get("arm_l")
		var arm_r: Node3D = p.get("arm_r")
		if leg_l: leg_l.rotation.x = swing
		if leg_r: leg_r.rotation.x = -swing
		if arm_l: arm_l.rotation.x = -swing * 0.7
		if arm_r: arm_r.rotation.x = swing * 0.7
		node.position.y = -0.2 + absf(sin(p["phase"])) * 0.025

func _mark(pos: Vector3, size: Vector3, color: Color) -> void:
	_marking_xf.append(Transform3D(Basis.from_scale(size), pos))
	_marking_col.append(color)

func _add_road_markings() -> void:
	# Center dashed line north-south
	for z in range(-120, 121, 10):
		if abs(z) % 20 == 0:
			_mark(Vector3(0, 0.07, z), Vector3(0.5, 0.02, 5.5), Color(0.95, 0.9, 0.4))
	# Center dashed line east-west
	for x in range(-120, 121, 10):
		if abs(x) % 20 == 0:
			_mark(Vector3(x, 0.07, 0), Vector3(5.5, 0.02, 0.5), Color(0.95, 0.9, 0.4))
	# Side road markings
	for z in range(-100, 101, 12):
		_mark(Vector3(-70, 0.07, z), Vector3(0.4, 0.02, 4.0), Color(0.9, 0.9, 0.9))
		_mark(Vector3(70, 0.07, z), Vector3(0.4, 0.02, 4.0), Color(0.9, 0.9, 0.9))
	for x in range(-100, 101, 12):
		_mark(Vector3(x, 0.07, -70), Vector3(4.0, 0.02, 0.4), Color(0.9, 0.9, 0.9))
		_mark(Vector3(x, 0.07, 70), Vector3(4.0, 0.02, 0.4), Color(0.9, 0.9, 0.9))
	# Crosswalks near center
	for i in range(6):
		_mark(Vector3(-6 + i * 2.4, 0.07, 12), Vector3(1.2, 0.02, 3.0), Color(0.95, 0.95, 0.95))
		_mark(Vector3(-6 + i * 2.4, 0.07, -12), Vector3(1.2, 0.02, 3.0), Color(0.95, 0.95, 0.95))
		_mark(Vector3(12, 0.07, -6 + i * 2.4), Vector3(3.0, 0.02, 1.2), Color(0.95, 0.95, 0.95))
		_mark(Vector3(-12, 0.07, -6 + i * 2.4), Vector3(3.0, 0.02, 1.2), Color(0.95, 0.95, 0.95))

	# Вся разметка — один MultiMesh (один draw call вместо сотни)
	var unit := BoxMesh.new()
	unit.size = Vector3.ONE
	_add_multimesh(unit, _marking_xf, _marking_col, false)

func _add_traffic_lights() -> void:
	var positions = [
		Vector3(-11, 0, -11),
		Vector3(11, 0, -11),
		Vector3(-11, 0, 11),
		Vector3(11, 0, 11),
		Vector3(-70, 0, -12),
		Vector3(70, 0, 12),
		Vector3(-12, 0, 70),
		Vector3(12, 0, -70)
	]
	for p in positions:
		_make_traffic_light(p)

func _make_traffic_light(pos: Vector3) -> void:
	var pole := MeshInstance3D.new()
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.1
	pole_mesh.bottom_radius = 0.12
	pole_mesh.height = 4.2
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.2, 0.2, 0.22)
	pole_mesh.material = pole_mat
	pole.mesh = pole_mesh
	pole.position = pos + Vector3(0, 2.1, 0)
	add_child(pole)

	var box := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3(0.5, 1.1, 0.4)
	var box_mat := StandardMaterial3D.new()
	box_mat.albedo_color = Color(0.1, 0.1, 0.12)
	box_mesh.material = box_mat
	box.mesh = box_mesh
	box.position = pos + Vector3(0, 4.5, 0)
	add_child(box)

	var colors = [Color(1, 0.2, 0.2), Color(1, 0.9, 0.2), Color(0.2, 1, 0.3)]
	for i in range(3):
		var lamp := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.12
		s.height = 0.24
		var m := StandardMaterial3D.new()
		m.albedo_color = colors[i]
		m.emission_enabled = true
		m.emission = colors[i]
		m.emission_energy_multiplier = 1.5
		s.material = m
		lamp.mesh = s
		lamp.position = pos + Vector3(0, 4.8 - i * 0.32, 0.22)
		add_child(lamp)

func _add_parked_cars() -> void:
	var spots = [
		Vector3(-15, 0.35, -28), Vector3(-15, 0.35, -22), Vector3(-15, 0.35, -16),
		Vector3(15, 0.35, 28), Vector3(15, 0.35, 22), Vector3(15, 0.35, 16),
		Vector3(-82, 0.35, -10), Vector3(-82, 0.35, 10),
		Vector3(82, 0.35, -10), Vector3(82, 0.35, 10),
		Vector3(28, 0.35, -82), Vector3(22, 0.35, -82)
	]
	var cols = [Color(0.8,0.15,0.15), Color(0.15,0.35,0.85), Color(0.9,0.9,0.9), Color(0.2,0.75,0.35), Color(0.95,0.6,0.1)]
	for i in range(spots.size()):
		var car_node := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.7, 0.8, 3.4)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = cols[i % cols.size()]
		mat.roughness = 0.4
		mat.metallic = 0.2
		box.material = mat
		car_node.mesh = box
		car_node.position = spots[i]
		if abs(spots[i].x) > 40:
			car_node.rotation.y = PI * 0.5
		add_child(car_node)

		var top := MeshInstance3D.new()
		var top_box := BoxMesh.new()
		top_box.size = Vector3(1.3, 0.6, 1.6)
		var top_mat := StandardMaterial3D.new()
		top_mat.albedo_color = Color(0.15, 0.18, 0.22)
		top_mat.roughness = 0.3
		top_box.material = top_mat
		top.mesh = top_box
		top.position = spots[i] + Vector3(0, 0.65, -0.2)
		if abs(spots[i].x) > 40:
			top.rotation.y = PI * 0.5
		add_child(top)

func _spawn_traffic_cars() -> void:
	var routes = [
		{"a": Vector3(-4, 0.35, -110), "b": Vector3(-4, 0.35, 110), "color": Color(0.85, 0.2, 0.2)},
		{"a": Vector3(4, 0.35, 110), "b": Vector3(4, 0.35, -110), "color": Color(0.2, 0.45, 0.9)},
		{"a": Vector3(-110, 0.35, 4), "b": Vector3(110, 0.35, 4), "color": Color(0.95, 0.85, 0.2)},
		{"a": Vector3(110, 0.35, -4), "b": Vector3(-110, 0.35, -4), "color": Color(0.2, 0.8, 0.45)},
	]
	for i in range(routes.size()):
		var r = routes[i]
		var node := Node3D.new()
		node.name = "TrafficCar_%d" % i
		add_child(node)

		var paint := StandardMaterial3D.new()
		paint.albedo_color = r["color"]
		paint.roughness = 0.35
		paint.metallic = 0.35

		var dark := StandardMaterial3D.new()
		dark.albedo_color = Color(0.12, 0.13, 0.16)
		dark.roughness = 0.8

		var glass := StandardMaterial3D.new()
		glass.albedo_color = Color(0.45, 0.75, 0.95, 0.8)
		glass.roughness = 0.1
		glass.metallic = 0.1
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

		var light_mat := StandardMaterial3D.new()
		light_mat.albedo_color = Color(1.0, 0.95, 0.7)
		light_mat.emission_enabled = true
		light_mat.emission = Color(1.0, 0.9, 0.5)
		light_mat.emission_energy_multiplier = 1.2

		var rear_mat := StandardMaterial3D.new()
		rear_mat.albedo_color = Color(0.9, 0.15, 0.1)
		rear_mat.emission_enabled = true
		rear_mat.emission = Color(1.0, 0.2, 0.1)
		rear_mat.emission_energy_multiplier = 0.8

		var stripe_mat := StandardMaterial3D.new()
		stripe_mat.albedo_color = Color(0.95, 0.95, 0.95)
		stripe_mat.roughness = 0.5

		# Lower body
		var body := MeshInstance3D.new()
		var body_mesh := BoxMesh.new()
		body_mesh.size = Vector3(1.8, 0.55, 3.8)
		body.mesh = body_mesh
		body.material_override = paint
		body.position = Vector3(0, 0.35, 0)
		node.add_child(body)

		# Upper cabin
		var cabin := MeshInstance3D.new()
		var cabin_mesh := BoxMesh.new()
		cabin_mesh.size = Vector3(1.35, 0.55, 1.6)
		cabin.mesh = cabin_mesh
		cabin.material_override = paint
		cabin.position = Vector3(0, 0.85, -0.15)
		node.add_child(cabin)

		# Racing stripes (texture/detail)
		for sx in [-0.35, 0.35]:
			var stripe := MeshInstance3D.new()
			var sm := BoxMesh.new()
			sm.size = Vector3(0.18, 0.02, 3.7)
			stripe.mesh = sm
			stripe.material_override = stripe_mat
			stripe.position = Vector3(sx, 0.63, 0)
			node.add_child(stripe)

		# Windows
		var win_front := MeshInstance3D.new()
		var wf := BoxMesh.new()
		wf.size = Vector3(1.2, 0.4, 0.05)
		win_front.mesh = wf
		win_front.material_override = glass
		win_front.position = Vector3(0, 0.86, 0.66)
		node.add_child(win_front)

		var win_back := MeshInstance3D.new()
		var wb := BoxMesh.new()
		wb.size = Vector3(1.2, 0.4, 0.05)
		win_back.mesh = wb
		win_back.material_override = glass
		win_back.position = Vector3(0, 0.86, -0.96)
		node.add_child(win_back)

		for side in [-1, 1]:
			var win_side := MeshInstance3D.new()
			var ws := BoxMesh.new()
			ws.size = Vector3(0.05, 0.35, 1.2)
			win_side.mesh = ws
			win_side.material_override = glass
			win_side.position = Vector3(side * 0.68, 0.86, -0.15)
			node.add_child(win_side)

		# Wheels
		for sx in [-1, 1]:
			for sz in [-1, 1]:
				var wheel := MeshInstance3D.new()
				var wm := CylinderMesh.new()
				wm.top_radius = 0.32
				wm.bottom_radius = 0.32
				wm.height = 0.22
				wheel.mesh = wm
				wheel.material_override = dark
				wheel.rotation.z = PI * 0.5
				wheel.position = Vector3(sx * 0.85, 0.2, sz * 1.15)
				node.add_child(wheel)

		# Headlights / taillights
		for side in [-1, 1]:
			var hl := MeshInstance3D.new()
			var hlm := BoxMesh.new()
			hlm.size = Vector3(0.35, 0.15, 0.05)
			hl.mesh = hlm
			hl.material_override = light_mat
			hl.position = Vector3(side * 0.55, 0.35, 1.91)
			node.add_child(hl)

			var tl := MeshInstance3D.new()
			var tlm := BoxMesh.new()
			tlm.size = Vector3(0.35, 0.12, 0.05)
			tl.mesh = tlm
			tl.material_override = rear_mat
			tl.position = Vector3(side * 0.55, 0.35, -1.91)
			node.add_child(tl)

		# Collision body so player car can hit it
		var body_col := StaticBody3D.new()
		body_col.name = "TrafficBody"
		body_col.add_to_group("traffic")
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(1.9, 1.2, 3.9)
		col.shape = shape
		col.position = Vector3(0, 0.6, 0)
		body_col.add_child(col)
		node.add_child(body_col)

		node.position = r["a"]
		traffic_cars.append({
			"node": node,
			"a": r["a"],
			"b": r["b"],
			"speed": rng.randf_range(5.0, 8.5),
			"t": rng.randf_range(0.0, 1.0),
			"dir": 1
		})

func _update_traffic_cars(delta: float) -> void:
	for c in traffic_cars:
		var node: Node3D = c["node"]
		var a: Vector3 = c["a"]
		var b: Vector3 = c["b"]
		var dist = a.distance_to(b)
		if dist < 0.001:
			continue
		c["t"] += (c["speed"] * delta / dist) * c["dir"]
		if c["t"] >= 1.0:
			c["t"] = 1.0
			c["dir"] = -1
		elif c["t"] <= 0.0:
			c["t"] = 0.0
			c["dir"] = 1
		node.position = a.lerp(b, c["t"])
		var look_target = a.lerp(b, c["t"] + (0.01 * c["dir"]))
		if node.position.distance_to(look_target) > 0.001:
			node.look_at(Vector3(look_target.x, node.position.y, look_target.z), Vector3.UP)

# ------------------------------------------------------------------
#  Тротуары, уличная мебель, деревья (всё через MultiMesh — дёшево по производительности)
# ------------------------------------------------------------------
func _add_multimesh(mesh: Mesh, xforms: Array[Transform3D], colors: Array[Color], cast_shadows: bool = true, material: Material = null) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors.size() == xforms.size()
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	if material == null:
		var sm := StandardMaterial3D.new()
		sm.vertex_color_use_as_albedo = mm.use_colors
		sm.roughness = 0.9
		material = sm
	mmi.material_override = material
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

# Свободна ли точка (вне дорог и домов с запасом)
func _is_free(p: Vector2, road_margin: float, building_margin: float) -> bool:
	for r in road_rects:
		if r.grow(road_margin).has_point(p):
			return false
	for b in building_rects:
		if b.grow(building_margin).has_point(p):
			return false
	return true

func _build_sidewalks() -> void:
	var xforms: Array[Transform3D] = []
	var seg := 4.0
	var sw := 3.4      # ширина тротуара
	var sh := 0.07     # высота (чуть выше дороги; без коллизии, чтобы не цеплять машину)
	for r in road_rects:
		var along_x := r.size.x > r.size.y
		var length: float = r.size.x if along_x else r.size.y
		var n := int(ceil(length / seg))
		var step := length / float(n)
		var c0 := r.get_center()
		for side in [-1.0, 1.0]:
			var s: float = side
			for i in range(n):
				var t := -length * 0.5 + step * (float(i) + 0.5)
				var c: Vector2
				var sz: Vector2   # размер в плоскости XZ
				if along_x:
					c = Vector2(c0.x + t, c0.y + s * (r.size.y * 0.5 + sw * 0.5))
					sz = Vector2(step + 0.02, sw)
				else:
					c = Vector2(c0.x + s * (r.size.x * 0.5 + sw * 0.5), c0.y + t)
					sz = Vector2(sw, step + 0.02)
				var seg_rect := Rect2(c - sz * 0.5, sz)
				var blocked := false
				for rr in road_rects:
					if rr.grow(-0.05).intersects(seg_rect):
						blocked = true
						break
				if not blocked:
					for b in building_rects:
						if b.grow(0.3).intersects(seg_rect):
							blocked = true
							break
				if blocked:
					continue
				xforms.append(Transform3D(Basis.from_scale(Vector3(sz.x, sh, sz.y)), Vector3(c.x, sh * 0.5, c.y)))
	var unit := BoxMesh.new()
	unit.size = Vector3.ONE
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.63, 0.62, 0.59)
	mat.roughness = 0.95
	var none: Array[Color] = []
	_add_multimesh(unit, xforms, none, false, mat)

func _build_street_props() -> void:
	var pole_xf: Array[Transform3D] = []
	var head_xf: Array[Transform3D] = []
	var seat_xf: Array[Transform3D] = []
	var back_xf: Array[Transform3D] = []
	var leg_xf: Array[Transform3D] = []
	var bin_xf: Array[Transform3D] = []
	var bin_col: Array[Color] = []
	var placed := {}

	for r in road_rects:
		var along_x := r.size.x > r.size.y
		var length: float = r.size.x if along_x else r.size.y
		var half_w: float = (r.size.y if along_x else r.size.x) * 0.5
		var c0 := r.get_center()
		var count := int(length / 7.0)
		var lead := (length - float(count) * 7.0) * 0.5
		for side in [-1.0, 1.0]:
			var s: float = side
			var normal := Vector2(0, s) if along_x else Vector2(s, 0)
			var along := Vector2(1, 0) if along_x else Vector2(0, 1)
			var out3 := Vector3(normal.x, 0.0, normal.y)
			var bs := Basis.looking_at(-out3, Vector3.UP)
			for i in range(count):
				var t := -length * 0.5 + lead + (float(i) + 0.5) * 7.0
				var k := i % 8
				var kind := ""
				if k % 2 == 0:
					kind = "tree"
				elif k % 4 == 1:
					kind = "lamp"
				elif k == 3:
					kind = "bench"
				else:
					kind = "bin"
				var off := half_w + (2.8 if (kind == "bench" or kind == "bin") else 1.0)
				var p := c0 + along * t + normal * off
				if absf(p.x) > 152.0 or absf(p.y) > 152.0:
					continue
				var key := Vector2i(roundi(p.x / 1.5), roundi(p.y / 1.5))
				if placed.has(key):
					continue
				if not _is_free(p, 0.8, 1.2):
					continue
				placed[key] = true
				match kind:
					"tree":
						_add_tree(p)
					"lamp":
						pole_xf.append(Transform3D(Basis.IDENTITY, Vector3(p.x, 2.5, p.y)))
						head_xf.append(Transform3D(bs, Vector3(p.x - out3.x * 0.4, 5.05, p.y - out3.z * 0.4)))
					"bench":
						var o := Vector3(p.x, 0.0, p.y)
						seat_xf.append(Transform3D(bs, o + bs * Vector3(0, 0.45, 0)))
						back_xf.append(Transform3D(bs, o + bs * Vector3(0, 0.8, 0.22)))
						leg_xf.append(Transform3D(bs, o + bs * Vector3(-0.65, 0.22, 0)))
						leg_xf.append(Transform3D(bs, o + bs * Vector3(0.65, 0.22, 0)))
					"bin":
						bin_xf.append(Transform3D(Basis.IDENTITY, Vector3(p.x, 0.37, p.y)))
						bin_col.append(Color(0.16, 0.38, 0.22) if rng.randf() < 0.6 else Color(0.25, 0.27, 0.3))

	var none: Array[Color] = []

	# Фонари (без OmniLight — только светящиеся головки, чтобы не грузить рендер)
	var pole := CylinderMesh.new()
	pole.top_radius = 0.07
	pole.bottom_radius = 0.1
	pole.height = 5.0
	pole.radial_segments = 6
	pole.rings = 1
	_add_multimesh(pole, pole_xf, none, true, _get_mat(Color(0.2, 0.2, 0.22), 0.6, 0.3))
	var head := BoxMesh.new()
	head.size = Vector3(0.34, 0.16, 1.0)
	var head_mat := StandardMaterial3D.new()
	head_mat.albedo_color = Color(1.0, 0.95, 0.75)
	head_mat.emission_enabled = true
	head_mat.emission = Color(1.0, 0.9, 0.6)
	head_mat.emission_energy_multiplier = 1.6
	_add_multimesh(head, head_xf, none, false, head_mat)

	# Лавочки
	var seat := BoxMesh.new()
	seat.size = Vector3(1.6, 0.08, 0.45)
	var back := BoxMesh.new()
	back.size = Vector3(1.6, 0.42, 0.06)
	var leg := BoxMesh.new()
	leg.size = Vector3(0.07, 0.45, 0.4)
	var wood := _get_mat(Color(0.45, 0.3, 0.18), 0.85)
	_add_multimesh(seat, seat_xf, none, false, wood)
	_add_multimesh(back, back_xf, none, false, wood)
	_add_multimesh(leg, leg_xf, none, false, _get_mat(Color(0.15, 0.15, 0.17), 0.5, 0.4))

	# Урны
	var bin := CylinderMesh.new()
	bin.top_radius = 0.24
	bin.bottom_radius = 0.2
	bin.height = 0.74
	bin.radial_segments = 8
	bin.rings = 1
	_add_multimesh(bin, bin_xf, bin_col, false)

func _add_tree(p: Vector2) -> void:
	var s := rng.randf_range(0.85, 1.4)
	var b := Basis(Vector3.UP, rng.randf() * TAU)
	var trunk_c := Color(0.36, 0.25, 0.15).lerp(Color(0.24, 0.16, 0.1), rng.randf())
	_trunk_xf.append(Transform3D(b * Basis.from_scale(Vector3(s, s, s)), Vector3(p.x, 1.1 * s, p.y)))
	_trunk_col.append(trunk_c)
	if rng.randf() < 0.62:
		# Лиственное дерево: шар листвы
		var g := Color.from_hsv(rng.randf_range(0.22, 0.36), rng.randf_range(0.5, 0.75), rng.randf_range(0.38, 0.62))
		_ball_xf.append(Transform3D(b * Basis.from_scale(Vector3(1.7 * s, 1.5 * s, 1.7 * s)), Vector3(p.x, 3.0 * s, p.y)))
		_ball_col.append(g)
	else:
		# Ёлка: два конуса
		var g2 := Color.from_hsv(rng.randf_range(0.30, 0.37), rng.randf_range(0.6, 0.8), rng.randf_range(0.28, 0.45))
		_cone_xf.append(Transform3D(b * Basis.from_scale(Vector3(s, s, s)), Vector3(p.x, 3.2 * s, p.y)))
		_cone_col.append(g2)
		_cone_xf.append(Transform3D(b * Basis.from_scale(Vector3(0.7 * s, 0.7 * s, 0.7 * s)), Vector3(p.x, 4.7 * s, p.y)))
		_cone_col.append(g2.lightened(0.08))
	_tree_points.append(p)

func _scatter_trees() -> void:
	# Деревья "парками" на свободной земле между домами и вокруг города
	var count := 0
	for i in range(700):
		if count >= 140:
			break
		var p := Vector2(rng.randf_range(-150.0, 150.0), rng.randf_range(-150.0, 150.0))
		if p.distance_to(Vector2(0, 20)) < 8.0:
			continue
		if not _is_free(p, 3.0, 2.5):
			continue
		_add_tree(p)
		count += 1

func _finalize_vegetation() -> void:
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.12
	trunk.bottom_radius = 0.18
	trunk.height = 2.2
	trunk.radial_segments = 6
	trunk.rings = 1
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 10
	ball.rings = 6
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 1.4
	cone.height = 2.6
	cone.radial_segments = 8
	cone.rings = 1
	_add_multimesh(trunk, _trunk_xf, _trunk_col, true)
	_add_multimesh(ball, _ball_xf, _ball_col, true)
	_add_multimesh(cone, _cone_xf, _cone_col, true)

	# Коллизия стволов — одно статическое тело с общей формой
	var body := StaticBody3D.new()
	body.name = "TreeColliders"
	add_child(body)
	var shape := CylinderShape3D.new()
	shape.radius = 0.3
	shape.height = 3.0
	for p in _tree_points:
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = Vector3(p.x, 1.5, p.y)
		body.add_child(cs)
