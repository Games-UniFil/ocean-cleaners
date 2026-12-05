class_name Player
extends CharacterBody2D # (ou Node2D, dependendo do seu nó raiz)

signal health_changed(current: int, max_amount: int)

# 1. Definição dos Estados
enum State {
	IDLE,
	RUN,
	ATTACK,
	DEAD
}

# 2. Propriedades Configuráveis (Stats)
@export_category("Stats")
@export var speed: int = 200
@export var attack_duration: float = 0.6 # Duração de 0.6 segundos do ataque
@export var max_health: int = 100
@export var attack_damage: int = 0 # Dano base compartilhado entre os ataques

@export_category("Defesa")
# Depois de levar dano, o tubarão fica este tempo (segundos) sem poder ser ferido de novo.
# Sem isso, vários inimigos colados batiam todos no mesmo instante e davam "hitkill".
@export var tempo_invulneravel: float = 0.5

@export_category("Espadada (cone)")
@export_range(30.0, 360.0) var cone_angulo: float = 150.0 # abertura do golpe, em graus (120 a 180 é o ideal)
@export var cone_raio: float = 140.0 # até onde a espadada alcança, em pixels

# 3. Variáveis de Controle
var state: State = State.IDLE
var move_direction: Vector2 = Vector2.ZERO
var health: int
var attack_speed_multiplier: float = 1.0 # 1.0 = cadência normal
var attack_duration_base: float = 0.6
# Upgrade do ataque principal. Espadachim: golpes sucessivos extras da espadada.
# Bolhudo: bolhas extras por disparo (em leque). 0 = normal; cada upgrade soma 1.
var golpes_extras: int = 0
const GOLPES_EXTRAS_MAXIMO: int = 2 # no máximo 3 cortes por ataque (1 + 2 extras)
const INTERVALO_GOLPE_EXTRA: float = 0.16 # segundos entre os golpes (diminui com a cadência)
var _invulneravel_ate_ms: int = 0 # momento (ms) até o qual não leva dano

# Vampirismo: fração da vida máxima recuperada a cada inimigo derrotado (0.03 = 3%)
var vampirismo: float = 0.0
const VAMPIRISMO_MAXIMO: float = 0.30

# ------------------------------
# Builds: o jogador escolhe no menu com qual ataque o tubarão começa.
# Cada build tem o seu ataque PRINCIPAL, o item na mão do tubarão (sprite) e a lista
# de ataques que combinam com ela. Quem segura a espada não solta bolha, e vice-versa.
# ------------------------------
# Máximo de ataques ao mesmo tempo: 1 principal + 2 escolhidos durante a partida.
# Chegou no limite, a escolha de "novo ataque" passa a oferecer melhorias.
const LIMITE_ATAQUES: int = 3
const BUILDS: Dictionary = {
	"espadachim": {
		"nome": "Espadachim",
		"principal": "mordida",
		"pool": ["agua_viva", "pulso", "ourico"],
		"sprite": "res://assets/tiny_swords/Resources/Gold Mine/Gemini_Generated_Image_pyhfolpyhfolpyhf (1).png",
	},
	"bolhudo": {
		"nome": "Bolhudo",
		"principal": "bolha",
		"pool": ["lula", "agua_viva", "ourico"],
		"sprite": "res://assets/tubarao_bolhas_sheet.png",
	},
}
var build: String = "espadachim"

# Ataques desbloqueados. O tubarão começa só com o ataque principal da build.
# A cada N inimigos derrotados o jogador escolhe um novo ataque para desbloquear.
var ataques_desbloqueados: Dictionary = {
	"mordida": false,
	"bolha": false,
	"pulso": false,
	"ourico": false,
	"agua_viva": false,
	"lula": false,
}
# Ataques que já existem na cena do player (são ligados/desligados)
const CAMINHO_ATAQUE: Dictionary = {
	"mordida": "Habilidades/Mordida",
	"bolha": "Habilidades/JatoBolhas",
	"pulso": "Habilidades/Redemoinho",
}
# Ataques criados por código na hora em que são desbloqueados
const SCRIPT_ATAQUE: Dictionary = {
	"agua_viva": "res://scripts/abilities/ability_agua_viva.gd",
	"lula": "res://scripts/abilities/ability_lula.gd",
}
const NOME_NO_ATAQUE: Dictionary = {"agua_viva": "AguaViva", "lula": "Lula"}
# Ponta da varinha da build de bolhas (relativo aos pés, olhando para a direita)
const PONTA_VARINHA: Vector2 = Vector2(31, -51)
const OURICOS_INICIAIS: int = 2

# Ouriços orbitais: quantidade de ouriços girando em volta do tubarão
var ouricos: int = 0
const OURICOS_MAXIMO: int = 6

# Multiplicador de alcance de cada ataque (1.0 = normal, 1.2 = +20%)
var alcance: Dictionary = {"mordida": 1.0, "pulso": 1.0, "bolha": 1.0, "ourico": 1.0, "agua_viva": 1.0, "lula": 1.0}

# 4. Referência Direta ao AnimationPlayer
@onready var animation_player: AnimationPlayer = $AnimationPlayer
@onready var attack_area: Area2D = $AttackArea
@onready var som_game_over: AudioStreamPlayer2D = $SomGameOver


func _ready() -> void:
	# Jogo visto de cima: sem "chão". No modo padrão (plataforma) um corpo que encosta
	# em cima de outro é carregado junto, como se fosse uma plataforma (arrastava os mobs/boss)
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	health = max_health
	attack_duration_base = attack_duration
	# Som de game over temático (o nó continua sendo usado: o _die espera ele terminar)
	var fim := Sons.stream("game_over")
	if fim:
		som_game_over.stream = fim
		som_game_over.volume_db = -2.0
	add_to_group("player")

	# Build escolhida no menu (sem menu, por exemplo rodando o mapa direto: espadachim)
	var escolhida: String = str(get_tree().get_meta("build_inicial", "espadachim"))
	_aplicar_build(escolhida)

	print("Player: build %s, começa com '%s'. Limite de %d ataques." % [
		BUILDS[build]["nome"], ataque_principal(), LIMITE_ATAQUES
	])
	health_changed.emit(health, max_health)

	# Mantém a AnimationTree desligada para usar o controle direto e seguro do AnimationPlayer
	if has_node("AnimationTree"):
		$AnimationTree.active = false


# 5. Loop de Física Principal
func _physics_process(_delta: float) -> void:
	if state == State.DEAD:
		return

	# O personagem pode andar mesmo enquanto estiver atacando
	movement_loop()


# 6. Encontra o inimigo vivo mais próximo (usado pelas habilidades automáticas)
func find_nearest_enemy() -> Node2D:
	var nearest: Node2D = null
	var nearest_dist: float = INF

	for inimigo in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(inimigo) or not inimigo.visible:
			continue

		var dist: float = global_position.distance_to(inimigo.global_position)

		if dist < nearest_dist:
			nearest_dist = dist
			nearest = inimigo

	return nearest


# 6.1 Usado pelas habilidades automáticas para saber se ainda podem agir
func is_dead() -> bool:
	return state == State.DEAD


# 7. Lógica de Movimentação (WASD / Direcionais e joystick virtual do celular)
func movement_loop() -> void:
	# Lendo os comandos de movimento do teclado
	# get_vector respeita a intensidade: teclado dá 1.0 (igual antes) e o joystick
	# do celular dá valores entre 0 e 1 (quanto mais longe do centro, mais rápido)
	move_direction = Input.get_vector("left", "right", "up", "down")

	var motion: Vector2 = move_direction * speed
	set_velocity(motion)
	move_and_slide()

	# Altera a direção horizontal do sprite baseado em para onde ele está ANDANDO
	if move_direction.x < 0:
		$Sprite2D.flip_h = true
	elif move_direction.x > 0:
		$Sprite2D.flip_h = false

	# Durante o ataque, mantém o estado ATTACK e a animação de ataque
	if state == State.ATTACK:
		return

	# Troca de animações de movimento
	if motion != Vector2.ZERO:
		state = State.RUN
		animation_player.play("correr")
	else:
		state = State.IDLE
		animation_player.play("idle")


# 8. Ativa o ataque de Mordida mirando numa posição-alvo (chamado pela habilidade automática)
# dano_proprio permite que cada habilidade adicione seu próprio dano ao dano base do Player
func perform_bite_attack(
	target_position: Vector2,
	dano_proprio: int = 0
) -> void:
	if state == State.ATTACK or state == State.DEAD:
		return

	state = State.ATTACK
	Sons.tocar("corte_agua")

	var attack_direction: Vector2 = global_position.direction_to(target_position).normalized()

	# Vira o sprite para o lado do ataque
	if attack_direction.x < 0:
		$Sprite2D.flip_h = true
	else:
		$Sprite2D.flip_h = false

	# Escolhe a animação de ataque (Cima, Baixo ou Lado)
	if abs(attack_direction.y) >= abs(attack_direction.x):
		if attack_direction.y < 0:
			animation_player.play("attack_up")
		else:
			animation_player.play("attack_down")
	else:
		animation_player.play("attack_right")

	# O corte de água sai logo no começo do golpe (resposta rápida ao botão) e o dano
	# entra um instante depois, quando o arco já está aberto na frente do tubarão
	_corte_lado = 1.0
	get_tree().create_timer(
		attack_duration * CORTE_MOMENTO
	).timeout.connect(_spawn_corte.bind(attack_direction))
	get_tree().create_timer(
		attack_duration * CORTE_MOMENTO + CORTE_ATRASO_DANO
	).timeout.connect(_deal_attack_damage.bind(dano_proprio, attack_direction))

	# Golpes sucessivos extras (upgrade do ataque principal): cada um repete dano + corte
	for i in golpes_extras:
		var atraso: float = attack_duration * CORTE_MOMENTO + INTERVALO_GOLPE_EXTRA * (i + 1) / attack_speed_multiplier
		get_tree().create_timer(atraso).timeout.connect(
			_golpe_extra.bind(dano_proprio, attack_direction)
		)

	# Cronômetro de 0.6 segundos para encerrar o ataque e liberar o personagem
	get_tree().create_timer(attack_duration).timeout.connect(_on_attack_animation_finished)


# 8.0 Efeito visual do corte de água (animação em arco de 8 quadros, empilhados na vertical)
const CORTE_TEXTURA := "res://assets/ui/waterCut_sheet.png"
const CORTE_QUADROS: int = 8
const CORTE_DURACAO: float = 0.34 # tempo da animação inteira (segundos)
# Em que parte do ataque o corte sai (0.15 = logo no começo) e quanto depois dele entra o dano
const CORTE_MOMENTO: float = 0.15
const CORTE_ATRASO_DANO: float = 0.09 # o dano entra quando o corte já se estendeu
# Quanto o arco "varre" girando enquanto abre (graus) — alterna o lado a cada golpe
const CORTE_VARREDURA_GRAUS: float = 26.0
# Ajustes do desenho do corte (tamanho e distância em pixels, rotação em graus)
const CORTE_LARGURA: float = 300.0
const CORTE_DESLOCAMENTO: float = 60.0
# O corte sai da espada (a esta distância do centro do corpo, já na frente do tubarão),
# nasce com este tamanho e leva esta parte da animação para chegar na posição final
const CORTE_SAIDA_ESPADA: float = 22.0
const CORTE_ESCALA_INICIAL: float = 0.18
const CORTE_TEMPO_EXTENSAO: float = 0.45
# Se o arco aparecer virado para o lado errado, mude este valor (90, 180 ou -90)
const CORTE_ROTACAO_EXTRA_GRAUS: float = 0.0
# Corpo do tubarão (centro) e do inimigo, usados na checagem do cone
const CENTRO_CORPO: Vector2 = Vector2(0, -35)
const RAIO_INIMIGO: float = 30.0
const RAIO_CORPO_A_CORPO: float = 45.0 # muito perto: acerta mesmo fora do cone

var _corte_lado: float = 1.0

func _spawn_corte(direcao: Vector2) -> void:
	if state == State.DEAD or not ResourceLoader.exists(CORTE_TEXTURA):
		return

	var textura := load(CORTE_TEXTURA) as Texture2D
	var mult: float = alcance["mordida"] # cresce junto com o upgrade de alcance da espadada

	var corte := Sprite2D.new()
	corte.texture = textura
	corte.hframes = 1
	corte.vframes = CORTE_QUADROS
	corte.frame = 0
	corte.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	corte.z_index = 5

	# A origem fica na BASE do quadro: o arco nasce no ponto do golpe e abre para a frente
	var altura_quadro: float = textura.get_height() / float(CORTE_QUADROS)
	corte.offset = Vector2(0.0, -altura_quadro / 2.0)

	# O arco da imagem aponta "para cima": gira para apontar na direção do ataque.
	# Ele começa um pouco virado para um lado e varre até o outro (golpes seguidos alternam).
	var angulo: float = direcao.angle() + PI / 2.0 + deg_to_rad(CORTE_ROTACAO_EXTRA_GRAUS)
	var varre: float = deg_to_rad(CORTE_VARREDURA_GRAUS) * _corte_lado
	_corte_lado = -_corte_lado
	corte.rotation = angulo - varre * 0.6

	# O arco ocupa ~95% da largura da imagem
	var escala_final: float = (CORTE_LARGURA * mult) / (textura.get_width() * 0.95)
	# Nasce pequeno, colado na espada, e se estende até o tamanho/distância normais
	corte.scale = Vector2(escala_final * CORTE_ESCALA_INICIAL, escala_final * CORTE_ESCALA_INICIAL)
	corte.modulate = Color(1.6, 1.7, 1.9) # nasce brilhando e assenta na cor normal

	# Sai da espada (logo na frente do corpo) e avança até a distância atual do corte.
	# As posições são relativas ao tubarão: o corte acompanha ele enquanto se mexe.
	var saida: Vector2 = CENTRO_CORPO + direcao * CORTE_SAIDA_ESPADA
	var destino: Vector2 = CENTRO_CORPO + direcao * CORTE_DESLOCAMENTO * mult
	corte.global_position = global_position + saida
	get_tree().current_scene.add_child(corte)

	var d: float = CORTE_DURACAO
	var tween := corte.create_tween()
	tween.set_parallel(true)
	# Quadros: rápido no começo (o golpe "estala") e mais lento no fim (respingos sumindo)
	tween.tween_method(
		func(v: float) -> void: corte.frame = clampi(int(v), 0, CORTE_QUADROS - 1),
		0.0, CORTE_QUADROS - 0.01, d
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	# Varredura: gira do lado inicial até um pouco depois do centro
	tween.tween_property(corte, "rotation", angulo + varre * 0.4, d * 0.55)		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	# Se estende para a frente e abre (passa um pouco do tamanho e assenta)
	tween.tween_property(corte, "scale", Vector2(escala_final * 1.08, escala_final * 1.04), d * CORTE_TEMPO_EXTENSAO)		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(corte, "scale", Vector2.ONE * escala_final, d * (1.0 - CORTE_TEMPO_EXTENSAO))		.set_delay(d * CORTE_TEMPO_EXTENSAO).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(corte, "modulate", Color.WHITE, d * 0.3)
	# Viaja da espada até a posição final, sempre acompanhando o tubarão
	var seguir := func(t: float) -> void:
		if is_instance_valid(self):
			corte.global_position = global_position + saida.lerp(destino, t)
	tween.tween_method(seguir, 0.0, 1.0, d * CORTE_TEMPO_EXTENSAO).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# Depois de estendido continua grudado no tubarão até sumir
	var grudar := func(_t: float) -> void:
		if is_instance_valid(self):
			corte.global_position = global_position + destino
	tween.tween_method(grudar, 0.0, 1.0, d * (1.0 - CORTE_TEMPO_EXTENSAO)).set_delay(d * CORTE_TEMPO_EXTENSAO)
	# Some suave no final
	tween.tween_property(corte, "modulate:a", 0.0, d * 0.35).set_delay(d * 0.7)
	tween.set_parallel(false)
	tween.tween_callback(corte.queue_free)


# Golpe extra da sequência: mira de novo no inimigo mais próximo (se houver perto)
func _golpe_extra(dano_proprio: int, direcao_original: Vector2) -> void:
	if state == State.DEAD:
		return

	var direcao: Vector2 = direcao_original
	var alvo: Node2D = find_nearest_enemy()
	if alvo != null and global_position.distance_to(alvo.global_position) <= cone_raio * alcance["mordida"] * 1.5:
		direcao = global_position.direction_to(alvo.global_position)

	Sons.tocar("corte_agua", null, -2.0, 1.08)
	_spawn_corte(direcao)
	get_tree().create_timer(CORTE_ATRASO_DANO).timeout.connect(
		_deal_attack_damage.bind(dano_proprio, direcao)
	)


# Upgrade do ataque principal: +1 golpe sucessivo (ou +1 bolha no leque)
func aumentar_golpes_extras(quantidade: int = 1) -> void:
	golpes_extras = mini(golpes_extras + quantidade, maximo_golpes_extras())


# Espadada e bolha: no máximo 3 por ataque (1 + 2 extras)
func maximo_golpes_extras() -> int:
	return GOLPES_EXTRAS_MAXIMO


# 8.1 Dano em cone: atinge os inimigos NA FRENTE do golpe (cone_angulo graus), até cone_raio.
# Soma o dano base do Player ao dano próprio da habilidade.
func _deal_attack_damage(dano_proprio: int = 0, direcao: Vector2 = Vector2.RIGHT) -> void:
	if state == State.DEAD:
		return

	var dano_final: int = attack_damage + dano_proprio
	var origem: Vector2 = global_position + CENTRO_CORPO
	var raio: float = cone_raio * alcance["mordida"] # cresce com o upgrade de alcance
	var meio_cone: float = deg_to_rad(cone_angulo) / 2.0

	for inimigo in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(inimigo) or not inimigo.visible:
			continue

		if not inimigo.has_method("take_damage"):
			continue

		# Usa o centro do corpo do inimigo (a posição dele fica nos pés)
		var alvo_p: Vector2 = EfeitosAtaque.ponto_alvo(inimigo, origem, inimigo.global_position + Vector2(0, -30))
		var para_inimigo: Vector2 = alvo_p - origem
		var dist: float = para_inimigo.length()

		# Alvo grande (boss) já mede até a borda dele: sem a folga do corpo de um mob comum
		var folga: float = 0.0 if inimigo.has_method("ponto_mais_perto") else RAIO_INIMIGO
		if dist > raio + folga:
			continue

		# Fora do cone não acerta (exceto colado no tubarão)
		if dist > RAIO_CORPO_A_CORPO and absf(direcao.angle_to(para_inimigo)) > meio_cone:
			continue

		inimigo.take_damage(dano_final)


# 9. Destrava o personagem após o ataque terminar
func _on_attack_animation_finished() -> void:
	if state != State.ATTACK:
		return

	state = State.IDLE

	# Checa se o jogador já está segurando alguma tecla para voltar correndo imediatamente
	var input_dir = Vector2(
		int(Input.is_action_pressed("right")) - int(Input.is_action_pressed("left")),
		int(Input.is_action_pressed("down")) - int(Input.is_action_pressed("up"))
	)

	if input_dir != Vector2.ZERO:
		state = State.RUN
		animation_player.play("correr")
	else:
		animation_player.play("idle")


# 10. Recebe dano de um inimigo
func take_damage(amount: int) -> void:
	if state == State.DEAD:
		return

	# Período de invulnerabilidade logo após levar dano
	var agora: int = Time.get_ticks_msec()
	if agora < _invulneravel_ate_ms:
		return
	_invulneravel_ate_ms = agora + int(tempo_invulneravel * 1000.0)

	health -= amount
	Sons.tocar("player_dano")

	if health <= 0:
		health = 0
		health_changed.emit(health, max_health)
		_die()
	else:
		health_changed.emit(health, max_health)
		_flash_hit()


func _flash_hit() -> void:
	modulate = Color(1.0, 0.4, 0.4)
	await get_tree().create_timer(0.12).timeout

	if state == State.DEAD:
		return

	# Fica um pouco transparente enquanto está invulnerável
	modulate = Color(1, 1, 1, 0.7)
	await get_tree().create_timer(maxf(tempo_invulneravel - 0.12, 0.0)).timeout

	if state != State.DEAD:
		modulate = Color(1, 1, 1)


func _die() -> void:
	state = State.DEAD
	velocity = Vector2.ZERO
	move_and_slide()

	# Trava os controles e mostra visualmente que o jogador morreu
	set_physics_process(false)
	som_game_over.play()

	var tween := create_tween()
	tween.tween_property(self, "modulate", Color(1.0, 0.25, 0.25, 1.0), 0.15)
	tween.tween_property(self, "modulate:a", 0.0, 0.6)
	await tween.finished

	if som_game_over.playing:
		await som_game_over.finished

	get_tree().change_scene_to_file("res://scenes/ui/game_over.tscn")


# ------------------------------
# Sistema de upgrades
# ------------------------------

func aumentar_vida_maxima(valor: int) -> void:
	max_health += valor
	health += valor
	health = min(health, max_health)

	health_changed.emit(health, max_health)


func aumentar_dano(valor: int) -> void:
	attack_damage += valor


func aumentar_velocidade(valor: float) -> void:
	speed += valor


# Cadência de ataque: percentual = 0.15 significa +15% de ataques por segundo.
# Reduz a duração do golpe da Mordida e o intervalo (Timer) de todas as habilidades.
func aumentar_cadencia(percentual: float) -> void:
	attack_speed_multiplier += percentual
	attack_duration = max(0.2, attack_duration_base / attack_speed_multiplier)
	_atualizar_timers_habilidades()


func _atualizar_timers_habilidades() -> void:
	var habilidades := get_node_or_null("Habilidades")
	if habilidades == null:
		return

	for habilidade in habilidades.get_children():
		var timer := habilidade.get_node_or_null("Timer") as Timer
		if timer == null:
			continue

		# Guarda o intervalo original na primeira vez, para sempre calcular a partir dele
		if not habilidade.has_meta("cooldown_base"):
			habilidade.set_meta("cooldown_base", timer.wait_time)

		var base: float = habilidade.get_meta("cooldown_base")
		timer.wait_time = max(0.15, base / attack_speed_multiplier)


# Amplia o alcance de um ataque: "mordida" (corte), "pulso" (redemoinho), "bolha", "ourico" (tamanho),
# "agua_viva" (raio da zona elétrica) ou "lula" (tamanho da nuvem de tinta).
# percentual = 0.2 significa +20% (soma ao que já tinha).
# Tamanho máximo de cada ataque: 2.0 = o dobro do original (+100%).
const ALCANCE_MAXIMO: float = 2.0

func aumentar_alcance(ataque: String, percentual: float) -> void:
	if not alcance.has(ataque):
		return

	alcance[ataque] = minf(alcance[ataque] + percentual, ALCANCE_MAXIMO)
	var mult: float = alcance[ataque]

	match ataque:
		"mordida":
			var forma := get_node_or_null("AttackArea/CollisionShape2D") as CollisionShape2D
			if forma:
				forma.scale = Vector2.ONE * mult
		"pulso":
			var pulso := get_node_or_null("Habilidades/Redemoinho")
			if pulso:
				if not pulso.has_meta("radius_base"):
					pulso.set_meta("radius_base", pulso.radius)
				pulso.radius = float(pulso.get_meta("radius_base")) * mult
		"bolha":
			var jato := get_node_or_null("Habilidades/JatoBolhas")
			if jato:
				jato.escala_projetil = mult
		"ourico":
			var ourico := get_node_or_null("Habilidades/Ourico")
			if ourico:
				ourico.definir_escala(mult)
		"agua_viva", "lula":
			var no := get_node_or_null("Habilidades/" + NOME_NO_ATAQUE[ataque])
			if no:
				no.escala_raio = mult


func alcance_no_maximo(ataque: String) -> bool:
	return float(alcance.get(ataque, 1.0)) >= ALCANCE_MAXIMO - 0.001


# Quanto de alcance extra o ataque já tem, em % (para mostrar no painel)
func alcance_extra_percentual(ataque: String) -> int:
	return roundi((float(alcance.get(ataque, 1.0)) - 1.0) * 100.0)


# Vampirismo: percentual = 0.03 significa +3% da vida máxima por inimigo derrotado.
func aumentar_vampirismo(percentual: float) -> void:
	vampirismo = minf(vampirismo + percentual, VAMPIRISMO_MAXIMO)


# Chamado pelo HUD toda vez que um inimigo é derrotado
func curar_por_abate() -> void:
	if vampirismo <= 0.0 or state == State.DEAD or health >= max_health:
		return

	var cura: int = maxi(1, roundi(max_health * vampirismo))
	health = mini(health + cura, max_health)
	health_changed.emit(health, max_health)

	# Brilho verde rápido para o jogador perceber que curou
	modulate = Color(0.55, 1.0, 0.65)
	await get_tree().create_timer(0.12).timeout

	if state != State.DEAD:
		modulate = Color(1, 1, 1)


# Ouriço orbital: cada escolha adiciona mais um ouriço girando em volta do tubarão.
func aumentar_ouricos(quantidade: int = 1) -> void:
	ouricos = mini(ouricos + quantidade, OURICOS_MAXIMO)

	var habilidades := get_node_or_null("Habilidades")
	if habilidades == null:
		return

	var ourico := habilidades.get_node_or_null("Ourico")
	if ourico == null:
		ourico = load("res://scripts/abilities/ability_ourico.gd").new()
		ourico.name = "Ourico"
		ourico.player = self
		ourico.position = Vector2(0, -36) # gira em volta do corpo, não dos pés
		habilidades.add_child(ourico)

	ourico.escala_tamanho = alcance["ourico"]
	ourico.definir_quantidade(ouricos)


# ------------------------------
# Desbloqueio de ataques
# ------------------------------

func tem_ataque(ataque: String) -> bool:
	return ataques_desbloqueados.get(ataque, false)


func desbloquear_ataque(ataque: String) -> void:
	if not ataques_desbloqueados.has(ataque) or tem_ataque(ataque):
		return
	# Fora da build ou já no limite: não entra
	if not ataque_combina(ataque) or not pode_ter_novo_ataque():
		return

	ataques_desbloqueados[ataque] = true

	if ataque == "ourico":
		aumentar_ouricos(OURICOS_INICIAIS)
	elif SCRIPT_ATAQUE.has(ataque):
		_criar_ataque(ataque)
	else:
		_ligar_ataque(ataque, true)


# Atalho de teste: libera os ataques da build até o limite
func desbloquear_todos_ataques() -> void:
	for ataque in BUILDS[build]["pool"]:
		desbloquear_ataque(ataque)


# ------------------------------
# Builds
# ------------------------------
func _aplicar_build(id: String) -> void:
	build = id if BUILDS.has(id) else "espadachim"
	var dados: Dictionary = BUILDS[build]

	for ataque in ataques_desbloqueados:
		ataques_desbloqueados[ataque] = false
	ataques_desbloqueados[dados["principal"]] = true

	# Liga só o principal (o Timer dos outros para junto)
	for ataque in CAMINHO_ATAQUE:
		_ligar_ataque(ataque, tem_ataque(ataque))

	# Item na mão: espada + escudo dourado, ou varinha de coral + concha
	var sprite := get_node_or_null("Sprite2D") as Sprite2D
	if sprite and ResourceLoader.exists(dados["sprite"]):
		sprite.texture = load(dados["sprite"]) as Texture2D

	# Bolha como ataque PRINCIPAL é mais forte e mais rápida que a bolha "extra"
	if dados["principal"] == "bolha":
		var jato := get_node_or_null("Habilidades/JatoBolhas")
		if jato and jato.has_method("virar_principal"):
			jato.virar_principal()


func ataque_principal() -> String:
	return BUILDS[build]["principal"]


# O ataque faz sentido para a build atual? (principal ou da lista dela)
func ataque_combina(ataque: String) -> bool:
	return ataque == ataque_principal() or (BUILDS[build]["pool"] as Array).has(ataque)


func quantidade_ataques() -> int:
	var n: int = 0
	for ataque in ataques_desbloqueados:
		if ataques_desbloqueados[ataque]:
			n += 1
	return n


func pode_ter_novo_ataque() -> bool:
	return quantidade_ataques() < LIMITE_ATAQUES


# Cria os ataques que não ficam na cena (água-viva, lula)
func _criar_ataque(ataque: String) -> void:
	var habilidades := get_node_or_null("Habilidades")
	if habilidades == null or habilidades.has_node(NOME_NO_ATAQUE[ataque]):
		return
	var no: Node2D = load(SCRIPT_ATAQUE[ataque]).new()
	no.name = NOME_NO_ATAQUE[ataque]
	no.player = self
	no.escala_raio = alcance[ataque]
	habilidades.add_child(no)
	# Já entra com a cadência de ataque que o jogador tiver
	_atualizar_timers_habilidades()


# Ponto de onde sai a bolha (ponta da varinha, do lado para onde está virado)
func ponta_da_varinha() -> Vector2:
	var p: Vector2 = PONTA_VARINHA
	if $Sprite2D.flip_h:
		p.x = -p.x
	return global_position + p


# Tubarão "conjura" a bolha: vira para o alvo e dá um pulinho elástico (pés no chão)
var _tw_disparo: Tween = null
const SPRITE_ESCALA_BASE: Vector2 = Vector2(1.0535715, 0.97738695)
const SPRITE_POSICAO_BASE: Vector2 = Vector2(0, -36)
const SPRITE_MEIA_ALTURA: float = 73.0

func animar_disparo(alvo: Vector2) -> void:
	if state == State.DEAD:
		return
	var s := $Sprite2D as Sprite2D
	s.flip_h = alvo.x < global_position.x
	if _tw_disparo and _tw_disparo.is_valid():
		_tw_disparo.kill()
	var aplicar := func(k: float) -> void:
		s.scale = SPRITE_ESCALA_BASE * Vector2(1.0 + 0.12 * k, 1.0 - 0.1 * k)
		s.position = SPRITE_POSICAO_BASE + Vector2(0, SPRITE_MEIA_ALTURA * 0.1 * k)
	_tw_disparo = create_tween()
	_tw_disparo.tween_method(aplicar, 1.0, 0.0, 0.32).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


# Liga/desliga uma habilidade automática: desligada, o Timer dela não conta
func _ligar_ataque(ataque: String, ligado: bool) -> void:
	var habilidade := get_node_or_null(CAMINHO_ATAQUE.get(ataque, "")) as Node
	if habilidade == null:
		return

	habilidade.process_mode = (
		Node.PROCESS_MODE_INHERIT if ligado else Node.PROCESS_MODE_DISABLED
	)
