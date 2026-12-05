extends Node2D
class_name ArenaBoss
## Arena do boss: o cenário novo + paredes invisíveis. Criada por código pelo
## GerenciadorInimigos, bem longe do mapa principal, para o jogador ser levado até ela.

const TEXTURA: Texture2D = preload("res://assets/cenario_boss.png")

# Quanto o desenho é ampliado (1536x1024 vira ~2600x1740, parecido com o mapa principal)
const ESCALA: float = 1.7
# Parte da imagem (em fração) onde o jogador NÃO pode andar: objetos e a superfície da água
const MARGEM_ESQUERDA: float = 0.07
const MARGEM_DIREITA: float = 0.07
const MARGEM_CIMA: float = 0.14
const MARGEM_BAIXO: float = 0.08
const ESPESSURA_PAREDE: float = 120.0

# Contorno do chão onde dá para andar, em pixels da imagem original (1536x1024).
# Segue a borda do chão desviando do navio, barris, canos, gaiolas, pneus e pedras.
# Para ajustar: mude os pontos e ligue MOSTRAR_COLISAO para ver a linha no jogo.
const CONTORNO_CHAO: PackedVector2Array = [
	Vector2(210, 330), Vector2(330, 290), Vector2(470, 245), Vector2(560, 200),
	Vector2(700, 170), Vector2(870, 200), Vector2(1000, 215), Vector2(1080, 235),
	Vector2(1220, 260), Vector2(1320, 310), Vector2(1440, 360), Vector2(1500, 400),
	Vector2(1490, 480), Vector2(1440, 560), Vector2(1400, 650), Vector2(1240, 740),
	Vector2(1200, 820), Vector2(1060, 870), Vector2(980, 905), Vector2(800, 950),
	Vector2(560, 950), Vector2(470, 895), Vector2(370, 850), Vector2(330, 780),
	Vector2(260, 640), Vector2(180, 590), Vector2(100, 520), Vector2(80, 440),
	Vector2(130, 380),
]
const ESPESSURA_CONTORNO: float = 90.0
const MOSTRAR_COLISAO: bool = false
# Quanto a câmera da luta pode ver além das bordas esquerda/direita do cenário
const MARGEM_CAMERA_LUTA: float = 500.0

var tamanho: Vector2 = Vector2.ZERO
var _contorno: PackedVector2Array = []


func _ready() -> void:
	tamanho = TEXTURA.get_size() * ESCALA

	var fundo := Sprite2D.new()
	fundo.texture = TEXTURA
	fundo.scale = Vector2.ONE * ESCALA
	fundo.z_index = -100   # sempre atrás do jogador e dos efeitos
	add_child(fundo)
	# Cópias espelhadas dos lados: quando a câmera da luta afasta o zoom para mostrar
	# o boss inteiro, aparece um pouco além da borda do cenário (sem área vazia)
	for lado in [-1, 1]:
		var copia := Sprite2D.new()
		copia.texture = TEXTURA
		copia.scale = Vector2.ONE * ESCALA
		copia.flip_h = true
		copia.position = Vector2(lado * tamanho.x, 0.0)
		copia.z_index = -100
		add_child(copia)

	var paredes := StaticBody2D.new()
	paredes.name = "LimitesArena"
	add_child(paredes)
	_criar_contorno(paredes)
	_criar_paredes_externas(paredes)


# Paredes que seguem o contorno do chão: cada lado do contorno vira um bloco grosso
# empurrado para FORA, e cada ponta ganha um círculo para não sobrar fresta.
func _criar_contorno(paredes: StaticBody2D) -> void:
	var meio_imagem: Vector2 = TEXTURA.get_size() / 2.0
	_contorno.clear()
	for p in CONTORNO_CHAO:
		_contorno.append((p - meio_imagem) * ESCALA)

	var centro := Vector2.ZERO
	for p in _contorno:
		centro += p
	centro /= _contorno.size()

	var n: int = _contorno.size()
	for i in n:
		var a: Vector2 = _contorno[i]
		var b: Vector2 = _contorno[(i + 1) % n]
		var normal: Vector2 = (b - a).orthogonal().normalized()
		# A normal tem que apontar para fora do chão (longe do centro)
		if normal.dot((a + b) / 2.0 - centro) < 0.0:
			normal = -normal
		var bloco := CollisionPolygon2D.new()
		bloco.polygon = PackedVector2Array([
			a, b, b + normal * ESPESSURA_CONTORNO, a + normal * ESPESSURA_CONTORNO
		])
		paredes.add_child(bloco)

		var ponta := CollisionShape2D.new()
		var circulo := CircleShape2D.new()
		circulo.radius = 24.0
		ponta.shape = circulo
		ponta.position = a
		paredes.add_child(ponta)


# Retângulo de segurança em volta de tudo (nada sai da arena mesmo se passar do contorno)
func _criar_paredes_externas(paredes: StaticBody2D) -> void:
	var area := Rect2(-tamanho / 2.0, tamanho).grow(-20.0)
	var e: float = ESPESSURA_PAREDE
	var retangulos: Array[Rect2] = [
		Rect2(area.position.x - e, area.position.y - e, area.size.x + 2.0 * e, e),
		Rect2(area.position.x - e, area.end.y, area.size.x + 2.0 * e, e),
		Rect2(area.position.x - e, area.position.y - e, e, area.size.y + 2.0 * e),
		Rect2(area.end.x, area.position.y - e, e, area.size.y + 2.0 * e),
	]
	for r in retangulos:
		var forma := CollisionShape2D.new()
		var ret := RectangleShape2D.new()
		ret.size = r.size
		forma.shape = ret
		forma.position = r.position + r.size / 2.0
		paredes.add_child(forma)


func _draw() -> void:
	if not MOSTRAR_COLISAO or _contorno.is_empty():
		return
	var fechado := _contorno.duplicate()
	fechado.append(_contorno[0])
	draw_polyline(fechado, Color(1, 0, 0), 4.0)


# Se um ponto (global) está dentro do chão
func dentro_do_chao(ponto_global: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(ponto_global - global_position, _contorno)


# Área onde se pode andar, em coordenadas locais (o centro da arena é 0,0)
func _area_jogavel_local() -> Rect2:
	var topo_esq := Vector2(-tamanho.x / 2.0, -tamanho.y / 2.0)
	return Rect2(
		topo_esq.x + tamanho.x * MARGEM_ESQUERDA,
		topo_esq.y + tamanho.y * MARGEM_CIMA,
		tamanho.x * (1.0 - MARGEM_ESQUERDA - MARGEM_DIREITA),
		tamanho.y * (1.0 - MARGEM_CIMA - MARGEM_BAIXO)
	)


# Área onde se pode andar, em coordenadas globais (usada pelos golpes do boss)
func area_jogavel() -> Rect2:
	var local: Rect2 = _area_jogavel_local()
	return Rect2(global_position + local.position, local.size)


# Onde o boss nasce (parte de cima, no meio)
func ponto_boss() -> Vector2:
	return global_position + Vector2(0.0, -tamanho.y * 0.12)


# Onde o jogador aparece ao entrar (parte de baixo, no meio)
func ponto_entrada() -> Vector2:
	return global_position + Vector2(0.0, tamanho.y * 0.2)


# Até onde a câmera da luta pode mostrar (a imagem e um pedaço das cópias dos lados)
func limites_camera_luta() -> Rect2:
	return limites_camera().grow_individual(MARGEM_CAMERA_LUTA, 0.0, MARGEM_CAMERA_LUTA, 0.0)


# Limites da câmera (a imagem inteira, para não mostrar nada fora dela)
func limites_camera() -> Rect2:
	return Rect2(global_position - tamanho / 2.0, tamanho)
