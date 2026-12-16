@tool
extends Node3D

# ==============================================================================
# gun3D.gd
# Script de renderizado y logica del arma
# ==============================================================================

@export_group("Sonido")
@export var sonido_vacio: AudioStream
@export var sonido_recarga: AudioStream
@export var sonido_rafaga: AudioStream
@export var sonido_individual: AudioStream
@onready var reproductor: AudioStreamPlayer3D = $AudioStreamPlayer3D
@export_group("Caracteristicas")
@export var daño: int = 12
@export var automatica: bool = false
@export var cadencia: float = 0.1
@export var cargador: int = 12
@export var municion_max: int = 96
@export var tiempo_recarga: float = 2.0
@onready var raycast: RayCast3D
var balas_actuales: int
var municion_reserva: int
var puede_disparar: bool = true
var clic_previo: bool = false
var cambiando: bool = false
var recargando: bool = false
@export_group("Retroceso")
@export var retroceso_arma: float = 0.08
@export var retroceso_camara: float = 2.0
@export var suavizado_retroceso: float = 12.0
var camara: Camera3D
var pos_inicial: Vector3
@export_group("Textura")
@export var textura: Texture2D:
	set(valor):
		textura = valor
		actualizar_mallas()
@export var fuego: Texture2D:
	set(valor):
		fuego = valor
		actualizar_mallas()
@export var grosor: float = 0.05:
	set(valor):
		grosor = valor
		actualizar_mallas()
@export var tamano_pixel: float = 0.05:
	set(valor):
		tamano_pixel = valor
		actualizar_mallas()
@onready var mesh_fuego: MeshInstance3D = get_node_or_null("Fuego")
@export_group("Animaciones")
@export var rotacion_sprint: Vector3 = Vector3(-15.0, 45.0, -25.0) # Grados: cruza el arma frente al pecho
@export var offset_sprint: Vector3 = Vector3(-0.15, -0.08, 0.05) # Desplazamiento al correr
@export var velocidad_anim_sprint: float = 10.0
@export var amplitud_bob_arma: float = 0.012 # Balanceo al caminar/correr
var jugador: CharacterBody3D
var rot_inicial: Vector3
var tiempo_bob_arma: float = 0.0

# ==============================================================================
# RENDERIZADO
# ==============================================================================

func actualizar_mallas() -> void:
	var mesh_instance = get_node_or_null("MeshInstance3D")
	if mesh_instance and textura:
		mesh_instance.mesh = generar_mallas(textura)
	var nodo_fuego = get_node_or_null("Fuego")
	if nodo_fuego and fuego:
		nodo_fuego.mesh = generar_mallas(fuego, true)

func generar_mallas(tex: Texture2D, emisivo: bool = false) -> ArrayMesh:
	if not tex:
		return null
	var img = tex.get_image()
	if not img:
		return null
	var ancho = img.get_width()
	var alto = img.get_height()
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Centrar el pivote del arma
	var offset_x = (ancho * tamano_pixel) / 2.0
	var offset_y = (alto * tamano_pixel) / 2.0
	var z_frente = grosor / 2.0
	var z_atras = -grosor / 2.0
	for y in range(alto):
		for x in range(ancho):
			var color = img.get_pixel(x, y)
			if color.a < 0.5: # Ignorar píxeles transparentes
				continue
			st.set_color(color)
			var x0 = x * tamano_pixel - offset_x
			var x1 = (x + 1) * tamano_pixel - offset_x
			# Invertir Y porque en imagenes 0 es arriba y en 3D +Y es arriba
			var y0 = (alto - y) * tamano_pixel - offset_y
			var y1 = (alto - y - 1) * tamano_pixel - offset_y
			# Cara Frontal (+Z)
			_agregar_quad(st, Vector3(x0, y0, z_frente), Vector3(x1, y0, z_frente), Vector3(x1, y1, z_frente), Vector3(x0, y1, z_frente), Vector3.BACK)
			# Cara Trasera (-Z)
			_agregar_quad(st, Vector3(x1, y0, z_atras), Vector3(x0, y0, z_atras), Vector3(x0, y1, z_atras), Vector3(x1, y1, z_atras), Vector3.FORWARD)
			# Bordes (solo si el pixel vecino esta vacio o fuera de rango)
			if x == 0 or img.get_pixel(x - 1, y).a < 0.5: # Izquierda
				_agregar_quad(st, Vector3(x0, y0, z_atras), Vector3(x0, y0, z_frente), Vector3(x0, y1, z_frente), Vector3(x0, y1, z_atras), Vector3.LEFT)
			if x == ancho - 1 or img.get_pixel(x + 1, y).a < 0.5: # Derecha
				_agregar_quad(st, Vector3(x1, y0, z_frente), Vector3(x1, y0, z_atras), Vector3(x1, y1, z_atras), Vector3(x1, y1, z_frente), Vector3.RIGHT)
			if y == 0 or img.get_pixel(x, y - 1).a < 0.5: # Arriba
				_agregar_quad(st, Vector3(x0, y0, z_atras), Vector3(x1, y0, z_atras), Vector3(x1, y0, z_frente), Vector3(x0, y0, z_frente), Vector3.UP)
			if y == alto - 1 or img.get_pixel(x, y + 1).a < 0.5: # Abajo
				_agregar_quad(st, Vector3(x0, y1, z_frente), Vector3(x1, y1, z_frente), Vector3(x1, y1, z_atras), Vector3(x0, y1, z_atras), Vector3.DOWN)
	var malla = st.commit()
	# Crear material para leer los colores de los vertices
	var material = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.45 # Evita brillos plasticos excesivos
	if emisivo:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	malla.surface_set_material(0, material)
	return malla

func _agregar_quad(st: SurfaceTool, v0: Vector3, v1: Vector3, v2: Vector3, v3: Vector3, normal: Vector3):
	st.set_normal(normal)
	st.add_vertex(v0)
	st.add_vertex(v1)
	st.add_vertex(v2)
	st.add_vertex(v0)
	st.add_vertex(v2)
	st.add_vertex(v3)

# ==============================================================================
# Disparo
# ==============================================================================

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	balas_actuales = cargador
	municion_reserva = municion_max
	pos_inicial = position
	rot_inicial = rotation_degrees
	if mesh_fuego:
		mesh_fuego.hide()
	_conectar_jugador.call_deferred()

func _conectar_jugador() -> void:
	jugador = get_tree().get_first_node_in_group("jugador")
	if jugador:
		camara = jugador.get_node("Camera3D")
		raycast = jugador.get_node("Camera3D/RayCast3D")

func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var corriendo := false
	var velocidad_horiz := 0.0
	if jugador:
		# No aplica pose de sprint si esta recargando
		corriendo = jugador.get("esprintando") == true and not recargando
		velocidad_horiz = Vector2(jugador.velocity.x, jugador.velocity.z).length()
	# Animacion de posicion y rotacion
	if not recargando and not cambiando:
		var pos_objetivo := pos_inicial
		var rot_objetivo := rot_inicial
		if corriendo:
			pos_objetivo += offset_sprint
			rot_objetivo = rot_inicial + rotacion_sprint
		# Balanceo de pasos en el arma
		if jugador and jugador.is_on_floor() and velocidad_horiz > 0.5:
			var mult := 1.6 if corriendo else 1.0
			tiempo_bob_arma += delta * velocidad_horiz * 2.2 * mult
			pos_objetivo.y += sin(tiempo_bob_arma) * amplitud_bob_arma * mult
			pos_objetivo.x += cos(tiempo_bob_arma * 0.5) * amplitud_bob_arma * mult
		else:
			tiempo_bob_arma = 0.0
		position = position.lerp(pos_objetivo, velocidad_anim_sprint * delta)
		rotation_degrees = rotation_degrees.lerp(rot_objetivo, velocidad_anim_sprint * delta)
	# Bloqueo de disparo mientras corre o tiene el mouse libre
	var bloqueo_input := (not OS.has_feature("mobile") and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED)
	var clic_actual := Input.is_action_pressed("disparo_mobile") if OS.has_feature("mobile") else Input.is_action_pressed("click_izquierdo")
	if bloqueo_input or corriendo or recargando or cambiando:
		clic_previo = clic_actual
		return
	if automatica:
		if clic_actual and puede_disparar and not recargando:
			disparar_arma()
	else:
		if clic_actual and not clic_previo and puede_disparar and not recargando:
			disparar_arma()
	clic_previo = clic_actual

func _unhandled_input(event: InputEvent) -> void:
	if not OS.has_feature("mobile") and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if recargando or cambiando:
		return
	if event.is_action_pressed("recarga"):
		recargar()

func disparar_arma() -> void:
	if balas_actuales <= 0:
		reproductor.stream = sonido_vacio
		reproductor.play()
		#print("SIN MUNICION")
		return
	puede_disparar = false
	balas_actuales -= 1
	mostrar_fuego()
	position.z += retroceso_arma
	if camara:
		camara.rotation.x = clamp(camara.rotation.x + deg_to_rad(retroceso_camara), deg_to_rad(-85), deg_to_rad(85))
	if raycast and raycast.is_colliding():
		var objetivo = raycast.get_collider()
		var punto_impacto = raycast.get_collision_point()
		if objetivo.has_method("recibir_daño"):
			objetivo.recibir_daño(daño)
	if automatica:
		reproductor.stream = sonido_rafaga
		reproductor.play()
	else:
		reproductor.stream = sonido_individual
		reproductor.play()
	await get_tree().create_timer(cadencia).timeout
	puede_disparar = true

func recargar() -> void:
	if balas_actuales == cargador or municion_reserva <= 0:
		return
	recargando = true
	rotation_degrees = rot_inicial
	if sonido_recarga and reproductor:
		reproductor.stream = sonido_recarga
		reproductor.play()
	var tiempo_mov = tiempo_recarga * 0.25
	var tween_bajar = create_tween()
	tween_bajar.tween_property(self, "position:y", pos_inicial.y - 1, tiempo_mov).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await get_tree().create_timer(tiempo_recarga - tiempo_mov).timeout
	var balas_necesarias = cargador - balas_actuales
	var balas_a_cargar = min(balas_necesarias, municion_reserva)
	balas_actuales += balas_a_cargar
	municion_reserva -= balas_a_cargar
	var tween_subir = create_tween()
	tween_subir.tween_property(self, "position:y", pos_inicial.y, tiempo_mov).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tween_subir.finished
	recargando = false

func guardar_arma(duracion: float = 0.18) -> void:
	cambiando = true
	puede_disparar = false
	var tween = create_tween().set_parallel(true)
	tween.tween_property(self, "position:y", pos_inicial.y - 0.8, duracion)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_property(self, "rotation_degrees:x", rot_inicial.x - 25.0, duracion)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tween.finished

func sacar_arma(duracion: float = 0.22) -> void:
	cambiando = true
	puede_disparar = false
	# Empieza escondida abajo y un poco inclinada
	position.y = pos_inicial.y - 0.8
	rotation_degrees.x = rot_inicial.x - 25.0
	var tween = create_tween().set_parallel(true)
	tween.tween_property(self, "position:y", pos_inicial.y, duracion)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "rotation_degrees:x", rot_inicial.x, duracion)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tween.finished
	cambiando = false
	puede_disparar = true

func mostrar_fuego() -> void:
	if not mesh_fuego:
		return
	mesh_fuego.show()
	await get_tree().create_timer(0.05).timeout
	mesh_fuego.hide()

# ==============================================================================
# Interaccion
# ==============================================================================

func llenar_municion() -> bool:
	if municion_reserva == municion_max:
		return false
	municion_reserva = municion_max
	return true
