extends Control

const UIStyle = preload("res://scripts/ui_style.gd")

@onready var bar: ProgressBar = $Center/Panel/VBox/ProgressBar
@onready var label: Label = $Center/Panel/VBox/StatusLabel
@onready var name_label: Label = $Center/Panel/VBox/NameLabel

var progress := 0.0
var done := false
var finish_timer := 0.0

func _ready():
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	UIStyle.add_background(self)
	UIStyle.style_tree($Center/Panel)
	name_label.text = "Водитель: " + GameState.player_name
	bar.value = 0

func _process(delta):
	if done:
		finish_timer += delta
		if finish_timer >= 0.25:
			get_tree().change_scene_to_file("res://scenes/world.tscn")
		return

	progress += delta * 35.0
	bar.value = min(progress, 100.0)

	if progress < 30:
		label.text = "Загрузка гаража..."
	elif progress < 65:
		label.text = "Подготовка машины..."
	elif progress < 95:
		label.text = "Загрузка мира..."
	else:
		label.text = "Готово!"

	if progress >= 100.0:
		done = true
