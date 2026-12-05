extends CanvasLayer
class_name SetaPortal
## Flechinha que mostra onde está um portal aberto.
##  - Portal fora da tela: a flecha fica presa na borda da tela, apontando para ele.
##  - Portal na tela: a flecha fica em cima dele, quicando para baixo.
## Some sozinha quando o portal some (atravessou ou foi fechado).

const COR := Color(0.72, 0.45, 1.0)          # roxo do portal
const COR_BORDA := Color(0.08, 0.03, 0.14)
const MARGEM: float = 70.0                    # distância da borda da tela
const ALTURA_EM_CIMA: float = 120.0           # acima do portal quando ele aparece na tela

var alvo: Node2D
var _seta: _Desenho
var _t: float = 0.0


static func mostrar(pai: Node, alvo_: Node2D) -> SetaPortal:
	var s := SetaPortal.new()
	s.alvo = alvo_
	pai.add_child(s)
	return s


func _ready() -> void:
	layer = 5
	_seta = _Desenho.new()
	add_child(_seta)
	_seta.scale = Vector2.ZERO
	create_tween().tween_property(_seta, "scale", Vector2.ONE * 1.5, 0.35)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	if alvo == null or not is_instance_valid(alvo) or not alvo.is_inside_tree():
		queue_free()
		return
	_t += delta
	_seta.pulso = 0.5 + 0.5 * sin(_t * 6.0)
	var tela: Vector2 = get_viewport().get_visible_rect().size
	# posição do portal na tela (já com a câmera)
	var p: Vector2 = alvo.get_global_transform_with_canvas().origin
	var dentro := Rect2(Vector2.ZERO, tela).grow(-MARGEM)
	if dentro.has_point(p):
		# Em cima do portal, quicando
		var quique: float = absf(sin(_t * 4.0)) * 18.0
		_seta.position = p - Vector2(0.0, ALTURA_EM_CIMA + quique)
		_seta.rotation = PI / 2.0       # apontando para baixo
	else:
		# Na borda da tela, na direção do portal
		var centro: Vector2 = tela / 2.0
		var dir: Vector2 = (p - centro).normalized()
		var meia: Vector2 = dentro.size / 2.0
		var k: float = minf(meia.x / maxf(absf(dir.x), 0.001), meia.y / maxf(absf(dir.y), 0.001))
		_seta.position = centro + dir * k - dir * sin(_t * 6.0) * 8.0
		_seta.rotation = dir.angle()


## A flecha em si (aponta para +X; o nó gira para apontar)
class _Desenho extends Node2D:
	var pulso: float = 0.0

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var forma := PackedVector2Array([Vector2(30, 0), Vector2(-14, -24), Vector2(-4, 0), Vector2(-14, 24)])
		# brilho em volta
		draw_circle(Vector2.ZERO, 34.0 + 6.0 * pulso, Color(SetaPortal.COR, 0.16 + 0.1 * pulso))
		# contorno escuro + miolo roxo + reflexo claro
		var borda := PackedVector2Array()
		for v in forma:
			borda.append(v * 1.25)
		draw_colored_polygon(borda, SetaPortal.COR_BORDA)
		draw_colored_polygon(forma, SetaPortal.COR.lerp(Color.WHITE, 0.25 * pulso))
		draw_colored_polygon(PackedVector2Array([Vector2(22, 0), Vector2(-8, -16), Vector2(-2, -4)]),
			Color(1, 1, 1, 0.45))
