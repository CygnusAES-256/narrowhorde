extends Control

@onready var estadistica_bajas: Label = $Estadisticas/VBoxContainer/BajasTotales/BajasLabel
@onready var version_label: Label = $Version/Version
@onready var sfx_click: AudioStreamPlayer = $SfxClick
@onready var trans: ColorRect = $Transicion

func _ready() -> void:
	version_label.text = ProjectSettings.get_setting("application/config/version")
	if estadistica_bajas and GameManager.has_method("obtener_estadisticas"):
		var bajas_totales = GameManager.obtener_estadisticas()
		estadistica_bajas.text = bajas_totales
	conectar_sonidos_botones()
	ocultar_transicion(0.8)

func ocultar_transicion(duracion: float) -> void:
	trans.visible = true
	trans.modulate.a = 1.0
	trans.mouse_filter = Control.MOUSE_FILTER_STOP
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE)
	tween.set_ease(Tween.EASE_OUT)
	tween.tween_property(trans, "modulate:a", 0.0, duracion)
	await tween.finished
	trans.visible = false
	trans.mouse_filter = Control.MOUSE_FILTER_IGNORE

func presionar_salir() -> void:
	get_tree().quit()

func conectar_sonidos_botones() -> void:
	for boton in find_children("*", "Button", true, false):
		boton.pivot_offset = boton.size / 2.0
		boton.mouse_entered.connect(func():
			var tween_button = create_tween()
			tween_button.tween_property(boton, "scale", Vector2(1.04, 1.04), 0.08)
		)
		boton.mouse_exited.connect(func():
			var tween_button = create_tween()
			tween_button.tween_property(boton, "scale", Vector2.ONE, 0.08)
		)
		boton.pressed.connect(func(): sfx_click.play())

# ==============================================================================
# Mapas
# ==============================================================================

func _on_button_almacen_pressed() -> void:
	await get_tree().create_timer(0.12).timeout
	GameManager.iniciar_carga_mapa("almacen")
