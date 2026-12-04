extends Inimigo
class_name InimigoElite
## Elite: grandão, resistente e rápido. Nasce a cada N abates (ver GerenciadorInimigos).
## Ataque normal: soco corpo a corpo (herdado do Inimigo).
## Ataque especial: a cada `intervalo_onda` segundos em campo, pula até onde o jogador está
## e, ao cair, solta uma onda em área. A área aparece marcada no chão antes da queda.

const TEX_ONDA: Texture2D = preload("res://assets/elite_onda_sheet.png")

@export_category("Onda (ataque especial)")
@export var intervalo_onda: float = 3.0     # segundos em campo entre uma onda e a próxima
@export var raio_onda: float = 200.0         # tamanho da área (pixels)
@export var dano_onda: int = 60
@export var distancia_max_pulo: float = 560.0 # alcance do pulo
@export var gatilho_onda: float = 750.0      # só pula se o jogador estiver a até esta distância
@export var tempo_preparo: float = 0.4      # agacha antes de pular (a área já aparece no chão)
@export var tempo_no_ar: float = 0.7
@export var altura_pulo: float = 210.0
@export var tempo_recuperacao: float = 0.45   # fica parado depois de cair

# O chão é visto de lado/inclinado: a área é uma elipse um pouco achatada
const ACHATAMENTO: float = 0.8
# Tamanho (px) da arte da onda dentro de cada quadro de 256x256 do elite_onda_sheet.png
const ONDA_CONTEUDO_PX: float = 240.0

var _tempo_onda: float = 0.0
var _dano_onda_base: int = 0
var _pulando: bool = false
var _pos_sprite_base: Vector2 = Vector2.ZERO
var _tween_pulo: Tween = null
var _aviso: Node2D = null


func _ready() -> void:
	super()
	_dano_onda_base = dano_onda
	_pos_sprite_base = sprite.position
	_tempo_onda = intervalo_onda


# Além de vida/velocidade/dano, o dano da onda também sobe com a dificuldade
func aplicar_dificuldade(mult_vida: float, mult_dano: float, mult_velocidade: float) -> void:
	super(mult_vida, mult_dano, mult_velocidade)
	dano_onda = maxi(1, roundi(_dano_onda_base * mult_dano))


func renascer(posicao_spawn: Vector2, alvo: Node2D) -> void:
	_cancelar_pulo()
	super(posicao_spawn, alvo)
	_tempo_onda = intervalo_onda


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return

	# Escondido = guardado no pool: não pode agir
	if not visible:
		set_physics_process(false)
		return

	# Durante o pulo quem manda é o tween: nada de perseguir ou socar
	if _pulando:
		return

	_tempo_onda -= delta
	if _tempo_onda <= 0.0 and not is_attacking and _pode_usar_onda():
		_iniciar_pulo()
		return

	super(delta)


func _pode_usar_onda() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	return global_position.distance_to(player.global_position) <= gatilho_onda


# ------------------------------
# Pulo + onda
# ------------------------------
func _iniciar_pulo() -> void:
	_pulando = true
	velocity = Vector2.ZERO

	# Onde vai cair: em cima do jogador (limitado ao alcance do pulo)
	var alvo: Vector2 = player.global_position
	var distancia: float = global_position.distance_to(alvo)
	if distancia > distancia_max_pulo:
		alvo = global_position + global_position.direction_to(alvo) * distancia_max_pulo

	_face_target(alvo)
	_mostrar_aviso(alvo)

	# Não bloqueia nem é bloqueado enquanto está no ar
	collision_shape.set_deferred("disabled", true)

	animation_player.play("jump_prep")

	var tween := create_tween()
	_tween_pulo = tween

	# 1) Agacha
	tween.tween_interval(tempo_preparo)

	# 2) Sobe e voa até o alvo
	tween.tween_callback(func() -> void: animation_player.play("jump_air"))
	tween.tween_property(self, "global_position", alvo, tempo_no_ar)
	# arco do pulo (só o desenho sobe; o corpo vai reto até o alvo)
	tween.parallel().tween_method(_arco_do_pulo, 0.0, 1.0, tempo_no_ar)

	# 3) Cai e solta a onda
	tween.tween_callback(_cair.bind(alvo))

	# 4) Recupera o fôlego e volta a agir
	tween.tween_interval(tempo_recuperacao)
	tween.tween_callback(_terminar_pulo)


func _arco_do_pulo(t: float) -> void:
	# parábola: 0 no chão, 1 no topo (t = 0.5), 0 no chão
	var altura: float = 4.0 * t * (1.0 - t)
	sprite.position = _pos_sprite_base + Vector2(0.0, -altura * altura_pulo)


func _cair(centro: Vector2) -> void:
	sprite.position = _pos_sprite_base
	collision_shape.set_deferred("disabled", false)
	animation_player.play("jump_land")

	_remover_aviso()
	_criar_onda(centro)

	# Dano em área (elipse achatada, igual ao desenho)
	if player != null and is_instance_valid(player) and player.has_method("take_damage"):
		var dif: Vector2 = player.global_position - centro
		dif.y /= ACHATAMENTO
		if dif.length() <= raio_onda:
			player.take_damage(dano_onda)


func _terminar_pulo() -> void:
	_pulando = false
	_tween_pulo = null
	_tempo_onda = intervalo_onda
	if state != State.DEAD:
		state = State.IDLE
		animation_player.play("idle")


# Cancela um pulo em andamento (morte ou renascimento pelo pool)
func _cancelar_pulo() -> void:
	if _tween_pulo and _tween_pulo.is_valid():
		_tween_pulo.kill()
	_tween_pulo = null
	_pulando = false
	_remover_aviso()
	if sprite:
		sprite.position = _pos_sprite_base


func _die() -> void:
	_cancelar_pulo()
	animation_player.play("death")
	super()


# ------------------------------
# Efeitos visuais da onda
# ------------------------------
func _mostrar_aviso(centro: Vector2) -> void:
	_remover_aviso()
	var cena := get_parent()
	if cena == null:
		return

	var aviso := AvisoOnda.new()
	aviso.raio = raio_onda
	aviso.scale = Vector2(1.0, ACHATAMENTO)
	aviso.z_index = 1
	aviso.global_position = centro
	cena.add_child(aviso)
	_aviso = aviso

	# O preenchimento cresce até a borda: quando chega, o elite cai
	var tween := aviso.create_tween()
	tween.tween_method(aviso.definir_progresso, 0.0, 1.0, tempo_preparo + tempo_no_ar)


func _remover_aviso() -> void:
	if _aviso and is_instance_valid(_aviso):
		_aviso.queue_free()
	_aviso = null


func _criar_onda(centro: Vector2) -> void:
	var cena := get_parent()
	if cena == null:
		return

	var onda := Sprite2D.new()
	onda.texture = TEX_ONDA
	onda.hframes = 3
	onda.vframes = 2
	onda.frame = 0
	onda.z_index = 1
	onda.global_position = centro

	var escala: float = (raio_onda * 2.0) / ONDA_CONTEUDO_PX
	onda.scale = Vector2(escala * 0.5, escala * 0.5 * ACHATAMENTO)
	cena.add_child(onda)

	var tween := onda.create_tween()
	tween.set_parallel(true)
	# passa pelos 6 quadros do desenho
	tween.tween_method(func(v: float) -> void: onda.frame = clampi(int(v), 0, 5), 0.0, 5.99, 0.75)
	# abre rápido até o tamanho cheio
	tween.tween_property(onda, "scale", Vector2(escala, escala * ACHATAMENTO), 0.3)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# some no final
	tween.tween_property(onda, "modulate:a", 0.0, 0.25).set_delay(0.55)
	tween.set_parallel(false)
	tween.tween_callback(onda.queue_free)


# Marcação no chão da área do ataque (círculo + preenchimento que cresce)
class AvisoOnda extends Node2D:
	var raio: float = 340.0
	var progresso: float = 0.0

	func definir_progresso(valor: float) -> void:
		progresso = valor
		queue_redraw()

	func _draw() -> void:
		draw_circle(Vector2.ZERO, raio, Color(1.0, 0.2, 0.1, 0.10))
		draw_circle(Vector2.ZERO, raio * progresso, Color(1.0, 0.25, 0.1, 0.22))
		draw_arc(Vector2.ZERO, raio, 0.0, TAU, 72, Color(1.0, 0.35, 0.2, 0.85), 4.0, true)
