extends RefCounted
class_name BossAnims
## Catálogo das animações do Rei Petróleo.
##
## Cada animação é uma tira horizontal (assets/boss/frames/<nome>.png) com quadros do
## mesmo tamanho (w x h). (ax, ay) é o ponto de apoio dentro do quadro: os "pés" do
## corpo, a base da mão, a origem do jato... É esse ponto que fica na posição do nó,
## então a animação não "treme" de um quadro para o outro.
##
## As tiras têm QUADROS INTERMEDIÁRIOS gerados entre os desenhos originais (por fluxo
## óptico): onde o desenho tinha 4 quadros, a tira tem 8 ou 10. `chaves` diz onde
## cada quadro ORIGINAL caiu na tira nova. O código dos golpes sempre fala em quadros
## originais (0, 1, 2, 3...) e as funções daqui passam pelos intermediários sozinhas.

const PASTA := "res://assets/boss/frames/"

const INFO: Dictionary = {
	# Forma 1: gosma bola
	"gosma_dir": {"n": 8, "w": 267, "h": 266, "ax": 134, "ay": 262, "chaves": [0, 2, 4, 6]},
	"gosma_salto": {"n": 8, "w": 267, "h": 266, "ax": 134, "ay": 262, "chaves": [0, 1, 2, 3, 4, 5, 6, 7]}, # pulo em cima do tubarão
	"gosma_esq": {"n": 8, "w": 268, "h": 267, "ax": 134, "ay": 263, "chaves": [0, 2, 4, 6]},
	"transformacao": {"n": 16, "w": 229, "h": 345, "ax": 115, "ay": 338, "chaves": [0, 3, 6, 9, 12, 15]},
	# Forma 2: fábrica
	"fab_idle": {"n": 8, "w": 159, "h": 158, "ax": 80, "ay": 153, "chaves": [0, 2, 4, 6]},
	"fab_raiva": {"n": 8, "w": 170, "h": 162, "ax": 84, "ay": 157, "chaves": [0, 2, 4, 6]},
	"fab_dano": {"n": 10, "w": 190, "h": 133, "ax": 89, "ay": 129, "chaves": [0, 3, 6, 9]},
	"fab_vomito": {"n": 10, "w": 184, "h": 149, "ax": 93, "ay": 145, "chaves": [0, 3, 6, 9]}, # vomita para a ESQUERDA
	"fab_riso": {"n": 8, "w": 161, "h": 145, "ax": 81, "ay": 141, "chaves": [0, 2, 4, 6]},
	"fab_morte": {"n": 13, "w": 164, "h": 109, "ax": 82, "ay": 105, "chaves": [0, 3, 6, 9, 12]},
	"fab_boca": {"n": 14, "w": 159, "h": 184, "ax": 80, "ay": 153, "chaves": [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13]}, # DE FRENTE: 0-7 abre a boca, 8-13 aberta (loop)
	"fab_olha_esq": {"n": 8, "w": 159, "h": 158, "ax": 80, "ay": 153, "chaves": [0, 2, 4, 6]}, # olhos para a esquerda
	"fab_olha_dir": {"n": 8, "w": 159, "h": 158, "ax": 80, "ay": 153, "chaves": [0, 2, 4, 6]}, # olhos para a direita
	"fab_deboche": {"n": 8, "w": 159, "h": 158, "ax": 80, "ay": 153, "chaves": [0, 1, 2, 3, 4, 5, 6, 7]}, # pisca/debocha
	"fab_grito": {"n": 8, "w": 159, "h": 184, "ax": 80, "ay": 153, "chaves": [0, 2, 4, 6]}, # ultra: boca no máximo, olhos em brasa
	"fab_virar": {"n": 8, "w": 160, "h": 114, "ax": 80, "ay": 110, "chaves": [0, 3, 4, 7]}, # 0-1 olham p/ esquerda, 2-3 p/ direita
	# Mãos (golpes da forma 1)
	"mao_esmagar": {"n": 10, "w": 189, "h": 182, "ax": 95, "ay": 178, "chaves": [0, 3, 6, 9]},
	"mao_peteleco": {"n": 10, "w": 186, "h": 163, "ax": 93, "ay": 159, "chaves": [0, 3, 6, 9]}, # peteleco para a DIREITA
	"mao_agarrar": {"n": 10, "w": 166, "h": 168, "ax": 83, "ay": 164, "chaves": [0, 3, 6, 9]},
	"mao_tapa": {"n": 10, "w": 165, "h": 180, "ax": 83, "ay": 176, "chaves": [0, 3, 6, 9]}, # varre para a ESQUERDA
	"onda": {"n": 16, "w": 194, "h": 105, "ax": 97, "ay": 101, "chaves": [0, 2, 4, 6, 8, 10, 12, 14]},
	# Golpes de petróleo (forma 2)
	"jato": {"n": 11, "w": 131, "h": 126, "ax": 4, "ay": 63, "chaves": [0, 2, 4, 6, 8, 10]}, # sai da esquerda para a DIREITA
	"coluna": {"n": 13, "w": 145, "h": 158, "ax": 73, "ay": 154, "chaves": [0, 3, 6, 9, 12]},
	"geiser": {"n": 13, "w": 161, "h": 160, "ax": 81, "ay": 156, "chaves": [0, 3, 6, 9, 12]},
	"gota": {"n": 5, "w": 143, "h": 174, "ax": 72, "ay": 170, "chaves": [0, 1, 2, 3, 4]},
	"chuva_poca": {"n": 13, "w": 147, "h": 139, "ax": 74, "ay": 135, "chaves": [0, 3, 6, 9, 12]},
	"chuva": {"n": 13, "w": 160, "h": 220, "ax": 80, "ay": 216, "chaves": [0, 3, 6, 9, 12]},
}

static var _cache: Dictionary = {}


static func textura(nome: String) -> Texture2D:
	if not _cache.has(nome):
		_cache[nome] = load(PASTA + nome + ".png")
	return _cache[nome]


## Quantos quadros ORIGINAIS a animação tem
static func quadros(nome: String) -> int:
	return (INFO[nome]["chaves"] as Array).size()


## Quantos quadros a tira tem (contando os intermediários)
static func quadros_tira(nome: String) -> int:
	return INFO[nome]["n"]


## Posição na tira do quadro original `i`
static func chave(nome: String, i: int) -> int:
	var c: Array = INFO[nome]["chaves"]
	return c[clampi(i, 0, c.size() - 1)]


## Troca a animação de um Sprite2D (sem centralizar: o ponto de apoio fica na origem do nó).
static func aplicar(sprite: Sprite2D, nome: String, espelhar: bool = false) -> void:
	var info: Dictionary = INFO[nome]
	sprite.texture = textura(nome)
	sprite.centered = false
	sprite.hframes = info["n"]
	sprite.vframes = 1
	sprite.flip_h = espelhar
	sprite.set_meta("anim", nome)
	# Espelhado, o ponto de apoio passa para o outro lado do quadro
	var ax: float = (info["w"] - info["ax"]) if espelhar else info["ax"]
	sprite.offset = Vector2(-ax, -info["ay"])
	sprite.frame = 0


## Cria um Sprite2D já configurado com a animação.
static func criar(nome: String, espelhar: bool = false) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	aplicar(s, nome, espelhar)
	return s


## Mostra o quadro original `i` (parado)
static func definir(sprite: Sprite2D, i: int) -> void:
	sprite.frame = chave(sprite.get_meta("anim"), i)


## Toca do quadro original `de` até `ate` (passando por todos os intermediários) em
## `duracao` segundos. ate = -1 vai até o último. Devolve o tween (pode dar await).
static func tocar(sprite: Sprite2D, duracao: float, de: int = 0, ate: int = -1) -> Tween:
	var nome: String = sprite.get_meta("anim")
	if ate < 0:
		ate = quadros(nome) - 1
	var q0: int = chave(nome, de)
	var q1: int = chave(nome, ate)
	var menor: int = mini(q0, q1)
	var maior: int = maxi(q0, q1)
	var fim: float = float(q1) + (0.999 if q1 >= q0 else -0.999)
	var mudar_quadro := func(v: float) -> void:
		if is_instance_valid(sprite):
			sprite.frame = clampi(int(v), menor, maior)
	var tw := sprite.create_tween()
	tw.tween_method(mudar_quadro, float(q0), fim, maxf(duracao, 0.01))
	return tw
