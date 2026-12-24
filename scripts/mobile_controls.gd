extends CanvasLayer

# Виртуальный джойстик слева внизу для телефона.
# Пешком — ходьба, в машине — руль: он шлёт те же действия "move_*",
# поэтому player_character.gd и car.gd менять не приходилось.
# ГАЗ/НАЗАД — только в машине, прыжок — только пешком.

const STICK_MIN := 150.0      # минимальный диаметр базы, px
const STICK_MAX := 210.0      # максимальный диаметр базы, px
const STICK_PAD := 44.0       # отступ от краёв экрана
const DEAD_ZONE := 0.18       # зона покоя (доли радиуса)

@onready var btn_up: Button = $Controls/Up
@onready var btn_down: Button = $Controls/Down

var btn_jump: Button
var stick_base: Panel
var stick_knob: Panel

var _stick_size := 190.0
var _knob_size := 84.0
var _touch_id := -1           # палец, держащий джойстик (-1 — нет)
var _mouse_stick := false     # джойстик зажат мышью (десктоп)
# источники ввода: action -> {"btn": bool, "stick": bool, "strength": float}
var _src: Dictionary = {}

func _ready() -> void:
	# Показываем контролы на всех устройствах (для телефона удобно)
	visible = true
	_create_jump_button()
	_create_stick()
	_connect_button(btn_up, "move_forward")
	_connect_button(btn_down, "move_back")
	_connect_button(btn_jump, "jump")

	# Чтобы Space (прыжок) не "нажимал" кнопку, на которой остался фокус
	for b in [btn_up, btn_down, btn_jump]:
		b.focus_mode = Control.FOCUS_NONE

	get_viewport().size_changed.connect(_layout_stick)
	_layout_stick()
	set_on_foot(false)

func _create_jump_button() -> void:
	btn_jump = Button.new()
	btn_jump.name = "Jump"
	btn_jump.text = "ПРЫЖОК"
	btn_jump.anchor_left = 1.0
	btn_jump.anchor_top = 1.0
	btn_jump.anchor_right = 1.0
	btn_jump.anchor_bottom = 1.0
	btn_jump.offset_left = -170.0
	btn_jump.offset_top = -220.0
	btn_jump.offset_right = -50.0
	btn_jump.offset_bottom = -130.0
	btn_jump.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	btn_jump.grow_vertical = Control.GROW_DIRECTION_BEGIN
	$Controls.add_child(btn_jump)

# --- виртуальный джойстик -------------------------------------------

func _create_stick() -> void:
	stick_base = Panel.new()
	stick_base.name = "StickBase"
	stick_base.mouse_filter = Control.MOUSE_FILTER_STOP
	stick_base.anchor_left = 0.0
	stick_base.anchor_top = 1.0
	stick_base.anchor_right = 0.0
	stick_base.anchor_bottom = 1.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.09, 0.35)
	sb.border_color = Color(1.0, 0.84, 0.3, 0.55)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(int(_stick_size * 0.5))
	stick_base.add_theme_stylebox_override("panel", sb)
	$Controls.add_child(stick_base)

	stick_knob = Panel.new()
	stick_knob.name = "StickKnob"
	stick_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var kb := StyleBoxFlat.new()
	kb.bg_color = Color(1.0, 0.84, 0.3, 0.85)
	kb.set_corner_radius_all(int(_knob_size * 0.5))
	stick_knob.add_theme_stylebox_override("panel", kb)
	stick_base.add_child(stick_knob)

# Размер под экран: база ~30% от меньшей стороны, с ограничениями
func _layout_stick() -> void:
	var vs: Vector2 = get_viewport().get_visible_rect().size
	if vs.x > 10.0 and vs.y > 10.0:
		_stick_size = clampf(minf(vs.x, vs.y) * 0.3, STICK_MIN, STICK_MAX)
		_stick_size = minf(_stick_size, vs.y - STICK_PAD * 2.0)
		_knob_size = _stick_size * 0.44
	stick_base.offset_left = STICK_PAD
	stick_base.offset_right = STICK_PAD + _stick_size
	stick_base.offset_top = -STICK_PAD - _stick_size
	stick_base.offset_bottom = -STICK_PAD
	var sb := stick_base.get_theme_stylebox("panel") as StyleBoxFlat
	if sb != null:
		sb.set_corner_radius_all(int(_stick_size * 0.5))
	stick_knob.size = Vector2(_knob_size, _knob_size)
	var kb := stick_knob.get_theme_stylebox("panel") as StyleBoxFlat
	if kb != null:
		kb.set_corner_radius_all(int(_knob_size * 0.5))
	stick_knob.position = Vector2(
		(_stick_size - _knob_size) * 0.5,
		(_stick_size - _knob_size) * 0.5)

# Зона захвата пальцем — база с запасом, чтобы палец не проскальзывал
func _zone_rect() -> Rect2:
	return Rect2(
		stick_base.global_position - Vector2(24.0, 24.0),
		stick_base.size + Vector2(48.0, 48.0))

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			if _touch_id == -1 and _zone_rect().has_point(t.position):
				_touch_id = t.index
				_update_stick(t.position)
				get_viewport().set_input_as_handled()
		elif t.index == _touch_id:
			_reset_stick()
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _touch_id:
			_update_stick(d.position)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var m := event as InputEventMouseButton
		# палец уже держит джойстик — мышь-эмуляцию тача игнорируем
		if _touch_id != -1 or m.button_index != MOUSE_BUTTON_LEFT:
			return
		if m.pressed and _zone_rect().has_point(m.position):
			_mouse_stick = true
			_update_stick(m.position)
			get_viewport().set_input_as_handled()
		elif not m.pressed and _mouse_stick:
			_reset_stick()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		if _mouse_stick and _touch_id == -1:
			_update_stick((event as InputEventMouseMotion).position)
			get_viewport().set_input_as_handled()

func _update_stick(screen_pos: Vector2) -> void:
	var center: Vector2 = stick_base.global_position + stick_base.size * 0.5
	var v: Vector2 = screen_pos - center
	var radius: float = _stick_size * 0.5
	v = v.limit_length(radius)
	stick_knob.position = center - stick_base.global_position + v - stick_knob.size * 0.5
	var n: Vector2 = v / radius
	if n.length() < DEAD_ZONE:
		n = Vector2.ZERO
	_apply_stick(n)

func _reset_stick() -> void:
	_touch_id = -1
	_mouse_stick = false
	if stick_knob != null:
		stick_knob.position = Vector2(
			(_stick_size - _knob_size) * 0.5,
			(_stick_size - _knob_size) * 0.5)
	_apply_stick(Vector2.ZERO)

# Наклон стика -> аналоговые действия move_* (сила = угол, до 1.0)
func _apply_stick(n: Vector2) -> void:
	_set_src("move_forward", "stick", n.y < 0.0, clampf(-n.y, 0.0, 1.0))
	_set_src("move_back", "stick", n.y > 0.0, clampf(n.y, 0.0, 1.0))
	_set_src("move_left", "stick", n.x < 0.0, clampf(-n.x, 0.0, 1.0))
	_set_src("move_right", "stick", n.x > 0.0, clampf(n.x, 0.0, 1.0))

# --- единый реестр источников ввода ----------------------------------
# Кнопка и джойстик могут держать одно действие одновременно (палец на
# стике, второй — на ГАЗ): action отпускается, только когда отпустили оба.

func _set_src(action: String, source: String, on: bool, strength: float = 1.0) -> void:
	if not _src.has(action):
		_src[action] = {"btn": false, "stick": false, "strength": 0.0}
	var e: Dictionary = _src[action]
	var was: bool = bool(e["btn"]) or bool(e["stick"])
	e[source] = on
	if source == "stick":
		e["strength"] = strength if on else 0.0
	var now: bool = bool(e["btn"]) or bool(e["stick"])
	if now:
		var eff: float = 1.0 if bool(e["btn"]) else float(e["strength"])
		if not Input.is_action_pressed(action) or not is_equal_approx(Input.get_action_strength(action), eff):
			if Input.is_action_pressed(action):
				Input.action_release(action)
			Input.action_press(action, eff)
	elif was:
		Input.action_release(action)

# --- кнопки ------------------------------------------------------------

func _connect_button(btn: Button, action: String) -> void:
	btn.button_down.connect(_set_src.bind(action, "btn", true, 1.0))
	btn.button_up.connect(_set_src.bind(action, "btn", false, 1.0))
	btn.mouse_exited.connect(_on_btn_exit.bind(btn, action))

func _on_btn_exit(btn: Button, action: String) -> void:
	if btn.button_pressed:
		btn.button_pressed = false
		_set_src(action, "btn", false, 1.0)

# Вызывается из world.gd: в машине — ГАЗ/НАЗАД, пешком — джойстик и прыжок
func set_on_foot(on_foot: bool) -> void:
	btn_up.visible = not on_foot
	btn_down.visible = not on_foot
	btn_jump.visible = on_foot
	if on_foot:
		_set_src("move_forward", "btn", false, 1.0)
		_set_src("move_back", "btn", false, 1.0)
	else:
		_src.erase("jump")
		if Input.is_action_pressed("jump"):
			Input.action_release("jump")
