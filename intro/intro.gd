extends Control

@export_file("*.tscn") var next_scene: String = "res://scene/mainMenu.tscn"

@onready var logo: TextureRect = $CenterContainer/TextureRect
var _transitioning := false

func _ready() -> void:
	logo.modulate.a = 0.0
	_play_intro()

func _play_intro() -> void:
	var tween := create_tween()
	tween.tween_property(logo, "modulate:a", 1.0, 0.8).set_trans(Tween.TRANS_SINE) #transicion de tiempo (0.8)
	tween.tween_interval(1.4) # tiempo en pantalla
	tween.tween_property(logo, "modulate:a", 0.0, 0.8).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(logo.hide)
	tween.tween_callback(_go_to_menu)

func _go_to_menu() -> void:
	if _transitioning:
		return
	_transitioning = true
	logo.hide()
	logo.texture = null
	if next_scene != "" and ResourceLoader.exists(next_scene):
		get_tree().change_scene_to_file(next_scene)
