extends CanvasLayer

# ==============================================================================
# pauseMenu.gd
# ==============================================================================

signal pausa_cambiada(pausado: bool)
var is_paused: bool = false
@onready var boton_continuar: Button = $Control/Container/VBoxContainer/botonContinuar
@onready var boton_salir: Button = $Control/Container/VBoxContainer/botonSalir

func _ready() -> void:
	get_tree().set_auto_accept_quit(false)
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_manejar_retroceso()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pausa"):
		_manejar_retroceso()

# ==============================================================================
# Control de Pausa
# ==============================================================================

func _manejar_retroceso() -> void:
	if GameManager and not GameManager.juego_activo:
		return
	alternar_pausa()

func alternar_pausa() -> void:
	visible = not visible
	is_paused = visible
	get_tree().paused = visible
	pausa_cambiada.emit(is_paused)
	if not OS.has_feature("mobile"):
		if visible:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func presionar_continuar() -> void:
	alternar_pausa()

func presionar_menu() -> void:
	is_paused = false
	if GameManager and GameManager.has_method("guardar_estadisticas"):
		GameManager.guardar_estadisticas(GameManager.parasite_death_count)
		GameManager.parasite_death_count = 0
	hide()
	get_tree().paused = false
	GameManager.juego_activo = false
	pausa_cambiada.emit(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scene/mainMenu.tscn")

func presionar_salir() -> void:
	get_tree().quit()
