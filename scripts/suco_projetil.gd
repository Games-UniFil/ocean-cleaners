extends Area2D
## Respingo de suco disparado pela caixinha. Voa em linha reta e fere o tubarão.
##
## O ponto (0,0) deste nó é a ponta ("cabeça") do respingo: é ali que fica a área
## de colisão, então o dano acontece quando a ponta do suco encosta no tubarão.
##
## Quadros da imagem suco_projetil_sheet.png (4 colunas x 3 linhas, da esquerda p/ direita):
##   0-2  : a gota nasce na boca da caixinha
##   3-4  : voando (esticada, alterna entre os dois)
##   5-8  : bate e espalha
##   9-11 : gotinhas se dissolvendo

var velocity: Vector2 = Vector2.ZERO
var damage: int = 8
var lifetime: float = 3.0

const ESCALA: float = 0.7

# Impacto (explosão no tubarão)
const ESCALA_IMPACTO: float = 1.9      # o respingo cresce até ESCALA * isto quando bate
const RECUO_IMPACTO: float = 12.0      # quão perto do centro do tubarão o suco explode (menor = mais dentro)
const ALTURA_CORPO: float = 35.0       # altura do centro do corpo do tubarão
const GOTAS_IMPACTO: int = 26          # gotinhas que saem voando na explosão
const COR_SUCO := Color(1.0, 0.62, 0.08)
const COR_SUCO_CLARA := Color(1.0, 0.86, 0.38)

const PASSO_NASCER: float = 0.05   # tempo de cada quadro 0-2
const PASSO_VOO: float = 0.07      # tempo de cada quadro 3-4 (em loop)
const PASSO_IMPACTO: float = 0.06  # tempo de cada quadro do impacto
const QUADROS_NASCER: int = 3

# Ao acertar o tubarão: bate, espalha e dissolve. Se só acabar o tempo: só dissolve.
const QUADROS_ACERTO: Array[int] = [5, 6, 7, 8, 9, 10, 11]
const QUADROS_FIM_DO_TEMPO: Array[int] = [9, 10, 11]

@onready var sprite: Sprite2D = $Sprite2D

var _tempo: float = 0.0
var _acabou: bool = false
static var _textura_gota: Texture2D = null


func _ready() -> void:
	body_entered.connect(_on_body_entered)

	# A arte já aponta para a direita, então é só girar para a direção do tiro
	sprite.rotation = velocity.angle()
	sprite.scale = Vector2.ONE * ESCALA
	sprite.frame = 0


func _physics_process(delta: float) -> void:
	if _acabou:
		return

	_tempo += delta
	position += velocity * delta
	_atualizar_quadro()

	lifetime -= delta
	if lifetime <= 0.0:
		_terminar(QUADROS_FIM_DO_TEMPO)


func _atualizar_quadro() -> void:
	var fim_nascer: float = QUADROS_NASCER * PASSO_NASCER
	if _tempo < fim_nascer:
		sprite.frame = int(_tempo / PASSO_NASCER)
	else:
		sprite.frame = QUADROS_NASCER + int((_tempo - fim_nascer) / PASSO_VOO) % 2


func _on_body_entered(body: Node) -> void:
	if _acabou or not body.is_in_group("player"):
		return

	if body.has_method("take_damage"):
		body.take_damage(damage)

	# Explode MAIS PERTO: em vez de parar na borda do tubarão, a ponta do suco avança
	# até perto do centro do corpo dele (e a arte passa a ser desenhada por cima).
	var dir: Vector2 = velocity.normalized()
	if body is Node2D:
		var centro: Vector2 = (body as Node2D).global_position + Vector2(0, -ALTURA_CORPO)
		global_position = centro - dir * RECUO_IMPACTO
	z_index = 5

	Sons.tocar("gota_splat", global_position)
	_efeito_impacto()
	_terminar(QUADROS_ACERTO)


# Explosão chamativa: o respingo "estoura" (cresce rápido e brilha) e solta gotinhas
func _efeito_impacto() -> void:
	sprite.scale = Vector2.ONE * ESCALA * 1.2
	sprite.modulate = Color(2.2, 1.9, 1.3) # clarão no começo

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(sprite, "scale", Vector2.ONE * ESCALA * ESCALA_IMPACTO, 0.12) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(sprite, "modulate", Color.WHITE, 0.2)

	var cena := get_tree().current_scene
	if cena == null:
		return

	var gotas := CPUParticles2D.new()
	gotas.texture = _pegar_textura_gota()
	gotas.one_shot = true
	gotas.explosiveness = 1.0
	gotas.amount = GOTAS_IMPACTO
	gotas.lifetime = 0.55
	gotas.spread = 180.0
	gotas.gravity = Vector2.ZERO
	gotas.initial_velocity_min = 110.0
	gotas.initial_velocity_max = 320.0
	gotas.damping_min = 180.0
	gotas.damping_max = 300.0
	gotas.scale_amount_min = 0.4
	gotas.scale_amount_max = 1.2
	var g := Gradient.new()
	g.colors = PackedColorArray([
		Color(COR_SUCO_CLARA.r, COR_SUCO_CLARA.g, COR_SUCO_CLARA.b, 1.0),
		Color(COR_SUCO.r, COR_SUCO.g, COR_SUCO.b, 0.9),
		Color(COR_SUCO.r * 0.9, COR_SUCO.g * 0.6, 0.0, 0.0),
	])
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	gotas.color_ramp = g
	gotas.z_index = 6
	cena.add_child(gotas)
	gotas.global_position = global_position
	gotas.finished.connect(gotas.queue_free)
	gotas.emitting = true


static func _pegar_textura_gota() -> Texture2D:
	if _textura_gota == null:
		var g := Gradient.new()
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		g.offsets = PackedFloat32Array([0.0, 0.55, 0.72])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 24
		t.height = 24
		_textura_gota = t
	return _textura_gota


# Para o tiro e toca a animação final quadro a quadro; depois some
func _terminar(quadros: Array[int]) -> void:
	_acabou = true
	set_deferred("monitoring", false)

	for q in quadros:
		sprite.frame = q
		await get_tree().create_timer(PASSO_IMPACTO).timeout
		if not is_instance_valid(self):
			return

	queue_free()
