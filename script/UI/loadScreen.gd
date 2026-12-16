extends Control

@onready var fondo_preview: TextureRect = $Fondo
@onready var label_nombre: Label = $nombreLabel
@onready var barra_progreso: ProgressBar = $ProgressBar

var ruta_objetivo: String = ""
var progreso: Array = []

func _ready() -> void:
	# Leer los datos del mapa desde GameManager
	var datos: Dictionary = GameManager.MAPAS_DATA[GameManager.mapa_actual_id]
	label_nombre.text = datos["nombre"]
	# Elige una imagen al azar de la lista de ese mapa
	var lista_imagenes: Array = datos["imagenes"]
	if not lista_imagenes.is_empty():
		fondo_preview.texture = lista_imagenes.pick_random()
	# Iniciar la carga asincrona del mapa
	ruta_objetivo = datos["ruta_escena"]
	ResourceLoader.load_threaded_request(ruta_objetivo)

func _process(_delta: float) -> void:
	if ruta_objetivo == "":
		return
	var estado = ResourceLoader.load_threaded_get_status(ruta_objetivo, progreso)
	if estado == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		barra_progreso.value = progreso[0] * 100.0
	elif estado == ResourceLoader.THREAD_LOAD_LOADED:
		barra_progreso.value = 100.0
		var escena_cargada = ResourceLoader.load_threaded_get(ruta_objetivo)
		set_process(false)
		await get_tree().create_timer(5).timeout
		GameManager.juego_activo = true
		get_tree().change_scene_to_packed(escena_cargada)
