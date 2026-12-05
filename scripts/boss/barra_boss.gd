extends CanvasLayer
class_name BarraBoss
## Barra de vida do boss no topo da tela (logo abaixo da barra do HUD).
## Tem uma "sombra" clara que desce devagar atrás da vida e uma marca nos 50%
## (ponto em que o Rei Petróleo muda de forma).

const LARGURA: float = 900.0
const ALTURA: float = 26.0
const COR_FASE_1 := Color(0.95, 0.75, 0.12)
const COR_FASE_2 := Color(0.95, 0.32, 0.12)

var boss: BossReiPetroleo
var _painel: Control
var _nome: Label
var _barra: Control
var _vida: float = 1.0
var _sombra: float = 1.0
var _cor: Color = COR_FASE_1
var _tween_sombra: Tween


func _ready() -> void:
	layer = 5

	_painel = Control.new()
	_painel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_painel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_painel.size = Vector2(LARGURA, ALTURA + 44.0)
	_painel.position = Vector2(-LARGURA / 2.0, _topo())
	_painel.modulate.a = 0.0
	add_child(_painel)

	_nome = Label.new()
	_nome.text = "REI PETRÓLEO"
	_nome.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nome.size = Vector2(LARGURA, 36)
	_nome.add_theme_font_size_override("font_size", 26)
	_nome.add_theme_color_override("font_color", Color.WHITE)
	_nome.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.07))
	_nome.add_theme_constant_override("outline_size", 8)
	_painel.add_child(_nome)

	_barra = Control.new()
	_barra.position = Vector2(0, 38)
	_barra.size = Vector2(LARGURA, ALTURA)
	_barra.draw.connect(_desenhar)
	_painel.add_child(_barra)

	if boss:
		boss.vida_mudou.connect(_ao_mudar_vida)
		boss.fase_mudou.connect(_ao_mudar_fase)
		boss.derrotado.connect(esconder)

	var tw := create_tween()
	tw.tween_property(_painel, "modulate:a", 1.0, 0.4)


# Logo abaixo da barra de cima do HUD (se encontrar), senão um valor fixo
func _topo() -> float:
	var hud := get_tree().current_scene.find_child("HUD", true, false)
	if hud:
		var barra := hud.get_node_or_null("Margin/TopBar") as Control
		if barra:
			return barra.get_global_rect().end.y + 12.0
	return 110.0


func _ao_mudar_vida(atual: int, maximo: int) -> void:
	var nova: float = clampf(float(atual) / float(maxi(maximo, 1)), 0.0, 1.0)
	if nova < _vida:
		# sombra espera um pouco e depois desce até a vida
		if _tween_sombra and _tween_sombra.is_valid():
			_tween_sombra.kill()
		_tween_sombra = create_tween()
		_tween_sombra.tween_interval(0.35)
		_tween_sombra.tween_method(_definir_sombra, _sombra, nova, 0.45)
	else:
		_sombra = nova
	_vida = nova
	_barra.queue_redraw()


func _definir_sombra(v: float) -> void:
	_sombra = v
	_barra.queue_redraw()


func _ao_mudar_fase(fase: int) -> void:
	_cor = COR_FASE_2 if fase == 2 else COR_FASE_1
	_nome.text = "REI PETRÓLEO — FÁBRICA" if fase == 2 else "REI PETRÓLEO"
	var tw := create_tween()
	tw.tween_property(_painel, "scale", Vector2(1.06, 1.06), 0.1)
	tw.tween_property(_painel, "scale", Vector2.ONE, 0.2)
	_barra.queue_redraw()


func esconder() -> void:
	var tw := create_tween()
	tw.tween_property(_painel, "modulate:a", 0.0, 0.8)
	tw.tween_callback(queue_free)


func _desenhar() -> void:
	var s: Vector2 = _barra.size
	# contorno + fundo
	_barra.draw_rect(Rect2(Vector2(-4, -4), s + Vector2(8, 8)), Color(0.05, 0.05, 0.07))
	_barra.draw_rect(Rect2(Vector2.ZERO, s), Color(0.18, 0.16, 0.2))
	# sombra (dano recente)
	_barra.draw_rect(Rect2(Vector2.ZERO, Vector2(s.x * _sombra, s.y)), Color(1.0, 0.95, 0.85))
	# vida
	_barra.draw_rect(Rect2(Vector2.ZERO, Vector2(s.x * _vida, s.y)), _cor)
	# brilho em cima
	_barra.draw_rect(Rect2(Vector2.ZERO, Vector2(s.x * _vida, s.y * 0.3)), Color(1, 1, 1, 0.25))
	# marca dos 50%
	_barra.draw_rect(Rect2(Vector2(s.x * 0.5 - 2, -6), Vector2(4, s.y + 12)), Color(0.05, 0.05, 0.07))
