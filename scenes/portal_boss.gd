extends Node2D
class_name PortalBoss
## Portal que leva à arena do boss. Criado por código pelo GerenciadorInimigos.
## Abre com uma animação, gira até o jogador encostar e então avisa (jogador_entrou).

signal jogador_entrou

const TEXTURA: Texture2D = preload("res://assets/portal_boss_sheet.png")
const QUADROS: int = 8
const ESCALA: float = 0.62          # tamanho padrão do portal na tela

# Tamanho deste portal (o da torre é menor, para caber na passagem)
var escala: float = ESCALA
const FPS_GIRO: float = 12.0        # velocidade da animação de giro
const RAIO_ATIVACAO: float = 75.0   # distância mínima (pixels) para o jogador "entrar"
# Corpo do tubarão (círculo de colisão dele, no player.tscn) e uma folguinha:
# basta o corpo ENCOSTAR na parte visível do portal para entrar
const CENTRO_CORPO_JOGADOR := Vector2(1.0, -33.0)
const RAIO_CORPO_JOGADOR: float = 28.0
const FOLGA_TOQUE: float = 14.0

var _sprite: Sprite2D
var _girando: bool = false
var _ativo: bool = false
var _tempo: float = 0.0


func _ready() -> void:
	z_index = 3

	_sprite = Sprite2D.new()
	_sprite.texture = TEXTURA
	_sprite.hframes = QUADROS
	_sprite.vframes = 1
	_sprite.frame = 0   # o quadro 0 (buraco escuro) é a "abertura"
	_sprite.scale = Vector2.ZERO
	_sprite.modulate.a = 0.0
	add_child(_sprite)

	# Abertura: cresce com um "pulinho" e aparece
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(_sprite, "scale", Vector2.ONE * escala, 0.8)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_sprite, "modulate:a", 1.0, 0.5)
	tween.set_parallel(false)
	tween.tween_interval(0.25)
	tween.tween_callback(_comecar_giro)


func _comecar_giro() -> void:
	_girando = true
	_ativo = true


func _process(delta: float) -> void:
	if not _girando:
		return
	# Do quadro 1 ao 7 em loop
	_tempo += delta * FPS_GIRO
	_sprite.frame = 1 + int(_tempo) % (QUADROS - 1)


func _physics_process(_delta: float) -> void:
	if not _ativo:
		return

	var jogador := get_tree().get_first_node_in_group("player") as Node2D
	if jogador == null or not is_instance_valid(jogador):
		return

	# Encostou: o corpo do tubarão toca o redemoinho visível do portal
	var raio_visivel: float = TEXTURA.get_width() / float(QUADROS) * escala * 0.42
	var alcance: float = maxf(RAIO_ATIVACAO, raio_visivel + RAIO_CORPO_JOGADOR + FOLGA_TOQUE)
	var centro_jogador: Vector2 = jogador.global_position + CENTRO_CORPO_JOGADOR
	if global_position.distance_to(centro_jogador) <= alcance:
		_ativo = false
		jogador_entrou.emit()


# O portal some (chamado depois que o jogador atravessa)
func desaparecer() -> void:
	_ativo = false
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(_sprite, "scale", Vector2.ZERO, 0.45)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_property(_sprite, "modulate:a", 0.0, 0.45)
	tween.set_parallel(false)
	tween.tween_callback(queue_free)
