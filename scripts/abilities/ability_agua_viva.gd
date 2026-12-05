extends Node2D
## Habilidade "Água-viva": de tempos em tempos o tubarão lança uma água-viva num arco
## até o MAIOR grupo de inimigos por perto. Ao cair ela vira uma zona elétrica: dá
## choque (dano contínuo) em quem está dentro e deixa lento. Depois murcha e some.
##
## Criada pelo Player (desbloquear_ataque) quando o jogador escolhe esse ataque.
## O alcance do ataque (upgrade) aumenta o raio da zona.

@export var cooldown: float = 5.5
@export var dano_tick: int = 3          # dano por choque
@export var parcela_dano_base: float = 0.3 # quanto do dano base do jogador entra em cada choque
@export var intervalo_tick: float = 0.5 # segundos entre choques
@export var raio: float = 130.0
@export var duracao: float = 3.0        # quanto tempo a zona fica ativa
@export var alcance_lancamento: float = 540.0
@export var lentidao: float = 0.65      # velocidade dos inimigos dentro da zona (0.65 = 65%)

var player: Node = null
var escala_raio: float = 1.0 # upgrade de alcance

var _timer: Timer


func _ready() -> void:
	_timer = Timer.new()
	_timer.name = "Timer" # o Player procura "Timer" para aplicar a cadência de ataque
	_timer.wait_time = cooldown
	_timer.timeout.connect(_lancar)
	add_child(_timer)
	_timer.start()
	# Primeiro lançamento logo depois de desbloquear (o jogador vê o ataque novo na hora)
	get_tree().create_timer(0.6, false).timeout.connect(_lancar)


func _lancar() -> void:
	if not is_instance_valid(player) or player.is_dead():
		return

	var alvo = _melhor_alvo()
	if alvo == null:
		return

	var zona := ZonaAguaViva.new()
	zona.raio = raio * escala_raio
	zona.dano = dano_tick + roundi(player.attack_damage * parcela_dano_base)
	zona.intervalo = intervalo_tick
	zona.duracao = duracao
	zona.lentidao = lentidao
	get_tree().current_scene.add_child(zona)
	zona.lancar(player.global_position + Vector2(0, -40), alvo)


# Inimigo com mais vizinhos em volta (dentro do raio da zona), perto do jogador
func _melhor_alvo():
	var inimigos: Array = []
	for i in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(i) and i.visible and i.global_position.distance_to(player.global_position) <= alcance_lancamento:
			inimigos.append(i)
	if inimigos.is_empty():
		return null

	var r: float = raio * escala_raio
	var melhor: Vector2 = inimigos[0].global_position
	var melhor_nota: float = -1.0
	for a in inimigos:
		var nota: float = 0.0
		for b in inimigos:
			if a.global_position.distance_to(b.global_position) <= r:
				nota += 1.0
		# Empate: prefere o mais perto do jogador
		nota -= a.global_position.distance_to(player.global_position) / (alcance_lancamento * 10.0)
		if nota > melhor_nota:
			melhor_nota = nota
			melhor = a.global_position
	return melhor


# ==============================================================================
# A água-viva em si: voo em arco -> pouso (estouro) -> zona elétrica -> murchar
# ==============================================================================
class ZonaAguaViva extends Node2D:
	var raio: float = 140.0
	var dano: int = 4
	var intervalo: float = 0.4
	var duracao: float = 4.0
	var lentidao: float = 0.5

	var _corpo: Sprite2D
	var _sombra: Sprite2D
	var _fase: String = "voo"
	var _t: float = 0.0
	var _t_zona: float = 0.0
	var _raio_visual: float = 0.0
	var _tick: float = 0.15
	var _brilho: float = 0.0
	var _raios: Array = []       # faíscas soltas dentro da zona
	var _tempo_raios: float = 0.0
	var _choques: Array = []     # [pontos, vida] dos raios até os inimigos atingidos
	var _escala_corpo: float = 0.85

	func _ready() -> void:
		z_index = 1

		_sombra = Sprite2D.new()
		_sombra.texture = EfeitosAtaque.textura_nuvem()
		_sombra.modulate = Color(0, 0, 0, 0.0)
		_sombra.scale = Vector2(0.55, 0.2)
		add_child(_sombra)

		_corpo = Sprite2D.new()
		_corpo.texture = load("res://assets/agua_viva_sheet.png")
		_corpo.hframes = 8
		_corpo.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_corpo.z_index = 5
		_corpo.offset = Vector2(0, -20) # o "pé" fica embaixo do sino
		add_child(_corpo)

	# Sai de `de` e cai em `ate`, fazendo um arco
	func lancar(de: Vector2, ate: Vector2) -> void:
		global_position = ate
		var inicio: Vector2 = de - ate
		var dist: float = inicio.length()
		var tempo: float = clampf(dist / 750.0, 0.38, 0.7)
		Sons.tocar("agua_viva_lanca")
		var altura: float = 90.0 + dist * 0.22
		_corpo.position = inicio
		_corpo.scale = Vector2.ONE * _escala_corpo * 0.55

		var voar := func(t: float) -> void:
			if not is_instance_valid(_corpo):
				return
			_corpo.position = inicio.lerp(Vector2.ZERO, t) + Vector2(0, -altura * 4.0 * t * (1.0 - t))
			# Gira um pouquinho no ar (vai e volta) e cresce chegando perto do chão
			_corpo.rotation = sin(t * TAU) * 0.35 * (1.0 - t)
			_corpo.scale = Vector2.ONE * _escala_corpo * lerpf(0.55, 1.0, t)
			_sombra.modulate.a = 0.35 * t
			_sombra.scale = Vector2(0.55, 0.2) * lerpf(0.4, 1.0, t)

		var tw := create_tween()
		tw.tween_method(voar, 0.0, 1.0, tempo).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_callback(_pousar)

	func _pousar() -> void:
		_fase = "zona"
		Sons.tocar("agua_viva_pousa", global_position)
		_corpo.rotation = 0.0
		# Estouro igual ao suco: clarão + esmaga no chão e volta com elástico
		EfeitosAtaque.estourar(_corpo)
		_corpo.scale = Vector2(1.55, 0.5) * _escala_corpo
		var tw := _corpo.create_tween()
		tw.tween_property(_corpo, "scale", Vector2.ONE * _escala_corpo, 0.5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		EfeitosAtaque.respingo(get_parent(), global_position, Color(1.0, 0.55, 0.9), Color(0.5, 0.2, 0.9), 24, 1.1)
		EfeitosAtaque.respingo(get_parent(), global_position, Color(0.6, 0.95, 1.0), Color(0.2, 0.5, 1.0), 12, 0.8)
		# A zona abre com TRANS_BACK (passa um pouco do tamanho e assenta)
		var abrir := create_tween()
		abrir.tween_property(self, "_raio_visual", raio, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_brilho = 1.0

	func _process(delta: float) -> void:
		_t += delta
		_brilho = maxf(0.0, _brilho - delta * 4.0)

		match _fase:
			"voo":
				_corpo.frame = int(_t / 0.05) % 8
			"zona":
				_t_zona += delta
				_corpo.frame = int(_t / 0.09) % 8
				# Flutua devagar sobre a zona
				_corpo.position = Vector2(sin(_t * 1.7) * 3.0, -6.0 + sin(_t * 3.2) * 5.0)
				_tick -= delta
				if _tick <= 0.0:
					_tick = intervalo
					_choque()
				if _t_zona >= duracao:
					_murchar()
			"fim":
				_corpo.frame = int(_t / 0.13) % 8

		# Faíscas soltas trocam bem rápido (parece eletricidade viva)
		_tempo_raios -= delta
		if _tempo_raios <= 0.0 and _raio_visual > 10.0:
			_tempo_raios = 0.07
			_raios.clear()
			for i in randi_range(2, 4):
				var fim: Vector2 = Vector2.RIGHT.rotated(randf() * TAU) * _raio_visual * randf_range(0.45, 0.95)
				var ini: Vector2 = fim * randf_range(0.0, 0.4) + Vector2(0, -10)
				_raios.append(EfeitosAtaque.zigue_zague(ini, fim, 7.0, 5))

		for c in _choques:
			c[1] -= delta
		_choques = _choques.filter(func(c) -> bool: return c[1] > 0.0)
		queue_redraw()

	func _choque() -> void:
		var algum: bool = false
		for inimigo in get_tree().get_nodes_in_group("enemies"):
			if not is_instance_valid(inimigo) or not inimigo.visible:
				continue
			var dif: Vector2 = EfeitosAtaque.ponto_alvo(inimigo, global_position, inimigo.global_position) - global_position
			if dif.length() > raio + 20.0:
				continue
			EfeitosAtaque.dano_continuo(inimigo, dano)
			if inimigo.has_method("aplicar_lentidao"):
				inimigo.aplicar_lentidao(lentidao, intervalo + 0.35)
			# Raio da água-viva até o inimigo
			_choques.append([EfeitosAtaque.zigue_zague(Vector2(0, -16), dif + Vector2(0, -30), 10.0, 7), 0.12])
			algum = true
		if algum:
			_brilho = 1.0
			Sons.tocar("choque", global_position)
			# O sino pisca a cada choque
			_corpo.modulate = Color(1.8, 1.8, 2.2)
			_corpo.create_tween().tween_property(_corpo, "modulate", Color.WHITE, 0.15)

	func _murchar() -> void:
		_fase = "fim"
		var tw := create_tween().set_parallel(true)
		tw.tween_property(self, "_raio_visual", 0.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.tween_property(_corpo, "scale", Vector2(1.25, 0.35) * _escala_corpo, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		tw.tween_property(_corpo, "position:y", 8.0, 0.5)
		tw.tween_property(_corpo, "modulate:a", 0.0, 0.5).set_delay(0.1)
		tw.tween_property(_sombra, "modulate:a", 0.0, 0.5)
		tw.chain().tween_callback(queue_free)
		get_tree().create_timer(0.3).timeout.connect(func() -> void:
			if is_inside_tree():
				EfeitosAtaque.respingo(get_parent(), global_position, Color(1.0, 0.6, 0.95), Color(0.4, 0.2, 0.8), 14, 0.7)
		)

	func _draw() -> void:
		if _raio_visual <= 1.0:
			return
		var r: float = _raio_visual * (1.0 + sin(_t * 6.0) * 0.025)
		var b: float = _brilho
		# Chão eletrizado
		draw_circle(Vector2.ZERO, r, Color(0.55, 0.3, 0.95, 0.13 + 0.1 * b))
		draw_circle(Vector2.ZERO, r * 0.62, Color(0.95, 0.5, 1.0, 0.07 + 0.06 * b))
		# Borda que pulsa
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 72, Color(0.7, 0.9, 1.0, 0.55 + 0.4 * b), 3.0, true)
		draw_arc(Vector2.ZERO, r + 4.0, 0.0, TAU, 72, Color(0.7, 0.9, 1.0, 0.15 + 0.2 * b), 6.0, true)
		# Anel tracejado girando por dentro
		var a0: float = _t * 0.9
		for k in 12:
			var a: float = a0 + k * TAU / 12.0
			draw_arc(Vector2.ZERO, r * 0.8, a, a + 0.26, 6, Color(1.0, 0.7, 1.0, 0.4), 2.0, true)
		# Faíscas
		for pts in _raios:
			draw_polyline(pts, Color(0.6, 0.85, 1.0, 0.25), 5.0, true)
			draw_polyline(pts, Color(0.9, 0.97, 1.0, 0.9), 1.6, true)
		# Raios até os inimigos atingidos
		for c in _choques:
			var a: float = clampf(c[1] / 0.12, 0.0, 1.0)
			draw_polyline(c[0], Color(0.65, 0.85, 1.0, 0.35 * a), 7.0, true)
			draw_polyline(c[0], Color(1.0, 1.0, 1.0, a), 2.2, true)
