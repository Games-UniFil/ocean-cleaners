extends Node
class_name CameraBoss
## Durante a luta contra o boss, garante que ele SEMPRE apareça na tela.
## A câmera continua seguindo o tubarão; só quando o boss ficaria de fora ela:
##   1. desliza na direção do boss (offset), o mínimo necessário;
##   2. se ainda não couber, afasta o zoom até caber os dois.
## Nunca afasta mais que o tamanho da arena (para não mostrar o vazio fora do cenário).
## Quando o boss morre, volta suave para o zoom normal e se apaga.

# Folga em volta do tubarão e do boss (em pixels do mundo)
const MARGEM_JOGADOR: float = 140.0
const MARGEM_BOSS: float = 50.0
# Se nem no zoom mínimo couber tudo, o tubarão pode chegar mais perto da borda da tela
const MARGEM_JOGADOR_MINIMA: float = 55.0
# Quão rápido a câmera acompanha (maior = mais rápido)
const SUAVIDADE_ZOOM: float = 3.0
const SUAVIDADE_DESLOCAMENTO: float = 5.0

var camera: Camera2D
var boss: Node2D
var jogador: Node2D
var limites: Rect2          # área da arena (mesmos limites da câmera)

var _zoom_base: Vector2 = Vector2.ONE
var _offset_base: Vector2 = Vector2.ZERO
var _voltando: bool = false
var _centro: Vector2 = Vector2.INF     # centro da tela desejado (suavizado)
# Tremor de tela: somado por cima do enquadramento (não briga com ele)
var _tremor: float = 0.0
var _tremor_dur: float = 0.0
var _tremor_t: float = 0.0


static func criar(pai: Node, camera_: Camera2D, boss_: Node2D, jogador_: Node2D, limites_: Rect2) -> CameraBoss:
	var c := CameraBoss.new()
	c.camera = camera_
	c.boss = boss_
	c.jogador = jogador_
	c.limites = limites_
	pai.add_child(c)
	return c


## Tremor de tela (os golpes do boss chamam isto em vez de mexer no offset da câmera)
func tremer(forca: float, duracao: float = 0.25) -> void:
	if forca >= _tremor * (1.0 - _tremor_t / maxf(_tremor_dur, 0.001)):
		_tremor = forca
		_tremor_dur = duracao
		_tremor_t = 0.0


func _ready() -> void:
	add_to_group("camera_boss")
	_zoom_base = camera.zoom
	_offset_base = camera.offset
	process_priority = 100    # depois do tubarão e do boss se moverem


func _process(delta: float) -> void:
	if not is_instance_valid(camera) or not is_instance_valid(jogador):
		queue_free()
		return
	if _voltando:
		return
	if not is_instance_valid(boss) or not boss.has_method("area_visivel"):
		_voltar()
		return
	var calc: Array = _calcular()
	var kz: float = 1.0 - exp(-SUAVIDADE_ZOOM * delta)
	var ko: float = 1.0 - exp(-SUAVIDADE_DESLOCAMENTO * delta)
	camera.zoom = camera.zoom.lerp(calc[0], kz)
	if _centro == Vector2.INF:
		_centro = _centro_limitado(jogador.global_position + _offset_base, camera.zoom)
	_centro = _centro.lerp(calc[1], ko)
	# O offset do Camera2D NÃO respeita os limites: calcula a partir de onde a câmera
	# já está (presa nos limites) e prende o centro final dentro da arena também
	var base: Vector2 = _centro_da_camera(jogador.global_position + _offset_base, camera.zoom)
	camera.offset = _centro_limitado(_centro, camera.zoom) - base + _offset_base + _sacudida(delta)


func _sacudida(delta: float) -> Vector2:
	if _tremor_t >= _tremor_dur:
		return Vector2.ZERO
	_tremor_t += delta
	var f: float = _tremor * (1.0 - _tremor_t / _tremor_dur)
	return Vector2(randf_range(-f, f), randf_range(-f, f))


## Onde o próprio Camera2D põe o centro (mesma conta dos limites dele, que não
## são os nossos: os nossos são mais largos)
func _centro_da_camera(p: Vector2, z: Vector2) -> Vector2:
	var tam: Vector2 = camera.get_viewport_rect().size / z
	var ini: Vector2 = p - tam / 2.0
	var lim_ini := Vector2(camera.limit_left, camera.limit_top)
	var lim_fim := Vector2(camera.limit_right, camera.limit_bottom)
	for eixo in 2:
		if ini[eixo] + tam[eixo] > lim_fim[eixo]:
			ini[eixo] = lim_fim[eixo] - tam[eixo]
		if ini[eixo] < lim_ini[eixo]:
			ini[eixo] = lim_ini[eixo]
	return ini + tam / 2.0


## Centro da tela preso dentro da área que pode aparecer, para o zoom dado
func _centro_limitado(p: Vector2, z: Vector2) -> Vector2:
	var meia: Vector2 = camera.get_viewport_rect().size / z / 2.0
	for eixo in 2:
		var lo: float = limites.position[eixo] + meia[eixo]
		var hi: float = limites.end[eixo] - meia[eixo]
		p[eixo] = clampf(p[eixo], lo, hi) if lo <= hi else (lo + hi) / 2.0
	return p


## Devolve [zoom, centro da tela] para o tubarão e o boss caberem na tela
func _calcular() -> Array:
	var tela: Vector2 = camera.get_viewport_rect().size
	var alvo_jog := Rect2(jogador.global_position, Vector2.ZERO).grow(MARGEM_JOGADOR)
	var alvo_boss: Rect2 = (boss.area_visivel() as Rect2).grow(MARGEM_BOSS)
	var juntos: Rect2 = alvo_jog.merge(alvo_boss)

	# Zoom: o normal, ou o necessário para caber tudo (sem passar do tamanho da arena)
	var z: float = _zoom_base.x
	z = minf(z, minf(tela.x / juntos.size.x, tela.y / juntos.size.y))
	var z_min: float = maxf(tela.x / limites.size.x, tela.y / limites.size.y)
	z = clampf(z, minf(z_min, _zoom_base.x), _zoom_base.x)
	var meia: Vector2 = tela / z / 2.0

	# Centro: fica no tubarão; só anda o necessário para o boss entrar na tela
	var centro: Vector2 = jogador.global_position + _offset_base
	for eixo in 2:
		var lo: float = juntos.end[eixo] - meia[eixo]       # menor centro que ainda mostra o fim
		var hi: float = juntos.position[eixo] + meia[eixo]  # maior centro que ainda mostra o começo
		if lo <= hi:
			centro[eixo] = clampf(centro[eixo], lo, hi)
		else:
			# Não cabe tudo nem no zoom mínimo: o tubarão tem prioridade, o boss fica o mais visível possível
			var jog_min := Rect2(jogador.global_position, Vector2.ZERO).grow(MARGEM_JOGADOR_MINIMA)
			var lo_j: float = jog_min.end[eixo] - meia[eixo]
			var hi_j: float = jog_min.position[eixo] + meia[eixo]
			centro[eixo] = clampf((lo + hi) / 2.0, lo_j, hi_j)
	return [Vector2(z, z), centro]


func _voltar() -> void:
	_voltando = true
	var tw := create_tween().set_parallel()
	tw.tween_property(camera, "zoom", _zoom_base, 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(camera, "offset", _offset_base, 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.chain().tween_callback(queue_free)
