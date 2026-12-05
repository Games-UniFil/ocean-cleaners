extends Node2D
## Habilidade "Lula": de tempos em tempos uma lulinha sai do tubarão, nada em jatos
## até um grupo de inimigos, solta uma NUVEM DE TINTA e foge. Quem fica dentro da
## nuvem leva dano aos pouquinhos e fica CEGO: para de perseguir e vaga perdido.
##
## Criada pelo Player (desbloquear_ataque) quando o jogador escolhe esse ataque.
## O alcance do ataque (upgrade) aumenta o tamanho da nuvem.

@export var cooldown: float = 6.5
@export var dano_tick: int = 3
@export var parcela_dano_base: float = 0.25 # quanto do dano base do jogador entra em cada tick
@export var intervalo_tick: float = 0.5
@export var raio: float = 115.0
@export var duracao: float = 2.6        # quanto tempo a nuvem fica
@export var tempo_cegueira: float = 1.1 # cada inimigo fica cego UMA vez por nuvem (não renova)
@export var alcance_lancamento: float = 480.0

var player: Node = null
var escala_raio: float = 1.0 # upgrade de alcance

var _timer: Timer


func _ready() -> void:
	_timer = Timer.new()
	_timer.name = "Timer" # o Player procura "Timer" para aplicar a cadência de ataque
	_timer.wait_time = cooldown
	_timer.timeout.connect(_soltar)
	add_child(_timer)
	_timer.start()
	get_tree().create_timer(0.8, false).timeout.connect(_soltar)


func _soltar() -> void:
	if not is_instance_valid(player) or player.is_dead():
		return

	var alvo = _melhor_alvo()
	if alvo == null:
		return

	var lula := Lula.new()
	lula.raio = raio * escala_raio
	lula.dano = dano_tick + roundi(player.attack_damage * parcela_dano_base)
	lula.intervalo = intervalo_tick
	lula.duracao = duracao
	lula.tempo_cegueira = tempo_cegueira
	get_tree().current_scene.add_child(lula)
	lula.nadar(player.global_position + Vector2(0, -36), alvo)


# Inimigo com mais vizinhos dentro do raio da nuvem, perto do jogador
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
		nota -= a.global_position.distance_to(player.global_position) / (alcance_lancamento * 10.0)
		if nota > melhor_nota:
			melhor_nota = nota
			melhor = a.global_position
	return melhor + Vector2(0, -30) # mira no corpo, não nos pés


# ==============================================================================
# A lulinha: nada em jatos -> incha -> solta a tinta -> foge sumindo
# ==============================================================================
class Lula extends Node2D:
	var raio: float = 125.0
	var dano: int = 3
	var intervalo: float = 0.35
	var duracao: float = 3.5
	var tempo_cegueira: float = 1.6

	const ESCALA: float = 0.9
	const JATOS: int = 2 # quantos "impulsos" ela dá até chegar

	var _s: Sprite2D
	var _rastro: CPUParticles2D
	var _t: float = 0.0
	var _vel_quadro: float = 0.06

	func _ready() -> void:
		z_index = 6
		_s = Sprite2D.new()
		_s.texture = load("res://assets/lula_sheet.png")
		_s.hframes = 8
		_s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_s.scale = Vector2.ONE * ESCALA
		add_child(_s)

		# Bolhinhas saindo de trás enquanto ela nada
		_rastro = CPUParticles2D.new()
		_rastro.texture = EfeitosAtaque.textura_gota()
		_rastro.amount = 14
		_rastro.lifetime = 0.45
		_rastro.direction = Vector2.LEFT
		_rastro.spread = 25.0
		_rastro.gravity = Vector2.ZERO
		_rastro.initial_velocity_min = 30.0
		_rastro.initial_velocity_max = 80.0
		_rastro.scale_amount_min = 0.4
		_rastro.scale_amount_max = 1.0
		_rastro.color = Color(0.85, 0.95, 1.0, 0.7)
		_rastro.position = Vector2(-26, 0)
		_rastro.show_behind_parent = true
		add_child(_rastro)

	func _process(delta: float) -> void:
		_t += delta
		_s.frame = int(_t / _vel_quadro) % 8

	func nadar(de: Vector2, ate: Vector2) -> void:
		global_position = de
		var dir: Vector2 = de.direction_to(ate)
		if dir == Vector2.ZERO:
			dir = Vector2.RIGHT
		_virar_para(dir)
		var tempo: float = clampf(de.distance_to(ate) / 560.0, 0.4, 0.85)
		Sons.tocar("lula_jato")

		# Sai "cuspida" do tubarão: nasce pequena e estoura no tamanho
		_s.scale = Vector2.ONE * ESCALA * 0.3
		EfeitosAtaque.estourar(_s)

		# Jatos: cada impulso acelera de uma vez e vai freando (como lula de verdade),
		# e o corpo estica na hora do impulso e volta
		var mover := func(t: float) -> void:
			var s: float = t * JATOS
			var k: float = minf(floorf(s), JATOS - 1)
			var fr: float = clampf(s - k, 0.0, 1.0)
			var f: float = (k + 1.0 - pow(1.0 - fr, 3.0)) / JATOS
			global_position = de.lerp(ate, f)
			var estica: float = 0.28 * pow(1.0 - fr, 2.0)
			var nasce: float = minf(1.0, t * 6.0)
			_s.scale = Vector2(1.0 + estica, 1.0 - estica * 0.6) * ESCALA * lerpf(0.3, 1.0, nasce)

		var tw := create_tween()
		tw.tween_method(mover, 0.0, 1.0, tempo)
		tw.tween_callback(_soltar_tinta.bind(dir))

	func _virar_para(dir: Vector2) -> void:
		# A arte nada para a DIREITA. Indo para a esquerda espelha em vez de ficar de cabeça para baixo.
		if dir.x < 0.0:
			_s.flip_h = true
			rotation = (-dir).angle()
			_rastro.position = Vector2(26, 0)
			_rastro.direction = Vector2.RIGHT
		else:
			_s.flip_h = false
			rotation = dir.angle()

	func _soltar_tinta(dir: Vector2) -> void:
		_rastro.emitting = false
		_vel_quadro = 0.035
		# Incha (TRANS_BACK) e "espirra" a tinta com um clarão
		var tw := create_tween()
		tw.tween_property(_s, "scale", Vector2(0.8, 1.35) * ESCALA, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_callback(func() -> void:
			var nuvem := NuvemTinta.new()
			nuvem.raio = raio
			nuvem.dano = dano
			nuvem.intervalo = intervalo
			nuvem.duracao = duracao
			nuvem.tempo_cegueira = tempo_cegueira
			get_parent().add_child(nuvem)
			nuvem.global_position = global_position
			Sons.tocar("lula_tinta", global_position)
			EfeitosAtaque.respingo(get_parent(), global_position, Color(0.3, 0.2, 0.45), Color(0.05, 0.02, 0.1), 26, 1.2, 4)
			EfeitosAtaque.estourar(_s)
		)
		# Foge para a frente, rápido, encolhendo e sumindo
		tw.tween_property(_s, "scale", Vector2(1.3, 0.75) * ESCALA, 0.08)
		var fuga: Vector2 = global_position + dir * 190.0
		tw.tween_property(self, "global_position", fuga, 0.45).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(_s, "scale", Vector2.ONE * ESCALA * 0.6, 0.45)
		tw.parallel().tween_property(self, "modulate:a", 0.0, 0.35).set_delay(0.12)
		tw.tween_callback(queue_free)


# ==============================================================================
# Nuvem de tinta: várias manchas macias que crescem, "respiram" e se desfazem
# ==============================================================================
class NuvemTinta extends Node2D:
	var raio: float = 125.0
	var dano: int = 3
	var intervalo: float = 0.35
	var duracao: float = 3.5
	var tempo_cegueira: float = 1.6

	var _manchas: Array = [] # [sprite, deslocamento, fase, velocidade, escala base]
	var _t: float = 0.0
	var _tick: float = 0.1
	var _acabando: bool = false
	var _ja_cegos: Dictionary = {} # quem já ficou cego por esta nuvem

	func _ready() -> void:
		z_index = 3 # por cima dos inimigos: eles "somem" dentro da tinta
		var tex: Texture2D = EfeitosAtaque.textura_nuvem()
		var n: int = 9
		for i in n:
			var s := Sprite2D.new()
			s.texture = tex
			var escuro: bool = i < 6
			s.modulate = Color(0.08, 0.05, 0.14, 0.0) if escuro else Color(0.3, 0.18, 0.45, 0.0)
			var desloc: Vector2 = Vector2.ZERO if i == 0 else Vector2.RIGHT.rotated(TAU * i / n + randf_range(-0.3, 0.3)) * raio * randf_range(0.3, 0.6)
			var tam: float = (raio * (1.05 if escuro else 0.55)) / 128.0 * randf_range(0.85, 1.15)
			s.scale = Vector2.ONE * tam * 0.1
			add_child(s)
			_manchas.append([s, desloc, randf() * TAU, randf_range(1.2, 2.2), tam])

			# Nasce do centro e se espalha (cada mancha um pouquinho depois da outra)
			var alvo_a: float = 0.8 if escuro else 0.45
			var tw := s.create_tween().set_parallel(true)
			tw.tween_property(s, "scale", Vector2.ONE * tam, 0.4).set_delay(i * 0.03).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(s, "modulate:a", alvo_a, 0.2).set_delay(i * 0.03)

	func _process(delta: float) -> void:
		_t += delta
		# Manchas ondulando devagar (a nuvem parece viva, não um carimbo parado)
		for m in _manchas:
			var s: Sprite2D = m[0]
			var abre: float = minf(1.0, _t / 0.4)
			s.position = m[1] * abre + Vector2(sin(_t * m[3] + m[2]), cos(_t * m[3] * 0.8 + m[2])) * 7.0
			# Depois de nascer, "respira" (cresce e encolhe de leve)
			if not _acabando and _t > 0.7:
				var forca: float = clampf((_t - 0.7) / 0.5, 0.0, 1.0)
				s.scale = Vector2.ONE * m[4] * (1.0 + 0.06 * forca * sin(_t * 2.4 + m[2]))

		if _acabando:
			return
		_tick -= delta
		if _tick <= 0.0:
			_tick = intervalo
			_cegar()
		if _t >= duracao:
			_desfazer()

	func _cegar() -> void:
		for inimigo in get_tree().get_nodes_in_group("enemies"):
			if not is_instance_valid(inimigo) or not inimigo.visible:
				continue
			var alvo_p: Vector2 = EfeitosAtaque.ponto_alvo(inimigo, global_position, inimigo.global_position + Vector2(0, -30))
			if alvo_p.distance_to(global_position) > raio:
				continue
			EfeitosAtaque.dano_continuo(inimigo, dano)
			var id: int = inimigo.get_instance_id()
			if inimigo.has_method("aplicar_cegueira") and not _ja_cegos.has(id):
				_ja_cegos[id] = true
				inimigo.aplicar_cegueira(tempo_cegueira)

	func _desfazer() -> void:
		_acabando = true
		# A tinta se espalha e clareia até sumir
		var tw := create_tween().set_parallel(true)
		for m in _manchas:
			var s: Sprite2D = m[0]
			tw.tween_property(s, "scale", s.scale * 1.35, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			tw.tween_property(s, "modulate:a", 0.0, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		tw.tween_property(self, "position:y", position.y - 12.0, 0.7)
		tw.chain().tween_callback(queue_free)
