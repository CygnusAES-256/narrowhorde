extends Node3D

@export var precio_por_bala: int = 2
@export var texto_base = "Comprar municion [ %d ]"
@export var texto_llena: String = "Municion llena"
var texto: String:
	get:
		return obtener_texto_actual()

func _ready() -> void:
	add_to_group("interactuable")

func interactuar(player: Node) -> void:
	var arma := obtener_arma_jugador(player)
	if not arma:
		return
	var faltante := calcular_faltante(arma)
	if faltante <= 0:
		return
	var costo_total := faltante * precio_por_bala
	if GameManager.player_game_score >= costo_total:
		if player and player.has_method("llenar_arma") and player.llenar_arma():
			GameManager.player_game_score -= costo_total

func obtener_arma_jugador(player_ref: Node = null) -> Node:
	var player := player_ref if is_instance_valid(player_ref) else get_tree().get_first_node_in_group("jugador")
	if not player:
		return null
	if player.has_method("obtener_arma_equipada"):
		return player.obtener_arma_equipada()
	var mano := player.get_node_or_null("Camera3D/Hand")
	if mano and mano.get_child_count() > 0:
		return mano.get_child(0)
	return player.get("arma_actual")

func calcular_faltante(arma: Node) -> int:
	if not arma:
		return 0
	var max_res: int = int(arma.get("municion_max"))
	var act_res: int = int(arma.get("municion_reserva"))
	return maxi(0, max_res - act_res)

func calcular_costo(arma: Node) -> int:
	return calcular_faltante(arma) * precio_por_bala

func obtener_texto_actual() -> String:
	var arma := obtener_arma_jugador()
	if not arma:
		return ""
	var faltante := calcular_faltante(arma)
	if faltante <= 0:
		return texto_llena
	return texto_base % calcular_costo(arma)
