extends Node

signal juego_estado_cambiado(activo: bool)
var juego_activo: bool = false:
	set(valor):
		juego_activo = valor
		juego_estado_cambiado.emit(juego_activo)
var player_game_score: int = 0
var parasite_death_count: int = 0
var player_position: Vector3 = Vector3.ZERO
var mapa_actual_id: String = "almacen"
const MAPAS_DATA: Dictionary = {
	"almacen": {
		"nombre": "EL ALMACÉN",
		"ruta_escena": "res://scene/map/bodega/Bodega.tscn",
		"imagenes": [
			preload("res://assets/loadScreens/bodegaLoad01.png"),
		],
		"consejo": "Aprovecha el tiempo entre rondas..."
	}
}

func iniciar_carga_mapa(map_id: String) -> void:
	if MAPAS_DATA.has(map_id):
		mapa_actual_id = map_id
		get_tree().change_scene_to_file("res://scene/loadScreen.tscn")
	else:
		push_error("No existe el map_id: " + map_id)

func iniciar_partida() -> void:
	player_game_score = 0
	juego_activo = true

func terminar_partida() -> void:
	juego_activo = false

func player_coordinates(pos: Vector3) -> void:
	player_position = pos

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and not OS.has_feature("mobile"):
		if event.keycode == KEY_F1:
			tomar_captura_pantalla()

# ==============================================================================
# Sonidos globales
# ==============================================================================

func crear_sonidos(sonido: AudioStream, volumen_db: float = 0.0, variacion_pitch: float = 0.0) -> void:
	if not sonido:
		return
	var reproductor := AudioStreamPlayer.new()
	reproductor.stream = sonido
	reproductor.volume_db = volumen_db
	if variacion_pitch > 0.0:
		reproductor.pitch_scale = randf_range(1.0 - variacion_pitch, 1.0 + variacion_pitch)
	add_child(reproductor)
	reproductor.finished.connect(reproductor.queue_free)
	reproductor.play()

func guardar_estadisticas(bajas: int) -> void:
	var ruta_estadisticas := "user://estadisticas.save"
	var bajas_totales: int = 0
	if FileAccess.file_exists(ruta_estadisticas):
		var archivo = FileAccess.open(ruta_estadisticas, FileAccess.READ)
		if archivo != null:
			bajas_totales = archivo.get_64()
			archivo.close()
	bajas_totales += bajas
	var estadisticas_file = FileAccess.open(ruta_estadisticas, FileAccess.WRITE)
	if estadisticas_file != null:
		estadisticas_file.store_64(bajas_totales)
		estadisticas_file.close()
	else:
		print("ERROR DE GUARDADO: ", FileAccess.get_open_error())

func obtener_estadisticas() -> String:
	var ruta_estadisticas := "user://estadisticas.save"
	if FileAccess.file_exists(ruta_estadisticas):
		var estadisticas = FileAccess.open(ruta_estadisticas, FileAccess.READ)
		if estadisticas != null:
			var total: String
			total = str(estadisticas.get_64())
			estadisticas.close()
			return total
	return "0"

# ==============================================================================
# Otras funciones
# ==============================================================================

func tomar_captura_pantalla(nombre_prefijo: String = "screenshot") -> void:
	await RenderingServer.frame_post_draw
	var imagen := get_viewport().get_texture().get_image()
	if imagen == null:
		push_warning("No se pudo obtener la imagen del viewport.")
		return
	var dir_ruta := "res://gameScreenshots"
	var ruta_absoluta_dir := ProjectSettings.globalize_path(dir_ruta)
	DirAccess.make_dir_recursive_absolute(ruta_absoluta_dir)
	var tiempo := Time.get_datetime_string_from_system().replace(":", "-")
	var ruta_guardado := "%s/%s_%s.png" % [dir_ruta, nombre_prefijo, tiempo]
	var err := imagen.save_png(ruta_guardado)
	if err == OK:
		print("Captura guardada en: ", ProjectSettings.globalize_path(ruta_guardado))
	else:
		push_error("Error al guardar captura (código %d): %s" % [err, ruta_guardado])
