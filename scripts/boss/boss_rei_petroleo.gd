extends CharacterBody2D
class_name BossReiPetroleo
## REI PETRÓLEO — o boss final, uma mancha de petróleo viva.
##
## Forma 1 (gosma bola): anda atrás do tubarão e ataca com MÃOS de petróleo:
##   esmagar, peteleco, agarrar, tapa e onda de petróleo.
## Ao chegar em 50% da vida ele se TRANSFORMA na forma 2.
## Forma 2 (fábrica): golpes de petróleo — jato (vômito), chuva, meteoros e colunas.
##
## Todo golpe tem fases, igual ao projétil do suco: aparece -> se prepara (antecipação,
## com aviso no chão) -> golpeia -> impacto (onda de choque, respingos, tremida) -> some.
## As animações usam as tiras com quadros intermediários (ver BossAnims).
##
## Criado por código pelo GerenciadorInimigos dentro da arena. Fica no grupo "enemies"
## para as habilidades do tubarão acertarem ele. O jogo é um loop: a cada vitória o
## gerenciador chama aplicar_ciclo() e ele volta mais forte, resistente e rápido.

signal vida_mudou(atual: int, maximo: int)
signal fase_mudou(fase: int)
signal derrotado

@export_category("Stats")
@export var max_health: int = 8000
@export var dano_contato: int = 15

@export_category("Forma 1 (gosma)")
@export var velocidade_gosma: float = 75.0
@export var dano_esmagar: int = 25
@export var dano_peteleco: int = 12
@export var dano_agarrar: int = 20
@export var dano_tapa: int = 22
@export var dano_salto: int = 26

@export_category("Forma 2 (fábrica)")
@export var velocidade_fabrica: float = 45.0
@export var dano_jato: int = 25
@export var dano_chuva: int = 18
@export var dano_meteoro: int = 20
@export var dano_coluna: int = 22
@export var dano_erupcao: int = 95   # ultra ataque (a arena inteira inunda)

const ACHATAMENTO: float = BossEfeitos.ACHATAMENTO
# Centro do corpo em relação à origem (as habilidades do tubarão miram em origem + (0,-30))
const CENTRO_CORPO: Vector2 = Vector2(0, -30)
const PES_Y: float = 80.0
const ESCALA_GOSMA: float = 1.2
const ESCALA_TRANSFORMACAO: float = 1.9
const ESCALA_FABRICA: float = 4.0     # inteiro: o pixel art fica nítido
const RAIO_GOSMA: float = 125.0
const RAIO_FABRICA: float = 220.0
const RAIO_SALTO: float = 175.0       # área do baque do pulo da gosma
const ALTURA_SALTO: float = 520.0
# Corpo da fábrica no desenho (quadro 159x158, pés em y=153): telhado em y=66, chaminés em y=42,
# paredes de x=15 a x=142. Em pixels do mundo, relativo à posição do boss:
const FAB_TELHADO_Y: float = PES_Y - 87.0 * ESCALA_FABRICA
const FAB_CHAMINE_Y: float = PES_Y - 111.0 * ESCALA_FABRICA
const FAB_MEIA_LARGURA: float = 64.0 * ESCALA_FABRICA
const SOMBRA_GOSMA: float = 165.0
const SOMBRA_FABRICA: float = 300.0
const SOMBRA_ACHATADA: float = 0.35     # igual ao desenho da BossEfeitos.Sombra
# Quanto a fábrica cresceu em relação ao tamanho antigo (2.0): ajusta boca, fumaça etc.
const K_FAB: float = ESCALA_FABRICA / 2.0
const CENTRO_JOGADOR: Vector2 = Vector2(0, -35)
const RITMO_MAXIMO: float = 2.0


enum Estado { ESPERANDO, LUTANDO, TRANSFORMANDO, MORTO }

var health: int
var fase: int = 1
var estado: Estado = Estado.ESPERANDO
var player: Node2D = null
var arena: ArenaBoss = null
# Quantas vezes ele já foi derrotado antes desta luta (0 = primeira luta)
var ciclo: int = 0
# Multiplicador de velocidade de tudo (golpes, avisos, movimento). Cresce a cada ciclo.
var ritmo: float = 1.0

var _corpo: Sprite2D
var _forma: CollisionShape2D
var _sombra: BossEfeitos.Sombra
var _pingos: CPUParticles2D
var _escala_base: float = ESCALA_GOSMA
var _squash: Vector2 = Vector2.ONE   # esticar/achatar do corpo (animado por tweens)
var _salto: float = 0.0              # altura do pulo do corpo (animado por tweens)
var _respiracao: float = 0.035
var _t: float = 0.0
var _anim: String = ""
var _anim_fps: float = 14.0
var _anim_loop: bool = true
var _anim_tempo: float = 0.0
var _anim_espelhar: bool = false
var _loop_de: int = 0              # em loop, recomeça deste quadro (a boca aberta repete só o fim da tira)
# Ultra ataque: acontece ao chegar nestas frações da vida (uma vez cada)
const ULTRA_EM: Array[float] = [0.35, 0.15]
var _ultras_feitos: int = 0
var _emendados: int = 0          # golpes emendados seguidos (combo)
# Forma 2: a fábrica fica no TOPO da arena; o tubarão só anda abaixo desta linha (y global)
var _limite_cima: float = -INF
var _barreira: StaticBody2D = null
# Expressões: até quando a cara atual (deboche etc.) fica, e controle de quando debochar
var _expressao_ate_ms: int = 0
var _proximo_deboche_ms: int = 0
var _vida_jogador_antes: int = -1
var _atacando: bool = false        # durante um golpe ele não anda
var _anim_travada: bool = false    # animação de golpe tocando no corpo
var _tremor_corpo: float = 0.0
var _cooldown: float = 2.0
# Rosnado baixo de vez em quando durante a luta (ameaça constante, sem virar spam)
const ROSNADO_INTERVALO: Vector2 = Vector2(9.0, 15.0)
var _proximo_rosnado: float = 7.0
var _ultimo_golpe: String = ""
var _contato_ate_ms: int = 0
var _dano_anim_ate_ms: int = 0
var _flash_tween: Tween
var _squash_tween: Tween
var _lentidao_aplicada: float = 0.0
var _preso_ate_ms: int = 0
var _efeitos: Array[Node] = []     # mãos/avisos vivos (somem na transformação e na morte)


# ==============================
# Preparação
# ==============================

## Chamado pelo gerenciador ANTES de pôr o boss na cena. c = vitórias anteriores.
func aplicar_ciclo(c: int, mult_vida: float, mult_dano: float, mult_ritmo: float) -> void:
	ciclo = maxi(c, 0)
	if ciclo == 0:
		return
	max_health = roundi(max_health * pow(mult_vida, ciclo))
	var fd: float = pow(mult_dano, ciclo)
	dano_contato = roundi(dano_contato * fd)
	dano_esmagar = roundi(dano_esmagar * fd)
	dano_peteleco = roundi(dano_peteleco * fd)
	dano_agarrar = roundi(dano_agarrar * fd)
	dano_tapa = roundi(dano_tapa * fd)
	dano_salto = roundi(dano_salto * fd)
	dano_jato = roundi(dano_jato * fd)
	dano_chuva = roundi(dano_chuva * fd)
	dano_meteoro = roundi(dano_meteoro * fd)
	dano_coluna = roundi(dano_coluna * fd)
	dano_erupcao = roundi(dano_erupcao * fd)
	ritmo = minf(pow(mult_ritmo, ciclo), RITMO_MAXIMO)
	velocidade_gosma *= ritmo
	velocidade_fabrica *= ritmo


func _ready() -> void:
	# Jogo visto de cima: sem "chão". No modo padrão (plataforma) um corpo que encosta
	# em cima de outro é carregado junto, como se fosse uma plataforma (arrastava os mobs/boss)
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	health = max_health
	add_to_group("enemies")
	add_to_group("boss")
	z_index = 0

	_sombra = BossEfeitos.Sombra.new()
	_sombra.raio = SOMBRA_GOSMA
	_sombra.position = Vector2(0, PES_Y - 6)
	add_child(_sombra)

	_corpo = Sprite2D.new()
	_corpo.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_corpo.position = Vector2(0, PES_Y)
	add_child(_corpo)

	# Petróleo pingando do corpo o tempo todo
	_pingos = CPUParticles2D.new()
	_pingos.texture = BossEfeitos.textura_gota()
	_pingos.amount = 10
	_pingos.lifetime = 0.7
	_pingos.local_coords = false
	_pingos.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_pingos.emission_rect_extents = Vector2(105, 30)
	_pingos.direction = Vector2.DOWN
	_pingos.spread = 10.0
	_pingos.gravity = Vector2(0, 700)
	_pingos.initial_velocity_min = 0.0
	_pingos.initial_velocity_max = 40.0
	_pingos.scale_amount_min = 0.5
	_pingos.scale_amount_max = 1.1
	var g := Gradient.new()
	g.colors = PackedColorArray([BossEfeitos.COR_PETROLEO_BRILHO, BossEfeitos.COR_PETROLEO, Color(BossEfeitos.COR_PETROLEO, 0.0)])
	g.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	_pingos.color_ramp = g
	_pingos.position = Vector2(0, PES_Y - 60)
	_pingos.z_index = 1
	add_child(_pingos)

	_forma = CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = RAIO_GOSMA
	_forma.shape = c
	_forma.position = CENTRO_CORPO
	add_child(_forma)

	_tocar("gosma_dir", 14.0, true)

	if player == null:
		player = get_tree().get_first_node_in_group("player") as Node2D


# ------------------------------
# Controle de fora (gerenciador)
# ------------------------------

## Animação de aparecer: a mancha se espalha e a gosma sobe dela
func surgir() -> void:
	var mancha := BossEfeitos.Mancha.new()
	mancha.raio = 195.0
	_cena().add_child(mancha)
	mancha.global_position = global_position + Vector2(0, PES_Y - 8)
	mancha.abrir(0.4)
	_squash = Vector2(1.5, 0.0)
	_sombra.modulate.a = 0.0
	await _esperar_real(0.35)
	_som("boss_surgir")
	BossEfeitos.respingo(_cena(), global_position + Vector2(0, PES_Y - 20), 1.6, 30)
	var tw := create_tween()
	tw.tween_property(self, "_squash", Vector2(0.75, 1.3), 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(_sombra, "modulate:a", 1.0, 0.3)
	tw.tween_property(self, "_squash", Vector2(1.2, 0.85), 0.14)
	tw.tween_property(self, "_squash", Vector2.ONE, 0.5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	mancha.fechar(0.5, 0.4)
	await tw.finished


## Começa a luta (depois da tela de apresentação)
func comecar() -> void:
	estado = Estado.LUTANDO
	_som("boss_rugido", -3.0)
	_cooldown = 1.2
	vida_mudou.emit(health, max_health)


# ==============================
# Animação do corpo
# ==============================

# fps em quadros DA TIRA (com intermediários) por segundo
func _tocar(nome: String, fps: float, loop: bool, espelhar: bool = false) -> void:
	if _anim == nome and _anim_espelhar == espelhar and loop and _anim_loop:
		_anim_fps = fps
		return
	_anim = nome
	_anim_fps = fps
	_anim_loop = loop
	_anim_tempo = 0.0
	_anim_espelhar = espelhar
	_loop_de = 0
	BossAnims.aplicar(_corpo, nome, espelhar)


## Toca uma animação do corpo inteira uma vez e espera ela acabar
func _tocar_e_esperar(nome: String, fps: float, espelhar: bool = false) -> void:
	_anim_travada = true
	_anim = ""
	_tocar(nome, fps * ritmo, false, espelhar)
	await _esperar_real(BossAnims.quadros_tira(nome) / (fps * ritmo))
	_anim_travada = false


## Passa o corpo do quadro original `de` ao `ate` (animação controlada pelo golpe)
func _corpo_quadros(nome: String, de: int, ate: int, duracao: float, espelhar: bool = false) -> Tween:
	if _anim != nome or _anim_espelhar != espelhar:
		BossAnims.aplicar(_corpo, nome, espelhar)
		_anim = nome
		_anim_espelhar = espelhar
	_anim_fps = 0.0
	return BossAnims.tocar(_corpo, duracao, de, ate)


func _process(delta: float) -> void:
	_t += delta
	# O tempo corre sempre durante a luta; se vencer no meio de um golpe, espera ele acabar
	if estado == Estado.LUTANDO:
		_proximo_rosnado -= delta
		if _proximo_rosnado <= 0.0 and not _atacando:
			_proximo_rosnado = randf_range(ROSNADO_INTERVALO.x, ROSNADO_INTERVALO.y)
			_som("boss_rosnado")
	if _anim != "" and _anim_fps > 0.0:
		_anim_tempo += delta * _anim_fps
		var n: int = _corpo.hframes
		if _anim_loop:
			_corpo.frame = _loop_de + int(_anim_tempo) % maxi(n - _loop_de, 1)
		else:
			_corpo.frame = mini(int(_anim_tempo), n - 1)

	# Corpo vivo: respira (estica e achata devagar) e treme quando está carregando algo
	var resp: float = sin(_t * TAU * 1.3) * _respiracao
	_corpo.scale = Vector2(_escala_base * _squash.x * (1.0 + resp), _escala_base * _squash.y * (1.0 - resp))
	var tremor := Vector2.ZERO
	if _tremor_corpo > 0.0:
		tremor = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _tremor_corpo
	_corpo.position = Vector2(0, PES_Y - _salto) + tremor
	# A sombra encolhe quando ele está no ar
	var no_ar: float = clampf(1.0 - _salto / 250.0, 0.4, 1.0)
	_sombra.scale = Vector2(_squash.x * no_ar, no_ar)


# ==============================
# Loop principal
# ==============================
func _physics_process(delta: float) -> void:
	_atualizar_lentidao()
	if estado == Estado.LUTANDO:
		_ver_se_debocha()

	if estado != Estado.LUTANDO:
		return
	if not _jogador_valido():
		return

	_dano_por_contato()

	if not _atacando:
		_andar()
		_cooldown -= delta
		if _cooldown <= 0.0:
			_escolher_golpe()
	else:
		velocity = Vector2.ZERO
		_corpo.rotation = lerpf(_corpo.rotation, 0.0, 0.15)


func _andar() -> void:
	var alvo: Vector2 = player.global_position
	if fase == 2:
		_parada_no_centro()
		return
	var dist: float = global_position.distance_to(alvo)
	var vel: float = velocidade_gosma if fase == 1 else velocidade_fabrica
	# Não gruda no tubarão: para a uma distância confortável
	var parar_em: float = 150.0 if fase == 1 else 260.0
	if dist > parar_em:
		velocity = velocity.lerp(global_position.direction_to(alvo) * vel, 0.08)
	else:
		velocity = velocity.lerp(Vector2.ZERO, 0.15)
	move_and_slide()

	# Inclina para o lado que anda (a fábrica "rebola" ao se arrastar)
	var incl: float = clampf(velocity.x / maxf(vel, 1.0), -1.0, 1.0) * 0.07
	if fase == 2 and velocity.length() > 5.0:
		incl += sin(_t * 9.0) * 0.04
	_corpo.rotation = lerpf(_corpo.rotation, incl, 0.12)

	if _anim_travada:
		return
	var olhando_esq: bool = alvo.x < global_position.x
	if fase == 1:
		_tocar("gosma_esq" if olhando_esq else "gosma_dir", 14.0 * ritmo, true)
	elif Time.get_ticks_msec() < _dano_anim_ate_ms:
		pass
	elif velocity.length() > 8.0:
		_tocar_virar(olhando_esq)
	else:
		_tocar("fab_idle", 12.0 * ritmo, true)


# A fábrica fica plantada no meio da arena: só respira, balança um pouco e olha o tubarão
func _parada_no_centro() -> void:
	velocity = Vector2.ZERO
	_corpo.rotation = lerpf(_corpo.rotation, sin(_t * 1.7) * 0.015, 0.1)
	if _anim_travada or Time.get_ticks_msec() < _dano_anim_ate_ms or Time.get_ticks_msec() < _expressao_ate_ms:
		return
	# Os olhos seguem o tubarão
	var dx: float = player.global_position.x - global_position.x
	var cara: String = "fab_idle"
	if dx < -140.0:
		cara = "fab_olha_esq"
	elif dx > 140.0:
		cara = "fab_olha_dir"
	_trocar_cara(cara, 12.0 * ritmo)


## Troca a animação de rosto sem a fumaça "pular" (continua do mesmo quadro)
func _trocar_cara(nome: String, fps: float) -> void:
	if _anim == nome:
		_anim_fps = fps
		return
	var tempo: float = _anim_tempo
	_tocar(nome, fps, true)
	_anim_tempo = tempo


## Quando um golpe acerta o tubarão, a fábrica debocha (pisca um olho e fecha o outro)
func _ver_se_debocha() -> void:
	if fase != 2 or not _jogador_valido() or not ("health" in player):
		return
	var vida: int = int(player.health)
	if _vida_jogador_antes >= 0 and vida < _vida_jogador_antes:
		var agora: int = Time.get_ticks_msec()
		if agora >= _proximo_deboche_ms and not _anim_travada:
			_proximo_deboche_ms = agora + 4000
			_expressao_ate_ms = agora + 950
			_anim = ""
			_tocar("fab_deboche", 12.0, false)
			_esticar(Vector2(1.06, 0.95), 0.2)
	_vida_jogador_antes = vida


# Fábrica andando: vai e volta entre os quadros do lado para onde olha (0-1 ou 2-3)
func _tocar_virar(olhando_esq: bool) -> void:
	if _anim != "fab_virar":
		BossAnims.aplicar(_corpo, "fab_virar")
		_anim = "fab_virar"
		_anim_espelhar = false
	_anim_fps = 0.0
	var a: int = BossAnims.chave("fab_virar", 0 if olhando_esq else 2)
	var b: int = BossAnims.chave("fab_virar", 1 if olhando_esq else 3)
	var vai_volta: float = 0.5 - 0.5 * cos(_t * 7.0 * ritmo)
	_corpo.frame = a + int(round(vai_volta * (b - a)))


func _dano_por_contato() -> void:
	var agora: int = Time.get_ticks_msec()
	if agora < _contato_ate_ms:
		return
	# no ar (pulo) ele não encosta em ninguém
	if _salto > 30.0:
		return
	var cj: Vector2 = _centro_jogador()
	if cj.distance_to(ponto_mais_perto(cj)) <= 30.0:
		_contato_ate_ms = agora + 1000
		player.take_damage(dano_contato)
		_esticar(Vector2(1.12, 0.9), 0.2)


func _escolher_golpe() -> void:
	var golpes: Array[String]
	if fase == 1:
		golpes = ["esmagar", "peteleco", "agarrar", "tapa", "salto"]
	else:
		# Ultra ataque ao chegar em certas frações da vida (tem prioridade)
		if _ultras_feitos < ULTRA_EM.size() and health <= max_health * ULTRA_EM[_ultras_feitos]:
			_ultras_feitos += 1
			_ultimo_golpe = "erupcao"
			_executar("erupcao")
			return
		golpes = ["jato", "chuva", "meteoros", "colunas", "espiral", "varredura"]
	golpes.erase(_ultimo_golpe)
	var golpe: String = golpes.pick_random()
	_ultimo_golpe = golpe
	_executar(golpe)


func _executar(golpe: String) -> void:
	_atacando = true
	velocity = Vector2.ZERO
	var fase_inicio: int = fase
	match golpe:
		"esmagar": await _golpe_esmagar()
		"peteleco": await _golpe_peteleco()
		"agarrar": await _golpe_agarrar()
		"tapa": await _golpe_tapa()
		"salto": await _golpe_salto()
		"jato": await _golpe_jato()
		"chuva": await _golpe_chuva()
		"meteoros": await _golpe_meteoros()
		"colunas": await _golpe_colunas()
		"espiral": await _golpe_espiral()
		"varredura": await _golpe_varredura()
		"erupcao": await _golpe_erupcao()
	if not is_instance_valid(self) or fase != fase_inicio or estado != Estado.LUTANDO:
		return
	_atacando = false
	_anim_travada = false
	_tremor_corpo = 0.0
	# Quanto menos vida, menor a pausa entre os golpes...
	var raiva: float = _raiva()
	var pausa: float = lerpf(randf_range(1.2, 1.9), randf_range(0.25, 0.45), raiva)
	# ...e mais chance de EMENDAR outro golpe logo em seguida (combo)
	if _emendados < (2 if raiva > 0.7 else 1) and randf() < raiva * 0.6:
		_emendados += 1
		pausa = 0.25
	else:
		_emendados = 0
	_cooldown = pausa / ritmo


## 0 com a vida cheia (na forma atual) até 1 quase morto: quanto menos vida, mais ataques.
## Forma 1 vai de 100% a 50% da vida; forma 2 de 50% a 0%.
func _raiva() -> float:
	var ini: float = 1.0 if fase == 1 else 0.5
	return clampf((ini - float(health) / maxf(max_health, 1.0)) / 0.5, 0.0, 1.0)


func _furioso() -> bool:
	return health <= max_health * 0.25


## true enquanto o golpe deve continuar (luta seguindo e na mesma fase)
func _segue(fase_golpe: int) -> bool:
	return is_instance_valid(self) and is_inside_tree() and estado == Estado.LUTANDO \
		and fase == fase_golpe and _jogador_valido()


## Duração ajustada ao ritmo (a cada ciclo tudo fica mais rápido)
func T(segundos: float) -> float:
	# Com pouca vida os golpes ficam até 40% mais rápidos (mais ataques por minuto)
	return segundos / (ritmo * (1.0 + 0.4 * _raiva()))


## Espera (respeita o ritmo e a pausa do jogo)
func _esperar(segundos: float) -> void:
	await get_tree().create_timer(T(segundos), false).timeout


## Espera sem ajustar pelo ritmo
func _esperar_real(segundos: float) -> void:
	await get_tree().create_timer(segundos, false).timeout


# ==============================
# FORMA 1 — golpes de MÃO
# ==============================

# Mão que sai de uma mancha no chão. Devolve [mao, mancha].
func _mao_do_chao(nome: String, pos: Vector2, escala: float, espelhar: bool = false, raio_mancha: float = 70.0) -> Array:
	var mancha := BossEfeitos.Mancha.new()
	mancha.raio = raio_mancha
	_cena().add_child(mancha)
	mancha.global_position = pos
	mancha.abrir(T(0.22))
	_efeito(mancha)

	var mao := BossAnims.criar(nome, espelhar)
	mao.z_index = 4
	mao.scale = Vector2(escala * 1.25, 0.0)
	_cena().add_child(mao)
	mao.global_position = pos
	mao.set_meta("escala", escala)
	_efeito(mao)
	# Brota da mancha: estica para cima passando do ponto e assenta
	var tw := mao.create_tween()
	tw.tween_interval(T(0.12))
	tw.tween_property(mao, "scale", Vector2(escala * 0.85, escala * 1.15), T(0.18)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mao, "scale", Vector2.ONE * escala, T(0.25)).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	BossEfeitos.respingo(_cena(), pos, 0.5, 10, 5)
	return [mao, mancha]


# A mão afunda de volta na mancha e as duas somem (sem tipo: podem já ter sumido)
func _mao_afunda(mao, mancha, atraso: float) -> void:
	if is_instance_valid(mao):
		var e: float = mao.get_meta("escala", 1.0)
		var tw: Tween = mao.create_tween()
		tw.tween_interval(atraso)
		tw.tween_property(mao, "scale", Vector2(e * 1.2, 0.0), T(0.22)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.tween_callback(mao.queue_free)
	if is_instance_valid(mancha):
		mancha.fechar(atraso + T(0.15), T(0.25))


# Impacto no chão: onda de choque + respingo + tremida + som
func _impacto(pos: Vector2, raio: float, forca: float) -> void:
	BossEfeitos.Choque.mostrar(_cena(), pos, raio * 1.5, 0.35)
	BossEfeitos.respingo(_cena(), pos, forca, 18)
	BossEfeitos.explosao_gotas(_cena(), pos, forca, 26)
	_tremer(5.0 * forca + 2.0)
	_som("boss_impacto", (forca - 1.0) * 4.0)


# ESMAGAR: mãos saem do chão onde o tubarão está, sobem tomando impulso e socam
func _golpe_esmagar() -> void:
	_esticar(Vector2(0.85, 1.15), 0.25)
	var qtd: int = 4 if _furioso() else 3
	for i in qtd:
		if not _segue(1):
			return
		_mao_esmagar(player.global_position)
		await _esperar(0.5)
	await _esperar(0.9)


func _mao_esmagar(alvo: Vector2) -> void:
	var raio: float = 95.0
	var preparo: float = T(0.95)
	_efeito(BossEfeitos.AvisoCirculo.mostrar(_cena(), alvo, raio, preparo))
	var r := _mao_do_chao("mao_esmagar", alvo, 0.9, false, 85.0)
	var mao: Sprite2D = r[0]
	var mancha: BossEfeitos.Mancha = r[1]
	var base_y: float = alvo.y

	# Abre a mão (quadros 0 -> 1) e sobe tomando impulso
	BossAnims.tocar(mao, preparo * 0.5, 0, 1)
	var tw := mao.create_tween()
	tw.tween_interval(preparo * 0.35)
	tw.tween_property(mao, "global_position:y", base_y - 55.0, preparo * 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(mao, "rotation", 0.06, preparo * 0.55)
	# Desce socando (quadros 1 -> 3) bem rápido
	tw.tween_property(mao, "global_position:y", base_y, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(mao, "rotation", 0.0, 0.07)
	tw.parallel().tween_callback(func() -> void: BossAnims.tocar(mao, 0.1, 1, 3))
	tw.tween_callback(_soco_esmagar.bind(alvo, raio))
	tw.tween_callback(BossEfeitos.estourar.bind(mao, 1.0))
	# Achata com o impacto e volta
	tw.tween_property(mao, "scale", Vector2(1.08, 0.82) * 0.9, 0.06)
	tw.tween_property(mao, "scale", Vector2.ONE * 0.9, 0.18).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	await tw.finished
	_mao_afunda(mao, mancha, T(0.25))


func _soco_esmagar(alvo: Vector2, raio: float) -> void:
	if not _segue(1):
		return
	_impacto(alvo, raio, 1.0)
	if _no_circulo(player.global_position, alvo, raio):
		player.take_damage(dano_esmagar)


# PETELECO: duas mãos saem do chão ao lado do boss, miram e dão petelecos de gotas
func _golpe_peteleco() -> void:
	_esticar(Vector2(1.15, 0.88), 0.2)
	var maos: Array = []
	for lado in [-1.0, 1.0]:
		var pos: Vector2 = global_position + Vector2(lado * 200.0, 30.0)
		var mira_esq: bool = player.global_position.x < pos.x
		maos.append(_mao_do_chao("mao_peteleco", pos, 0.78, mira_esq, 60.0)) # arte: peteleco p/ direita
	await _esperar(0.45)

	var rajadas: int = 3 if _furioso() else 2
	for r in rajadas:
		for par in maos:
			if not _segue(1):
				return
			if not is_instance_valid(par[0]):
				continue
			_peteleco(par[0])
			await _esperar(0.22)
		await _esperar(0.35)
	for par in maos:
		_mao_afunda(par[0], par[1], T(0.2))
	await _esperar(0.6)


func _peteleco(mao: Sprite2D) -> void:
	# Vira para o tubarão
	var mira_esq: bool = player.global_position.x < mao.global_position.x
	if mao.flip_h != mira_esq:
		BossAnims.aplicar(mao, "mao_peteleco", mira_esq)
	var e: float = mao.get_meta("escala", 0.78)
	var lado: float = -1.0 if mira_esq else 1.0
	var tw := mao.create_tween()
	# Antecipação: dobra o dedo (0 -> 1) puxando para trás
	tw.tween_callback(func() -> void: BossAnims.tocar(mao, T(0.22), 0, 1))
	tw.tween_property(mao, "rotation", -0.18 * lado, T(0.22)).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(mao, "scale", Vector2(e * 0.92, e * 1.08), T(0.22))
	# Peteleco! (1 -> 3) bem rápido, com tranco para a frente
	tw.tween_callback(func() -> void: BossAnims.tocar(mao, 0.09, 1, 3))
	tw.tween_property(mao, "rotation", 0.12 * lado, 0.07)
	tw.parallel().tween_property(mao, "scale", Vector2(e * 1.12, e * 0.9), 0.07)
	tw.tween_callback(_atirar_peteleco.bind(mao, mira_esq))
	tw.tween_property(mao, "rotation", 0.0, T(0.25)).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(mao, "scale", Vector2.ONE * e, T(0.25))


func _atirar_peteleco(mao: Sprite2D, mira_esq: bool) -> void:
	if not _segue(1) or not is_instance_valid(mao):
		return
	_som("boss_peteleco")
	var origem: Vector2 = mao.global_position + Vector2(-70.0 if mira_esq else 70.0, -85.0)
	BossEfeitos.respingo(_cena(), origem, 0.35, 8)
	var dir: Vector2 = origem.direction_to(_centro_jogador())
	var vel: float = 450.0 * ritmo
	for k in [-1.0, 0.0, 1.0]:
		_atirar_gota(origem, dir.rotated(deg_to_rad(15.0 * k)) * vel, dano_peteleco)


# AGARRAR: a mancha se espalha embaixo do tubarão, a mão sai aberta e fecha
func _golpe_agarrar() -> void:
	var qtd: int = 2 if health <= max_health * 0.75 else 1
	for i in qtd:
		if not _segue(1):
			return
		await _agarrao(player.global_position)
		await _esperar(0.3)
	await _esperar(0.6)


func _agarrao(alvo: Vector2) -> void:
	var raio: float = 85.0
	var preparo: float = T(1.0)
	_efeito(BossEfeitos.AvisoCirculo.mostrar(_cena(), alvo, raio, preparo))
	await _esperar_real(preparo * 0.35)
	if not _segue(1):
		return
	var r := _mao_do_chao("mao_agarrar", alvo + Vector2(0, 30), 0.88, false, 95.0)
	var mao: Sprite2D = r[0]
	var mancha = r[1]
	# Abre bem a mão (0 -> 1), mexendo os dedos
	BossAnims.tocar(mao, preparo * 0.4, 0, 1)
	var mexe := mao.create_tween().set_loops(4)
	mexe.tween_property(mao, "rotation", 0.06, preparo * 0.08)
	mexe.tween_property(mao, "rotation", -0.06, preparo * 0.08)
	await _esperar_real(preparo * 0.65)
	if not is_instance_valid(mao):
		return
	if not _segue(1):
		_mao_afunda(mao, mancha, 0.0)
		return
	mexe.kill()
	mao.rotation = 0.0
	# FECHA (1 -> 3) num instante
	BossAnims.tocar(mao, 0.1, 1, 3)
	await _esperar_real(0.1)
	if not is_instance_valid(mao):
		return
	var pegou: bool = _segue(1) and _no_circulo(player.global_position, alvo, raio)
	BossEfeitos.respingo(_cena(), alvo, 0.6, 12)
	if pegou:
		player.take_damage(dano_agarrar)
		_prender_jogador(1.0)
		BossEfeitos.estourar(mao)
		BossEfeitos.explosao_gotas(_cena(), _centro_jogador(), 0.9)
		_tremer(5.0)
		_som("boss_agarrar")
		# Aperta o tubarão (pulsa) enquanto segura
		var aperta := mao.create_tween().set_loops(3)
		aperta.tween_property(mao, "scale", Vector2(0.96, 0.82), 0.12)
		aperta.tween_property(mao, "scale", Vector2(0.88, 0.9), 0.12)
		_mao_afunda(mao, mancha, 0.8)
	else:
		# Errou: a mão bate no chão de raiva
		var tw := mao.create_tween()
		tw.tween_property(mao, "scale", Vector2(1.0, 0.75), 0.06)
		tw.tween_property(mao, "scale", Vector2.ONE * 0.88, 0.2).set_trans(Tween.TRANS_ELASTIC)
		_mao_afunda(mao, mancha, T(0.35))


# TAPA: uma mão gigante sai do canto da arena, toma impulso e varre na altura do tubarão
func _golpe_tapa() -> void:
	var area: Rect2 = _area_arena()
	var y: float = player.global_position.y
	var largura: float = 130.0
	var da_direita: bool = player.global_position.x < area.get_center().x
	var preparo: float = T(1.0)
	_efeito(BossEfeitos.AvisoFaixa.mostrar(_cena(),
		Vector2(area.end.x if da_direita else area.position.x, y),
		PI if da_direita else 0.0, area.size.x, largura, preparo))

	# A arte varre para a ESQUERDA; vindo da esquerda, espelha
	var x_ini: float = area.end.x - 40.0 if da_direita else area.position.x + 40.0
	var x_fim: float = area.position.x - 220.0 if da_direita else area.end.x + 220.0
	var r := _mao_do_chao("mao_tapa", Vector2(x_ini, y + largura * 0.5), 1.15, not da_direita, 90.0)
	var mao: Sprite2D = r[0]
	var mancha = r[1]
	# Toma impulso: puxa para trás (0 -> 1)
	BossAnims.tocar(mao, preparo * 0.6, 0, 1)
	var recuo := mao.create_tween()
	recuo.tween_interval(preparo * 0.3)
	recuo.tween_property(mao, "global_position:x", x_ini + (60.0 if da_direita else -60.0), preparo * 0.6)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	recuo.parallel().tween_property(mao, "rotation", 0.12 if da_direita else -0.12, preparo * 0.6)
	await _esperar_real(preparo)
	if not is_instance_valid(mao):
		return
	if not _segue(1):
		_mao_afunda(mao, mancha, 0.0)
		return
	if is_instance_valid(mancha):
		mancha.fechar(0.0, 0.2)
	_som("boss_tapa")

	# Gotas voando atrás da mão
	var spray := CPUParticles2D.new()
	spray.texture = BossEfeitos.textura_gota()
	spray.amount = 40
	spray.lifetime = 0.5
	spray.local_coords = false
	spray.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	spray.emission_rect_extents = Vector2(30, 70)
	spray.direction = Vector2(1 if da_direita else -1, -0.4)
	spray.spread = 25.0
	spray.gravity = Vector2(0, 900)
	spray.initial_velocity_min = 80.0
	spray.initial_velocity_max = 220.0
	spray.scale_amount_min = 0.6
	spray.scale_amount_max = 1.3
	spray.color = BossEfeitos.COR_PETROLEO
	spray.position = Vector2(0, -90)
	mao.add_child(spray)

	var acertou: Array[bool] = [false]
	var tempo: float = T(0.55)
	var cena: Node = _cena()
	var passo_tapa := func(_v: float) -> void:
		if not is_instance_valid(mao):
			return
		BossEfeitos.fantasma(cena, mao, 0.18)
		if not acertou[0] and _segue(1):
			var p: Vector2 = player.global_position
			if absf(p.y - y) <= largura * 0.5 + 10.0 and absf(p.x - mao.global_position.x) <= 95.0:
				acertou[0] = true
				player.take_damage(dano_tapa)
				_empurrar_jogador(Vector2(-1.0 if da_direita else 1.0, 0.0) * 140.0)
				_tremer(6.0)
				BossEfeitos.estourar(mao)
				BossEfeitos.explosao_gotas(cena, p + CENTRO_JOGADOR, 1.0)
	var tw := mao.create_tween()
	tw.tween_property(mao, "global_position:x", x_fim, tempo).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(mao, "rotation", 0.0, tempo * 0.3)
	tw.parallel().tween_callback(func() -> void: BossAnims.tocar(mao, tempo * 0.35, 1, 3))
	tw.parallel().tween_method(passo_tapa, 0.0, 1.0, tempo)
	tw.tween_callback(BossEfeitos.dissolver.bind(mao, 0.15))
	await _esperar_real(tempo)
	await _esperar(0.6)


# ONDA: a gosma pula, cai batendo no chão e uma onda de petróleo atravessa a arena
# SALTO: a gosma pula EM CIMA do tubarão. Marca o alvo no chão, sobe bem alto (a sombra
# persegue o alvo) e cai com tudo: onda de choque, respingos e uma poça que deixa lento.
# Com pouca vida ela emenda 2 ou 3 pulos seguidos.
func _golpe_salto() -> void:
	var pulos: int = 1 + int(_raiva() * 2.0 + 0.3)
	for i in pulos:
		if not _segue(1):
			return
		await _um_salto(i == pulos - 1)


func _um_salto(ultimo: bool) -> void:
	var preparo: float = T(0.5 if ultimo else 0.38)
	var no_ar: float = T(0.95)
	# Mira onde o tubarão VAI estar (um pouco à frente dele)
	var mira: Vector2 = player.global_position
	if player is CharacterBody2D:
		mira += (player as CharacterBody2D).velocity * no_ar * 0.35
	var alvo: Vector2 = _dentro_da_arena(mira)
	var pes_alvo: Vector2 = alvo + Vector2(0, PES_Y - 10)
	_efeito(BossEfeitos.AvisoCirculo.mostrar(_cena(), pes_alvo, RAIO_SALTO, preparo + no_ar))

	# 1) Agacha tremendo (a poça embaixo espalha)
	_anim_travada = true
	_corpo_quadros("gosma_salto", 0, 1, preparo)
	_som("boss_carga", -6.0)
	var tw := create_tween()
	tw.tween_property(self, "_squash", Vector2(1.3, 0.68), preparo).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(self, "_tremor_corpo", 3.5, preparo)
	await _esperar_real(preparo)
	if not _segue(1):
		return

	# 2) Decola: estica, fios de petróleo, sobe alto e voa até o alvo
	_tremor_corpo = 0.0
	# durante o pulo não tem dano de encostar: o dano é o baque da queda
	_contato_ate_ms = Time.get_ticks_msec() + int((no_ar + 1.0) * 1000.0)
	z_index = 5
	_forma.set_deferred("disabled", true)
	BossEfeitos.respingo(_cena(), global_position + Vector2(0, PES_Y - 10), 1.2, 22)
	_corpo_quadros("gosma_salto", 2, 5, no_ar * 0.6)
	var voo := create_tween()
	voo.tween_property(self, "global_position", alvo, no_ar).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	voo.parallel().tween_property(self, "_salto", ALTURA_SALTO, no_ar * 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	voo.parallel().tween_property(self, "_squash", Vector2(0.72, 1.4), no_ar * 0.2)
	voo.parallel().tween_property(self, "_squash", Vector2(0.95, 1.05), no_ar * 0.25).set_delay(no_ar * 0.2)
	voo.parallel().tween_property(self, "_salto", 0.0, no_ar * 0.55).set_delay(no_ar * 0.45)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	voo.parallel().tween_property(self, "_squash", Vector2(0.8, 1.3), no_ar * 0.2).set_delay(no_ar * 0.8)
	# rastro de gotas pingando enquanto voa
	for k in 4:
		get_tree().create_timer(no_ar * (0.15 + k * 0.2)).timeout.connect(func() -> void:
			if is_instance_valid(self) and _salto > 40.0:
				BossEfeitos.respingo(_cena(), global_position + Vector2(0, PES_Y - _salto), 0.6, 6))
	await _esperar_real(no_ar)
	z_index = 0
	_forma.set_deferred("disabled", false)
	if not _segue(1):
		return

	# 3) SPLAT: cai achatando, choque, respingos e poça grudenta
	_salto = 0.0
	_corpo_quadros("gosma_salto", 6, 7, T(0.3))
	_squash = Vector2(1.55, 0.55)
	var volta := create_tween()
	volta.tween_property(self, "_squash", Vector2.ONE, T(0.5)).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	var pes: Vector2 = global_position + Vector2(0, PES_Y - 10)
	_som("boss_impacto", 2.0)
	_som("boss_onda")
	_tremer(16.0 if ultimo else 11.0)
	BossEfeitos.Choque.mostrar(_cena(), pes, RAIO_SALTO * 2.2, 0.45)
	BossEfeitos.Choque.mostrar(_cena(), pes, RAIO_SALTO * 1.3, 0.3)
	BossEfeitos.respingo(_cena(), pes, 2.4, 55)
	var poca := BossEfeitos.Poca.new()
	poca.raio = RAIO_SALTO * 0.9
	poca.duracao = 5.0
	_cena().add_child(poca)
	poca.global_position = pes
	# o baque já é o dano: sem o dano de encostar logo em seguida
	_contato_ate_ms = Time.get_ticks_msec() + 900
	if _no_circulo(player.global_position, pes, RAIO_SALTO):
		player.take_damage(dano_salto)
		BossEfeitos.explosao_gotas(_cena(), _centro_jogador(), 1.2)
	# Ninguém fica preso dentro da gosma: quem estava embaixo é jogado para fora
	var para_jog: Vector2 = player.global_position - pes
	if para_jog.length() < RAIO_GOSMA + 70.0:
		var dir: Vector2 = para_jog.normalized() if para_jog.length() > 1.0 else Vector2.DOWN
		_empurrar_jogador(dir * (RAIO_GOSMA + 90.0 - para_jog.length()))
	await _esperar_real(T(0.45 if ultimo else 0.25))
	_anim_travada = false
	_anim = ""


# ==============================
# TRANSFORMAÇÃO (50% da vida)
# ==============================
func _transformar() -> void:
	estado = Estado.TRANSFORMANDO
	_atacando = true
	_anim_travada = true
	velocity = Vector2.ZERO
	_limpar_efeitos()
	_restaurar_velocidade_jogador()
	modulate = Color.WHITE
	_corpo.rotation = 0.0
	_salto = 0.0

	# Câmera lenta no golpe que quebrou ele
	_hitstop(0.25, 0.35)
	_clarao(0.6, 0.4)

	# 1) A gosma treme, incha e pisca, pingando muito, enquanto escorrega até o meio da arena
	_som("boss_carga")
	_anim = ""
	_tocar("gosma_dir", 28.0, true)
	_pingos.amount = 40
	var trono: Vector2 = _ponto_trono()
	var desliza := create_tween()
	desliza.tween_property(self, "global_position", trono, 1.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var tw := create_tween()
	tw.tween_property(self, "_tremor_corpo", 7.0, 1.1)
	tw.parallel().tween_property(self, "_squash", Vector2(1.18, 1.12), 1.1).set_trans(Tween.TRANS_SINE)
	for i in 6:
		tw.parallel().tween_property(_corpo, "modulate", Color(2.0, 1.8, 0.8), 0.09).set_delay(i * 0.18)
		tw.parallel().tween_property(_corpo, "modulate", Color.WHITE, 0.09).set_delay(i * 0.18 + 0.09)
	await tw.finished
	if estado == Estado.MORTO:
		return

	# 2) Derrete e vira fábrica (16 quadros, com bolhas estourando)
	_corpo.modulate = Color.WHITE
	_squash = Vector2.ONE
	_escala_base = ESCALA_TRANSFORMACAO
	_anim = ""
	_tocar("transformacao", 7.5, false)
	_tremor_corpo = 3.0
	for i in 8:
		await _esperar_real(0.27)
		if estado == Estado.MORTO:
			return
		_tremer(3.0 + i)
		BossEfeitos.respingo(_cena(), global_position + Vector2(randf_range(-150, 150), randf_range(-210, 40)), 0.6, 10)
		if i >= 5:
			BossEfeitos.fumaca(_cena(), global_position + Vector2(randf_range(25, 120), -350), 0.8)
	_tremor_corpo = 0.0

	# 3) Pronto: vira a fábrica com uma explosão
	_som("boss_transforma")
	_tremer(18.0)
	_clarao(0.8, 0.5)
	BossEfeitos.Choque.mostrar(_cena(), global_position + Vector2(0, PES_Y - 10), 620.0, 0.6)
	BossEfeitos.respingo(_cena(), global_position + Vector2(0, PES_Y - 30), 2.8, 60)
	fase = 2
	_escala_base = ESCALA_FABRICA
	_sombra.raio = SOMBRA_FABRICA
	_sombra.queue_redraw()
	_pingos.amount = 18
	_pingos.emission_rect_extents = Vector2(FAB_MEIA_LARGURA * 0.85, 25)
	# Corpo físico da fábrica: as paredes do prédio, do telhado até o meio da sombra
	var ret := RectangleShape2D.new()
	var base_y: float = PES_Y + SOMBRA_FABRICA * SOMBRA_ACHATADA * 0.5
	ret.size = Vector2(FAB_MEIA_LARGURA * 2.0, base_y - FAB_TELHADO_Y)
	_forma.shape = ret
	_forma.position = Vector2(0.0, (FAB_TELHADO_Y + base_y) / 2.0)
	_criar_barreira()
	_afastar_jogador_do_corpo()
	fase_mudou.emit(2)
	_esticar(Vector2(1.3, 0.75), 0.5)

	# 4) Ruge soltando fumaça
	_som("boss_rugido_grande")
	_proximo_rosnado = 10.0
	_anim = ""
	_tocar("fab_raiva", 12.0, true)
	_tremor_corpo = 2.0
	for i in 4:
		BossEfeitos.fumaca(_cena(), global_position + Vector2(randf_range(10, 80), -230) * K_FAB, 1.6)
		await _esperar_real(0.4)
	if estado == Estado.MORTO:
		return
	_tremor_corpo = 0.0
	_anim_travada = false

	estado = Estado.LUTANDO
	_atacando = false
	_cooldown = T(0.8)
	_ultimo_golpe = ""


# ==============================
# FORMA 2 — golpes de PETRÓLEO
# ==============================

# JATO: a fábrica incha, treme e vomita um jato de petróleo na direção do tubarão
func _golpe_jato() -> void:
	var rajadas: int = 2 if _furioso() else 1
	for r in rajadas:
		if not _segue(2):
			return
		await _um_jato()
		await _esperar(0.35)
	_anim = ""
	_tocar("fab_idle", 12.0 * ritmo, true)
	_anim_travada = false
	await _esperar(0.4)


func _um_jato() -> void:
	var boca: Vector2 = _boca()
	var dir: Vector2 = boca.direction_to(_centro_jogador())
	var preparo: float = T(0.9)
	_efeito(BossEfeitos.AvisoFaixa.mostrar(_cena(), boca, dir.angle(), COMPRIMENTO_JATO, LARGURA_JATO, preparo))
	# Antecipação: abre a boca de frente, a fornalha acende, incha e treme
	_som("boss_carga", -8.0)
	_abrir_boca(preparo)
	await _esperar_real(preparo)
	if not _segue(2):
		return
	# Mira de novo um pouquinho (só 8 graus: quem desviou durante o aviso escapa)
	var nova: Vector2 = boca.direction_to(_centro_jogador())
	var ang: float = dir.angle() + clampf(wrapf(nova.angle() - dir.angle(), -PI, PI), -0.14, 0.14)
	_boca_aberta()
	_esticar(Vector2(0.94, 1.08), 0.15)
	_som("boss_jato")
	_tremer(6.0)
	await _disparar_jato(ang, ang, T(0.8), COMPRIMENTO_JATO, LARGURA_JATO)
	if not _segue(2):
		return
	_fechar_boca()
	await _esperar(0.3)
	_anim = ""


const COMPRIMENTO_JATO: float = 1700.0
const LARGURA_JATO: float = 125.0
# Meio da boca em relação aos pés, em pixels do desenho (o vão entre os dentes)
const BOCA_Y_DESENHO: float = -16.0


func _boca() -> Vector2:
	return global_position + Vector2(0.0, PES_Y + BOCA_Y_DESENHO * _escala_base)


## Abre a boca de frente (quadros 0-7 da fab_boca): a fornalha da garganta vai acendendo
func _abrir_boca(duracao: float) -> void:
	_anim_travada = true
	_corpo_quadros("fab_boca", 0, 7, duracao)
	var tw := create_tween()
	tw.tween_property(self, "_squash", Vector2(1.06, 1.05), duracao).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(self, "_tremor_corpo", 3.5, duracao)
	# o brilho da fornalha também ilumina o corpo
	tw.parallel().tween_property(_corpo, "modulate", Color(1.25, 1.05, 0.95), duracao)


## Boca escancarada pulsando (quadros 8-13 em loop) enquanto cospe
func _boca_aberta() -> void:
	if _anim != "fab_boca":
		BossAnims.aplicar(_corpo, "fab_boca")
		_anim = "fab_boca"
		_anim_espelhar = false
	_anim_fps = 18.0
	_anim_loop = true
	_anim_tempo = 0.0
	_loop_de = 8
	_tremor_corpo = 1.5


func _fechar_boca() -> void:
	_tremor_corpo = 0.0
	_squash = Vector2.ONE
	_corpo_quadros("fab_boca", 7, 0, T(0.3))
	var tw := create_tween()
	tw.tween_property(_corpo, "modulate", Color.WHITE, T(0.3))


## Jato de petróleo saindo da BOCA. Gira de `ang_ini` até `ang_fim` durante `ativo`
## (iguais = jato reto). Quando mira para cima (para trás da fábrica) sai por trás do corpo.
func _disparar_jato(ang_ini: float, ang_fim: float, ativo: float, comprimento: float, largura: float) -> void:
	var boca: Vector2 = _boca()
	var jato := Node2D.new()
	jato.z_index = 4
	jato.rotation = ang_ini
	_cena().add_child(jato)
	jato.global_position = boca
	_efeito(jato)
	BossEfeitos.respingo(_cena(), boca, 1.2, 24)
	var grossura: float = largura / 95.0
	var passo: float = 112.0 * grossura
	var pedacos: int = int(comprimento / passo)
	var n_tira: int = BossAnims.quadros_tira("jato")
	var partes: Array[Sprite2D] = []
	for i in pedacos:
		var s := BossAnims.criar("jato")
		s.position = Vector2(i * passo, 0)
		s.scale = Vector2(1.05 * grossura, 0.0)
		jato.add_child(s)
		partes.append(s)
		var cresce := s.create_tween()
		cresce.tween_interval(i * 0.03)
		cresce.tween_property(s, "scale:y", 0.95 * grossura, 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		cresce.parallel().tween_callback(func() -> void: BossAnims.tocar(s, 0.22, 0, 5))

	# Respingo na ponta do jato e na boca
	var ponta := CPUParticles2D.new()
	ponta.texture = BossEfeitos.textura_gota()
	ponta.amount = 36
	ponta.lifetime = 0.45
	ponta.local_coords = false
	ponta.direction = Vector2.RIGHT
	ponta.spread = 70.0
	ponta.gravity = Vector2(0, 700)
	ponta.initial_velocity_min = 100.0
	ponta.initial_velocity_max = 300.0
	ponta.scale_amount_min = 0.6
	ponta.scale_amount_max = 1.5
	ponta.color = BossEfeitos.COR_PETROLEO
	jato.add_child(ponta)
	var na_boca := CPUParticles2D.new()
	na_boca.texture = BossEfeitos.textura_gota()
	na_boca.amount = 20
	na_boca.lifetime = 0.35
	na_boca.direction = Vector2.RIGHT
	na_boca.spread = 45.0
	na_boca.gravity = Vector2(0, 600)
	na_boca.initial_velocity_min = 80.0
	na_boca.initial_velocity_max = 200.0
	na_boca.scale_amount_min = 0.5
	na_boca.scale_amount_max = 1.2
	na_boca.color = BossEfeitos.COR_PETROLEO
	jato.add_child(na_boca)

	var acertou: Array[bool] = [false]
	var t0: int = Time.get_ticks_msec()
	var passo_jato := func(v: float) -> void:
		var decorrido: float = (Time.get_ticks_msec() - t0) / 1000.0
		var alcance: float = minf(decorrido / (pedacos * 0.03 + 0.08), 1.0) * comprimento
		var ang: float = lerp_angle(ang_ini, ang_fim, ease(v, -1.6))
		jato.rotation = ang
		var dir: Vector2 = Vector2.from_angle(ang)
		# Mirando para cima o jato passa por trás da fábrica
		jato.z_index = -1 if dir.y < -0.3 else 4
		ponta.position = Vector2(alcance, 0)
		for k in partes.size():
			if decorrido > k * 0.03 + 0.22:
				partes[k].frame = n_tira - 4 + int(decorrido * 16.0 + k) % 4
		if not acertou[0] and _segue(2) and _na_faixa(_centro_jogador(), boca, dir, alcance, largura * 0.6):
			acertou[0] = true
			player.take_damage(dano_jato)
			_empurrar_jogador(dir * 120.0)
			BossEfeitos.explosao_gotas(_cena(), _centro_jogador(), 1.0)
	var tw2 := jato.create_tween()
	tw2.tween_method(passo_jato, 0.0, 1.0, ativo)
	tw2.tween_callback(func() -> void:
		ponta.emitting = false
		na_boca.emitting = false
		for i in partes.size():
			var some := partes[i].create_tween()
			some.tween_interval(i * 0.02)
			some.tween_property(partes[i], "scale:y", 0.0, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN))
	tw2.tween_interval(pedacos * 0.02 + 0.5)
	tw2.tween_callback(jato.queue_free)
	await _esperar_real(ativo)


# VARREDURA: abre a boca e varre a arena com o jato, num leque que passa por cima do tubarão
func _golpe_varredura() -> void:
	var boca: Vector2 = _boca()
	var alvo: float = boca.direction_to(_centro_jogador()).angle()
	var abertura: float = deg_to_rad(120.0 if _furioso() else 95.0)
	var sentido: float = 1.0 if randf() < 0.5 else -1.0
	var a0: float = alvo - abertura / 2.0 * sentido
	var a1: float = alvo + abertura / 2.0 * sentido
	var preparo: float = T(1.15)
	_efeito(BossEfeitos.AvisoSetor.mostrar(_cena(), boca, a0, a1, COMPRIMENTO_JATO - 200.0, preparo))
	_som("boss_carga", -4.0)
	_abrir_boca(preparo)
	await _esperar_real(preparo)
	if not _segue(2):
		return
	_boca_aberta()
	_som("boss_jato", 2.0)
	_tremer(9.0)
	await _disparar_jato(a0, a1, T(1.4), COMPRIMENTO_JATO - 200.0, LARGURA_JATO * 0.9)
	if not _segue(2):
		return
	_fechar_boca()
	await _esperar(0.9)
	_anim = ""


# ULTRA — ERUPÇÃO: a fábrica superaquece, abre bolhas de água limpa pela arena e inunda
# TUDO de petróleo. Só quem estiver dentro de uma bolha escapa. Depois, chuva de meteoros.
const RAIO_ZONA_SEGURA: float = 135.0

func _golpe_erupcao() -> void:
	_anunciar("ERUPÇÃO DE PETRÓLEO!", "Corra para uma bolha de água limpa!")
	_som("boss_rugido_grande")
	_tremer(10.0)
	_clarao(0.35, 0.4)
	var espera: float = maxf(T(3.4), 2.6)
	_abrir_boca(T(0.9))
	# Superaquece: o corpo pulsa vermelho e as chaminés soltam muita fumaça
	var calor := create_tween().set_loops(int(espera / 0.5) + 2)
	calor.tween_property(_corpo, "modulate", Color(1.6, 0.75, 0.6), 0.25)
	calor.tween_property(_corpo, "modulate", Color(1.2, 0.95, 0.9), 0.25)
	var zonas: Array[Vector2] = _pontos_zonas_seguras(3)
	var avisos: Array = []
	for z in zonas:
		var zs := BossEfeitos.ZonaSegura.mostrar(_cena(), z, RAIO_ZONA_SEGURA, espera)
		_efeito(zs)
		avisos.append(zs)
	var passos: int = int(espera / 0.3)
	for i in passos:
		if not _segue(2):
			calor.kill()
			return
		if i == 3:
			# GRITO: boca escancarada, olhos arregalados e em brasa
			_anim = ""
			_tocar("fab_grito", 14.0, true)
			_tremor_corpo = 2.5
		BossEfeitos.fumaca(_cena(), global_position + Vector2(randf_range(10, 80), -230) * K_FAB, 1.6)
		if i % 3 == 0:
			_som("boss_rosnado", -2.0)
		_tremer(2.0 + i * 0.4)
		await _esperar_real(0.3)
	if not _segue(2):
		calor.kill()
		return

	# INUNDA
	_som("boss_transforma")
	_som("boss_onda", 3.0)
	_clarao(0.5, 0.35)
	_tremer(18.0)
	_esticar(Vector2(1.2, 0.85), 0.3)
	BossEfeitos.Choque.mostrar(_cena(), global_position + Vector2(0, PES_Y - 10), 700.0, 0.6)
	var inund := BossEfeitos.Inundacao.new()
	inund.area = _area_arena()
	inund.origem = global_position + Vector2(0, PES_Y)
	inund.zonas = zonas
	inund.raio_zona = RAIO_ZONA_SEGURA
	_cena().add_child(inund)
	_efeito(inund)
	var enchendo: Tween = inund.encher(T(1.0))
	var acertou: bool = false
	var ate_ms: int = Time.get_ticks_msec() + int((T(1.0) + 1.4) * 1000.0)
	while Time.get_ticks_msec() < ate_ms:
		if not _segue(2):
			break
		if not acertou and inund.cobre(player.global_position):
			acertou = true
			player.take_damage(dano_erupcao)
			BossEfeitos.explosao_gotas(_cena(), _centro_jogador(), 1.4)
			_prender_jogador(1.0)
		await get_tree().process_frame
	if enchendo and enchendo.is_valid():
		enchendo.kill()
	calor.kill()
	if is_instance_valid(inund):
		inund.secar(0.8)
	for zs in avisos:
		if is_instance_valid(zs):
			zs.sumir()
	if not _segue(2):
		return
	_fechar_boca()
	await _esperar(0.5)
	# Rescaldo: gotas gigantes caindo pela arena
	_tocar("fab_riso", 12.0 * ritmo, true)
	_anim_travada = true
	for i in 6:
		if not _segue(2):
			return
		_meteoro_em(_ponto_livre_na_arena() if i % 2 else _dentro_da_arena(player.global_position))
		await _esperar(0.3)
	_anim_travada = false
	await _esperar(1.2)


## Zonas seguras espalhadas: longe da fábrica e longe umas das outras
func _pontos_zonas_seguras(qtd: int) -> Array[Vector2]:
	var a: Rect2 = _area_arena().grow(-RAIO_ZONA_SEGURA - 30.0)
	var pontos: Array[Vector2] = []
	var tentativas: int = 0
	while pontos.size() < qtd and tentativas < 200:
		tentativas += 1
		var p := Vector2(randf_range(a.position.x, a.end.x), randf_range(a.position.y, a.end.y))
		if p.distance_to(global_position) < RAIO_FABRICA + RAIO_ZONA_SEGURA + 160.0:
			continue
		var longe: bool = true
		for q in pontos:
			if p.distance_to(q) < 520.0:
				longe = false
				break
		if longe:
			pontos.append(p)
	return pontos


## Letreiro grande no meio da tela (ultra ataque)
func _anunciar(titulo: String, subtitulo: String) -> void:
	var camada := CanvasLayer.new()
	camada.layer = 30
	var caixa := VBoxContainer.new()
	caixa.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	caixa.position.y = 190.0
	caixa.alignment = BoxContainer.ALIGNMENT_CENTER
	caixa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	camada.add_child(caixa)
	for t in [[titulo, 62, Color(1.0, 0.45, 0.2)], [subtitulo, 30, Color(0.55, 0.95, 1.0)]]:
		var l := Label.new()
		l.text = t[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", t[1])
		l.add_theme_color_override("font_color", t[2])
		l.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.05))
		l.add_theme_constant_override("outline_size", 14)
		caixa.add_child(l)
	get_tree().root.add_child(camada)
	_efeito(camada)
	await get_tree().process_frame
	caixa.pivot_offset = caixa.size / 2.0
	var tela: Vector2 = get_viewport().get_visible_rect().size
	caixa.position.x = (tela.x - caixa.size.x) / 2.0
	# Embaixo da tela: a fábrica fica lá em cima e o rosto dela (gritando) tem que aparecer
	caixa.position.y = tela.y - caixa.size.y - 120.0
	caixa.scale = Vector2(1.6, 1.6)
	caixa.modulate.a = 0.0
	var tw := caixa.create_tween()
	tw.tween_property(caixa, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(caixa, "modulate:a", 1.0, 0.15)
	tw.tween_interval(2.2)
	tw.tween_property(caixa, "modulate:a", 0.0, 0.4)
	tw.tween_callback(camada.queue_free)


# CHUVA: a fábrica ruge soltando fumaça e chove petróleo em volta do tubarão (deixa poças)
func _golpe_chuva() -> void:
	for i in 3:
		BossEfeitos.fumaca(_cena(), global_position + Vector2(randf_range(10, 80), -230) * K_FAB, 1.3)
	_som("boss_chuva")
	await _tocar_e_esperar("fab_raiva", 12.0)
	if not _segue(2):
		return
	_tocar("fab_idle", 12.0 * ritmo, true)
	# Chove pela arena inteira: algumas gotas em cima do tubarão, o resto espalhado
	var qtd: int = 14 if _furioso() else 10
	var perto: int = 3
	for i in qtd:
		if not _segue(2):
			return
		var alvo: Vector2
		if i < perto:
			alvo = player.global_position if i == 0 else player.global_position + Vector2.from_angle(randf() * TAU) * randf_range(110.0, 240.0)
		else:
			alvo = _ponto_livre_na_arena()
		_chuva_em(_dentro_da_arena(alvo))
		await _esperar(0.12)
	await _esperar(1.3)


func _chuva_em(alvo: Vector2) -> void:
	var raio: float = 85.0
	var preparo: float = T(1.0)
	_efeito(BossEfeitos.AvisoCirculo.mostrar(_cena(), alvo, raio, preparo))
	var chuva := BossAnims.criar("chuva")
	chuva.z_index = 4
	chuva.scale = Vector2.ONE * 0.9
	chuva.modulate.a = 0.0
	_cena().add_child(chuva)
	chuva.global_position = alvo + Vector2(0, raio * ACHATAMENTO * 0.6)
	_efeito(chuva)
	var tw := chuva.create_tween()
	# gotas caindo (0 -> 2) enquanto o aviso enche
	tw.tween_property(chuva, "modulate:a", 1.0, 0.2)
	tw.parallel().tween_callback(func() -> void: BossAnims.tocar(chuva, preparo, 0, 2))
	tw.tween_interval(maxf(preparo - 0.2, 0.01))
	# bate no chão (2 -> 4)
	tw.tween_callback(func() -> void: BossAnims.tocar(chuva, T(0.35), 2, 4))
	tw.tween_callback(_chuva_bate.bind(alvo, raio))
	tw.tween_callback(BossEfeitos.estourar.bind(chuva, 1.25))
	tw.tween_interval(T(0.4))
	tw.tween_callback(BossEfeitos.dissolver.bind(chuva, 0.25))


func _chuva_bate(alvo: Vector2, raio: float) -> void:
	if not _segue(2):
		return
	_som("boss_gota", -3.0)
	BossEfeitos.respingo(_cena(), alvo, 0.7, 14)
	BossEfeitos.Choque.mostrar(_cena(), alvo, raio * 1.2, 0.3)
	if _no_circulo(player.global_position, alvo, raio):
		player.take_damage(dano_chuva)
	var poca := BossEfeitos.Poca.new()
	poca.raio = raio
	poca.duracao = 4.0
	_cena().add_child(poca)
	poca.global_position = alvo


# METEOROS: a fábrica ri e gotas gigantes caem do céu atrás do tubarão
func _golpe_meteoros() -> void:
	_anim_travada = true
	_anim = ""
	_tocar("fab_riso", 12.0 * ritmo, true)
	var qtd: int = 6 if _furioso() else 4
	for i in qtd:
		if not _segue(2):
			return
		# Mira um pouco à frente de onde o tubarão está indo
		var prev: Vector2 = Vector2.ZERO
		if player is CharacterBody2D:
			prev = (player as CharacterBody2D).velocity * 0.5
		_meteoro_em(_dentro_da_arena(player.global_position + prev))
		_meteoro_em(_ponto_livre_na_arena())
		_esticar(Vector2(0.92, 1.1), 0.18)
		await _esperar(0.42)
	_anim_travada = false
	await _esperar(1.0)


func _meteoro_em(alvo: Vector2) -> void:
	var raio: float = 90.0
	var queda: float = T(0.95)
	_efeito(BossEfeitos.AvisoCirculo.mostrar(_cena(), alvo, raio, queda))
	# Sombra cresce no chão conforme a gota se aproxima
	var sombra := BossEfeitos.Sombra.new()
	sombra.raio = 70.0
	sombra.scale = Vector2.ONE * 0.2
	_cena().add_child(sombra)
	sombra.global_position = alvo
	_efeito(sombra)
	var gota := BossAnims.criar("gota")
	gota.z_index = 6
	gota.scale = Vector2(0.8, 1.15)
	_cena().add_child(gota)
	gota.global_position = alvo + Vector2(0, -900)
	_efeito(gota)
	_som("boss_meteoro")
	var tw := gota.create_tween()
	tw.tween_property(gota, "global_position", alvo + Vector2(0, raio * ACHATAMENTO * 0.5), queda)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_callback(func() -> void: BossAnims.tocar(gota, queda, 0, 1))
	tw.parallel().tween_property(sombra, "scale", Vector2.ONE, queda).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(sombra.queue_free)
	tw.tween_callback(_meteoro_bate.bind(alvo, raio))
	tw.tween_callback(BossAnims.definir.bind(gota, 3))
	tw.tween_callback(BossEfeitos.estourar.bind(gota, 1.0))
	tw.tween_callback(BossEfeitos.dissolver.bind(gota, 0.15))


func _meteoro_bate(alvo: Vector2, raio: float) -> void:
	if not _segue(2):
		return
	_som("boss_gota", 3.0)
	# Explode num gêiser de petróleo
	var geiser := BossAnims.criar("geiser")
	geiser.z_index = 5
	geiser.scale = Vector2.ONE * 1.1
	_cena().add_child(geiser)
	geiser.global_position = alvo + Vector2(0, raio * ACHATAMENTO * 0.5)
	_efeito(geiser)
	BossEfeitos.estourar(geiser, 1.35)
	var tw := BossAnims.tocar(geiser, T(0.6))
	tw.tween_callback(BossEfeitos.dissolver.bind(geiser, 0.25))
	_impacto(alvo, raio, 1.1)
	if _no_circulo(player.global_position, alvo, raio):
		player.take_damage(dano_meteoro)
	# respingos que voam para os lados
	# (nascem fora do círculo, para não acertar de novo quem já levou o impacto)
	for k in 4:
		var d: Vector2 = Vector2.from_angle(k * TAU / 4.0 + PI / 4.0)
		_atirar_gota(alvo + Vector2(0, -20) + d * (raio + 30.0), d * 300.0 * ritmo,
			int(dano_meteoro * 0.5), 0.6)


# COLUNAS: colunas de petróleo caem do céu em linha, da fábrica até o tubarão
func _golpe_colunas() -> void:
	for i in 2:
		BossEfeitos.fumaca(_cena(), global_position + Vector2(randf_range(10, 80), -230) * K_FAB, 1.3)
	await _tocar_e_esperar("fab_raiva", 14.0)
	if not _segue(2):
		return
	_tocar("fab_idle", 12.0 * ritmo, true)
	var linhas: int = 3 if _furioso() else 1
	var base_dir: Vector2 = global_position.direction_to(player.global_position)
	for l in linhas:
		var dir: Vector2 = base_dir.rotated(deg_to_rad((l - (linhas - 1) / 2.0) * 25.0))
		_linha_de_colunas(global_position + dir * 140.0 * K_FAB, dir)
	await _esperar(2.2)


func _linha_de_colunas(inicio: Vector2, dir: Vector2) -> void:
	# Vai até a parede da arena
	for i in 20:
		if not _segue(2):
			return
		var pos: Vector2 = inicio + dir * (i * 125.0)
		if not _area_arena().grow(40.0).has_point(pos):
			return
		_coluna_em(pos)
		await _esperar(0.13)


func _coluna_em(alvo: Vector2) -> void:
	var raio: float = 70.0
	var preparo: float = T(0.65)
	_efeito(BossEfeitos.AvisoCirculo.mostrar(_cena(), alvo, raio, preparo))
	await _esperar_real(preparo)
	if not _segue(2):
		return
	_som("boss_coluna")
	var col := BossAnims.criar("coluna")
	col.z_index = 5
	col.scale = Vector2(0.95, 1.1)
	_cena().add_child(col)
	col.global_position = alvo + Vector2(0, raio * ACHATAMENTO * 0.6)
	_efeito(col)
	var tw := BossAnims.tocar(col, T(0.6))
	tw.tween_callback(BossEfeitos.dissolver.bind(col, 0.22))
	# A coluna leva um instante para chegar no chão (quadro 1)
	await _esperar(0.12)
	if not _segue(2):
		return
	BossEfeitos.estourar(col, 1.2)
	_impacto(alvo, raio, 0.7)
	if _no_circulo(player.global_position, alvo, raio):
		player.take_damage(dano_coluna)


# ESPIRAL: a fábrica gira as chaminés e cospe gotas em espiral para a arena inteira.
# Os braços giram devagar: dá para desviar andando em volta dela, entre os braços.
func _golpe_espiral() -> void:
	_anim_travada = true
	_anim = ""
	_tocar("fab_raiva", 14.0 * ritmo, true)
	_som("boss_carga", -4.0)
	var tw := create_tween()
	tw.tween_property(self, "_tremor_corpo", 3.0, T(0.6))
	tw.parallel().tween_property(self, "_squash", Vector2(1.08, 0.94), T(0.6)).set_trans(Tween.TRANS_SINE)
	for i in 2:
		BossEfeitos.fumaca(_cena(), global_position + Vector2(randf_range(10, 80), -230) * K_FAB, 1.3)
	await _esperar(0.7)
	if not _segue(2):
		return
	var bracos: int = 8 if _furioso() else 6
	var rajadas: int = 22 if _furioso() else 18
	var giro: float = randf() * TAU
	var sentido: float = 1.0 if randf() < 0.5 else -1.0
	var origem: Vector2 = _boca()
	var vel: float = 270.0 * ritmo
	for r in rajadas:
		if not _segue(2):
			break
		for b in bracos:
			var d: Vector2 = Vector2.from_angle(giro + b * TAU / bracos)
			# a fábrica está no topo: os braços que apontam para cima (para a parede) não saem
			if d.y < -0.05:
				continue
			_atirar_gota(origem + d * 50.0, d * vel, int(dano_chuva * 0.6), 5.5)
		giro += deg_to_rad(11.0) * sentido
		if r % 3 == 0:
			_som("boss_gota", -8.0)
			_esticar(Vector2(1.05, 0.96), 0.1)
		await _esperar(0.14)
	_tremor_corpo = 0.0
	_squash = Vector2.ONE
	_anim_travada = false
	_anim = ""
	_tocar("fab_idle", 12.0 * ritmo, true)
	await _esperar(1.0)


## Um ponto qualquer da arena onde dá para o tubarão estar (fora do corpo da fábrica)
func _ponto_livre_na_arena() -> Vector2:
	var a: Rect2 = _area_arena().grow(-60.0)
	var p: Vector2 = a.get_center()
	for i in 12:
		p = Vector2(randf_range(a.position.x, a.end.x), randf_range(a.position.y, a.end.y))
		if p.distance_to(global_position + CENTRO_CORPO) > RAIO_FABRICA + 90.0:
			return p
	return p


## Ao virar fábrica no meio da arena, o tubarão não pode ficar preso dentro dela
func _afastar_jogador_do_corpo() -> void:
	if not _jogador_valido():
		return
	var centro: Vector2 = global_position + CENTRO_CORPO
	var alvo: Vector2 = player.global_position
	# Acima da linha da fábrica: desce para a frente dela
	if alvo.y < _limite_cima + 70.0:
		alvo.y = _limite_cima + 70.0
	var para_jog: Vector2 = alvo - centro
	var minimo: float = RAIO_FABRICA + 60.0
	if para_jog.length() < minimo:
		var dir: Vector2 = para_jog.normalized() if para_jog.length() > 1.0 else Vector2.DOWN
		if dir.y < 0.3:
			dir = (dir + Vector2.DOWN).normalized()
		alvo = centro + dir * minimo
	if alvo.distance_to(player.global_position) < 1.0:
		return
	var tw := player.create_tween()
	tw.tween_property(player, "global_position", alvo, 0.3)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


# ==============================
# Dano / morte
# ==============================
func take_damage(amount: int) -> void:
	if estado != Estado.LUTANDO or amount <= 0:
		return
	# Na forma 1 a vida não passa de 50%: ele sempre se transforma antes de morrer
	var piso: int = int(max_health / 2.0) if fase == 1 else 0
	health = maxi(health - amount, piso)
	vida_mudou.emit(health, max_health)
	_som("boss_hit")
	_piscar()

	if fase == 2 and not _atacando and not _anim_travada and Time.get_ticks_msec() > _dano_anim_ate_ms + 2500:
		# De vez em quando cambaleia
		_dano_anim_ate_ms = Time.get_ticks_msec() + 450
		_anim = ""
		_tocar("fab_dano", 22.0, false)

	if health <= 0:
		_morrer()
	elif fase == 1 and health <= piso:
		_transformar()


func _piscar() -> void:
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	_corpo.modulate = Color(2.2, 2.0, 2.0)
	_flash_tween = create_tween()
	_flash_tween.tween_property(_corpo, "modulate", Color.WHITE, 0.2)
	# Recua um pouco com o golpe
	if not _atacando:
		_esticar(Vector2(1.07, 0.93), 0.16)


# Estica/achata o corpo e volta ao normal (elástico)
func _esticar(forma: Vector2, duracao: float) -> void:
	if _squash_tween and _squash_tween.is_valid():
		_squash_tween.kill()
	_squash = forma
	_squash_tween = create_tween()
	_squash_tween.tween_property(self, "_squash", Vector2.ONE, duracao).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _morrer() -> void:
	estado = Estado.MORTO
	_atacando = true
	_anim_travada = true
	velocity = Vector2.ZERO
	_limpar_efeitos()
	_restaurar_velocidade_jogador()
	remove_from_group("enemies")
	_forma.set_deferred("disabled", true)
	modulate = Color.WHITE
	_corpo.rotation = 0.0
	_salto = 0.0

	# Golpe final em câmera lenta
	_hitstop(0.2, 0.5)
	_clarao(0.9, 0.6)
	_som("boss_morte")
	_tremer(18.0)

	# Derrete (13 quadros) com explosões de petróleo pelo corpo
	_anim = ""
	_tocar("fab_morte", 4.2, false)
	_tremor_corpo = 4.0
	for i in 9:
		await _esperar_real(0.33)
		if not is_inside_tree():
			return
		var p: Vector2 = global_position + Vector2(randf_range(-120, 120) * K_FAB, randf_range(-170 * K_FAB, 40))
		BossEfeitos.respingo(_cena(), p, 0.9, 16)
		BossEfeitos.Choque.mostrar(_cena(), p, 90.0, 0.3)
		BossEfeitos.fumaca(_cena(), p, 0.7)
		_tremer(4.0 + i * 0.6)
		if i % 2 == 0:
			_som("boss_impacto", -6.0)
		_tremor_corpo = maxf(0.0, 4.0 - i * 0.5)
	_tremor_corpo = 0.0
	_pingos.emitting = false
	BossEfeitos.respingo(_cena(), global_position + Vector2(0, PES_Y - 20), 2.5, 60)
	BossEfeitos.Choque.mostrar(_cena(), global_position + Vector2(0, PES_Y - 10), 380.0 * K_FAB, 0.6)
	_tremer(12.0)
	await _esperar_real(0.6)
	derrotado.emit()
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 1.5)
	tw.tween_callback(queue_free)


# ==============================
# Utilidades
# ==============================
func _jogador_valido() -> bool:
	return player != null and is_instance_valid(player) \
		and not (player.has_method("is_dead") and player.is_dead())


## Ponto do boss mais perto de `p`. Ele leva dano no CORPO e na SOMBRA: dá para
## acertar encostando na sombra, mas não de longe (os ataques medem até este ponto).
func ponto_mais_perto(p: Vector2) -> Vector2:
	var corpo_p: Vector2
	if fase == 2:
		var x0: float = global_position.x - FAB_MEIA_LARGURA
		var y0: float = global_position.y + FAB_TELHADO_Y
		corpo_p = Vector2(clampf(p.x, x0, x0 + FAB_MEIA_LARGURA * 2.0), clampf(p.y, y0, global_position.y + PES_Y))
	else:
		var c: Vector2 = global_position + CENTRO_CORPO
		corpo_p = p if p.distance_to(c) <= RAIO_GOSMA else c + (p - c).normalized() * RAIO_GOSMA
	var rx: float = _sombra.raio
	var ry: float = _sombra.raio * SOMBRA_ACHATADA
	var cs: Vector2 = global_position + _sombra.position
	var d: Vector2 = p - cs
	var q := Vector2(d.x, d.y * rx / ry)       # elipse vira círculo
	var sombra_p: Vector2 = p
	if q.length() > rx:
		q = q.normalized() * rx
		sombra_p = cs + Vector2(q.x, q.y * ry / rx)
	return corpo_p if p.distance_squared_to(corpo_p) <= p.distance_squared_to(sombra_p) else sombra_p


func _centro_jogador() -> Vector2:
	return player.global_position + CENTRO_JOGADOR


func _no_circulo(ponto: Vector2, centro: Vector2, raio: float) -> bool:
	var d: Vector2 = ponto - centro
	d.y /= ACHATAMENTO
	return d.length() <= raio + 20.0


func _na_faixa(ponto: Vector2, inicio: Vector2, dir: Vector2, comprimento: float, meia_largura: float) -> bool:
	var rel: Vector2 = ponto - inicio
	var ao_longo: float = rel.dot(dir)
	var lado: float = absf(rel.dot(dir.orthogonal()))
	return ao_longo >= -20.0 and ao_longo <= comprimento and lado <= meia_largura + 20.0


func _cena() -> Node:
	return get_parent()


func _area_arena() -> Rect2:
	var a: Rect2
	if arena != null and is_instance_valid(arena):
		a = arena.area_jogavel()
	else:
		a = Rect2(global_position - Vector2(1100, 650), Vector2(2200, 1300))
	# Forma 2: a parte de cima é da fábrica; os golpes só miram onde o tubarão pode estar
	if _limite_cima > a.position.y:
		a = Rect2(a.position.x, _limite_cima, a.size.x, a.end.y - _limite_cima)
	return a


## Retângulo (global) que a câmera precisa mostrar: o corpo do boss.
## Tamanho FIXO por forma (não segue a animação), senão a câmera balança a cada golpe.
## Na fábrica é o prédio inteiro, das chaminés até a sombra.
func area_visivel() -> Rect2:
	if fase == 2:
		var fundo: float = PES_Y + SOMBRA_FABRICA * SOMBRA_ACHATADA
		return Rect2(global_position + Vector2(-FAB_MEIA_LARGURA - 40.0, FAB_CHAMINE_Y),
			Vector2(FAB_MEIA_LARGURA * 2.0 + 80.0, fundo - FAB_CHAMINE_Y))
	return Rect2(global_position + Vector2(-165.0, PES_Y - 330.0), Vector2(330.0, 345.0))


## Onde a fábrica se planta: no meio, lá em cima da arena (o tubarão sempre fica de frente)
func _ponto_trono() -> Vector2:
	var a: Rect2 = _area_arena()
	var y: float = a.position.y + 175.0
	if arena != null and is_instance_valid(arena):
		# as chaminés não podem passar do topo do cenário (senão somem da tela)
		y = maxf(y, arena.limites_camera().position.y - FAB_CHAMINE_Y + 25.0)
	return Vector2(a.get_center().x, y)


## Parede invisível na altura da fábrica: daqui para cima o tubarão não passa
func _criar_barreira() -> void:
	if _barreira != null:
		return
	var a: Rect2 = _area_arena()
	_limite_cima = global_position.y + 10.0
	_barreira = StaticBody2D.new()
	var forma := CollisionShape2D.new()
	var ret := RectangleShape2D.new()
	var topo: float = a.position.y - 600.0
	ret.size = Vector2(a.size.x + 800.0, _limite_cima - topo)
	forma.shape = ret
	_barreira.add_child(forma)
	_cena().add_child(_barreira)
	_barreira.global_position = Vector2(a.get_center().x, (topo + _limite_cima) / 2.0)
	_efeito(_barreira)


func _dentro_da_arena(p: Vector2) -> Vector2:
	var a: Rect2 = _area_arena().grow(-40.0)
	return Vector2(clampf(p.x, a.position.x, a.end.x), clampf(p.y, a.position.y, a.end.y))


func _efeito(no: Node) -> void:
	# Tira da lista os que já sumiram (freed), para ela não crescer sem parar
	var vivos: Array[Node] = []
	for e in _efeitos:
		if is_instance_valid(e):
			vivos.append(e)
	vivos.append(no)
	_efeitos = vivos


func _limpar_efeitos() -> void:
	for e in _efeitos:
		if is_instance_valid(e):
			e.queue_free()
	_efeitos.clear()
	if is_inside_tree():
		for p in get_tree().get_nodes_in_group("boss_pocas"):
			p.queue_free()


func _atirar_gota(origem: Vector2, vel: Vector2, dano: int, vida: float = 3.0) -> void:
	var g := BossEfeitos.GotaProjetil.new()
	g.velocidade = vel
	g.dano = dano
	g.vida = vida
	_cena().add_child(g)
	g.global_position = origem
	_efeito(g)


func _empurrar_jogador(deslocamento: Vector2) -> void:
	if not _jogador_valido() or not (player is CharacterBody2D):
		return
	var corpo := player as CharacterBody2D
	var tw := corpo.create_tween()
	var passos: int = 8
	for i in passos:
		tw.tween_callback(corpo.move_and_collide.bind(deslocamento / passos))
		tw.tween_interval(0.018)


## Sons do boss: sem posição (ele é o centro da luta, sempre ouvido em cheio)
func _som(nome: String, volume_extra: float = 0.0) -> void:
	Sons.tocar(nome, null, volume_extra)


## Tremida de câmera
func _tremer(forca: float) -> void:
	if not _jogador_valido():
		return
	# Com a câmera do boss ativa, o tremor passa por ela (senão a câmera "pula" para o tubarão)
	var cam_boss := get_tree().get_first_node_in_group("camera_boss")
	if cam_boss != null:
		cam_boss.tremer(forca)
		return
	var cam := player.get_node_or_null("Camera2D") as Camera2D
	if cam == null:
		return
	var tw := cam.create_tween()
	for i in 6:
		var f: float = forca * (1.0 - i / 6.0)
		tw.tween_property(cam, "offset", Vector2(randf_range(-f, f), randf_range(-f, f)), 0.035)
	tw.tween_property(cam, "offset", Vector2.ZERO, 0.04)


## Câmera lenta por um instante (momentos marcantes)
func _hitstop(escala: float, segundos: float) -> void:
	Engine.time_scale = escala
	await get_tree().create_timer(segundos, true, false, true).timeout
	Engine.time_scale = 1.0


## Clarão branco na tela inteira
func _clarao(intensidade: float, duracao: float) -> void:
	var camada := CanvasLayer.new()
	camada.layer = 40
	var luz := ColorRect.new()
	luz.color = Color(1, 1, 1, intensidade)
	luz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	luz.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	camada.add_child(luz)
	get_tree().root.add_child(camada)
	var tw := luz.create_tween()
	tw.tween_property(luz, "color:a", 0.0, duracao)
	tw.tween_callback(camada.queue_free)


# ------------------------------
# Lentidão (agarrão e poças)
# ------------------------------
func _prender_jogador(segundos: float) -> void:
	_preso_ate_ms = Time.get_ticks_msec() + int(segundos * 1000.0)


func _atualizar_lentidao() -> void:
	if not _jogador_valido() or not ("speed" in player):
		return
	var fator: float = 0.0  # quanto da velocidade é tirado (0 = normal)
	if estado == Estado.LUTANDO:
		if Time.get_ticks_msec() < _preso_ate_ms:
			fator = 0.85
		else:
			for p in get_tree().get_nodes_in_group("boss_pocas"):
				if p.contem(player.global_position):
					fator = 0.45
					break
	# Tira/devolve exatamente o que foi tirado (não atrapalha os upgrades de velocidade)
	var base: float = float(player.speed) + _lentidao_aplicada
	var nova_lentidao: float = roundf(base * fator)
	if nova_lentidao != _lentidao_aplicada:
		player.speed = int(base - nova_lentidao)
		_lentidao_aplicada = nova_lentidao


func _restaurar_velocidade_jogador() -> void:
	if _lentidao_aplicada != 0.0 and _jogador_valido():
		player.speed = int(player.speed + _lentidao_aplicada)
	_lentidao_aplicada = 0.0
	_preso_ate_ms = 0


func _exit_tree() -> void:
	_restaurar_velocidade_jogador()
	Engine.time_scale = 1.0
