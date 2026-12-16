extends Node3D

@export var precio: int = 500
@export var texto_base = "Comprar municion [ %d ]"
var texto: String:
	get:
		return texto_base % precio

func _ready() -> void:
	add_to_group("interactuable")

func interactuar(player: Node) -> void:
	if GameManager.player_game_score >= precio:
		if player.llenar_arma():
			GameManager.player_game_score -= precio
