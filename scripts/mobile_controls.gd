extends CanvasLayer

@onready var btn_left: Button = $Controls/Left
@onready var btn_right: Button = $Controls/Right
@onready var btn_up: Button = $Controls/Up
@onready var btn_down: Button = $Controls/Down

var btn_jump: Button

func _ready():
	# Показываем кнопки на всех устройствах (для телефона удобно)
	visible = true
	_create_jump_button()
	_connect_button(btn_left, "move_left")
	_connect_button(btn_right, "move_right")
	_connect_button(btn_up, "move_forward")
	_connect_button(btn_down, "move_back")
	_connect_button(btn_jump, "jump")

	# Чтобы Space (прыжок) не "нажимал" кнопку, на которой остался фокус
	for b in [btn_left, btn_right, btn_up, btn_down, btn_jump]:
		b.focus_mode = Control.FOCUS_NONE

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

# Вызывается из world.gd: меняет подписи кнопок и показывает "ПРЫЖОК" пешком
func set_on_foot(on_foot: bool) -> void:
	btn_up.text = "ВПЕРЁД" if on_foot else "ГАЗ"
	btn_down.text = "НАЗАД"
	btn_jump.visible = on_foot
	if not on_foot and Input.is_action_pressed("jump"):
		Input.action_release("jump")

func _connect_button(btn: Button, action: String) -> void:
	btn.button_down.connect(func(): Input.action_press(action))
	btn.button_up.connect(func(): Input.action_release(action))
	btn.mouse_exited.connect(func():
		if Input.is_action_pressed(action):
			Input.action_release(action)
	)
