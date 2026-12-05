extends Node2D

signal inimigo_derrotado(total: int)
signal nivel_subiu(novo_nivel: int)
signal xp_changed(xp_atual: int, xp_necessario: int, nivel: int)
signal dificuldade_subiu(nivel: int)
signal portal_aberto

@export var cena_inimigo: PackedScene
@export var tamanho_pool: int = 70
@export var tempo_spawn: float = 1.0 # intervalo no nível 1 (fica menor conforme o jogador sobe de nível)

# ------------------------------
# Ritmo de nascimento: quanto mais forte o jogador, mais inimigos
# ------------------------------
@export_category("Ritmo de spawn")
# Cada nível do jogador deixa o spawn esta fração mais rápido (0.08 = +8% por nível)
@export var bonus_ritmo_spawn_por_nivel: float = 0.08
# Teto: no máximo X vezes mais rápido que no nível 1
@export var ritmo_spawn_maximo: float = 3.5
# Mínimo de inimigos vivos no mapa: se tiver menos, nascem vários de uma vez.
# Cresce com o nível (base + por_nivel * (nível - 1)), limitado ao tamanho dos pools.
@export var minimo_vivos_base: int = 5
@export var minimo_vivos_por_nivel: float = 1.5
@export var maximo_por_tick: int = 4

# ------------------------------
# Segundo tipo de inimigo (caixinha de suco, ataca de longe)
# ------------------------------
@export_category("Caixinha de suco")
@export var cena_inimigo_suco: PackedScene = preload("res://scenes/inimigo_suco.tscn")
@export var tamanho_pool_suco: int = 35
# Chance (0 a 1) de cada spawn ser uma caixinha em vez de uma lata
@export_range(0.0, 1.0) var chance_suco: float = 0.4

# ------------------------------
# Elite (chefinho): nasce a cada N abates
# ------------------------------
@export_category("Elite")
@export var cena_inimigo_elite: PackedScene = preload("res://scenes/inimigo_elite.tscn")
@export var tamanho_pool_elite: int = 2
# No máximo quantos elites ao mesmo tempo no mapa
@export var maximo_elites_vivos: int = 2
# A cada quantos inimigos derrotados nasce um elite
@export var abates_por_elite: int = 50

# ------------------------------
# Portal e arena do boss
# ------------------------------
@export_category("Portal / Arena")
# Depois de quantos inimigos derrotados o portal aparece no mapa
@export var abates_para_portal: int = 200
# Onde o portal aparece (a "portinha" do mapa). Se existir um nó "PontoPortal"
# (Marker2D) na cena do mapa, ele é usado no lugar desta posição.
@export var posicao_portal: Vector2 = Vector2(515, 235)
# Onde a arena do boss é montada (longe do mapa principal)
@export var centro_arena: Vector2 = Vector2(10000, 700)
# Tamanho do portal da torre (menor, para caber na passagem)
@export var escala_portal_mapa: float = 0.45
# Ao voltar da arena, o tubarão aparece este tanto abaixo do portal da torre
@export var distancia_volta: float = 130.0

@export_category("Loop do boss")
# A cada vitória o boss volta mais forte. Multiplicadores por vitória (acumulam):
@export var boss_mult_vida: float = 1.6
@export var boss_mult_dano: float = 1.3
@export var boss_mult_ritmo: float = 1.15   # golpes e movimento mais rápidos (máx. 2x)

# Quantas vezes o Rei Petróleo já foi derrotado (o jogo é um loop infinito)
var ciclo_boss: int = 0
# Níveis que o jogador sempre ganha ao derrotar o boss
const NIVEIS_POR_BOSS: int = 3
var _abates_proximo_portal: int = 0
var _limites_camera_mapa: Rect2 = Rect2()
var _portal_saida: PortalBoss = null

@export var jogador: Node2D

# ------------------------------
# Dificuldade progressiva
# ------------------------------
@export_category("Dificuldade")
# A cada quantos inimigos derrotados os inimigos novos ficam mais fortes
@export var abates_por_nivel_dificuldade: int = 100
# Vida: multiplicador composto por nível (1.25 = +25% sobre o nível anterior, acumulando)
@export var mult_vida_por_nivel: float = 1.25
# Dano: aumento LINEAR por nível (0.08 = +8% do dano original por nível), com teto
@export var bonus_dano_por_nivel: float = 0.08
@export var mult_dano_maximo: float = 2.5
# Velocidade: aumento LINEAR por nível (0.06 = +6% da velocidade original por nível), com teto
@export var bonus_velocidade_por_nivel: float = 0.06
@export var mult_velocidade_maximo: float = 2.0

# 0 = normal; sobe 1 a cada `abates_por_nivel_dificuldade` abates
var nivel_dificuldade: int = 0

# ------------------------------
# Área de spawn (dentro do mapa)
# ------------------------------
@export_category("Área de spawn")
# Distância mínima das paredes do mapa onde um inimigo pode nascer (pixels)
@export var margem_spawn: float = 120.0

# Área jogável do mapa. É calculada a partir das paredes ("LimitesMapa") no _ready;
# este valor só é usado se as paredes não forem encontradas.
var _area_mapa: Rect2 = Rect2(-69.0, -107.0, 2530.0, 1584.0)

# ------------------------------
# Progressão
# ------------------------------
@export_category("Progressão")
@export var xp_primeiro_nivel: int = 30
@export var multiplicador_xp: float = 1.3

# ------------------------------
# Depuração
# ------------------------------
@export_category("Depuração")
@export var debug_numeros_dano_ativos: bool = true

# ------------------------------
# Pool de inimigos
# ------------------------------
var pool_inimigos: Array[Inimigo] = []
var pool_suco: Array[Inimigo] = []
var pool_elite: Array[Inimigo] = []
# Elites que "deviam" ter nascido mas ainda não havia vaga no pool
var _elites_pendentes: int = 0
# Volta do boss: quando começou a "retomada" (mapa enchendo aos poucos); -1 = normal
var _retomada_ms: int = -1
const TEMPO_RETOMADA: float = 25.0 # segundos até o mapa voltar à lotação normal
var timer_spawn: Timer

# Portal / arena
var _portal_aberto: bool = false
var _portal: PortalBoss = null
var _arena: ArenaBoss = null
var em_arena: bool = false
var _transicao: CanvasLayer = null
var _boss: BossReiPetroleo = null
var _fade: ColorRect = null

# ------------------------------
# Estatísticas da partida
# ------------------------------
var total_derrotados: int = 0
var xp_total: int = 0
var nivel_atual: int = 1
var xp_atual_nivel: int = 0
var xp_necessario: int = 50


func _ready() -> void:
	# Define o XP necessário para o primeiro nível.
	xp_necessario = xp_primeiro_nivel
	_abates_proximo_portal = abates_para_portal

	_calcular_area_do_mapa()
	_inicializar_pool()
	_configurar_timer()

	# Aplica o estado inicial da opção de depuração.
	_atualizar_visibilidade_numeros_dano()


func _inicializar_pool() -> void:
	if cena_inimigo == null:
		push_error("Arraste o arquivo inimigo.tscn para o Inspetor do Gerenciador!")
	else:
		_criar_pool(cena_inimigo, tamanho_pool, pool_inimigos)

	if cena_inimigo_suco != null:
		_criar_pool(cena_inimigo_suco, tamanho_pool_suco, pool_suco)

	if cena_inimigo_elite != null:
		_criar_pool(cena_inimigo_elite, tamanho_pool_elite, pool_elite)


func _criar_pool(cena: PackedScene, tamanho: int, destino: Array[Inimigo]) -> void:
	for i in range(tamanho):
		var instancia = cena.instantiate()

		if instancia is Inimigo:
			var inimigo: Inimigo = instancia

			inimigo.hide()
			inimigo.set_physics_process(false)

			# Cada inimigo recebe a configuração atual da depuração.
			inimigo.mostrar_numeros_dano = debug_numeros_dano_ativos

			inimigo.died.connect(_on_inimigo_derrotado)

			add_child(inimigo)

			# O Godot liga o processamento sozinho ao entrar na cena, ignorando o
			# set_physics_process(false) feito antes. Sem isto, TODOS os inimigos do pool
			# ficavam ativos (escondidos, atacando e atirando) até serem usados.
			inimigo.set_physics_process(false)

			destino.append(inimigo)
		else:
			push_error(
				"O nó raiz da cena do inimigo precisa herdar de CharacterBody2D e ter 'class_name Inimigo'"
			)
			instancia.queue_free()


# ------------------------------
# Derrota de inimigos / XP
# ------------------------------
func _on_inimigo_derrotado(inimigo: Inimigo) -> void:
	total_derrotados += 1
	inimigo_derrotado.emit(total_derrotados)
	_verificar_dificuldade()
	_verificar_elite()
	_verificar_portal()

	# Vale mais quanto mais forte o inimigo (tipo e dificuldade em que nasceu)
	_adicionar_xp(inimigo.xp_atual())


func _adicionar_xp(valor: int) -> void:
	if valor <= 0:
		return

	xp_total += valor
	xp_atual_nivel += valor

	_verificar_level_up()

	xp_changed.emit(
		xp_atual_nivel,
		xp_necessario,
		nivel_atual
	)


# ------------------------------
# Sistema de Level Up
# ------------------------------
func _verificar_level_up() -> void:
	while xp_atual_nivel >= xp_necessario:
		xp_atual_nivel -= xp_necessario
		nivel_atual += 1
		xp_necessario = _calcular_xp_necessario(nivel_atual)

		print("DEBUG: jogador alcançou o nível ", nivel_atual)

		_atualizar_ritmo_spawn()
		nivel_subiu.emit(nivel_atual)


# Sobe exatamente `quantidade` níveis (recompensa do boss). O que faltava para o
# nível atual é completado e cada nível seguinte vem inteiro.
func ganhar_niveis(quantidade: int) -> void:
	for i in quantidade:
		var falta: int = xp_necessario - xp_atual_nivel
		xp_total += falta
		xp_atual_nivel += falta
		_verificar_level_up()
	xp_changed.emit(xp_atual_nivel, xp_necessario, nivel_atual)


func _calcular_xp_necessario(nivel: int) -> int:
	# Nível 1: 30 XP; níveis seguintes crescem pelo multiplicador.
	var xp: float = xp_primeiro_nivel * pow(multiplicador_xp, nivel - 1)
	return int(ceil(xp))


# ------------------------------
# Spawn
# ------------------------------
func _configurar_timer() -> void:
	timer_spawn = Timer.new()
	timer_spawn.wait_time = tempo_spawn
	timer_spawn.autostart = true
	timer_spawn.timeout.connect(_gerar_inimigo)
	add_child(timer_spawn)


func ritmo_spawn() -> float:
	return minf(1.0 + bonus_ritmo_spawn_por_nivel * (nivel_atual - 1), ritmo_spawn_maximo)


func minimo_vivos() -> int:
	var desejado: int = minimo_vivos_base + int(minimo_vivos_por_nivel * (nivel_atual - 1))
	return mini(desejado, pool_inimigos.size() + pool_suco.size())


func _atualizar_ritmo_spawn() -> void:
	if timer_spawn:
		timer_spawn.wait_time = tempo_spawn / ritmo_spawn()


func _inimigos_vivos() -> int:
	var n: int = 0
	for pool in [pool_inimigos, pool_suco, pool_elite]:
		for inimigo in pool:
			if inimigo.visible and inimigo.state != Inimigo.State.DEAD:
				n += 1
	return n


# Um tick do spawn: nasce 1 inimigo; se o mapa estiver vazio demais para o nível
# do jogador, nascem vários de uma vez (até `maximo_por_tick`)
func _gerar_inimigo() -> void:
	if jogador == null or em_arena:
		return

	var minimo: int = minimo_vivos()
	var maximo_tick: int = maximo_por_tick
	# Logo depois de voltar do boss o mapa começa vazio e vai enchendo aos poucos
	if _retomada_ms >= 0:
		var t: float = float(Time.get_ticks_msec() - _retomada_ms) / (TEMPO_RETOMADA * 1000.0)
		if t >= 1.0:
			_retomada_ms = -1
		else:
			minimo = roundi(lerpf(1.0, float(minimo), t))
			maximo_tick = 1
	var faltam: int = minimo - _inimigos_vivos()
	var quantidade: int = clampi(faltam, 1, maximo_tick)
	for i in quantidade:
		_gerar_um_inimigo()


func _gerar_um_inimigo() -> void:

	# Elite atrasado (já havia o máximo em campo): tenta de novo a cada tick
	if _tentar_gerar_elite():
		return

	# Sorteia se esta vaga será uma caixinha de suco ou uma lata
	var quer_suco: bool = not pool_suco.is_empty() and randf() < chance_suco

	if quer_suco and _renascer_do_pool(pool_suco):
		return

	# Sem caixinha livre (ou não sorteada): nasce uma lata
	_renascer_do_pool(pool_inimigos)


# A cada `abates_por_elite` abates nasce um elite
func _verificar_elite() -> void:
	if abates_por_elite <= 0 or jogador == null or em_arena:
		return

	if total_derrotados % abates_por_elite == 0:
		# A fila não acumula: no máximo 1 elite esperando vaga
		_elites_pendentes = mini(_elites_pendentes + 1, 1)

	_tentar_gerar_elite()


func _elites_vivos() -> int:
	var n: int = 0
	for inimigo in pool_elite:
		if inimigo.visible and inimigo.state != Inimigo.State.DEAD:
			n += 1
	return n


# Nasce o elite da fila, se houver vaga (máximo `maximo_elites_vivos` em campo)
func _tentar_gerar_elite() -> bool:
	if _elites_pendentes <= 0 or em_arena or _elites_vivos() >= maximo_elites_vivos:
		return false
	if not _renascer_do_pool(pool_elite):
		return false
	_elites_pendentes -= 1
	Sons.tocar("elite_chegada")
	return true


# Sobe a dificuldade a cada N abates (vale para os inimigos que nascerem daqui para frente)
func _verificar_dificuldade() -> void:
	if abates_por_nivel_dificuldade <= 0:
		return

	var novo_nivel: int = total_derrotados / abates_por_nivel_dificuldade
	if novo_nivel > nivel_dificuldade:
		nivel_dificuldade = novo_nivel
		print("DEBUG: dificuldade nível ", nivel_dificuldade,
			" (vida x%.2f, dano x%.2f, velocidade x%.2f)" % [
				_mult_vida(), _mult_dano(), _mult_velocidade()
			])
		dificuldade_subiu.emit(nivel_dificuldade)


func _mult_vida() -> float:
	return pow(mult_vida_por_nivel, nivel_dificuldade)


func _mult_dano() -> float:
	return minf(1.0 + bonus_dano_por_nivel * nivel_dificuldade, mult_dano_maximo)


func _mult_velocidade() -> float:
	return minf(1.0 + bonus_velocidade_por_nivel * nivel_dificuldade, mult_velocidade_maximo)


# Reaproveita o primeiro inimigo escondido do pool. Retorna false se não havia nenhum livre.
func _renascer_do_pool(pool: Array[Inimigo]) -> bool:
	for inimigo in pool:
		if not inimigo.visible:
			var pos = _obter_posicao_aleatoria_fora_da_tela()
			if pos == null:
				return false # nenhum lugar livre agora: tenta no próximo tick
			inimigo.aplicar_dificuldade(_mult_vida(), _mult_dano(), _mult_velocidade())
			inimigo.renascer(pos, jogador)
			return true

	return false


# Devolve null se não achar nenhum ponto livre (nunca nasce dentro de obstáculo:
# a física empurraria o inimigo para longe num quadro só, parecendo um teleporte)
func _obter_posicao_aleatoria_fora_da_tela():
	var area: Rect2 = _area_mapa.grow(-margem_spawn)
	var candidata: Vector2 = jogador.global_position

	# 1) Tenta nascer fora da tela, em volta do jogador, mas SEMPRE dentro do mapa
	for tentativa in 12:
		var raio: float = randf_range(500.0, 700.0)
		var angulo: float = randf() * TAU
		candidata = jogador.global_position + Vector2(cos(angulo), sin(angulo)) * raio

		if area.has_point(candidata) and _ponto_livre(candidata):
			return candidata

	# 2) Jogador perto de uma borda/canto: sorteia um ponto qualquer do mapa, longe dele
	for tentativa in 30:
		var ponto := Vector2(
			randf_range(area.position.x, area.end.x),
			randf_range(area.position.y, area.end.y)
		)
		if ponto.distance_to(jogador.global_position) >= 350.0 and _ponto_livre(ponto):
			return ponto

	# 3) Não achou lugar livre: não nasce agora (tenta de novo no próximo tick)
	return null


# Um inimigo cabe neste ponto? (não nasce dentro de pedras, navio, torre...)
func _ponto_livre(ponto: Vector2) -> bool:
	var consulta := PhysicsShapeQueryParameters2D.new()
	var circulo := CircleShape2D.new()
	circulo.radius = 62.0 # cabe até o elite (o maior inimigo)
	consulta.shape = circulo
	consulta.transform = Transform2D(0.0, ponto + Vector2(0.0, -60.0))
	consulta.collide_with_bodies = true
	consulta.collide_with_areas = false
	for r in get_world_2d().direct_space_state.intersect_shape(consulta, 4):
		if r.collider is StaticBody2D:
			return false
	return true


# Lê as paredes do mapa ("LimitesMapa") e descobre a área jogável por dentro delas
func _calcular_area_do_mapa() -> void:
	var limites := get_parent().find_child("LimitesMapa", true, false)
	if limites == null:
		push_warning("Gerenciador: 'LimitesMapa' não encontrado, usando a área padrão do mapa.")
		return

	var esquerda: float = -INF
	var direita: float = INF
	var topo: float = -INF
	var baixo: float = INF
	var achou: int = 0

	# Centro do mapa = média dos centros das paredes
	var paredes: Array[CollisionShape2D] = []
	var centro := Vector2.ZERO
	for filho in limites.get_children():
		if filho is CollisionShape2D and filho.shape is RectangleShape2D:
			paredes.append(filho)
			centro += filho.global_position
	if paredes.is_empty():
		return
	centro /= paredes.size()

	for parede in paredes:
		var metade: Vector2 = (parede.shape as RectangleShape2D).size * parede.global_transform.get_scale().abs() / 2.0
		var pos: Vector2 = parede.global_position

		if metade.x > metade.y:
			# Parede horizontal (cima ou baixo): a borda de dentro é a que olha para o centro
			if pos.y < centro.y:
				topo = pos.y + metade.y
			else:
				baixo = pos.y - metade.y
		else:
			# Parede vertical (esquerda ou direita)
			if pos.x < centro.x:
				esquerda = pos.x + metade.x
			else:
				direita = pos.x - metade.x
		achou += 1

	if achou >= 4 and esquerda < direita and topo < baixo:
		_area_mapa = Rect2(esquerda, topo, direita - esquerda, baixo - topo)


# ------------------------------
# Ferramentas de depuração
# ------------------------------

# Concede XP suficiente para subir exatamente um nível.
func debug_subir_nivel() -> void:
	if get_tree().paused:
		print("DEBUG: o jogo já está pausado.")
		return

	if xp_necessario <= 0:
		push_warning("DEBUG: o XP necessário para subir de nível é inválido.")
		return

	var xp_faltante: int = xp_necessario - xp_atual_nivel

	if xp_faltante <= 0:
		xp_faltante = 1

	print("DEBUG: concedendo ", xp_faltante, " XP para subir de nível.")
	_adicionar_xp(xp_faltante)


# Sobe a dificuldade um nível na hora (teste). Vale para os inimigos que nascerem daqui para frente.
func debug_subir_dificuldade() -> void:
	nivel_dificuldade += 1
	print("DEBUG: dificuldade nível ", nivel_dificuldade,
		" (vida x%.2f, dano x%.2f, velocidade x%.2f)" % [
			_mult_vida(), _mult_dano(), _mult_velocidade()
		])
	dificuldade_subiu.emit(nivel_dificuldade)


# ------------------------------
# Portal e arena do boss
# ------------------------------
func _verificar_portal() -> void:
	if _portal_aberto or em_arena or abates_para_portal <= 0:
		return
	if total_derrotados >= _abates_proximo_portal:
		_abrir_portal()


func _abrir_portal() -> void:
	if _portal_aberto:
		return
	_portal_aberto = true

	var posicao: Vector2 = posicao_portal
	var marcador := get_parent().get_node_or_null("PontoPortal") as Node2D
	if marcador != null:
		posicao = marcador.global_position

	_portal = PortalBoss.new()
	_portal.escala = escala_portal_mapa
	get_parent().add_child(_portal)
	_portal.global_position = posicao
	_portal.jogador_entrou.connect(_entrar_na_arena)
	# Flechinha indicando onde o portal abriu
	SetaPortal.mostrar(self, _portal)

	Sons.tocar("portal_abre")
	print("DEBUG: portal aberto em ", posicao)
	portal_aberto.emit()


# Entra na arena: o tubarão atravessa o portal da torre e o boss aparece
func _entrar_na_arena() -> void:
	if em_arena or _portal == null or not is_instance_valid(_portal):
		return
	em_arena = true

	# Suspense: a música do mapa some enquanto ele atravessa
	MusicaFundo.silenciar(1.5)
	# Nada de novos inimigos; os que estavam em campo somem
	timer_spawn.stop()
	_guardar_todos_os_inimigos()

	# Guarda os limites da câmera do mapa para a volta
	var camera := jogador.get_node_or_null("Camera2D") as Camera2D
	if camera:
		_limites_camera_mapa = Rect2(
			camera.limit_left, camera.limit_top,
			camera.limit_right - camera.limit_left, camera.limit_bottom - camera.limit_top
		)

	var portal := _portal
	_portal = null
	await _atravessar_portal(portal, func() -> Vector2:
		# Monta a arena na primeira vez
		if _arena == null:
			_arena = ArenaBoss.new()
			get_parent().add_child(_arena)
			_arena.global_position = centro_arena
		_ajustar_camera_para(_arena.limites_camera())
		return _arena.ponto_entrada())

	print("DEBUG: jogador está na arena do boss (ciclo ", ciclo_boss + 1, ").")
	await _comecar_boss()


# Volta da arena para o mapa principal pelo portal de saída. O loop recomeça:
# inimigos voltam a nascer e o portal da torre abre de novo depois de mais abates.
func _sair_da_arena() -> void:
	if not em_arena or _portal_saida == null or not is_instance_valid(_portal_saida):
		return
	var portal := _portal_saida
	_portal_saida = null

	await _atravessar_portal(portal, func() -> Vector2:
		# Com a tela escura: o mapa volta limpo (nada de inimigo esperando na saída)
		_guardar_todos_os_inimigos()
		_elites_pendentes = 0
		if _limites_camera_mapa.size != Vector2.ZERO:
			_ajustar_camera_para(_limites_camera_mapa)
		return _posicao_portal_mapa() + Vector2(0.0, distancia_volta))

	em_arena = false
	_portal_aberto = false
	MusicaFundo.voltar_normal(2.5)
	_abates_proximo_portal = total_derrotados + abates_para_portal
	_retomada_ms = Time.get_ticks_msec()
	timer_spawn.start()
	print("DEBUG: de volta ao mapa. Próximo portal em ", _abates_proximo_portal, " abates.")
	_aviso_central("O OCEANO AINDA PRECISA DE VOCÊ!
O Rei Petróleo vai voltar mais forte...", Color(1.0, 0.8, 0.3), 3.5)


# Onde fica o portal da torre (nó "PontoPortal" do mapa, ou posicao_portal)
func _posicao_portal_mapa() -> Vector2:
	var marcador := get_parent().get_node_or_null("PontoPortal") as Node2D
	return marcador.global_position if marcador != null else posicao_portal


# Sequência: o tubarão é puxado pelo portal girando -> tela escurece -> `levar` monta o
# destino e devolve onde ele aparece -> tela clareia -> ele "pula" para fora.
func _atravessar_portal(portal: PortalBoss, levar: Callable) -> void:
	var corpo := jogador as Node2D
	if corpo == null:
		return
	var sprite_jogador := corpo.get_node_or_null("Sprite2D") as Sprite2D
	var escala_original: Vector2 = sprite_jogador.scale if sprite_jogador else Vector2.ONE
	var centro_portal: Vector2 = portal.global_position + Vector2(0.0, 35.0) # pés do tubarão

	# O jogador não pode andar durante a transição
	corpo.set_physics_process(false)
	Sons.tocar("portal_entra")

	# 1) É puxado para dentro do portal girando e encolhendo
	var puxar := create_tween()
	puxar.set_parallel(true)
	puxar.tween_property(corpo, "global_position", centro_portal, 0.7)		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if sprite_jogador:
		puxar.tween_property(sprite_jogador, "scale", Vector2.ZERO, 0.7)			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		puxar.tween_property(sprite_jogador, "rotation", TAU * 2.0, 0.7)
	await puxar.finished

	# 2) A tela escurece e o portal fecha
	if is_instance_valid(portal):
		portal.desaparecer()
	await _fazer_fade(1.0, 0.5)

	# 3) Leva o jogador para o destino
	corpo.global_position = levar.call()
	var camera := corpo.get_node_or_null("Camera2D") as Camera2D
	if camera:
		camera.reset_smoothing()
	if sprite_jogador:
		sprite_jogador.rotation = 0.0
		sprite_jogador.scale = Vector2.ZERO

	# 4) A tela clareia e o jogador "pula" para fora
	await _fazer_fade(0.0, 0.7)
	corpo.set_physics_process(true)
	if sprite_jogador:
		var voltar := create_tween()
		voltar.tween_property(sprite_jogador, "scale", escala_original, 0.45)			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# ------------------------------
# Boss: Rei Petróleo
# ------------------------------
func _comecar_boss() -> void:
	if _boss != null and is_instance_valid(_boss):
		return
	await get_tree().create_timer(0.6).timeout

	_boss = BossReiPetroleo.new()
	_boss.player = jogador
	_boss.arena = _arena
	# A cada vitória ele volta muito mais forte, resistente e rápido
	_boss.aplicar_ciclo(ciclo_boss, boss_mult_vida, boss_mult_dano, boss_mult_ritmo)
	get_parent().add_child(_boss)
	_boss.global_position = _arena.ponto_boss()
	_boss.derrotado.connect(_on_boss_derrotado)
	# Câmera: o boss sempre aparece na tela (afasta o zoom só quando precisa)
	var camera := jogador.get_node_or_null("Camera2D") as Camera2D
	if camera:
		CameraBoss.criar(self, camera, _boss, jogador, _arena.limites_camera_luta())
	# Transformou em fábrica: a música troca para a versão pesada
	_boss.fase_mudou.connect(func(f: int) -> void: MusicaFundo.tocar_boss(f))

	# O jogador fica parado enquanto o boss aparece
	jogador.set_physics_process(false)
	await _boss.surgir()
	await get_tree().create_timer(0.3).timeout

	# A música do boss entra junto com a tela de apresentação (e ele ruge)
	MusicaFundo.tocar_boss(1, 0.6)
	Sons.tocar("boss_rugido")
	await IntroBoss.mostrar(self)

	jogador.set_physics_process(true)
	var barra := BarraBoss.new()
	barra.boss = _boss
	get_parent().add_child(barra)
	_boss.comecar()


func _on_boss_derrotado() -> void:
	ciclo_boss += 1
	print("DEBUG: Rei Petróleo derrotado! Vitórias: ", ciclo_boss)
	MusicaFundo.parar_boss(1.2)
	_aviso_central("O REI PETRÓLEO FOI DERROTADO!
O oceano está mais limpo... por enquanto.", Color(0.55, 0.95, 1.0), 4.0)

	# Recompensa: sempre +NIVEIS_POR_BOSS níveis (as escolhas aparecem uma depois da outra),
	# depois que a animação de morte já começou
	await get_tree().create_timer(1.5, false).timeout
	Sons.tocar("vitoria")
	_aviso_central("+%d NÍVEIS!" % NIVEIS_POR_BOSS, Color(1.0, 0.85, 0.3), 2.0)
	ganhar_niveis(NIVEIS_POR_BOSS)

	# Depois da comemoração, abre o portal de saída no meio da arena
	await get_tree().create_timer(3.0, false).timeout
	if not em_arena or _arena == null:
		return
	_boss = null
	_portal_saida = PortalBoss.new()
	get_parent().add_child(_portal_saida)
	_portal_saida.global_position = _arena.global_position + Vector2(0.0, 40.0)
	_portal_saida.jogador_entrou.connect(_sair_da_arena)
	SetaPortal.mostrar(self, _portal_saida)
	_aviso_central("UM PORTAL DE SAÍDA SE ABRIU!", Color(0.55, 0.85, 1.0), 2.5)


# Texto grande que aparece e some sozinho. Vai para a fila de avisos do HUD
# (um de cada vez); sem HUD, aparece no meio da tela.
func _aviso_central(texto: String, cor: Color, segundos: float) -> void:
	var hud := get_tree().current_scene.find_child("HUD", true, false) if get_tree().current_scene else null
	if hud != null and hud.has_method("avisar"):
		hud.avisar(texto, cor, segundos, 40)
		return
	var camada := CanvasLayer.new()
	camada.layer = 20
	add_child(camada)
	var aviso := Label.new()
	aviso.text = texto
	aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	aviso.mouse_filter = Control.MOUSE_FILTER_IGNORE
	aviso.add_theme_font_size_override("font_size", 44)
	aviso.add_theme_color_override("font_color", cor)
	aviso.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	aviso.add_theme_constant_override("outline_size", 10)
	camada.add_child(aviso)
	aviso.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	aviso.grow_horizontal = Control.GROW_DIRECTION_BOTH
	aviso.grow_vertical = Control.GROW_DIRECTION_BOTH
	aviso.modulate.a = 0.0
	var tw := aviso.create_tween()
	tw.tween_property(aviso, "modulate:a", 1.0, 0.5)
	tw.tween_interval(segundos)
	tw.tween_property(aviso, "modulate:a", 0.0, 0.8)
	tw.tween_callback(camada.queue_free)


func _ajustar_camera_para(limites: Rect2) -> void:
	var camera := jogador.get_node_or_null("Camera2D") as Camera2D
	if camera == null:
		return
	camera.limit_left = int(limites.position.x)
	camera.limit_top = int(limites.position.y)
	camera.limit_right = int(limites.end.x)
	camera.limit_bottom = int(limites.end.y)
	camera.reset_smoothing()
	camera.force_update_scroll()


# Escurece (alvo 1.0) ou clareia (alvo 0.0) a tela. Use com await.
func _fazer_fade(alvo: float, duracao: float) -> void:
	if _transicao == null:
		_transicao = CanvasLayer.new()
		_transicao.layer = 100
		add_child(_transicao)
		_fade = ColorRect.new()
		_fade.color = Color(0.02, 0.06, 0.14, 1.0)
		_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_fade.modulate.a = 0.0
		_transicao.add_child(_fade)

	var tween := create_tween()
	tween.tween_property(_fade, "modulate:a", alvo, duracao)
	await tween.finished


# Esconde todos os inimigos em campo (voltam para o pool, sem contar como abate)
func _guardar_todos_os_inimigos() -> void:
	for inimigo in pool_inimigos + pool_suco + pool_elite:
		if not is_instance_valid(inimigo) or not inimigo.visible:
			continue
		if inimigo.has_method("_cancelar_pulo"):
			inimigo.call("_cancelar_pulo")
		inimigo.hide()
		inimigo.set_physics_process(false)
		inimigo.state = Inimigo.State.DEAD
		if inimigo.collision_shape:
			inimigo.collision_shape.set_deferred("disabled", true)


# Abre o portal na hora (teste)
func debug_abrir_portal() -> void:
	if jogador == null:
		return
	_abrir_portal()


# Abre o portal e põe o tubarão logo na frente dele (teste do boss)
func debug_ir_para_portal() -> void:
	if jogador == null or em_arena:
		print("DEBUG: já está na arena." if em_arena else "DEBUG: sem jogador.")
		return
	_abrir_portal()
	jogador.global_position = _posicao_portal_mapa() + Vector2(0.0, distancia_volta)
	var camera := jogador.get_node_or_null("Camera2D") as Camera2D
	if camera:
		camera.reset_smoothing()
	print("DEBUG: portal aberto e tubarão levado até ele.")


# Faz nascer um elite na hora (teste)
func debug_gerar_elite() -> void:
	if jogador == null:
		return
	if _renascer_do_pool(pool_elite):
		print("DEBUG: elite gerado pelo comando de teste.")
	else:
		print("DEBUG: não há elite livre no pool.")


# Atualiza todos os inimigos existentes no pool.
func _atualizar_visibilidade_numeros_dano() -> void:
	for inimigo in pool_inimigos + pool_suco + pool_elite:
		if is_instance_valid(inimigo):
			inimigo.mostrar_numeros_dano = debug_numeros_dano_ativos


func _input(event: InputEvent) -> void:
	# Disponível somente em uma execução de depuração.
	if not OS.has_feature("debug"):
		return

	if not (event is InputEventKey):
		return

	if not event.pressed or event.echo:
		return

	# Ctrl + Shift + L: subir um nível instantaneamente.
	if (
		event.ctrl_pressed
		and event.shift_pressed
		and event.keycode == KEY_L
	):
		print("DEBUG: comando de subir de nível acionado.")
		debug_subir_nivel()
		get_viewport().set_input_as_handled()

	# Ctrl + Shift + Z: subir a dificuldade um nível instantaneamente.
	elif (
		event.ctrl_pressed
		and event.shift_pressed
		and event.keycode == KEY_Z
	):
		debug_subir_dificuldade()
		get_viewport().set_input_as_handled()

	# Ctrl + Shift + B: faz nascer um elite na hora.
	elif (
		event.ctrl_pressed
		and event.shift_pressed
		and event.keycode == KEY_B
	):
		debug_gerar_elite()
		get_viewport().set_input_as_handled()

	# Ctrl + Shift + G: abre o portal do boss na hora e leva o tubarão até a frente dele.
	elif (
		event.ctrl_pressed
		and event.shift_pressed
		and event.keycode == KEY_G
	):
		debug_ir_para_portal()
		get_viewport().set_input_as_handled()

	# Ctrl + Shift + O: abre o portal do boss na hora.
	elif (
		event.ctrl_pressed
		and event.shift_pressed
		and event.keycode == KEY_O
	):
		debug_abrir_portal()
		get_viewport().set_input_as_handled()
