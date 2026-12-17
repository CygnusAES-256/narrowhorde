extends StaticBody3D

@export var precio: int = 950
@export var texto_abrir: String = "Abrir caja misteriosa [ %d ]"
@export var texto_recoger: String = "Tomar %s"
@export_group("Tiempos")
@export var tiempo_ruleta: float = 3.5
@export var tiempo_espera_recoger: float = 7.0
@export var altura_subida: float = 0.55

@export var armas_config: Array[Dictionary] = [
	{ "nombre": "P99", "escena": preload("res://scene/guns/weapon01.tscn"), "peso": 35 },
	{ "nombre": "Raptor", "escena": preload("res://scene/guns/weapon02.tscn"), "peso": 25 },
	{ "nombre": "Bastion", "escena": preload("res://scene/guns/weapon03.tscn"), "peso": 20 },
	{ "nombre": "Titan MK4", "escena": preload("res://scene/guns/weapon04.tscn"), "peso": 14 },
	{ "nombre": "Helios-X", "escena": preload("res://scene/guns/weapon05.tscn"), "peso": 6 }
]

@onready var tapa: Node3D = $gunbox/Tapa
@onready var marcador_arma: Marker3D = $Marker3D
@onready var luz: OmniLight3D = $OmniLight3D

enum Estado { CERRADA, GIRANDO, LISTA }
var estado: Estado = Estado.CERRADA

var nombre_arma_actual: String = ""
var escena_arma_actual: PackedScene = null
var modelo_visual_actual: Node3D = null
var pos_inicial_marcador: Vector3
var _id_ruleta: int = 0

var texto: String:
	get:
		match estado:
			Estado.CERRADA:
				return texto_abrir % precio
			Estado.LISTA:
				return texto_recoger % nombre_arma_actual
			_:
				return ""

func _ready() -> void:
	add_to_group("interactuable")
	if marcador_arma:
		pos_inicial_marcador = marcador_arma.position
	if luz:
		luz.visible = false

func interactuar(player: Node) -> void:
	if estado == Estado.CERRADA:
		var validas := _armas_validas()
		if GameManager.player_game_score >= precio and not validas.is_empty():
			GameManager.player_game_score -= precio
			iniciar_ruleta()
	elif estado == Estado.LISTA:
		entregar_arma(player)

func _armas_validas() -> Array[Dictionary]:
	var resultado: Array[Dictionary] = []
	for item in armas_config:
		if item.get("escena") != null and int(item.get("peso", 0)) > 0:
			resultado.append(item)
	return resultado

func _elegir_arma_ponderada(pool: Array[Dictionary]) -> Dictionary:
	var peso_total := 0
	for item in pool:
		peso_total += int(item.get("peso", 1))
	var roll := randi_range(1, max(1, peso_total))
	var acumulado := 0
	for item in pool:
		acumulado += int(item.get("peso", 1))
		if roll <= acumulado:
			return item
	return pool[0]

func iniciar_ruleta() -> void:
	_id_ruleta += 1
	var token := _id_ruleta
	estado = Estado.GIRANDO
	if luz:
		luz.visible = true
	if tapa:
		var tween_tapa := create_tween()
		tween_tapa.tween_property(tapa, "rotation_degrees:x", -75.0, 0.5)\
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if marcador_arma:
		marcador_arma.position = pos_inicial_marcador
		var tween_subida := create_tween()
		tween_subida.tween_property(marcador_arma, "position:y", pos_inicial_marcador.y + altura_subida, tiempo_ruleta)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	var pool := _armas_validas()
	var transcurrido := 0.0
	var intervalo := 0.14
	while transcurrido < tiempo_ruleta:
		if token != _id_ruleta or not is_inside_tree():
			return
		var elegida := _elegir_arma_ponderada(pool)
		mostrar_preview_arma(str(elegida.get("nombre", "Arma")), elegida.get("escena"))
		await get_tree().create_timer(intervalo).timeout
		transcurrido += intervalo
	if token != _id_ruleta or not is_inside_tree():
		return
	estado = Estado.LISTA
	var arma_ganadora := escena_arma_actual
	await get_tree().create_timer(tiempo_espera_recoger).timeout
	if token == _id_ruleta and estado == Estado.LISTA and escena_arma_actual == arma_ganadora:
		cerrar_caja()

func mostrar_preview_arma(nombre: String, escena: PackedScene) -> void:
	if not escena:
		return
	if is_instance_valid(modelo_visual_actual):
		modelo_visual_actual.queue_free()
	nombre_arma_actual = nombre
	escena_arma_actual = escena
	modelo_visual_actual = escena_arma_actual.instantiate()
	modelo_visual_actual.set_script(null)
	modelo_visual_actual.scale = Vector3.ONE * 0.45
	var fuego_preview := modelo_visual_actual.get_node_or_null("Fuego")
	if fuego_preview:
		fuego_preview.hide()
	if marcador_arma:
		marcador_arma.add_child(modelo_visual_actual)

func entregar_arma(player: Node) -> void:
	if escena_arma_actual and player and player.has_method("equipar_nueva_arma"):
		player.equipar_nueva_arma(escena_arma_actual)
	_id_ruleta += 1
	cerrar_caja()

func cerrar_caja() -> void:
	estado = Estado.CERRADA
	nombre_arma_actual = ""
	escena_arma_actual = null
	if is_instance_valid(modelo_visual_actual):
		modelo_visual_actual.queue_free()
	if marcador_arma:
		marcador_arma.position = pos_inicial_marcador
	if luz:
		luz.visible = false
	if tapa:
		var tween_cerrar := create_tween()
		tween_cerrar.tween_property(tapa, "rotation_degrees:x", 0.0, 0.45)\
			.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
