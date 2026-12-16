extends CharacterBody3D

# ==============================================================================
# hostil.gd
# Script de movimiento, pathfinding, combate y salud del enemigo escalable
# ==============================================================================

@export_group("Caracteristicas")
@export var salud_maxima: int = 20
@export var velocidad: float = 1
@export var aceleracion: float = 8.0
@export var velocidad_rotacion: float = 10.0
@export var puntos: int = 5
@export_group("Combate")
@export var daño_ataque: int = 48
@export var rango_ataque: float = 1.6
@export var cadencia_ataque: float = 1.2
@export_group("Sonido")
@export var sonido_ataque: AudioStream
@export var sonido_daño: AudioStream
@export var sonido_muerte: AudioStream
@export var sonido_impacto: AudioStream
@export_group("Visuales")
@export var textura: Texture2D
@export var frames_horizontales: int = 2
@export var velocidad_animacion: float = 0.25 # Segundos entre cada frame
@export var grosor: float = 0.08
@export var tamano_pixel: float = 0.03
# Nodos
@onready var agente: NavigationAgent3D = $NavigationAgent3D
@onready var reproductor: AudioStreamPlayer3D = get_node_or_null("AudioStreamPlayer3D")
@onready var mesh_instance: MeshInstance3D = $Textura

static var _cache_mallas: Dictionary = {}
static var _material_compartido: StandardMaterial3D = null

var salud_actual: int
var muerto: bool = false
var puede_atacar: bool = true
var objetivo_jugador: Node3D = null
var timer_ruta: float = 0.0
var gravedad: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var tiempo_atorado: float = 0.0
var ultima_pos_plana: Vector2 = Vector2.ZERO
var _timer_anim: float = 0.0
var _mallas_frames: Array[ArrayMesh] = []
var _frame_actual: int = 0
var _ultima_pos_objetivo: Vector3 = Vector3(INF, INF, INF)

func _ready() -> void:
	add_to_group("zombies")
	configurar_sprite()
	agente.target_desired_distance = 0.5
	salud_actual = salud_maxima
	agente.path_max_distance = 2.0
	timer_ruta = randf_range(0.0, 0.25)
	var jugadores := get_tree().get_nodes_in_group("jugador")
	if jugadores.size() > 0:
		objetivo_jugador = jugadores[0]
	# Esperar 1 frame de fisicas a que NavigationServer3D sincronice la malla
	await get_tree().physics_frame
	if not is_instance_valid(self) or not is_inside_tree():
		return
	if GameManager:
		agente.target_position = GameManager.player_position

func _physics_process(delta: float) -> void:
	if muerto:
		return
	if global_position.y < -15.0:
		morir()
		return
	# Aplicar gravedad
	if not is_on_floor():
		velocity.y -= gravedad * delta
	# Actualizar destino hacia GameManager.player_position cada 0.25s solo si el jugador se movio
	timer_ruta -= delta
	if timer_ruta <= 0.0:
		timer_ruta = 0.25
		if GameManager and GameManager.player_position.distance_squared_to(_ultima_pos_objetivo) > 0.16:
			_ultima_pos_objetivo = GameManager.player_position
			var mapa_nav := agente.get_navigation_map()
			if mapa_nav.is_valid():
				agente.target_position = NavigationServer3D.map_get_closest_point(mapa_nav, GameManager.player_position)
			else:
				agente.target_position = GameManager.player_position
	# Calcular distancia plana al jugador sin instanciar Vector3
	var dx := GameManager.player_position.x - global_position.x
	var dz := GameManager.player_position.z - global_position.z
	var distancia_sq := dx * dx + dz * dz
	var diferencia_altura := absf(global_position.y - GameManager.player_position.y)
	if distancia_sq <= rango_ataque * rango_ataque and diferencia_altura < 1.8:
		# Frenar y atacar cuando esta al alcance
		velocity.x = lerp(velocity.x, 0.0, aceleracion * delta)
		velocity.z = lerp(velocity.z, 0.0, aceleracion * delta)
		_mirar_hacia(GameManager.player_position, delta)
		if puede_atacar:
			atacar()
	elif not agente.is_navigation_finished():
		# Caminar hacia el siguiente punto de la ruta
		var siguiente_punto := agente.get_next_path_position()
		var direccion := siguiente_punto - global_position
		animar_caminata(delta)
		direccion.y = 0.0
		if direccion.length_squared() > 0.001:
			direccion = direccion.normalized()
		# Destrabar si se queda atorado contra un marco o esquina
		var pos_actual_plana := Vector2(global_position.x, global_position.z)
		if pos_actual_plana.distance_squared_to(ultima_pos_plana) < 0.0004:
			tiempo_atorado += delta
			if tiempo_atorado > 0.8:
				var lateral := Vector3(-direccion.z, 0.0, direccion.x) * (1.0 if randf() > 0.5 else -1.0)
				direccion = (direccion + lateral * 0.8).normalized()
				tiempo_atorado = 0.0
		else:
			tiempo_atorado = 0.0
			ultima_pos_plana = pos_actual_plana
		velocity.x = lerp(velocity.x, direccion.x * velocidad, aceleracion * delta)
		velocity.z = lerp(velocity.z, direccion.z * velocidad, aceleracion * delta)
		_mirar_hacia(siguiente_punto, delta)
	else:
		velocity.x = lerp(velocity.x, 0.0, aceleracion * delta)
		velocity.z = lerp(velocity.z, 0.0, aceleracion * delta)
	move_and_slide()

func _mirar_hacia(punto: Vector3, delta: float) -> void:
	var dir_x := punto.x - global_position.x
	var dir_z := punto.z - global_position.z
	if dir_x * dir_x + dir_z * dir_z > 0.001:
		var angulo_objetivo := atan2(-dir_x, -dir_z)
		rotation.y = lerp_angle(rotation.y, angulo_objetivo, velocidad_rotacion * delta)

# ==============================================================================
# Combate y Salud
# ==============================================================================

func atacar() -> void:
	puede_atacar = false
	if not is_instance_valid(objetivo_jugador):
		var jugadores := get_tree().get_nodes_in_group("jugador")
		if jugadores.size() > 0:
			objetivo_jugador = jugadores[0]
	if sonido_ataque and reproductor:
		reproductor.stream = sonido_ataque
		reproductor.play()
	# Pequeña anticipacion para que el jugador pueda esquivar
	await get_tree().create_timer(0.3).timeout
	# Verificar que el zombie siga vivo y dentro de la escena activa
	if not is_instance_valid(self) or not is_inside_tree() or muerto:
		return
	# Comprobar distancia plana Y altura antes de golpear
	if is_instance_valid(objetivo_jugador) and objetivo_jugador.is_inside_tree():
		var dist_plana := Vector2(global_position.x, global_position.z).distance_to(
			Vector2(objetivo_jugador.global_position.x, objetivo_jugador.global_position.z)
		)
		var dif_altura := absf(global_position.y - objetivo_jugador.global_position.y)
		if dist_plana <= rango_ataque + 0.4 and dif_altura < 1.8:
			if objetivo_jugador.has_method("recibir_daño"):
				objetivo_jugador.recibir_daño(daño_ataque)
	# Esperar el resto del tiempo de recarga (cadencia)
	var tiempo_restante := maxf(0.1, cadencia_ataque - 0.3)
	await get_tree().create_timer(tiempo_restante).timeout
	if not is_instance_valid(self) or not is_inside_tree() or muerto:
		return
	puede_atacar = true

func recibir_daño(cantidad: float) -> void:
	if muerto:
		return
	if sonido_impacto:
		var reproductor_impacto := AudioStreamPlayer.new()
		reproductor_impacto.volume_db = 5
		reproductor_impacto.stream = sonido_impacto
		reproductor_impacto.finished.connect(reproductor_impacto.queue_free)
		add_child(reproductor_impacto)
		reproductor_impacto.play()
	salud_actual -= int(round(cantidad))
	GameManager.player_game_score += puntos
	if salud_actual <= 0:
		morir()
	else:
		if sonido_daño and reproductor:
			reproductor.stream = sonido_daño
			reproductor.play()

func escalar_estadisticas(multiplicador: float) -> void:
	salud_maxima = int(round(salud_maxima * multiplicador))
	salud_actual = salud_maxima

func morir() -> void:
	if muerto:
		return
	muerto = true
	remove_from_group("zombies")
	GameManager.parasite_death_count += 1
	if is_inside_tree():
		get_tree().call_group("horde_manager", "zombie_muerto")
	# Desactivar colisiones para que los disparos y otros zombies no choquen con el cadaver
	$CollisionShape3D.set_deferred("disabled", true)
	if sonido_muerte and reproductor:
		reproductor.stream = sonido_muerte
		reproductor.play()
	# Animacion simple de caida hacia atras antes de eliminar el nodo
	var tween := create_tween()
	tween.tween_property(self, "rotation:x", deg_to_rad(90), 0.35).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	await tween.finished
	if not is_instance_valid(self) or not is_inside_tree():
		return
	await get_tree().create_timer(1.5).timeout
	if is_instance_valid(self):
		queue_free()

# ==============================================================================
# Cuerpo 2D render (Greedy Meshing + Cache)
# ==============================================================================

func configurar_sprite() -> void:
	if not mesh_instance or not textura:
		return
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var clave_cache := "%s_%d_%.3f_%.3f" % [textura.resource_path, frames_horizontales, grosor, tamano_pixel]
	if _cache_mallas.has(clave_cache):
		_mallas_frames = _cache_mallas[clave_cache]
		if _mallas_frames.size() > 0:
			mesh_instance.mesh = _mallas_frames[0]
		return
	_mallas_frames.clear()
	var img_completa := textura.get_image()
	if not img_completa:
		return
	if img_completa.is_compressed():
		img_completa.decompress()
	if img_completa.get_format() != Image.FORMAT_RGBA8:
		img_completa.convert(Image.FORMAT_RGBA8)
	var ancho_frame := img_completa.get_width() / frames_horizontales
	var alto_frame := img_completa.get_height()
	if not _material_compartido:
		_material_compartido = StandardMaterial3D.new()
		_material_compartido.vertex_color_use_as_albedo = true
		_material_compartido.roughness = 0.6
	var frames_generados: Array[ArrayMesh] = []
	for i in range(frames_horizontales):
		var region := Rect2i(i * ancho_frame, 0, ancho_frame, alto_frame)
		var sub_img := img_completa.get_region(region)
		var malla := _generar_malla_greedy(sub_img, _material_compartido)
		frames_generados.append(malla)
	_cache_mallas[clave_cache] = frames_generados
	_mallas_frames = frames_generados
	if _mallas_frames.size() > 0:
		mesh_instance.mesh = _mallas_frames[0]

func _generar_malla_greedy(img: Image, material: StandardMaterial3D) -> ArrayMesh:
	var ancho := img.get_width()
	var alto := img.get_height()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var offset_x := (ancho * tamano_pixel) / 2.0
	var z_frente := grosor / 2.0
	var z_atras := -grosor / 2.0
	# Preleer colores en un arreglo plano para evitar llamadas repetidas a get_pixel
	var total_celdas := ancho * alto
	var colores: Array[Color] = []
	var solidos := PackedByteArray()
	colores.resize(total_celdas)
	solidos.resize(total_celdas)
	for y in range(alto):
		for x in range(ancho):
			var idx := y * ancho + x
			var c := img.get_pixel(x, y)
			colores[idx] = c
			solidos[idx] = 1 if c.a >= 0.5 else 0
	# Greedy Meshing 2D para Caras Frontal y Trasera
	var visitados := PackedByteArray()
	visitados.resize(total_celdas)
	for y in range(alto):
		for x in range(ancho):
			var idx := y * ancho + x
			if solidos[idx] == 0 or visitados[idx] == 1:
				continue
			var color_base := colores[idx]
			# Expandir ancho (w) hacia la derecha mientras sea el mismo color
			var w := 1
			while x + w < ancho:
				var idx_der := y * ancho + (x + w)
				if solidos[idx_der] == 1 and visitados[idx_der] == 0 and colores[idx_der].is_equal_approx(color_base):
					w += 1
				else:
					break
			# Expandir alto (h) hacia abajo mientras toda la fila coincida
			var h := 1
			var expandir_alto := true
			while y + h < alto and expandir_alto:
				for k in range(w):
					var idx_abajo := (y + h) * ancho + (x + k)
					if solidos[idx_abajo] == 0 or visitados[idx_abajo] == 1 or not colores[idx_abajo].is_equal_approx(color_base):
						expandir_alto = false
						break
				if expandir_alto:
					h += 1
			# Marcar rectangulo completo como visitado
			for dy in range(h):
				for dx in range(w):
					visitados[(y + dy) * ancho + (x + dx)] = 1
			st.set_color(color_base)
			var x0 := x * tamano_pixel - offset_x
			var x1 := (x + w) * tamano_pixel - offset_x
			var y0 := (alto - y) * tamano_pixel
			var y1 := (alto - (y + h)) * tamano_pixel
			_agregar_quad(st, Vector3(x0, y0, z_frente), Vector3(x1, y0, z_frente), Vector3(x1, y1, z_frente), Vector3(x0, y1, z_frente), Vector3.BACK)
			_agregar_quad(st, Vector3(x1, y0, z_atras), Vector3(x0, y0, z_atras), Vector3(x0, y1, z_atras), Vector3(x1, y1, z_atras), Vector3.FORWARD)
	# Greedy Meshing 1D para Bordes Horizontales (Arriba y Abajo)
	for y in range(alto):
		var x := 0
		while x < ancho:
			var idx := y * ancho + x
			if solidos[idx] == 1 and (y == 0 or solidos[(y - 1) * ancho + x] == 0):
				var c := colores[idx]
				var w := 1
				while x + w < ancho:
					var idx_sig := y * ancho + (x + w)
					if solidos[idx_sig] == 1 and (y == 0 or solidos[(y - 1) * ancho + (x + w)] == 0) and colores[idx_sig].is_equal_approx(c):
						w += 1
					else:
						break
				st.set_color(c)
				var x0 := x * tamano_pixel - offset_x
				var x1 := (x + w) * tamano_pixel - offset_x
				var y0 := (alto - y) * tamano_pixel
				_agregar_quad(st, Vector3(x0, y0, z_atras), Vector3(x1, y0, z_atras), Vector3(x1, y0, z_frente), Vector3(x0, y0, z_frente), Vector3.UP)
				x += w
			else:
				x += 1
		x = 0
		while x < ancho:
			var idx := y * ancho + x
			if solidos[idx] == 1 and (y == alto - 1 or solidos[(y + 1) * ancho + x] == 0):
				var c := colores[idx]
				var w := 1
				while x + w < ancho:
					var idx_sig := y * ancho + (x + w)
					if solidos[idx_sig] == 1 and (y == alto - 1 or solidos[(y + 1) * ancho + (x + w)] == 0) and colores[idx_sig].is_equal_approx(c):
						w += 1
					else:
						break
				st.set_color(c)
				var x0 := x * tamano_pixel - offset_x
				var x1 := (x + w) * tamano_pixel - offset_x
				var y1 := (alto - y - 1) * tamano_pixel
				_agregar_quad(st, Vector3(x0, y1, z_frente), Vector3(x1, y1, z_frente), Vector3(x1, y1, z_atras), Vector3(x0, y1, z_atras), Vector3.DOWN)
				x += w
			else:
				x += 1
	# Greedy Meshing 1D para Bordes Verticales (Izquierda y Derecha)
	for x in range(ancho):
		var y := 0
		while y < alto:
			var idx := y * ancho + x
			if solidos[idx] == 1 and (x == 0 or solidos[y * ancho + (x - 1)] == 0):
				var c := colores[idx]
				var h := 1
				while y + h < alto:
					var idx_sig := (y + h) * ancho + x
					if solidos[idx_sig] == 1 and (x == 0 or solidos[(y + h) * ancho + (x - 1)] == 0) and colores[idx_sig].is_equal_approx(c):
						h += 1
					else:
						break
				st.set_color(c)
				var x0 := x * tamano_pixel - offset_x
				var y0 := (alto - y) * tamano_pixel
				var y1 := (alto - (y + h)) * tamano_pixel
				_agregar_quad(st, Vector3(x0, y0, z_atras), Vector3(x0, y0, z_frente), Vector3(x0, y1, z_frente), Vector3(x0, y1, z_atras), Vector3.LEFT)
				y += h
			else:
				y += 1
		y = 0
		while y < alto:
			var idx := y * ancho + x
			if solidos[idx] == 1 and (x == ancho - 1 or solidos[y * ancho + (x + 1)] == 0):
				var c := colores[idx]
				var h := 1
				while y + h < alto:
					var idx_sig := (y + h) * ancho + x
					if solidos[idx_sig] == 1 and (x == ancho - 1 or solidos[(y + h) * ancho + (x + 1)] == 0) and colores[idx_sig].is_equal_approx(c):
						h += 1
					else:
						break
				st.set_color(c)
				var x1 := (x + 1) * tamano_pixel - offset_x
				var y0 := (alto - y) * tamano_pixel
				var y1 := (alto - (y + h)) * tamano_pixel
				_agregar_quad(st, Vector3(x1, y0, z_frente), Vector3(x1, y0, z_atras), Vector3(x1, y1, z_atras), Vector3(x1, y1, z_frente), Vector3.RIGHT)
				y += h
			else:
				y += 1
	var malla := st.commit()
	if malla.get_surface_count() > 0:
		malla.surface_set_material(0, material)
	return malla

func _agregar_quad(st: SurfaceTool, v0: Vector3, v1: Vector3, v2: Vector3, v3: Vector3, normal: Vector3) -> void:
	st.set_normal(normal)
	st.add_vertex(v0)
	st.add_vertex(v1)
	st.add_vertex(v2)
	st.add_vertex(v0)
	st.add_vertex(v2)
	st.add_vertex(v3)

func animar_caminata(delta: float) -> void:
	if not mesh_instance or _mallas_frames.size() <= 1:
		return
	_timer_anim += delta
	if _timer_anim >= velocidad_animacion:
		_timer_anim = 0.0
		_frame_actual = (_frame_actual + 1) % _mallas_frames.size()
		mesh_instance.mesh = _mallas_frames[_frame_actual]
