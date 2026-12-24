extends Control

@onready var name_edit: LineEdit = $Center/GlassPanel/VBox/InputArea/NameEdit
@onready var play_button: Button = $Center/GlassPanel/VBox/InputArea/PlayButton
@onready var hint_label: Label = $Center/GlassPanel/VBox/Footer
@onready var btn_new_game: Button = $Center/GlassPanel/VBox/MainButtons/BtnNewGame
@onready var btn_continue: Button = $Center/GlassPanel/VBox/MainButtons/BtnContinue
@onready var btn_credits: Button = $Center/GlassPanel/VBox/MainButtons/BtnCredits

func _ready():
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	name_edit.text = GameState.player_name if GameState.player_name != "" else ""
	play_button.pressed.connect(_on_play_pressed)
	name_edit.text_submitted.connect(func(_t): _on_play_pressed())
	btn_new_game.pressed.connect(_on_new_game)
	btn_continue.pressed.connect(_on_continue)
	btn_credits.pressed.connect(_on_credits)

func _on_play_pressed():
	var nick = name_edit.text.strip_edges()
	if nick == "":
		nick = "Игрок"
	GameState.player_name = nick
	get_tree().change_scene_to_file("res://scenes/loading.tscn")

func _on_new_game():
	var nick = name_edit.text.strip_edges()
	if nick == "":
		nick = "Игрок"
	GameState.player_name = nick
	get_tree().change_scene_to_file("res://scenes/loading.tscn")

func _on_continue():
	if GameState.player_name != "":
		get_tree().change_scene_to_file("res://scenes/loading.tscn")
	else:
		_on_new_game()

func _on_credits():
	# Show credits - hide input, show text
	hint_label.text = "SvetoslavGTA • Разработано в Godot Engine • 2026"
	name_edit.visible = false
	play_button.visible = false
	btn_new_game.visible = false
	btn_continue.visible = false
	btn_credits.text = "Закрыть"
	btn_credits.pressed.connect(_on_close_credits)

func _on_close_credits():
	hint_label.text = "Нажмите кнопку Play для начала игры"
	name_edit.visible = true
	play_button.visible = true
	btn_new_game.visible = true
	btn_continue.visible = true
	btn_credits.text = "Авторы"
