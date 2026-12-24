extends Node

var player_name: String = "Игрок"

# --- машины ---
const CAR_MODELS := {
	"zhiguli": "res://assets/sedan.glb",                    # Жигули (дефолт)
	"bmw": "res://assets/car.glb",                          # BMW
	"lambo": "res://assets/lamborghini_huracan.glb",        # Ламборгини
}
const CAR_NAMES := {
	"zhiguli": "Жигули",
	"bmw": "BMW",
	"lambo": "Ламборгини",
}
const CAR_PRICES := {
	"zhiguli": 0,     # дефолтная, даётся бесплатно
	"bmw": 250,       # цена в монетах
	"lambo": 500,     # самая дорогая
}
const DEFAULT_CAR := "zhiguli"

var owned_cars: Array = [DEFAULT_CAR]
var current_car: String = DEFAULT_CAR

const SAVE_PATH := "user://game_state.cfg"

func _ready() -> void:
	_load()

func owns_car(car_id: String) -> bool:
	return car_id in owned_cars

func buy_car(car_id: String) -> void:
	if not (car_id in owned_cars):
		owned_cars.append(car_id)
	_save()

func set_current_car(car_id: String) -> void:
	if car_id in owned_cars:
		current_car = car_id
		_save()

func _save() -> void:
	var cf := ConfigFile.new()
	cf.set_value("cars", "owned", owned_cars)
	cf.set_value("cars", "current", current_car)
	cf.save(SAVE_PATH)

func _load() -> void:
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) != OK:
		return
	var owned = cf.get_value("cars", "owned", [DEFAULT_CAR])
	if owned is Array:
		owned_cars = owned
	var cur = cf.get_value("cars", "current", DEFAULT_CAR)
	if cur is String and cur in owned_cars:
		current_car = cur
