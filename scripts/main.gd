extends Node3D

var score := 0
@onready var score_label: Label = $UI/ScoreLabel

func _ready():
	_update_score()
	for coin in get_tree().get_nodes_in_group("coins"):
		coin.collected.connect(_on_coin_collected)

func _on_coin_collected():
	score += 1
	_update_score()
	# show win message when no coins left
	await get_tree().process_frame
	var remaining: int = get_tree().get_nodes_in_group("coins").size()
	if remaining == 0:
		score_label.text = "Счёт: %d  |  Ты собрал все монеты! Нажми Esc для мыши." % score

func _update_score():
	score_label.text = "Счёт: %d  |  WASD — ходить, Space — прыжок, мышь — смотреть" % score
