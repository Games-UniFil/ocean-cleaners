extends CanvasLayer
class_name IntroBoss
## Tela de apresentação do boss: faixa diagonal atravessando a tela, nome em letras
## pixeladas à esquerda e o retrato (com contorno branco) à direita.
## Pausa o jogo enquanto aparece. Use:  await IntroBoss.mostrar(self)

signal terminou

const RETRATO: Texture2D = preload("res://assets/boss/frames/retrato_gosma.png")
const NOME: String = "REI\nPETRÓLEO"
const SUBTITULO: String = "A MANCHA QUE ENGOLE O OCEANO"

const COR_FUNDO := Color(0.12, 0.12, 0.14, 0.92)
const COR_FAIXA := Color(0.11, 0.37, 0.43)
const COR_FAIXA_BORDA := Color(0.95, 0.78, 0.15)
const INCLINACAO: float = -0.09   # a faixa sobe para a direita
const ALTURA_FAIXA: float = 430.0
const DURACAO_PARADA: float = 2.4

var _raiz: Control
var _fundo: ColorRect
var _faixa: Control
var _nome: TextureRect
var _sub: TextureRect
var _retrato: TextureRect
var _pode_pular: bool = false
var _acabando: bool = false


static func mostrar(pai: Node) -> void:
	var intro := IntroBoss.new()
	pai.get_tree().root.add_child(intro)
	await intro.terminou


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true

	_raiz = Control.new()
	_raiz.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_raiz.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_raiz)

	_fundo = ColorRect.new()
	_fundo.color = COR_FUNDO
	_fundo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fundo.modulate.a = 0.0
	_raiz.add_child(_fundo)

	var tela: Vector2 = _raiz.get_viewport_rect().size

	# Faixa diagonal (desenhada) — começa fora da tela, à esquerda
	_faixa = Control.new()
	_faixa.size = tela
	_faixa.draw.connect(_desenhar_faixa)
	_faixa.position.x = -tela.x * 1.2
	_raiz.add_child(_faixa)

	# Nome em letras pixeladas
	_nome = _texto_pixelado(NOME, 26, 6, Color.WHITE, Color(0.05, 0.05, 0.07))
	_nome.position = Vector2(tela.x * 0.08, tela.y * 0.5 - _nome.size.y * 0.5 - 20.0)
	_nome.pivot_offset = _nome.size / 2.0
	_nome.scale = Vector2.ONE * 2.2
	_nome.modulate.a = 0.0
	_raiz.add_child(_nome)

	_sub = _texto_pixelado(SUBTITULO, 10, 3, COR_FAIXA_BORDA, Color(0.05, 0.05, 0.07))
	_sub.position = Vector2(tela.x * 0.085, _nome.position.y + _nome.size.y + 8.0)
	_sub.modulate.a = 0.0
	_raiz.add_child(_sub)

	# Retrato — entra pela direita
	_retrato = TextureRect.new()
	_retrato.texture = RETRATO
	_retrato.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_retrato.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_retrato.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var alt: float = ALTURA_FAIXA * 1.25
	_retrato.size = Vector2(alt * RETRATO.get_width() / RETRATO.get_height(), alt)
	_retrato.pivot_offset = _retrato.size / 2.0
	var x_final: float = tela.x * 0.68
	_retrato.position = Vector2(tela.x + 50.0, tela.y * 0.5 - alt * 0.5)
	_retrato.set_meta("x_final", x_final)
	_raiz.add_child(_retrato)

	_animar()


func _animar() -> void:
	var tw := create_tween()
	tw.tween_property(_fundo, "modulate:a", 1.0, 0.25)
	tw.tween_property(_faixa, "position:x", 0.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_retrato, "position:x", float(_retrato.get_meta("x_final")), 0.4)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(_tremer_tela)
	tw.parallel().tween_property(_nome, "modulate:a", 1.0, 0.12)
	tw.parallel().tween_property(_nome, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_sub, "modulate:a", 1.0, 0.3)
	tw.tween_callback(func() -> void: _pode_pular = true)
	# o retrato "respira"
	tw.tween_property(_retrato, "scale", Vector2(1.04, 0.97), DURACAO_PARADA * 0.5).set_trans(Tween.TRANS_SINE)
	tw.tween_property(_retrato, "scale", Vector2.ONE, DURACAO_PARADA * 0.5).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(_sair)


func _sair() -> void:
	if _acabando:
		return
	_acabando = true
	var tela: Vector2 = _raiz.get_viewport_rect().size
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_faixa, "position:x", tela.x * 1.2, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_property(_retrato, "position:x", tela.x * 1.3, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_property(_nome, "modulate:a", 0.0, 0.2)
	tw.tween_property(_sub, "modulate:a", 0.0, 0.2)
	tw.tween_property(_fundo, "modulate:a", 0.0, 0.3).set_delay(0.25)
	tw.set_parallel(false)
	tw.tween_callback(_fim)


func _fim() -> void:
	get_tree().paused = false
	terminou.emit()
	queue_free()


func _input(event: InputEvent) -> void:
	if not _pode_pular or _acabando:
		return
	if (event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch) \
			and event.is_pressed():
		get_viewport().set_input_as_handled()
		_sair()


func _desenhar_faixa() -> void:
	var t: Vector2 = _faixa.size
	var meio: float = t.y * 0.5
	var h: float = ALTURA_FAIXA * 0.5
	var d: float = t.x * INCLINACAO * 0.5
	var pontos := PackedVector2Array([
		Vector2(-50, meio - h - d), Vector2(t.x + 50, meio - h + d),
		Vector2(t.x + 50, meio + h + d), Vector2(-50, meio + h - d),
	])
	# borda amarela, depois a faixa
	var borda := PackedVector2Array()
	for i in pontos.size():
		borda.append(pontos[i] + Vector2(0, -10 if i < 2 else 10))
	_faixa.draw_colored_polygon(borda, COR_FAIXA_BORDA)
	_faixa.draw_colored_polygon(pontos, COR_FAIXA)


func _tremer_tela() -> void:
	var tw := create_tween()
	for i in 5:
		tw.tween_property(_raiz, "position", Vector2(randf_range(-10, 10), randf_range(-10, 10)), 0.03)
	tw.tween_property(_raiz, "position", Vector2.ZERO, 0.03)


## Texto com cara de pixel art: desenhado pequeno, sem suavização, e ampliado sem filtro.
func _texto_pixelado(texto: String, tamanho: int, ampliar: int, cor: Color, contorno: Color) -> TextureRect:
	var fonte := SystemFont.new()
	fonte.font_names = PackedStringArray(["Arial Black", "Impact", "Verdana", "Arial"])
	fonte.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	fonte.hinting = TextServer.HINTING_NONE
	fonte.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED

	var rotulo := Label.new()
	rotulo.text = texto
	rotulo.add_theme_font_override("font", fonte)
	rotulo.add_theme_font_size_override("font_size", tamanho)
	rotulo.add_theme_color_override("font_color", cor)
	rotulo.add_theme_color_override("font_outline_color", contorno)
	rotulo.add_theme_constant_override("outline_size", maxi(2, tamanho / 6))
	rotulo.add_theme_constant_override("line_spacing", -tamanho / 5)
	rotulo.position = Vector2(4, 2)

	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.process_mode = Node.PROCESS_MODE_ALWAYS
	vp.add_child(rotulo)
	add_child(vp)
	var tamanho_texto: Vector2 = rotulo.get_minimum_size()
	vp.size = Vector2i(int(tamanho_texto.x) + 8, int(tamanho_texto.y) + 4)

	var rect := TextureRect.new()
	rect.texture = vp.get_texture()
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.size = Vector2(vp.size) * ampliar
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect
