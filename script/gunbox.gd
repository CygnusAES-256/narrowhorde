extends StaticBody3D

@export var precio: int = 950
@export var texto_abrir: String = "Abrir caja misteriosa [ %d ]"
@export var texto_recoger: String = "Tomar %s"
@export_group("Tiempos")
@export var tiempo_ruleta: float = 3.5
@export var tiempo_espera_recoger: float = 7.0
@export var altura_subida: float = 0.55
var armas: Dictionary = {
	"Pistola01": preload("res://scene/guns/weapon01.tscn"),
	"Subfusil01": preload("res://scene/guns/weapon02.tscn"),
	"Rifle01": preload("res://scene/guns/weapon03.tscn"),
	"Rifle02": preload("res://scene/guns/weapon04.tscn"),
	"Laser01": preload("res://scene/guns/weapon05.tscn")
}
@onready var tapa: Node3D = $gunbox/Tapa
@onready var marcador_arma: Marker3D = $Marker3D
@onready var luz: OmniLight3D = $OmniLight3D

enum Estado { CERRADA, GIRANDO, LISTA }
var estado: Estado = Estado.CERRADA

var nombre_arma_actual: String = ""
var escena_arma_actual: PackedScene = null
var modelo_visual_actual: Node3D = null
var pos_inicial_marcador: Vector3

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
		if GameManager.player_game_score >= precio and not armas.is_empty():
			GameManager.player_game_score -= precio
			iniciar_ruleta()
	elif estado == Estado.LISTA:
		entregar_arma(player)

func iniciar_ruleta() -> void:
	estado = Estado.GIRANDO
	if luz:
		luz.visible = true
	# Abrir tapa (ajusta el eje X/Z o signo si abre hacia el otro lado)
	if tapa:
		var tween_tapa = create_tween()
		tween_tapa.tween_property(tapa, "rotation_degrees:x", -75.0, 0.5)\
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# Subir el Marker3D mientras gira
	if marcador_arma:
		marcador_arma.position = pos_inicial_marcador
		var tween_subida = create_tween()
		tween_subida.tween_property(marcador_arma, "position:y", pos_inicial_marcador.y + altura_subida, tiempo_ruleta)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	# Ciclar armas aleatoriamente con la misma probabilidad
	var nombres := armas.keys()
	var transcurrido := 0.0
	var intervalo := 0.14
	while transcurrido < tiempo_ruleta:
		var elegida: String = nombres.pick_random()
		mostrar_preview_arma(elegida)
		await get_tree().create_timer(intervalo).timeout
		transcurrido += intervalo
	# Arma final lista para tomar
	estado = Estado.LISTA
	var arma_ganadora := escena_arma_actual
	# Si el jugador no la recoge a tiempo, se cierra y se pierde
	await get_tree().create_timer(tiempo_espera_recoger).timeout
	if estado == Estado.LISTA and escena_arma_actual == arma_ganadora:
		cerrar_caja()

func mostrar_preview_arma(nombre: String) -> void:
	if is_instance_valid(modelo_visual_actual):
		modelo_visual_actual.queue_free()
	nombre_arma_actual = nombre
	escena_arma_actual = armas[nombre]
	modelo_visual_actual = escena_arma_actual.instantiate()
	# Quitar el script para que no dispare ni busque al jugador
	modelo_visual_actual.set_script(null)
	# Hacerla mas pequeña
	modelo_visual_actual.scale = Vector3.ONE * 0.45
	# Ocultar el nodo Fuego (esto oculta tanto la malla como su OmniLight3)
	var fuego_preview = modelo_visual_actual.get_node_or_null("Fuego")
	if fuego_preview:
		fuego_preview.hide()
	if marcador_arma:
		marcador_arma.add_child(modelo_visual_actual)

func entregar_arma(player: Node) -> void:
	if escena_arma_actual and player.has_method("equipar_nueva_arma"):
		player.equipar_nueva_arma(escena_arma_actual)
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
		var tween_cerrar = create_tween()
		tween_cerrar.tween_property(tapa, "rotation_degrees:x", 0.0, 0.45)\
			.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
