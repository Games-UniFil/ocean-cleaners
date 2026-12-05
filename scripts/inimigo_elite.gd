extends Inimigo
class_name InimigoElite
## Elite: grandão, resistente e rápido. Nasce a cada N abates (ver GerenciadorInimigos).
## Ataque normal: soco corpo a corpo (herdado do Inimigo).
## Ataque especial: a cada `intervalo_onda` segundos em campo, pula até onde o jogador está
## e, ao cair, solta uma onda em área. A área aparece marcada no chão antes da queda.

const TEX_ONDA: Texture2D = preload("res://assets/elite_onda_sheet.png")

@export_category("Onda (ataque especial)")
@export var intervalo_onda: float = 6.0     # segundos em campo entre uma onda e a próxima
@export var primeira_onda: float = 4.0      # ao nascer, espera isto antes do primeiro pulo
@export var raio_onda: float = 270.0         # tamanho da área (pixels)
@export var dano_onda: int = 60
@export var distancia_max_pulo: float = 560.0 # alcance do pulo
@export var gatilho_onda: float = 750.0      # só pula se o jogador estiver a até esta distância
@export var tempo_preparo: float = 0.7      # agacha antes de pular (a área já aparece no chão)
@export var tempo_no_ar: float = 0.85
@export var altura_pulo: float = 210.0
@export var tempo_recuperacao: float = 0.8   # fica parado depois de cair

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
# Visual do pulo (aplicado no sprite a cada quadro, ver _process)
var _squash: Vector2 = Vector2.ONE   # estica/achata mantendo os pés no chão
var _altura: float = 0.0             # altura do desenho no ar
var _tremor: float = 0.0
var _escala_sprite_base: Vector2 = Vector2.ONE
var _meia_altura_sprite: float = 0.0
var _sombra: SombraPulo = null
var _squash_tween: Tween = null
var _t_fantasma: float = 0.0
static var _tex_poeira: Texture2D = null


func _ready() -> void:
	super()
	_dano_onda_base = dano_onda
	_pos_sprite_base = sprite.position
	_escala_sprite_base = sprite.scale
	_meia_altura_sprite = sprite.get_rect().size.y * 0.5 * absf(sprite.scale.y)
	_tempo_onda = intervalo_onda
	_sombra = SombraPulo.new()
	_sombra.visible = false
	add_child(_sombra)
	move_child(_sombra, 0)


# Aplica o esticar/achatar e a altura do pulo no desenho, mantendo os pés no chão
func _process(delta: float) -> void:
	if sprite == null:
		return
	sprite.scale = _escala_sprite_base * _squash
	var tremor := Vector2.ZERO
	if _tremor > 0.0:
		tremor = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _tremor
	sprite.position = _pos_sprite_base + Vector2(0.0, _meia_altura_sprite * (1.0 - _squash.y) - _altura) + tremor
	if _sombra.visible:
		var no_ar: float = clampf(_altura / maxf(altura_pulo, 1.0), 0.0, 1.0)
		_sombra.scale = Vector2.ONE * (1.0 - 0.55 * no_ar)
		_sombra.modulate.a = 1.0 - 0.5 * no_ar
	# rastro (fantasmas) enquanto voa
	if _pulando and _altura > 20.0:
		_t_fantasma -= delta
		if _t_fantasma <= 0.0:
			_t_fantasma = 0.05
			_fantasma()


# Além de vida/velocidade/dano, o dano da onda também sobe com a dificuldade
func aplicar_dificuldade(mult_vida: float, mult_dano: float, mult_velocidade: float) -> void:
	super(mult_vida, mult_dano, mult_velocidade)
	dano_onda = maxi(1, roundi(_dano_onda_base * mult_dano))


func renascer(posicao_spawn: Vector2, alvo: Node2D) -> void:
	_cancelar_pulo()
	super(posicao_spawn, alvo)
	_tempo_onda = primeira_onda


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
	# Cego pela tinta não pula (não sabe onde o jogador está)
	if _tempo_onda <= 0.0 and not is_attacking and not esta_cego() and _pode_usar_onda():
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

	# Onde vai cair: AO LADO do jogador (nunca em cima dele nem dentro de pedra/navio/torre).
	# Cair encavalado em algo sólido fazia a física empurrar o elite (ou o tubarão) para
	# longe num quadro só — parecia um teleporte.
	var alvo_pouso = _achar_pouso()
	if alvo_pouso == null:
		# Nenhum lugar livre perto do jogador agora: tenta de novo daqui a pouco
		_pulando = false
		_tempo_onda = 0.8
		return
	var alvo: Vector2 = alvo_pouso

	_face_target(alvo)
	_mostrar_aviso(alvo)
	animation_player.play("jump_prep")
	_matar_squash()

	var tween := create_tween()
	_tween_pulo = tween

	# 1) Antecipação: agacha devagar tremendo (carregando o pulo)
	tween.tween_property(self, "_squash", Vector2(1.22, 0.76), tempo_preparo)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(self, "_tremor", 2.5, tempo_preparo)

	# 2) Decola: estica para cima, levanta poeira e some a colisão
	tween.tween_callback(_decolar)
	tween.tween_property(self, "_squash", Vector2(0.8, 1.25), 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# no ar: o corpo vai até o alvo e o desenho faz o arco; no topo volta ao normal
	tween.tween_property(self, "global_position", alvo, tempo_no_ar)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.parallel().tween_method(_arco_do_pulo, 0.0, 1.0, tempo_no_ar)
	tween.parallel().tween_property(self, "_squash", Vector2.ONE, tempo_no_ar * 0.4).set_delay(0.0)
	# descendo: estica de novo (caindo rápido)
	tween.parallel().tween_property(self, "_squash", Vector2(0.85, 1.18), tempo_no_ar * 0.3).set_delay(tempo_no_ar * 0.7)

	# 3) Cai e solta a onda
	tween.tween_callback(_cair.bind(alvo))
	# achata forte no impacto e volta com mola
	tween.tween_property(self, "_squash", Vector2(1.4, 0.65), 0.06)
	tween.tween_property(self, "_squash", Vector2.ONE, tempo_recuperacao).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

	# 4) Recupera o fôlego e volta a agir
	tween.tween_callback(_terminar_pulo)


func _decolar() -> void:
	_tremor = 0.0
	Sons.tocar("elite_pulo", global_position)
	animation_player.play("jump_air")
	# Não bloqueia nem é bloqueado enquanto está no ar
	collision_shape.set_deferred("disabled", true)
	_sombra.visible = true
	_poeira(global_position, 0.7, 14)


func _arco_do_pulo(t: float) -> void:
	# parábola: 0 no chão, 1 no topo (t = 0.5), 0 no chão
	_altura = 4.0 * t * (1.0 - t) * altura_pulo
	# inclina um pouco para o lado do pulo (sobe inclinado, desce reto)
	sprite.rotation = (0.12 if sprite.flip_h else -0.12) * (1.0 - t)


func _cair(centro: Vector2) -> void:
	_altura = 0.0
	sprite.rotation = 0.0
	_sombra.visible = false
	# Se alguém (o tubarão, outro inimigo) entrou no lugar enquanto ele estava no ar,
	# ajusta o pouso para o ponto livre mais perto antes de religar a colisão
	if not _ponto_livre(global_position):
		var perto = _ponto_livre_perto(global_position)
		if perto != null:
			global_position = perto
	collision_shape.set_deferred("disabled", false)
	animation_player.play("jump_land")

	# Impacto chamativo, como o estouro do suco: clarão, poeira para todos os lados e tremida
	sprite.modulate = Color(2.2, 2.0, 1.8)
	var flash := sprite.create_tween()
	flash.tween_property(sprite, "modulate", Color.WHITE, 0.2)
	_poeira(centro, 1.3, 28)
	_tremer_camera(centro)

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


func _matar_squash() -> void:
	if _squash_tween and _squash_tween.is_valid():
		_squash_tween.kill()
	_squash_tween = null


# ------------------------------
# Escolha do ponto de pouso
# ------------------------------
const FOLGA_POUSO: float = 12.0  # espaço extra entre o elite e o que estiver em volta


# Ponto livre ao lado do jogador, do lado de onde o elite vem (e dentro do alcance do pulo).
# Devolve null se não houver nenhum.
func _achar_pouso():
	var centro: Vector2 = player.global_position
	var vindo_de: Vector2 = centro.direction_to(global_position)
	if vindo_de == Vector2.ZERO:
		vindo_de = Vector2.RIGHT
	for dist in [110.0, 150.0, 190.0, 230.0]:
		for k in 9:
			# 0, +30, -30, +60, -60... graus a partir do lado de onde ele vem
			var giro: float = deg_to_rad(30.0 * ((k + 1) / 2) * (1 if k % 2 == 1 else -1))
			var ponto: Vector2 = centro + vindo_de.rotated(giro) * dist
			if global_position.distance_to(ponto) > distancia_max_pulo:
				continue
			if _ponto_livre(ponto):
				return ponto
	return null


# Ponto livre mais perto de `perto_de` (em anéis cada vez maiores). null se não achar.
func _ponto_livre_perto(perto_de: Vector2):
	for raio in [40.0, 80.0, 120.0, 170.0]:
		for k in 12:
			var ponto: Vector2 = perto_de + Vector2.RIGHT.rotated(TAU * k / 12.0) * raio
			if _ponto_livre(ponto):
				return ponto
	return null


# O corpo do elite cabe neste ponto sem encostar em nada sólido (paredes, pedras,
# jogador, outros inimigos)?
func _ponto_livre(ponto: Vector2) -> bool:
	if collision_shape == null or collision_shape.shape == null:
		return true
	var consulta := PhysicsShapeQueryParameters2D.new()
	var forma: Shape2D = collision_shape.shape
	if forma is CircleShape2D:
		var c := CircleShape2D.new()
		c.radius = (forma as CircleShape2D).radius + FOLGA_POUSO
		forma = c
	consulta.shape = forma
	consulta.transform = Transform2D(0.0, ponto + collision_shape.position)
	consulta.collision_mask = collision_mask | 1
	consulta.collide_with_bodies = true
	consulta.collide_with_areas = false
	consulta.exclude = [get_rid()]
	return get_world_2d().direct_space_state.intersect_shape(consulta, 1).is_empty()


# Cancela um pulo em andamento (morte ou renascimento pelo pool)
func _cancelar_pulo() -> void:
	if _tween_pulo and _tween_pulo.is_valid():
		_tween_pulo.kill()
	_tween_pulo = null
	_pulando = false
	_remover_aviso()
	_squash = Vector2.ONE
	_altura = 0.0
	_tremor = 0.0
	if _sombra:
		_sombra.visible = false
	if sprite:
		sprite.rotation = 0.0
		sprite.position = _pos_sprite_base


func _prefixo_som() -> String:
	return "elite"


# O elite é uma lata gigante: o mesmo "clang", só que bem mais grave
func _tocar_som_dano() -> void:
	Sons.tocar("lata_hit", global_position, 2.0, 0.62)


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

	Sons.tocar("elite_aviso", centro)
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

	Sons.tocar("elite_impacto", centro)
	# Anel de choque no chão (abre rápido e some)
	var choque := ChoqueOnda.new()
	choque.raio_final = raio_onda * 1.1
	choque.scale = Vector2(1.0, ACHATAMENTO)
	choque.z_index = 2
	cena.add_child(choque)
	choque.global_position = centro
	var tc := choque.create_tween()
	tc.tween_method(choque.definir, 0.0, 1.0, 0.4)
	tc.tween_callback(choque.queue_free)

	var onda := Sprite2D.new()
	onda.texture = TEX_ONDA
	onda.hframes = 3
	onda.vframes = 2
	onda.frame = 0
	onda.z_index = 1
	onda.global_position = centro
	onda.modulate = Color(1.9, 1.9, 1.9) # nasce brilhando

	var escala: float = (raio_onda * 2.0) / ONDA_CONTEUDO_PX
	onda.scale = Vector2(escala * 0.35, escala * 0.35 * ACHATAMENTO)
	cena.add_child(onda)

	var tween := onda.create_tween()
	tween.set_parallel(true)
	# quadros rápidos no começo (o impacto "estala") e mais lentos no fim
	tween.tween_method(func(v: float) -> void: onda.frame = clampi(int(v), 0, 5), 0.0, 5.99, 0.7)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	# abre passando um pouco do tamanho e assenta
	tween.tween_property(onda, "scale", Vector2(escala, escala * ACHATAMENTO) * 1.08, 0.2)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(onda, "scale", Vector2(escala, escala * ACHATAMENTO), 0.25).set_delay(0.2)
	tween.tween_property(onda, "modulate", Color.WHITE, 0.2)
	# dissolve: abre mais um pouco enquanto some
	tween.tween_property(onda, "modulate:a", 0.0, 0.25).set_delay(0.5)
	tween.tween_property(onda, "scale", Vector2(escala, escala * ACHATAMENTO) * 1.12, 0.25).set_delay(0.5)
	tween.set_parallel(false)
	tween.tween_callback(onda.queue_free)


# Poeira de areia que sai para todos os lados e freia no ar (igual às gotas do suco)
func _poeira(pos: Vector2, forca: float, quantidade: int) -> void:
	var cena := get_parent()
	if cena == null:
		return
	var p := CPUParticles2D.new()
	p.texture = _textura_poeira()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = quantidade
	p.lifetime = 0.6
	p.spread = 180.0
	p.gravity = Vector2(0, -30)
	p.initial_velocity_min = 120.0 * forca
	p.initial_velocity_max = 340.0 * forca
	p.damping_min = 220.0
	p.damping_max = 380.0
	p.scale_amount_min = 0.6 * forca
	p.scale_amount_max = 1.6 * forca
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1.0, 0.96, 0.85, 0.95), Color(0.85, 0.8, 0.65, 0.7), Color(0.7, 0.68, 0.6, 0.0)])
	g.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	p.color_ramp = g
	p.z_index = 3
	cena.add_child(p)
	p.global_position = pos + Vector2(0, -6)
	p.scale = Vector2(1.0, ACHATAMENTO)
	p.finished.connect(p.queue_free)
	p.emitting = true


func _tremer_camera(centro: Vector2) -> void:
	if player == null or not is_instance_valid(player):
		return
	var dist: float = player.global_position.distance_to(centro)
	if dist > raio_onda * 2.0:
		return
	var cam := player.get_node_or_null("Camera2D") as Camera2D
	if cam == null:
		return
	var forca: float = lerpf(9.0, 3.0, clampf(dist / (raio_onda * 2.0), 0.0, 1.0))
	var tw := cam.create_tween()
	for i in 6:
		var f: float = forca * (1.0 - i / 6.0)
		tw.tween_property(cam, "offset", Vector2(randf_range(-f, f), randf_range(-f, f)), 0.035)
	tw.tween_property(cam, "offset", Vector2.ZERO, 0.04)


# Cópia apagada do desenho que fica para trás no pulo
func _fantasma() -> void:
	var cena := get_parent()
	if cena == null:
		return
	var f := Sprite2D.new()
	f.texture = sprite.texture
	f.hframes = sprite.hframes
	f.vframes = sprite.vframes
	f.frame = sprite.frame
	f.flip_h = sprite.flip_h
	f.texture_filter = sprite.texture_filter
	f.global_transform = sprite.global_transform
	f.modulate = Color(1.0, 0.75, 0.6, 0.45)
	f.z_index = z_index - 1
	cena.add_child(f)
	var tw := f.create_tween()
	tw.tween_property(f, "modulate:a", 0.0, 0.2)
	tw.tween_callback(f.queue_free)


static func _textura_poeira() -> Texture2D:
	if _tex_poeira == null:
		var g := Gradient.new()
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		g.offsets = PackedFloat32Array([0.0, 0.5, 0.75])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 16
		t.height = 16
		_tex_poeira = t
	return _tex_poeira


# Marcação no chão da área do ataque: borda que pulsa + preenchimento que cresce até a
# borda. Pisca branco no finalzinho: é a hora da queda.
class AvisoOnda extends Node2D:
	var raio: float = 340.0
	var progresso: float = 0.0
	var _t: float = 0.0

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func definir_progresso(valor: float) -> void:
		progresso = valor

	func _draw() -> void:
		var pulso: float = 0.5 + 0.5 * sin(_t * 14.0)
		var final: bool = progresso > 0.85
		var borda: Color = Color.WHITE if final and int(_t * 20.0) % 2 == 0 else Color(1.0, 0.35, 0.2)
		draw_circle(Vector2.ZERO, raio, Color(1.0, 0.2, 0.1, 0.08 + 0.05 * pulso))
		var r: float = raio * ease(progresso, 0.6)
		draw_circle(Vector2.ZERO, r, Color(1.0, 0.25, 0.1, 0.22))
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 64, Color(1.0, 0.4, 0.2, 0.5), 3.0, true)
		draw_arc(Vector2.ZERO, raio, 0.0, TAU, 72, Color(borda, 0.75 + 0.25 * pulso), 4.0 + 2.0 * pulso, true)


# Anel de choque que abre no chão quando ele cai
class ChoqueOnda extends Node2D:
	var raio_final: float = 300.0
	var progresso: float = 0.0

	func definir(v: float) -> void:
		progresso = v
		queue_redraw()

	func _draw() -> void:
		var r: float = raio_final * ease(progresso, 0.35)
		var a: float = 1.0 - progresso
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 64, Color(1.0, 0.95, 0.85, 0.9 * a), 12.0 * a + 2.0, true)
		draw_arc(Vector2.ZERO, r * 0.82, 0.0, TAU, 64, Color(1.0, 0.5, 0.25, 0.6 * a), 6.0 * a + 1.0, true)


# Sombra oval embaixo do elite (só durante o pulo: diminui quanto mais alto ele está)
class SombraPulo extends Node2D:
	func _draw() -> void:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.35))
		draw_circle(Vector2.ZERO, 75.0, Color(0, 0, 0, 0.32))
		draw_circle(Vector2.ZERO, 50.0, Color(0, 0, 0, 0.2))
