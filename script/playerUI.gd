extends CanvasLayer

# ==============================================================================
# playerUI.gd
# ==============================================================================

@export var mano: Marker3D = null
@export var jugador: CharacterBody3D
# INTERFAZ PC
@onready var pc_ui: Control = $pcUI
@onready var pc_municion_label: Label = $pcUI/Municion/HBoxContainer/Municion
@onready var pc_reserva_label: Label = $pcUI/Municion/HBoxContainer/Reserva
@onready var pc_ronda_label: Label = $pcUI/Ronda/Label
@onready var pc_puntuacion_label: Label = $pcUI/Puntacion/CenterContainer/HBoxContainer/Puntuacion
@onready var pc_interaccion_label: Label = $pcUI/interaccion
@onready var pc_bajas_label: Label = $pcUI/Bajas/HBoxContainer/Contador
# INTERFAZ MOBILE
@onready var mobile_ui: Control = $mobileUI
@onready var mobile_municion_label: Label = $mobileUI/Visuales/Municion/HBoxContainer/Municion
@onready var mobile_reserva_label: Label = $mobileUI/Visuales/Municion/HBoxContainer/Reserva
@onready var mobile_ronda_label: Label = $mobileUI/Visuales/Ronda/Label
@onready var mobile_puntuacion_label: Label = $mobileUI/Visuales/Puntacion/CenterContainer/HBoxContainer/Puntuacion
@onready var mobile_interaccion_label: Label = $mobileUI/Visuales/interaccion
@onready var mobile_bajas_label: Label = $mobileUI/Visuales/Bajas/HBoxContainer/Contador
@onready var mobile_mov_button: TextureButton = $mobileUI/Movimiento
@onready var joystick_bolita: TextureRect = $mobileUI/Movimiento/bolita
@onready var mobile_dis_button: TextureButton = $mobileUI/Disparo
@onready var mobile_rec_button: TextureButton = $mobileUI/Recarga
@onready var mobile_int_button: TextureButton = $mobileUI/Interaccion
@onready var mobile_sal_button: TextureButton = $mobileUI/Salto
# INTERFAZ GENERAL
@onready var daño_visible: TextureRect = $Daño
@onready var stamina: ProgressBar = $Stamina
var arma_equipada: Node3D = null
var es_mobile: bool = false
var municion_label: Label
var reserva_label: Label
var ronda_label: Label
var puntuacion_label: Label
var interaccion_label: Label
var bajas_label: Label
var tocando_movimiento: bool = false
var indice_dedo_mov: int = -1
var indice_dedo_disparo: int = -1
var ultimo_toque_mov_ms: int = 0
var corriendo_mobile: bool = false

func _ready() -> void:
	es_mobile = OS.has_feature("mobile")
	pc_ui.visible = not es_mobile
	mobile_ui.visible = es_mobile
	if es_mobile:
		municion_label = mobile_municion_label
		reserva_label = mobile_reserva_label
		ronda_label = mobile_ronda_label
		puntuacion_label = mobile_puntuacion_label
		interaccion_label = mobile_interaccion_label
		bajas_label = mobile_bajas_label
		conectar_controles_mobile()
	else:
		municion_label = pc_municion_label
		reserva_label = pc_reserva_label
		ronda_label = pc_ronda_label
		puntuacion_label = pc_puntuacion_label
		interaccion_label = pc_interaccion_label
		bajas_label = pc_bajas_label
	PauseMenu.pausa_cambiada.connect(func(pausado): visible = not pausado)
	await get_tree().process_frame
	var horde_manager = get_tree().get_first_node_in_group("horde_manager")
	if horde_manager:
		horde_manager.ronda_iniciada.connect(_on_ronda_iniciada)
		horde_manager.ronda_completada.connect(_on_ronda_completada)
		# Si la UI cargo cuando la ronda ya habia iniciado
		if horde_manager.ronda_actual > 0:
			ronda_label.text = str(horde_manager.ronda_actual)
			animar_ronda()
	bajas_label.text = str(GameManager.parasite_death_count)

func _process(_delta: float) -> void:
	# Efecto de sangre/daño en pantalla (usando float() para evitar division entera)
	if is_instance_valid(jugador) and jugador.salud_maxima > 0:
		var porcentaje_vida = float(jugador.salud_actual) / float(jugador.salud_maxima)
		daño_visible.modulate.a = clamp(1.0 - porcentaje_vida, 0.0, 1.0)
	# Actualizar puntaje
	puntuacion_label.text = str(GameManager.player_game_score)
	bajas_label.text = str(GameManager.parasite_death_count)
	# Actualizar municipn
	if not mano:
		return
	arma_equipada = obtener_arma()
	if arma_equipada:
		municion_label.text = str(arma_equipada.balas_actuales)
		reserva_label.text = str(arma_equipada.municion_reserva)
		if arma_equipada.balas_actuales == 0:
			municion_label.modulate = Color.FIREBRICK
		else:
			municion_label.modulate = Color.WHITE
		if arma_equipada.municion_reserva == 0:
			reserva_label.modulate = Color.FIREBRICK
		else:
			reserva_label.modulate = Color.WHITE
		reserva_label.show() # Vuelve a mostrarlo por si antes estaba oculto
	else:
		municion_label.text = "SIN ARMA"
		reserva_label.hide()
	stamina.max_value = jugador.estamina_maxima
	stamina.value = jugador.estamina_actual
	stamina.visible = jugador.estamina_actual < jugador.estamina_maxima
	if jugador.texto_interaccion != "":
		interaccion_label.visible = true
		if es_mobile:
			interaccion_label.text = jugador.texto_interaccion
			mobile_int_button.visible = true
		else:
			interaccion_label.text = "[E] " + jugador.texto_interaccion
	else:
		interaccion_label.visible = false
		if es_mobile:
			mobile_int_button.visible = false

func obtener_arma() -> Node3D:
	if is_instance_valid(arma_equipada) and arma_equipada.visible:
		return arma_equipada
	for hijo in mano.get_children():
		if hijo.visible and "balas_actuales" in hijo:
			return hijo
	return null

func animar_ronda(parpadear: bool = false, duracion: float = 0.6) -> void:
	ronda_label.pivot_offset = ronda_label.size / 2.0
	var color_base = ronda_label.modulate
	var tween = create_tween()
	if parpadear:
		for i in range(int(duracion / 0.6)):
			tween.tween_property(ronda_label, "modulate", Color.WHITE * 1.5, 0.3)
			tween.tween_property(ronda_label, "modulate", color_base, 0.3)
	else:
		ronda_label.scale = Vector2(1.8, 1.8)
		ronda_label.modulate = Color.WHITE * 2.0
		tween.set_parallel(true)
		tween.tween_property(ronda_label, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(ronda_label, "modulate", color_base, 0.6)

func conectar_controles_mobile() -> void:
	mobile_dis_button.focus_mode = Control.FOCUS_NONE
	mobile_rec_button.focus_mode = Control.FOCUS_NONE
	mobile_int_button.focus_mode = Control.FOCUS_NONE
	mobile_mov_button.focus_mode = Control.FOCUS_NONE
	mobile_sal_button.focus_mode = Control.FOCUS_NONE
	if is_instance_valid(joystick_bolita):
		joystick_bolita.mouse_filter = Control.MOUSE_FILTER_IGNORE
		centrar_bolita_joystick.call_deferred()
	mobile_dis_button.gui_input.connect(_on_disparo_gui_input)
	mobile_rec_button.gui_input.connect(_on_recarga_gui_input)
	mobile_int_button.gui_input.connect(_on_interaccion_gui_input)
	mobile_sal_button.gui_input.connect(_on_salto_gui_input)
	mobile_mov_button.gui_input.connect(_on_movimiento_gui_input)

func centrar_bolita_joystick() -> void:
	if is_instance_valid(joystick_bolita):
		var centro := mobile_mov_button.size / 2.0
		joystick_bolita.position = centro - (joystick_bolita.size / 2.0)
		joystick_bolita.modulate = Color.WHITE

func _on_disparo_gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		mobile_dis_button.accept_event()
		if event.pressed and indice_dedo_disparo == -1:
			indice_dedo_disparo = event.index
			Input.action_press("disparo_mobile")
		elif not event.pressed and event.index == indice_dedo_disparo:
			indice_dedo_disparo = -1
			Input.action_release("disparo_mobile")
	elif event is InputEventScreenDrag and event.index == indice_dedo_disparo:
		mobile_dis_button.accept_event()
		if is_instance_valid(jugador):
			var relativo_seguro: Vector2 = event.relative.clamp(Vector2(-50.0, -50.0), Vector2(50.0, 50.0))
			jugador.rotar_camara(relativo_seguro, jugador.sensibilidad_touch)

func _on_recarga_gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		mobile_rec_button.accept_event()
		var accion := InputEventAction.new()
		accion.action = "recarga"
		accion.pressed = event.pressed
		Input.parse_input_event(accion)

func _on_interaccion_gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		mobile_int_button.accept_event()
		var accion := InputEventAction.new()
		accion.action = "interaccion"
		accion.pressed = event.pressed
		Input.parse_input_event(accion)

func _on_salto_gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		mobile_sal_button.accept_event()
		var accion := InputEventAction.new()
		accion.action = "salto"
		accion.pressed = event.pressed
		Input.parse_input_event(accion)

func _on_movimiento_gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		mobile_mov_button.accept_event()
		if event.pressed and indice_dedo_mov == -1:
			indice_dedo_mov = event.index
			var ahora := Time.get_ticks_msec()
			# Si el segundo toque ocurre en menos de 300 ms, activa sprint
			if ahora - ultimo_toque_mov_ms <= 300:
				corriendo_mobile = true
				Input.action_press("correr")
			ultimo_toque_mov_ms = ahora
			actualizar_direccion_joystick(event.position)
		elif not event.pressed and event.index == indice_dedo_mov:
			indice_dedo_mov = -1
			soltar_direccion_joystick()
	elif event is InputEventScreenDrag and event.index == indice_dedo_mov:
		mobile_mov_button.accept_event()
		actualizar_direccion_joystick(event.position)

func actualizar_direccion_joystick(pos_local: Vector2) -> void:
	var centro := mobile_mov_button.size / 2.0
	var radio := minf(centro.x, centro.y)
	var vector_dedo := pos_local - centro
	var delta := vector_dedo / radio
	# Mover la bolita limitada dentro del circulo del joystick
	if is_instance_valid(joystick_bolita):
		var max_desplazamiento := maxf(0.0, radio - (joystick_bolita.size.x * 0.5))
		var offset_visual := vector_dedo.limit_length(max_desplazamiento)
		joystick_bolita.position = centro + offset_visual - (joystick_bolita.size / 2.0)
		joystick_bolita.modulate = Color(0.54, 0.146, 0.198, 1.0) if corriendo_mobile else Color.WHITE
	var zona_muerta := 0.2
	if delta.y < -zona_muerta:
		Input.action_press("delante", clamp(-delta.y, 0.0, 1.0))
	else:
		Input.action_release("delante")
	if delta.y > zona_muerta:
		Input.action_press("atras", clamp(delta.y, 0.0, 1.0))
	else:
		Input.action_release("atras")
	if delta.x < -zona_muerta:
		Input.action_press("izquierda", clamp(-delta.x, 0.0, 1.0))
	else:
		Input.action_release("izquierda")
	if delta.x > zona_muerta:
		Input.action_press("derecha", clamp(delta.x, 0.0, 1.0))
	else:
		Input.action_release("derecha")

func soltar_direccion_joystick() -> void:
	Input.action_release("delante")
	Input.action_release("atras")
	Input.action_release("izquierda")
	Input.action_release("derecha")
	if corriendo_mobile:
		corriendo_mobile = false
		Input.action_release("correr")
	centrar_bolita_joystick()

# ==============================================================================
# Señales de HordeManager
# ==============================================================================

func _on_ronda_iniciada(numero_ronda: int, _total_zombies: int) -> void:
	ronda_label.text = str(numero_ronda)
	animar_ronda()

func _on_ronda_completada(_numero_ronda: int, tiempo_espera: float) -> void:
	animar_ronda(true, tiempo_espera)

# ==============================================================================
# Interfaz
# ==============================================================================

func _unhandled_input(event: InputEvent) -> void:
	if PauseMenu.is_paused:
		return
	if Input.is_action_just_pressed("ocultar_ui"):
		visible = not visible
