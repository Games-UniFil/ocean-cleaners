extends Node
## Central de efeitos sonoros (autoload "Sons").
##
##   Sons.tocar("lata_hit", global_position)   # posicional: some com a distância
##   Sons.tocar("level_up")                     # sem posição: toca "na cabeça" do jogador
##
## Cada som tem volume, intervalo mínimo entre repetições, máximo de vozes ao mesmo tempo
## e variação de tom. Assim 30 latas apanhando juntas não viram um paredão de barulho,
## e o mesmo som nunca sai idêntico duas vezes. Sons com variações (nome_1.wav,
## nome_2.wav...) são sorteados.
##
## Os arquivos foram gerados por síntese (assets/_originais/audio/gerar_sfx.py).

const PASTA := "res://assets/audio/sfx/"

# nome: [volume_db, intervalo_minimo (s), vozes_maximas, variacao_de_tom (0.1 = ±10%)]
const CATALOGO: Dictionary = {
	# Jogador e ataques
	"corte_agua": [-8.0, 0.04, 3, 0.07],
	"bolha_disparo": [-9.0, 0.05, 3, 0.10],
	"bolha_estouro": [-12.0, 0.03, 4, 0.12],
	"pulso": [-7.0, 0.10, 2, 0.05],
	"agua_viva_lanca": [-9.0, 0.10, 2, 0.08],
	"agua_viva_pousa": [-6.0, 0.10, 2, 0.06],
	"choque": [-17.0, 0.12, 2, 0.15],
	"lula_jato": [-9.0, 0.10, 2, 0.08],
	"lula_tinta": [-6.0, 0.10, 2, 0.06],
	"ourico_hit": [-19.0, 0.07, 2, 0.15],
	"player_dano": [-4.0, 0.10, 1, 0.06],
	# Inimigos
	"lata_hit": [-17.0, 0.04, 3, 0.12],
	"lata_morte": [-11.0, 0.05, 4, 0.10],
	"suco_hit": [-15.0, 0.04, 3, 0.12],
	"suco_morte": [-11.0, 0.05, 4, 0.10],
	"suco_tiro": [-13.0, 0.06, 3, 0.10],
	"gota_splat": [-15.0, 0.05, 3, 0.12],
	# Elite
	"elite_pulo": [-5.0, 0.20, 2, 0.05],
	"elite_aviso": [-9.0, 0.20, 2, 0.0],
	"elite_impacto": [-2.0, 0.20, 2, 0.05],
	"elite_morte": [-2.0, 0.20, 2, 0.04],
	"elite_chegada": [-5.0, 1.00, 1, 0.0],
	# Boss
	"boss_rugido": [-2.0, 0.50, 1, 0.04],
	"boss_rugido_grande": [0.0, 2.00, 1, 0.0],
	"boss_rosnado": [-7.0, 6.00, 1, 0.05], # no máximo 1 a cada 6 s
	"boss_surgir": [0.0, 1.00, 1, 0.0],
	"boss_impacto": [-3.0, 0.08, 3, 0.08],
	"boss_peteleco": [-5.0, 0.08, 2, 0.08],
	"boss_agarrar": [-4.0, 0.10, 2, 0.06],
	"boss_tapa": [-3.0, 0.10, 2, 0.06],
	"boss_onda": [-3.0, 0.20, 1, 0.04],
	"boss_carga": [-2.0, 1.00, 1, 0.0],
	"boss_transforma": [0.0, 1.00, 1, 0.0],
	"boss_jato": [-4.0, 0.15, 2, 0.06],
	"boss_chuva": [-7.0, 0.10, 2, 0.10],
	"boss_meteoro": [-10.0, 0.08, 3, 0.10],
	"boss_gota": [-7.0, 0.05, 4, 0.12],
	"boss_coluna": [-5.0, 0.08, 3, 0.08],
	"boss_hit": [-21.0, 0.12, 2, 0.15],
	"boss_morte": [0.0, 1.00, 1, 0.0],
	# Interface e portal
	"level_up": [-5.0, 0.20, 1, 0.0],
	"escolha": [-6.0, 0.10, 1, 0.0],
	"clique": [-12.0, 0.05, 2, 0.05],
	"sonar": [-11.0, 0.30, 1, 0.0],
	"portal_abre": [-4.0, 1.00, 1, 0.0],
	"portal_entra": [-3.0, 0.50, 1, 0.0],
	"vitoria": [-3.0, 1.00, 1, 0.0],
	"game_over": [-2.0, 1.00, 1, 0.0],
}

# Distância (px) em que um som posicional deixa de ser ouvido
const DISTANCIA_MAXIMA: float = 1700.0

var mudo: bool = false

var _streams: Dictionary = {}  # nome -> Array de AudioStream
var _ultimo_ms: Dictionary = {} # nome -> quando tocou pela última vez
var _vozes: Dictionary = {}     # nome -> quantos estão tocando agora


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS # sons da interface tocam com o jogo pausado
	for nome in CATALOGO:
		var lista: Array = []
		if ResourceLoader.exists(PASTA + nome + ".wav"):
			lista.append(load(PASTA + nome + ".wav"))
		var i: int = 1
		while ResourceLoader.exists(PASTA + "%s_%d.wav" % [nome, i]):
			lista.append(load(PASTA + "%s_%d.wav" % [nome, i]))
			i += 1
		if lista.is_empty():
			push_warning("Sons: nenhum arquivo para '%s'" % nome)
		_streams[nome] = lista


## Toca um som. `posicao` (Vector2 global) deixa o som posicional; null = sem posição.
## `volume_extra` em dB soma ao do catálogo; `tom` multiplica a altura (1.0 = normal).
func tocar(nome: String, posicao = null, volume_extra: float = 0.0, tom: float = 1.0) -> void:
	if mudo or not CATALOGO.has(nome):
		if not CATALOGO.has(nome):
			push_warning("Sons: '%s' não está no catálogo" % nome)
		return
	var lista: Array = _streams.get(nome, [])
	if lista.is_empty():
		return

	var cfg: Array = CATALOGO[nome]
	var agora: int = Time.get_ticks_msec()
	if agora - int(_ultimo_ms.get(nome, -100000)) < int(cfg[1] * 1000.0):
		return
	if int(_vozes.get(nome, 0)) >= int(cfg[2]):
		return
	_ultimo_ms[nome] = agora

	var cena: Node = get_tree().current_scene
	var p: Node
	if posicao is Vector2 and cena != null:
		var p2 := AudioStreamPlayer2D.new()
		p2.max_distance = DISTANCIA_MAXIMA
		p2.attenuation = 1.3
		cena.add_child(p2)
		p2.global_position = posicao
		p = p2
	else:
		p = AudioStreamPlayer.new()
		add_child(p)

	p.stream = lista.pick_random()
	p.volume_db = float(cfg[0]) + volume_extra
	var variacao: float = cfg[3]
	p.pitch_scale = maxf(0.1, tom * (1.0 + randf_range(-variacao, variacao)))
	_vozes[nome] = int(_vozes.get(nome, 0)) + 1
	# Conta a voz até o nó sair da árvore (vale também se a cena trocar no meio)
	p.tree_exiting.connect(func() -> void: _vozes[nome] = maxi(0, int(_vozes.get(nome, 1)) - 1))
	p.finished.connect(p.queue_free)
	p.play()


## O arquivo de um som (para quem precisa do próprio AudioStreamPlayer, ex.: game over)
func stream(nome: String) -> AudioStream:
	var lista: Array = _streams.get(nome, [])
	return lista.pick_random() if not lista.is_empty() else null
