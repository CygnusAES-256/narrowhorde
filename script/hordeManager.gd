extends Node
class_name HordeManager

signal ronda_iniciada(numero_ronda: int, total_zombies: int)
signal ronda_completada(numero_ronda: int, tiempo_espera: float)
signal zombies_restantes_cambiaron(restantes: int)

@export_group("Configuración de Horda")
@export var hostil_scene: PackedScene = preload("res://scene/hostil/parasito.tscn")
@export var map_spawns: Array[Marker3D] = []
@export var zombie_multiplier: float = 1.2
@export var alive_zombies: int = 28
@export var tiempo_entre_spawns: float = 1.5
@export var tiempo_entre_rondas: float = 10.0
@export var tiempo_minimo_spawns: float = 0.35
@export var distancia_minima_spawn: float = 8.0
@export var enemigos_config: Array[Dictionary] = [
	{ "escena": preload("res://scene/hostil/parasito.tscn"), "ronda_min": 1, "peso": 70 },
	{ "escena": preload("res://scene/hostil/parasito_rapido.tscn"), "ronda_min": 5, "peso": 30 },
	{ "escena": preload("res://scene/hostil/parasito_mutado.tscn"), "ronda_min": 10, "peso": 30 }
]
@export_group("Sonidos")
@export var sonido_ronda: AudioStream = preload("res://assets/sounds/round.wav")
var ronda_actual: int = 0
var max_zombies: int = 12
var zombies_por_spawnear: int = 0
var spawneando: bool = false
var zombies_restantes_ronda: int = 0
var esperando_siguiente_ronda: bool = false

func _ready() -> void:
	add_to_group("horde_manager")
	GameManager.juego_estado_cambiado.connect(_on_juego_estado_cambiado)
	if GameManager.juego_activo:
		iniciar_siguiente_ronda()
func _on_juego_estado_cambiado(activo: bool) -> void:
	if activo and ronda_actual == 0:
		iniciar_siguiente_ronda()
func set_spawns(spawns: Array[Marker3D]) -> void:
	map_spawns = spawns
	if GameManager.juego_activo and ronda_actual == 0:
		iniciar_siguiente_ronda()

# ==============================================================================
# LÓGICA DE RONDAS
# ==============================================================================

func _contar_zombies_vivos() -> int:
	return get_tree().get_nodes_in_group("zombies").size()

func iniciar_siguiente_ronda() -> void:
	if not GameManager.juego_activo:
		return
	esperando_siguiente_ronda = false
	ronda_actual += 1
	# Tiempo entre spawns: T(R) = max(0.08, 2 * 0.95^(R-1))
	tiempo_entre_spawns = max(0.08, 2.0 * pow(0.95, ronda_actual - 1))
	# Cantidad de parasitos (curva suave R1-R9, fórmula CoD en R10+)
	if ronda_actual < 10:
		var rondas_iniciales = [6, 8, 13, 18, 24, 27, 28, 28, 29]
		max_zombies = rondas_iniciales[ronda_actual - 1]
	else:
		max_zombies = 24 + int(0.09 * pow(ronda_actual, 2))
	zombies_por_spawnear = max_zombies
	zombies_restantes_ronda = max_zombies
	ronda_iniciada.emit(ronda_actual, max_zombies)
	zombies_restantes_cambiaron.emit(zombies_restantes_ronda)
	_intentar_spawnear()

func _intentar_spawnear() -> void:
	if spawneando or not GameManager.juego_activo:
		return
	spawneando = true
	while zombies_por_spawnear > 0 and _contar_zombies_vivos() < alive_zombies:
		if not GameManager.juego_activo or map_spawns.is_empty() or (enemigos_config.is_empty() and not hostil_scene):
			break
		spawnear_zombie()
		zombies_por_spawnear -= 1
		if zombies_por_spawnear > 0:
			await get_tree().create_timer(tiempo_entre_spawns).timeout
	spawneando = false

func spawnear_zombie() -> void:
	var spawns_seguros = map_spawns.filter(
		func(s): return is_instance_valid(s) and s.global_position.distance_to(GameManager.player_position) >= distancia_minima_spawn
	)
	var punto_spawn = spawns_seguros.pick_random() if not spawns_seguros.is_empty() else map_spawns.pick_random()
	var nuevo_zombie = _elegir_enemigo().instantiate()
	get_tree().current_scene.add_child(nuevo_zombie)
	nuevo_zombie.global_position = punto_spawn.global_position
	if nuevo_zombie.has_method("escalar_estadisticas"):
		nuevo_zombie.escalar_estadisticas(_calcular_multiplicador_vida(ronda_actual))

func _calcular_multiplicador_vida(ronda: int) -> float:
	if ronda <= 1:
		return 1.0
	elif ronda < 10:
		# Sube +50% por ronda hasta llegar a 5.0x en Ronda 9
		return 1.0 + (ronda - 1) * 0.5
	else:
		# En Ronda 10 vale 5.5x (HP_R10) y de ahi escala exponencial * 1.1^(R-10)
		var mult_ronda_10 = 5.5
		return mult_ronda_10 * pow(1.1, ronda - 10)

func _elegir_enemigo() -> PackedScene:
	# Filtrar solo los enemigos desbloqueados en la ronda actual
	var disponibles = enemigos_config.filter(func(e): return ronda_actual >= e["ronda_min"] and e["escena"] != null)
	if disponibles.is_empty():
		return hostil_scene # Respaldo por si acaso
	# Sumar los pesos totales de los disponibles (70 + 30 = 100)
	var peso_total: int = 0
	for e in disponibles:
		peso_total += e["peso"]
	# Tirar un dado entre 0 y peso_total para elegir segun su probabilidad real
	var roll = randi_range(1, peso_total)
	var acumulado: int = 0
	for e in disponibles:
		acumulado += e["peso"]
		if roll <= acumulado:
			return e["escena"]
	return disponibles[0]["escena"]

func zombie_muerto() -> void:
	if not GameManager.juego_activo:
		return
	var vivos_reales = _contar_zombies_vivos()
	zombies_restantes_ronda = vivos_reales + zombies_por_spawnear
	zombies_restantes_cambiaron.emit(zombies_restantes_ronda)
	if zombies_por_spawnear > 0 and not map_spawns.is_empty():
		_intentar_spawnear()
	elif vivos_reales <= 0 and not esperando_siguiente_ronda:
		GameManager.crear_sonidos(sonido_ronda)
		esperando_siguiente_ronda = true
		ronda_completada.emit(ronda_actual, tiempo_entre_rondas)
		await get_tree().create_timer(tiempo_entre_rondas).timeout
		iniciar_siguiente_ronda()
