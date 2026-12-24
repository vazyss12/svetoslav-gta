extends Control

const UIStyle = preload("res://scripts/ui_style.gd")

@onready var btn_play: Button = $Center/GlassPanel/VBox/Buttons/BtnPlay
@onready var btn_settings: Button = $Center/GlassPanel/VBox/Buttons/BtnSettings
@onready var btn_about: Button = $Center/GlassPanel/VBox/Buttons/BtnAbout
@onready var footer: Label = $Center/GlassPanel/VBox/Footer

func _ready():
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	UIStyle.add_background(self)
	UIStyle.style_tree($Center/GlassPanel)
	btn_play.pressed.connect(_on_play)
	btn_settings.pressed.connect(_on_settings)
	btn_about.pressed.connect(_on_about)
	btn_play.scale = Vector2(0.98, 0.98)
	btn_settings.scale = Vector2(0.98, 0.98)
	btn_about.scale = Vector2(0.98, 0.98)

func _unhandled_input(event):
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ENTER:
			_on_play()
		elif event.keycode == KEY_ESCAPE:
			get_tree().quit()

func _on_play():
	btn_play.scale = Vector2(1.0, 1.0)
	await get_tree().create_timer(0.1).timeout
	get_tree().change_scene_to_file("res://scenes/loading.tscn")

func _on_settings():
	footer.text = "Настройки: Громкость 80% | Графика Высокая | WASD + Мышь"

func _on_about():
	footer.text = "SvetoslavGTA — демо-игра на Godot Engine • v1.0"
