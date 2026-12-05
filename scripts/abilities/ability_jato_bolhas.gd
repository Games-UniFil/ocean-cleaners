extends Node
## Habilidade "Jato de Bolhas": dispara um projétil em direção ao inimigo
## mais próximo, em intervalos regulares.

const BOLHA_SCENE := preload("res://scenes/abilities/bolha.tscn")

@export var cooldown: float = 1.6
@export var dano_proprio: int = 10
@export var projectile_speed: float = 420.0
@export var player_path: NodePath

# Aumentada pelo upgrade de alcance: projétil maior e que percorre mais distância
var escala_projetil: float = 1.0

# Na build "Bolhudo" a bolha é o ataque PRINCIPAL: mais rápida, mais forte, sai da
# ponta da varinha e o upgrade do principal soma bolhas por disparo (em leque).
var principal: bool = false
const COOLDOWN_PRINCIPAL: float = 1.15
const DANO_PRINCIPAL: int = 12
const ABERTURA_LEQUE_GRAUS: float = 13.0

@onready var player: Player = get_node(player_path) as Player
@onready var timer: Timer = $Timer


func _ready() -> void:
	timer.wait_time = cooldown
	timer.one_shot = false
	timer.timeout.connect(_on_timeout)
	timer.start()


func _on_timeout() -> void:
	if not is_instance_valid(player):
		return

	if player.is_dead():
		return

	# Só dispara depois de o jogador desbloquear este ataque
	if player.has_method("tem_ataque") and not player.tem_ataque("bolha"):
		return

	var alvo: Node2D = player.find_nearest_enemy()
	if alvo == null:
		return

	if not principal:
		_disparar(alvo.global_position)
		return

	# Principal: tubarão conjura e solta 1 + upgrades bolhas, abertas em leque
	player.animar_disparo(alvo.global_position)
	var origem: Vector2 = player.ponta_da_varinha()
	var direcao: Vector2 = origem.direction_to(alvo.global_position + Vector2(0, -30))
	var total: int = 1 + player.golpes_extras
	for i in total:
		var desvio: float = (i - (total - 1) / 2.0) * deg_to_rad(ABERTURA_LEQUE_GRAUS)
		_disparar(origem + direcao.rotated(desvio) * 100.0, origem)


func virar_principal() -> void:
	principal = true
	cooldown = COOLDOWN_PRINCIPAL
	dano_proprio = DANO_PRINCIPAL
	timer.wait_time = cooldown
	set_meta("cooldown_base", cooldown) # a cadência de ataque calcula a partir daqui


func _disparar(alvo_posicao: Vector2, origem = null) -> void:
	if not is_instance_valid(player):
		return

	var saida: Vector2 = player.global_position if origem == null else origem
	Sons.tocar("bolha_disparo") # várias bolhas no mesmo instante tocam um som só
	var bolha := BOLHA_SCENE.instantiate()

	bolha.scale = Vector2.ONE * escala_projetil
	bolha.lifetime *= escala_projetil

	get_tree().current_scene.add_child(bolha)

	bolha.global_position = saida

	# Soma o dano base do Player ao dano próprio desta habilidade
	bolha.damage = player.attack_damage + dano_proprio

	# Define a direção e a velocidade do projétil
	bolha.velocity = (
		saida.direction_to(alvo_posicao)
		* projectile_speed
	)
