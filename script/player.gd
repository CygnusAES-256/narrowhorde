extends CharacterBody3D

# ==============================================================================
# player.gd
# ==============================================================================
 
# Movimiento
@export_group("Movimiento")
@export var velocidad_caminar: float = 4
@export var velocidad_correr: float = 7
@export var fuerza_salto: float = 4.5
@export var aceleracion: float = 10.0
# Camara y arma
@export_group("Cámara y Arma")
@export var arma_inicial = preload("res://scene/guns/weapon01.tscn")
@export var sensibilidad_mouse: float = 0.002
@export var sensibilidad_touch: float = 0.005
@export var intensidad_sway: float = 0.0005 # Cuanto se inclina el arma al girar
@export var suavizado_sway: float = 10.0
var indice_dedo_camara: int = -1
@export_group("Estadisticas")
@export var salud_maxima: float = 100.0
@export var tiempo_espera_cura: float = 5.0
@export var velocidad_cura: float = 0.01
@export var cantidad_cura: int = 2
var salud_actual: float
var muerto: bool = false
var timer_espera: float = 0.0
var timer_tick: float = 0.0
@export_group("Sprint")
@export var estamina_maxima: float = 2.0 # Segundos que aguanta corriendo
@export var tiempo_espera_estamina: float = 2.5 # Segundos antes de empezar a recuperar
@export var velocidad_recuperacion: float = 1.2 # Qué tan rápido se recupera
var estamina_actual: float
var timer_estamina: float = 0.0
var agotado: bool = false
var esprintando: bool = false
@export_group("Dinámica de Cámara")
@export var frecuencia_bob: float = 2.2 # Ritmo de los pasos
@export var amplitud_bob_y: float = 0.04 # Subida/bajada al caminar
@export var amplitud_bob_x: float = 0.03 # Balanceo lateral al caminar
@export var inclinacion_lateral: float = 2.0 # Grados de inclinación al hacer strafe
@export var fov_normal: float = 75.0
@export var fov_sprint: float = 82.0
var posicion_inicial_camara: Vector3
var tiempo_bob: float = 0.0
var estaba_en_suelo: bool = true
var offset_aterrizaje: float = 0.0
# Nodos
@onready var camara: Camera3D = $Camera3D
@onready var mano: Marker3D = $Camera3D/Hand
@onready var ray_interactuable: RayCast3D = $Camera3D/RayInteract
var arma_actual: Node3D
var cambiando_arma: bool = false
var gravedad: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var posicion_inicial_mano: Vector3
var texto_interaccion: String = ""
var guardado: bool = false

func _ready() -> void:
	add_to_group("jugador")
	call_deferred("equipar_arma")
	estamina_actual = estamina_maxima
	salud_actual = salud_maxima
	# Capturar el cursor del mouse en el centro de la pantalla
	if not OS.has_feature("mobile"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if mano:
		posicion_inicial_mano = mano.position
	if camara:
		posicion_inicial_camara = camara.position
		camara.fov = fov_normal

func _unhandled_input(event: InputEvent) -> void:
	if muerto:
		return
	# Rotacion de camara con el mouse (PC)
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotar_camara(event.relative, sensibilidad_mouse)
	# Rotacion de camara tactil (solo en dispositivos moviles reales, ignora Emulate Touch From Mouse en PC)
	elif OS.has_feature("mobile"):
		if event is InputEventScreenTouch:
			if event.pressed and indice_dedo_camara == -1:
				indice_dedo_camara = event.index
			elif not event.pressed and event.index == indice_dedo_camara:
				indice_dedo_camara = -1
		elif event is InputEventScreenDrag and event.index == indice_dedo_camara:
			var relativo_seguro: Vector2 = event.relative.clamp(Vector2(-50.0, -50.0), Vector2(50.0, 50.0))
			rotar_camara(relativo_seguro, sensibilidad_touch)
	if event.is_action_pressed("interaccion"):
		intentar_interactuar()

func rotar_camara(relativo: Vector2, sensibilidad: float) -> void:
	# Girar todo el cuerpo izquierda/derecha
	rotate_y(-relativo.x * sensibilidad)
	# Girar solo la camara arriba/abajo y limitar para no dar la vuelta completa
	camara.rotate_x(-relativo.y * sensibilidad)
	camara.rotation.x = clamp(camara.rotation.x, deg_to_rad(-85), deg_to_rad(85))
	# Aplicar inercia visual al arma segun el movimiento
	if mano:
		mano.position.x -= relativo.x * intensidad_sway
		mano.position.y += relativo.y * intensidad_sway

func _process(delta: float) -> void:
	if not muerto and salud_actual < salud_maxima:
		if timer_espera > 0:
			timer_espera -= delta
		else:
			timer_tick -= delta
			if timer_tick <= 0:
				salud_actual = clamp(salud_actual + cantidad_cura, 0, salud_maxima)
				timer_tick = velocidad_cura

func _physics_process(delta: float) -> void:
	if muerto:
		return
	# Aplicar gravedad
	if not is_on_floor():
		velocity.y -= gravedad * delta
	# Salto 
	if Input.is_action_just_pressed("salto") and is_on_floor():
		velocity.y = fuerza_salto
	# Obtener direccion de movimiento
	var input_dir := Input.get_vector("izquierda", "derecha", "delante", "atras")
	var direccion := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	# Determinar velocidad actual
	var velocidad_objetivo := calcular_velocidad_sprint(delta, input_dir)
	# Interpolar velocidad para un movimiento fluido
	if direccion:
		velocity.x = lerp(velocity.x, direccion.x * velocidad_objetivo, aceleracion * delta)
		velocity.z = lerp(velocity.z, direccion.z * velocidad_objetivo, aceleracion * delta)
	else:
		velocity.x = lerp(velocity.x, 0.0, aceleracion * delta)
		velocity.z = lerp(velocity.z, 0.0, aceleracion * delta)
	move_and_slide()
	actualizar_dinamica_camara(delta, input_dir)
	actualizar_mensaje_interaccion()
	if GameManager:
		GameManager.player_coordinates(global_position)
	if mano:
		mano.position = mano.position.lerp(posicion_inicial_mano, suavizado_sway * delta)
	

# ==============================================================================
# Salud
# ==============================================================================

func recibir_daño(cantidad: int) -> void:
	if muerto:
		return
	timer_espera = tiempo_espera_cura
	salud_actual = clamp(salud_actual - cantidad, 0, salud_maxima)
	if salud_actual <= 0:
		morir()

func morir() -> void:
	if muerto:
		return
	muerto = true
	GameManager.juego_activo = false
	if GameManager and GameManager.has_method("guardar_estadisticas") and not guardado:
		guardado = true
		GameManager.guardar_estadisticas(GameManager.parasite_death_count)
		GameManager.parasite_death_count = 0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await get_tree().create_timer(1.5).timeout
	# Para escena de muerte jeje
	get_tree().change_scene_to_file("res://scene/mainMenu.tscn")

# ==============================================================================
# Interaccion
# ==============================================================================

func llenar_arma() -> bool:
	if mano and mano.get_child_count() > 0:
		arma_actual = mano.get_child(0)
	if arma_actual and arma_actual.has_method("llenar_municion"):
		return arma_actual.llenar_municion()
	return false

func intentar_interactuar() -> void:
	if ray_interactuable.is_colliding():
		var objeto: Node = ray_interactuable.get_collider()
		if objeto.is_in_group("interactuable") and objeto.has_method("interactuar"):
			objeto.interactuar(self)

func actualizar_mensaje_interaccion() -> void:
	if ray_interactuable.is_colliding():
		var objeto: Node = ray_interactuable.get_collider()
		if objeto.is_in_group("interactuable"):
			# Si el objeto tiene la variable "texto", la lee; si no, usa uno por defecto
			texto_interaccion = objeto.get("texto") if objeto.get("texto") != null else "Interactuar"
			return
	texto_interaccion = ""

# ==============================================================================
# Sprint 
# ==============================================================================

func calcular_velocidad_sprint(delta: float, input_dir: Vector2) -> float:
	var quiere_correr := Input.is_action_pressed("correr") and input_dir.y < -0.1 and not agotado
	if quiere_correr and estamina_actual > 0.0:
		estamina_actual -= delta
		timer_estamina = tiempo_espera_estamina
		if estamina_actual <= 0.0:
			estamina_actual = 0.0
			agotado = true # Si esta agotado debe recuperar
		esprintando = true
		return velocidad_correr
	else:
		# Si suelta Shift o esta agotado, espera el cooldown y luego recupera
		if timer_estamina > 0.0:
			timer_estamina -= delta
		elif estamina_actual < estamina_maxima:
			estamina_actual = clamp(estamina_actual + velocidad_recuperacion * delta, 0.0, estamina_maxima)
			if agotado and estamina_actual >= estamina_maxima * 0.3:
				agotado = false
		esprintando = false
		return velocidad_caminar

# ==============================================================================
# Dinamica de Camara
# ==============================================================================

func actualizar_dinamica_camara(delta: float, input_dir: Vector2) -> void:
	if not camara:
		return
	# Detectar aterrizaje
	if is_on_floor() and not estaba_en_suelo:
		offset_aterrizaje = -0.15 # Hundimiento rápido de la cámara al caer
	estaba_en_suelo = is_on_floor()
	offset_aterrizaje = lerp(offset_aterrizaje, 0.0, 10.0 * delta)
	# Headbob (solo en el suelo y moviendose)
	var velocidad_horizontal := Vector2(velocity.x, velocity.z).length()
	var pos_objetivo := posicion_inicial_camara
	pos_objetivo.y += offset_aterrizaje
	if is_on_floor() and velocidad_horizontal > 0.5:
		tiempo_bob += delta * velocidad_horizontal * frecuencia_bob
		pos_objetivo.y += sin(tiempo_bob) * amplitud_bob_y
		pos_objetivo.x += cos(tiempo_bob * 0.5) * amplitud_bob_x
	else:
		tiempo_bob = 0.0
	camara.position = camara.position.lerp(pos_objetivo, 12.0 * delta)
	# Inclinacion lateral
	var rot_z_objetivo := deg_to_rad(-input_dir.x * inclinacion_lateral)
	camara.rotation.z = lerp(camara.rotation.z, rot_z_objetivo, 10.0 * delta)
	# FOV dinamico al esprintar
	var fov_objetivo := fov_sprint if esprintando else fov_normal
	camara.fov = lerp(camara.fov, fov_objetivo, 8.0 * delta)

# ==============================================================================
# Armas
# ==============================================================================

func equipar_arma() -> void:
	if mano and arma_inicial:
		var arma: Node3D = arma_inicial.instantiate()
		arma_actual = arma
		mano.add_child(arma)
		if arma.has_method("sacar_arma"):
			arma.sacar_arma()

func equipar_nueva_arma(nueva_arma_scene: PackedScene) -> void:
	if cambiando_arma:
		return
	cambiando_arma = true
	# Guardar el arma actual si existe
	if is_instance_valid(arma_actual):
		if arma_actual.has_method("guardar_arma"):
			await arma_actual.guardar_arma()
		if is_instance_valid(arma_actual):
			arma_actual.queue_free()
	# Instanciar y sacar la nueva arma
	var nueva_arma: Node3D = nueva_arma_scene.instantiate()
	arma_actual = nueva_arma
	mano.add_child(nueva_arma)
	if nueva_arma.has_method("sacar_arma"):
		await nueva_arma.sacar_arma()
	cambiando_arma = false

func obtener_arma_equipada() -> Node:
	if mano and mano.get_child_count() > 0:
		arma_actual = mano.get_child(0)
	return arma_actual
