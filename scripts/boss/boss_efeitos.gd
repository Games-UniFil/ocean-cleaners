extends RefCounted
class_name BossEfeitos
## Peças visuais dos golpes do Rei Petróleo: avisos no chão, ondas de choque, respingos,
## sombras, rastros, gotas (projéteis) e poças que deixam o tubarão mais lento.

# O chão é visto inclinado: círculos no chão viram elipses achatadas
const ACHATAMENTO: float = 0.8

const COR_AVISO := Color(1.0, 0.25, 0.1)
const COR_PETROLEO := Color(0.07, 0.07, 0.10)
const COR_PETROLEO_BRILHO := Color(0.42, 0.44, 0.58)

static var _tex_gota: Texture2D = null


## Bolinha macia usada pelas partículas de petróleo
static func textura_gota() -> Texture2D:
	if _tex_gota == null:
		var g := Gradient.new()
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		g.offsets = PackedFloat32Array([0.0, 0.6, 0.75])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 16
		t.height = 16
		_tex_gota = t
	return _tex_gota


## Respingo de gotas de petróleo que sobem e caem (com brilho azulado em algumas)
static func respingo(pai: Node, pos: Vector2, forca: float = 1.0, quantidade: int = 26, z: int = 6) -> void:
	if pai == null:
		return
	var p := CPUParticles2D.new()
	p.texture = textura_gota()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = maxi(4, int(quantidade * clampf(forca, 0.4, 2.5)))
	p.lifetime = 0.75
	p.direction = Vector2.UP
	p.spread = 75.0
	p.gravity = Vector2(0, 1100)
	p.initial_velocity_min = 160.0 * forca
	p.initial_velocity_max = 430.0 * forca
	p.scale_amount_min = 0.5 * forca
	p.scale_amount_max = 1.35 * forca
	p.angular_velocity_min = -200
	p.angular_velocity_max = 200
	var g := Gradient.new()
	g.colors = PackedColorArray([COR_PETROLEO_BRILHO, COR_PETROLEO, Color(COR_PETROLEO, 0.0)])
	g.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	p.color_ramp = g
	p.z_index = z
	pai.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.emitting = true


## Estouro de gotinhas para todos os lados, igual ao impacto do suco: saem rápido,
## freiam no ar (sem gravidade) e somem passando do brilho para o preto.
static func explosao_gotas(pai: Node, pos: Vector2, forca: float = 1.0, quantidade: int = 26, z: int = 7) -> void:
	if pai == null:
		return
	var p := CPUParticles2D.new()
	p.texture = textura_gota()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = maxi(6, int(quantidade * clampf(forca, 0.5, 2.0)))
	p.lifetime = 0.55
	p.spread = 180.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 110.0 * forca
	p.initial_velocity_max = 320.0 * forca
	p.damping_min = 180.0
	p.damping_max = 300.0
	p.scale_amount_min = 0.5 * forca
	p.scale_amount_max = 1.4 * forca
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0.75, 0.78, 0.95, 1.0), Color(COR_PETROLEO_BRILHO, 0.95), Color(COR_PETROLEO, 0.0)])
	g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	p.color_ramp = g
	p.z_index = z
	pai.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.emitting = true


## "Estouro" do impacto, igual ao suco: clarão (modulate ~2.2 voltando ao branco) e,
## se `crescer` > 1, cresce com TRANS_BACK e volta ao tamanho.
static func estourar(s: CanvasItem, crescer: float = 1.0) -> void:
	if not is_instance_valid(s):
		return
	s.modulate = Color(2.2, 2.1, 2.5, s.modulate.a)
	var tw := s.create_tween()
	tw.tween_property(s, "modulate", Color(1, 1, 1, s.modulate.a), 0.2)
	if crescer > 1.0 and s is Node2D:
		var n := s as Node2D
		var base: Vector2 = n.scale
		n.scale = base * 1.1
		tw.parallel().tween_property(n, "scale", base * crescer, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(n, "scale", base, 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Fase final de todo golpe: se dissolve (abre um pouco e some) e é apagado.
static func dissolver(s: Node2D, duracao: float = 0.25, atraso: float = 0.0) -> void:
	if not is_instance_valid(s):
		return
	var tw := s.create_tween()
	if atraso > 0.0:
		tw.tween_interval(atraso)
	tw.tween_property(s, "scale", s.scale * Vector2(1.15, 0.85), duracao).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(s, "modulate:a", 0.0, duracao)
	tw.tween_callback(s.queue_free)


## Fumaça escura subindo (chaminés, transformação)
static func fumaca(pai: Node, pos: Vector2, forca: float = 1.0) -> void:
	if pai == null:
		return
	var p := CPUParticles2D.new()
	p.texture = textura_gota()
	p.one_shot = true
	p.explosiveness = 0.6
	p.amount = int(18 * forca)
	p.lifetime = 1.3
	p.direction = Vector2.UP
	p.spread = 35.0
	p.gravity = Vector2(0, -60)
	p.initial_velocity_min = 60.0 * forca
	p.initial_velocity_max = 160.0 * forca
	p.damping_min = 40
	p.damping_max = 80
	var curva := Curve.new()
	curva.add_point(Vector2(0, 0.6))
	curva.add_point(Vector2(1, 1.0))
	p.scale_amount_curve = curva
	p.scale_amount_min = 3.0 * forca
	p.scale_amount_max = 5.5 * forca
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0.2, 0.2, 0.24, 0.85), Color(0.3, 0.3, 0.34, 0.0)])
	p.color_ramp = g
	p.z_index = 7
	pai.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.emitting = true


## Aviso redondo no chão: borda que pulsa + preenchimento que cresce até a borda.
## Pisca branco no final: é a hora do golpe.
class AvisoCirculo extends Node2D:
	var raio: float = 100.0
	var progresso: float = 0.0
	var cor: Color = COR_AVISO
	var _t: float = 0.0

	func _ready() -> void:
		z_index = 1
		scale = Vector2(1.0, ACHATAMENTO)

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func definir_progresso(valor: float) -> void:
		progresso = valor

	func _draw() -> void:
		var pulso: float = 0.5 + 0.5 * sin(_t * 14.0)
		var final: bool = progresso > 0.85
		var c: Color = Color.WHITE if final and int(_t * 20.0) % 2 == 0 else cor
		draw_circle(Vector2.ZERO, raio, Color(cor, 0.08 + 0.05 * pulso))
		# preenchimento com borda macia
		var r: float = raio * ease(progresso, 0.6)
		draw_circle(Vector2.ZERO, r, Color(cor, 0.22))
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, Color(cor, 0.5), 3.0, true)
		draw_arc(Vector2.ZERO, raio, 0.0, TAU, 64, Color(c, 0.75 + 0.25 * pulso), 4.0 + 2.0 * pulso, true)

	## Cria, anima e devolve o aviso (some sozinho depois de `duracao`).
	static func mostrar(pai: Node, centro: Vector2, raio_: float, duracao: float) -> AvisoCirculo:
		var a := AvisoCirculo.new()
		a.raio = raio_
		pai.add_child(a)
		a.global_position = centro
		a.modulate.a = 0.0
		var tw := a.create_tween()
		tw.tween_property(a, "modulate:a", 1.0, minf(0.15, duracao * 0.3))
		tw.parallel().tween_method(a.definir_progresso, 0.0, 1.0, duracao)
		tw.tween_property(a, "modulate:a", 0.0, 0.12)
		tw.tween_callback(a.queue_free)
		return a


## Aviso em faixa (retângulo girado): usado pelo jato e pelo tapa.
## A origem é o começo da faixa; ela vai na direção `rotation`.
class AvisoFaixa extends Node2D:
	var comprimento: float = 600.0
	var largura: float = 80.0
	var progresso: float = 0.0
	var _t: float = 0.0

	func _ready() -> void:
		z_index = 1

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func definir_progresso(valor: float) -> void:
		progresso = valor

	func _draw() -> void:
		var pulso: float = 0.5 + 0.5 * sin(_t * 14.0)
		var final: bool = progresso > 0.85
		var c: Color = Color.WHITE if final and int(_t * 20.0) % 2 == 0 else COR_AVISO
		var r := Rect2(0.0, -largura / 2.0, comprimento, largura)
		draw_rect(r, Color(COR_AVISO, 0.08 + 0.05 * pulso))
		draw_rect(Rect2(0.0, -largura / 2.0, comprimento * ease(progresso, 0.6), largura), Color(COR_AVISO, 0.22))
		draw_rect(r, Color(c, 0.75 + 0.25 * pulso), false, 4.0 + 2.0 * pulso)
		# setinhas mostrando a direção
		var passo: float = 140.0
		var desl: float = fmod(_t * 260.0, passo)
		var x: float = desl
		while x < comprimento - 20.0:
			var a: float = largura * 0.22
			draw_polyline(PackedVector2Array([Vector2(x - a, -a), Vector2(x, 0), Vector2(x - a, a)]),
				Color(COR_AVISO, 0.55), 4.0)
			x += passo

	static func mostrar(pai: Node, inicio: Vector2, angulo: float, comprimento_: float,
			largura_: float, duracao: float) -> AvisoFaixa:
		var a := AvisoFaixa.new()
		a.comprimento = comprimento_
		a.largura = largura_
		pai.add_child(a)
		a.global_position = inicio
		a.rotation = angulo
		a.modulate.a = 0.0
		var tw := a.create_tween()
		tw.tween_property(a, "modulate:a", 1.0, minf(0.15, duracao * 0.3))
		tw.parallel().tween_method(a.definir_progresso, 0.0, 1.0, duracao)
		tw.tween_property(a, "modulate:a", 0.0, 0.12)
		tw.tween_callback(a.queue_free)
		return a


## Onda de choque: anel que se abre no chão e some (impactos)
class Choque extends Node2D:
	var raio_final: float = 160.0
	var cor: Color = Color(0.85, 0.88, 1.0)
	var progresso: float = 0.0

	func _ready() -> void:
		z_index = 2
		scale = Vector2(1.0, ACHATAMENTO)

	func definir(v: float) -> void:
		progresso = v
		queue_redraw()

	func _draw() -> void:
		var r: float = raio_final * ease(progresso, 0.35)
		var a: float = 1.0 - progresso
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 64, Color(cor, 0.9 * a), 10.0 * a + 2.0, true)
		draw_arc(Vector2.ZERO, r * 0.8, 0.0, TAU, 64, Color(COR_PETROLEO, 0.6 * a), 6.0 * a + 1.0, true)

	static func mostrar(pai: Node, centro: Vector2, raio: float, duracao: float = 0.4) -> void:
		if pai == null:
			return
		var c := Choque.new()
		c.raio_final = raio
		pai.add_child(c)
		c.global_position = centro
		var tw := c.create_tween()
		tw.tween_method(c.definir, 0.0, 1.0, duracao)
		tw.tween_callback(c.queue_free)


## Sombra oval no chão (mãos, gotas caindo, o próprio boss)
class Sombra extends Node2D:
	var raio: float = 60.0
	var forca: float = 0.35

	func _ready() -> void:
		z_index = 0

	func _draw() -> void:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.35))
		draw_circle(Vector2.ZERO, raio, Color(0, 0, 0, forca))
		draw_circle(Vector2.ZERO, raio * 0.65, Color(0, 0, 0, forca * 0.6))


## Poça escura que se espalha no chão antes de algo sair dela (mãos)
class Mancha extends Node2D:
	var raio: float = 70.0
	var _t: float = 0.0

	func _ready() -> void:
		z_index = 1
		scale = Vector2(0.0, 0.0)

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, ACHATAMENTO * 0.55))
		var pts := PackedVector2Array()
		for i in 24:
			var ang: float = TAU * i / 24.0
			var r: float = raio * (1.0 + 0.08 * sin(ang * 5.0 + _t * 6.0))
			pts.append(Vector2.from_angle(ang) * r)
		draw_colored_polygon(pts, Color(COR_PETROLEO, 0.92))
		draw_arc(Vector2(-raio * 0.2, -raio * 0.25), raio * 0.45, PI * 1.1, PI * 1.6, 12,
			Color(COR_PETROLEO_BRILHO, 0.6), 4.0)

	func abrir(duracao: float) -> void:
		var tw := create_tween()
		tw.tween_property(self, "scale", Vector2.ONE, duracao).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	func fechar(atraso: float, duracao: float) -> void:
		var tw := create_tween()
		tw.tween_interval(atraso)
		tw.tween_property(self, "scale", Vector2.ZERO, duracao).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.tween_callback(queue_free)


## Cópia fantasma de um sprite que some (rastro de movimento rápido)
static func fantasma(pai: Node, de: Sprite2D, duracao: float = 0.22, cor: Color = Color(0.35, 0.37, 0.5, 0.55)) -> void:
	if pai == null or not is_instance_valid(de):
		return
	var f := Sprite2D.new()
	f.texture = de.texture
	f.hframes = de.hframes
	f.vframes = de.vframes
	f.frame = de.frame
	f.centered = de.centered
	f.offset = de.offset
	f.flip_h = de.flip_h
	f.texture_filter = de.texture_filter
	f.global_transform = de.global_transform
	f.z_index = de.z_index - 1
	f.modulate = cor
	pai.add_child(f)
	var tw := f.create_tween()
	tw.tween_property(f, "modulate:a", 0.0, duracao)
	tw.tween_callback(f.queue_free)


## Gota de petróleo atirada (peteleco e respingos dos meteoros). Igual ao suco:
## nasce (cresce esticando), voa (estica na direção do voo e balança) e estoura.
class GotaProjetil extends Area2D:
	var velocidade: Vector2 = Vector2.RIGHT * 400.0
	var dano: int = 12
	var vida: float = 3.0
	var escala: float = 0.45
	var _sprite: Sprite2D
	var _rastro: CPUParticles2D
	var _acabou: bool = false
	var _t: float = 0.0

	# O quadro 2 da tira "gota" é a gota voando (cabeça embaixo à esquerda, rastro para cima à direita)
	const ANGULO_ARTE: float = 2.6

	func _ready() -> void:
		z_index = 5
		monitorable = false
		var forma := CollisionShape2D.new()
		var c := CircleShape2D.new()
		c.radius = 18.0
		forma.shape = c
		add_child(forma)
		body_entered.connect(_ao_tocar)

		_sprite = BossAnims.criar("gota")
		BossAnims.definir(_sprite, 2)
		# A cabeça da gota fica na origem
		_sprite.offset = Vector2(-45, -142)
		_sprite.rotation = velocidade.angle() - ANGULO_ARTE
		_sprite.scale = Vector2.ZERO
		add_child(_sprite)

		# Rastro de gotinhas
		_rastro = CPUParticles2D.new()
		_rastro.texture = BossEfeitos.textura_gota()
		_rastro.amount = 14
		_rastro.lifetime = 0.35
		_rastro.local_coords = false
		_rastro.direction = -velocidade.normalized()
		_rastro.spread = 20.0
		_rastro.gravity = Vector2(0, 250)
		_rastro.initial_velocity_min = 20.0
		_rastro.initial_velocity_max = 60.0
		_rastro.scale_amount_min = 0.4
		_rastro.scale_amount_max = 0.9
		var g := Gradient.new()
		g.colors = PackedColorArray([COR_PETROLEO_BRILHO, Color(COR_PETROLEO, 0.0)])
		_rastro.color_ramp = g
		_rastro.z_index = 4
		add_child(_rastro)

		# Nasce: cresce rápido com um "pulinho"
		var tw := create_tween()
		tw.tween_property(_sprite, "scale", Vector2.ONE * escala * 1.15, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(_sprite, "scale", Vector2.ONE * escala, 0.07)

	func _physics_process(delta: float) -> void:
		if _acabou:
			return
		_t += delta
		global_position += velocidade * delta
		# Balança enquanto voa (gelatinoso)
		if _t > 0.16:
			var b: float = sin(_t * 26.0) * 0.08
			_sprite.scale = Vector2(escala * (1.0 + b), escala * (1.0 - b))
		vida -= delta
		if vida <= 0.0:
			_estourar(false)

	func _ao_tocar(corpo: Node) -> void:
		if _acabou or not corpo.is_in_group("player"):
			return
		if corpo.has_method("take_damage"):
			corpo.take_damage(dano)
		# estoura mais para dentro do tubarão, como o suco
		if corpo is Node2D:
			global_position = (corpo as Node2D).global_position + Vector2(0, -30) - velocidade.normalized() * 10.0
		_estourar(true)

	func _estourar(acertou: bool) -> void:
		_acabou = true
		Sons.tocar("gota_splat", global_position, 2.0, 0.7) # gota de petróleo: mais grave
		set_deferred("monitoring", false)
		_rastro.emitting = false
		BossAnims.definir(_sprite, 3)
		_sprite.rotation = 0.0
		_sprite.offset = Vector2(-60, -118)
		if acertou:
			BossEfeitos.explosao_gotas(get_parent(), global_position, 0.8, 26)
		else:
			BossEfeitos.respingo(get_parent(), global_position, 0.35, 12)
		var tw := create_tween()
		_sprite.scale = Vector2.ONE * escala * 1.2
		_sprite.modulate = Color(2.2, 2.1, 2.5) if acertou else Color(1.4, 1.4, 1.5)
		tw.tween_property(_sprite, "scale", Vector2.ONE * escala * (1.9 if acertou else 1.3), 0.12)\
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(_sprite, "modulate", Color.WHITE, 0.2)
		tw.tween_property(self, "modulate:a", 0.0, 0.22)
		tw.tween_callback(queue_free)


## Poça de petróleo no chão: deixa o tubarão mais lento enquanto ele está em cima.
## Espalha ao aparecer, ondula e some encolhendo depois de `duracao`.
class Poca extends Node2D:
	var raio: float = 80.0
	var duracao: float = 5.0
	var _sprite: Sprite2D
	var _ativa: bool = false
	var _t: float = 0.0
	var _esc: float = 1.0

	func _ready() -> void:
		z_index = 0
		add_to_group("boss_pocas")
		_sprite = BossAnims.criar("geiser")
		BossAnims.definir(_sprite, 4)
		# Quadro final = só a poça; a arte tem ~150 px de largura
		_esc = (raio * 2.2) / 150.0
		_sprite.scale = Vector2(_esc * 0.3, _esc * 0.2)
		_sprite.position = Vector2(0, 28.0 * _esc)
		add_child(_sprite)
		var tw := create_tween()
		tw.tween_property(_sprite, "scale", Vector2.ONE * _esc, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_callback(func() -> void: _ativa = true)
		tw.tween_interval(duracao)
		tw.tween_callback(func() -> void: _ativa = false)
		tw.tween_property(_sprite, "scale", Vector2(_esc * 0.2, _esc * 0.1), 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(_sprite, "modulate:a", 0.0, 0.6)
		tw.tween_callback(queue_free)

	func _process(delta: float) -> void:
		if not _ativa:
			return
		_t += delta
		var o: float = sin(_t * 3.0) * 0.03
		_sprite.scale = Vector2(_esc * (1.0 + o), _esc * (1.0 - o))

	func contem(ponto: Vector2) -> bool:
		if not _ativa:
			return false
		var d: Vector2 = ponto - global_position
		d.y /= ACHATAMENTO
		return d.length() <= raio


## Aviso em leque (setor): mostra por onde o jato vai VARRER, da boca até longe.
class AvisoSetor extends Node2D:
	var raio: float = 1400.0
	var ang_ini: float = 0.0
	var ang_fim: float = 1.0
	var progresso: float = 0.0
	var _t: float = 0.0

	func _ready() -> void:
		z_index = 1

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func definir_progresso(valor: float) -> void:
		progresso = valor

	func _pontos(r: float, a0: float, a1: float) -> PackedVector2Array:
		var pts := PackedVector2Array([Vector2.ZERO])
		var passos: int = 32
		for i in passos + 1:
			pts.append(Vector2.from_angle(lerpf(a0, a1, float(i) / passos)) * r)
		return pts

	func _draw() -> void:
		var pulso: float = 0.5 + 0.5 * sin(_t * 14.0)
		var final: bool = progresso > 0.85
		var c: Color = Color.WHITE if final and int(_t * 20.0) % 2 == 0 else COR_AVISO
		draw_colored_polygon(_pontos(raio, ang_ini, ang_fim), Color(COR_AVISO, 0.07 + 0.04 * pulso))
		# O preenchimento anda no sentido em que o jato vai varrer
		var a_prog: float = lerpf(ang_ini, ang_fim, ease(progresso, 0.6))
		if absf(a_prog - ang_ini) > 0.01:
			draw_colored_polygon(_pontos(raio, ang_ini, a_prog), Color(COR_AVISO, 0.2))
		var borda := _pontos(raio, ang_ini, ang_fim)
		borda.append(Vector2.ZERO)
		draw_polyline(borda, Color(c, 0.7 + 0.3 * pulso), 4.0 + 2.0 * pulso, true)
		# seta curva mostrando o sentido da varredura
		var r_seta: float = 260.0 + fmod(_t * 300.0, raio - 300.0)
		var a_seta: float = lerpf(ang_ini, ang_fim, 0.85)
		var ponta: Vector2 = Vector2.from_angle(a_seta) * r_seta
		var tras: Vector2 = Vector2.from_angle(a_seta - signf(ang_fim - ang_ini) * 0.06) * r_seta
		var lado: Vector2 = (ponta - tras).orthogonal().normalized() * 22.0
		draw_polyline(PackedVector2Array([tras + lado, ponta, tras - lado]), Color(COR_AVISO, 0.6), 5.0)

	static func mostrar(pai: Node, origem: Vector2, a0: float, a1: float, raio_: float, duracao: float) -> AvisoSetor:
		var a := AvisoSetor.new()
		a.raio = raio_
		a.ang_ini = a0
		a.ang_fim = a1
		pai.add_child(a)
		a.global_position = origem
		a.modulate.a = 0.0
		var tw := a.create_tween()
		tw.tween_property(a, "modulate:a", 1.0, minf(0.15, duracao * 0.3))
		tw.parallel().tween_method(a.definir_progresso, 0.0, 1.0, duracao)
		tw.tween_property(a, "modulate:a", 0.0, 0.12)
		tw.tween_callback(a.queue_free)
		return a


## Zona segura do ultra ataque: bolha de água limpa no chão (o petróleo não entra nela).
## Mostra quanto tempo falta com um anel que vai fechando.
class ZonaSegura extends Node2D:
	const COR := Color(0.45, 0.95, 1.0)
	var raio: float = 130.0
	var progresso: float = 0.0
	var _t: float = 0.0
	var _bolhas: Array = []

	func _ready() -> void:
		z_index = -1
		for i in 9:
			_bolhas.append([randf() * TAU, randf_range(0.2, 0.85), randf_range(0.6, 1.4), randf()])

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func definir_progresso(valor: float) -> void:
		progresso = valor

	func _draw() -> void:
		var pulso: float = 0.5 + 0.5 * sin(_t * 6.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, ACHATAMENTO))
		draw_circle(Vector2.ZERO, raio, Color(COR, 0.16 + 0.06 * pulso))
		draw_circle(Vector2.ZERO, raio * 0.6, Color(COR, 0.08))
		draw_arc(Vector2.ZERO, raio, 0.0, TAU, 64, Color(COR, 0.85), 4.0 + 2.0 * pulso, true)
		# tempo: arco grosso que vai sumindo
		var resta: float = 1.0 - progresso
		if resta > 0.0:
			draw_arc(Vector2.ZERO, raio + 14.0, -PI / 2.0, -PI / 2.0 + TAU * resta, 64,
				Color(1, 1, 1, 0.9), 7.0, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# bolhinhas subindo
		for b in _bolhas:
			var fase: float = fmod(_t * b[2] + b[3], 1.0)
			var p: Vector2 = Vector2.from_angle(b[0]) * raio * b[1]
			p.y *= ACHATAMENTO
			p.y -= fase * 70.0
			draw_arc(p, 4.0 + 5.0 * b[1], 0.0, TAU, 16, Color(COR, 0.8 * (1.0 - fase)), 2.0, true)

	static func mostrar(pai: Node, centro: Vector2, raio_: float, duracao: float) -> ZonaSegura:
		var z := ZonaSegura.new()
		z.raio = raio_
		pai.add_child(z)
		z.global_position = centro
		z.scale = Vector2.ZERO
		var tw := z.create_tween()
		tw.tween_property(z, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_method(z.definir_progresso, 0.0, 1.0, duracao)
		return z

	func sumir() -> void:
		var tw := create_tween()
		tw.tween_property(self, "modulate:a", 0.0, 0.4)
		tw.tween_callback(queue_free)


## Ultra ataque: a arena inteira é inundada de petróleo, saindo da fábrica em onda.
## Só as zonas seguras ficam limpas. Feita de muitas "bolhas" de petróleo (borda gosmenta).
class Inundacao extends Node2D:
	var area: Rect2
	var origem: Vector2
	var zonas: Array[Vector2] = []
	var raio_zona: float = 130.0
	var frente: float = 0.0       # até onde o petróleo já chegou (distância da origem)
	var secando: float = 0.0      # 0 = cheio, 1 = seco
	var _manchas: Array = []      # [pos local, raio, distância da origem, fase]
	var _t: float = 0.0
	var _dist_max: float = 0.0

	func _ready() -> void:
		z_index = -2
		var passo: float = 62.0
		var y: float = area.position.y - 30.0
		while y < area.end.y + 30.0:
			var x: float = area.position.x - 30.0
			while x < area.end.x + 30.0:
				var p := Vector2(x + randf_range(-18, 18), y + randf_range(-14, 14))
				var r: float = randf_range(48.0, 64.0)
				var livre: bool = true
				for z in zonas:
					var d: Vector2 = p - z
					d.y /= ACHATAMENTO
					if d.length() < raio_zona + r * 0.55:
						livre = false
						break
				if livre:
					var dist: float = p.distance_to(origem)
					_manchas.append([p - global_position, r, dist, randf() * TAU])
					_dist_max = maxf(_dist_max, dist)
				x += passo
			y += passo * 0.8

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var vis: float = 1.0 - secando
		if vis <= 0.0:
			return
		for m in _manchas:
			if m[2] > frente:
				continue
			# recém-chegada: cresce; depois ondula devagar
			var chegada: float = clampf((frente - m[2]) / 90.0, 0.0, 1.0)
			var r: float = m[1] * chegada * (0.92 + 0.08 * sin(_t * 3.0 + m[3])) * vis
			draw_circle(m[0], r, Color(COR_PETROLEO, 0.93))
		# brilhos lustrosos espalhados (poucos e fracos, aparecendo e sumindo devagar)
		for i in range(0, _manchas.size(), 5):
			var m: Array = _manchas[i]
			if m[2] > frente:
				continue
			var a: float = 0.07 * maxf(0.0, sin(_t * 1.3 + m[3] * 3.0))
			if a <= 0.005:
				continue
			draw_set_transform(m[0] + Vector2(-m[1] * 0.2, -m[1] * 0.25), 0.4, Vector2(1.0, 0.45))
			draw_circle(Vector2.ZERO, m[1] * 0.45 * vis, Color(COR_PETROLEO_BRILHO, a))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	## Enche a arena inteira em `duracao` segundos (da fábrica para fora)
	func encher(duracao: float) -> Tween:
		var tw := create_tween()
		tw.tween_property(self, "frente", _dist_max + 100.0, duracao).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		return tw

	## O petróleo atingiu este ponto? (fora das zonas seguras)
	func cobre(ponto: Vector2) -> bool:
		if secando > 0.5 or ponto.distance_to(origem) > frente:
			return false
		for z in zonas:
			var d: Vector2 = ponto - z
			d.y /= ACHATAMENTO
			if d.length() < raio_zona:
				return false
		return true

	func secar(duracao: float) -> void:
		var tw := create_tween()
		tw.tween_property(self, "secando", 1.0, duracao).set_trans(Tween.TRANS_SINE)
		tw.tween_callback(queue_free)
