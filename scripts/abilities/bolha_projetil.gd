extends Area2D
## Projétil de água disparado pela habilidade "Jato de Bolhas".
## Mesma fluidez do respingo da caixinha de suco: a bolha nasce (cresce e assenta),
## voa balançando e soltando bolhinhas, e ao acertar ESTOURA (clarão + cresce rápido +
## gotinhas para todos os lados) e se dissolve.
##
## Quadros de assets/bolha_sheet.png (4 colunas x 3 linhas):
##   0-2  : nasce
##   3-4  : voando (alterna, balançando)
##   5-8  : estoura (estica, aro quebra e abre)
##   9-11 : gotinhas se dissolvendo

const SHEET: Texture2D = preload("res://assets/bolha_sheet.png")

var velocity: Vector2 = Vector2.ZERO
var damage: int = 10
var lifetime: float = 2.5

const PASSO_NASCER: float = 0.05
const PASSO_VOO: float = 0.09
const PASSO_IMPACTO: float = 0.05
const QUADROS_NASCER: int = 3
const QUADROS_ACERTO: Array[int] = [5, 6, 7, 8, 9, 10, 11]
const QUADROS_FIM_DO_TEMPO: Array[int] = [6, 8, 9, 10, 11]
const ESCALA_IMPACTO: float = 1.9
const GOTAS_IMPACTO: int = 26
# A arte nova tem a bolha menor dentro do quadro: amplia para ficar do tamanho da antiga
const ESCALA: float = 1.35
const COR_AGUA_CLARA := Color(0.85, 0.97, 1.0)
const COR_AGUA := Color(0.45, 0.8, 1.0)

@onready var sprite: Sprite2D = $Sprite2D

var _tempo: float = 0.0
var _acabou: bool = false
var _rastro: CPUParticles2D
static var _tex_gota: Texture2D = null


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	sprite.texture = SHEET
	sprite.hframes = 4
	sprite.vframes = 3
	sprite.frame = 0
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	# Bolhinhas pequenas ficando para trás
	_rastro = CPUParticles2D.new()
	_rastro.texture = _textura_gota()
	_rastro.amount = 8
	_rastro.lifetime = 0.4
	_rastro.local_coords = false
	_rastro.direction = -velocity.normalized() if velocity != Vector2.ZERO else Vector2.LEFT
	_rastro.spread = 25.0
	_rastro.gravity = Vector2(0, -40)
	_rastro.initial_velocity_min = 15.0
	_rastro.initial_velocity_max = 45.0
	_rastro.scale_amount_min = 0.25
	_rastro.scale_amount_max = 0.55
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(COR_AGUA_CLARA, 0.9), Color(COR_AGUA, 0.0)])
	_rastro.color_ramp = g
	_rastro.z_index = -1
	add_child(_rastro)


func _physics_process(delta: float) -> void:
	if _acabou:
		return
	_tempo += delta
	position += velocity * delta
	_atualizar_quadro()
	lifetime -= delta
	if lifetime <= 0.0:
		_terminar(QUADROS_FIM_DO_TEMPO, false)


func _atualizar_quadro() -> void:
	var fim_nascer: float = QUADROS_NASCER * PASSO_NASCER
	if _tempo < fim_nascer:
		sprite.frame = int(_tempo / PASSO_NASCER)
		sprite.scale = Vector2.ONE * ESCALA
	else:
		sprite.frame = QUADROS_NASCER + int((_tempo - fim_nascer) / PASSO_VOO) % 2
		# Gelatinosa: balança um pouquinho enquanto voa
		var b: float = sin(_tempo * 22.0) * 0.05
		sprite.scale = Vector2(1.0 + b, 1.0 - b) * ESCALA


func _on_body_entered(body: Node) -> void:
	if _acabou or not body.is_in_group("enemies"):
		return
	if body.has_method("take_damage"):
		body.take_damage(damage)
	z_index = 5
	_terminar(QUADROS_ACERTO, true)


func _terminar(quadros: Array[int], acertou: bool) -> void:
	_acabou = true
	set_deferred("monitoring", false)
	_rastro.emitting = false
	Sons.tocar("bolha_estouro", global_position, 0.0 if acertou else -5.0)
	if acertou:
		_efeito_impacto()
	var tw := create_tween()
	for q in quadros:
		tw.tween_callback(func() -> void: sprite.frame = q)
		tw.tween_interval(PASSO_IMPACTO if acertou else PASSO_IMPACTO * 1.2)
	tw.tween_callback(queue_free)


# Estouro chamativo: a bolha cresce rápido, brilha e solta gotinhas
func _efeito_impacto() -> void:
	sprite.scale = Vector2.ONE * ESCALA * 1.2
	sprite.modulate = Color(2.0, 2.2, 2.4)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(sprite, "scale", Vector2.ONE * ESCALA * ESCALA_IMPACTO, 0.12) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(sprite, "modulate", Color.WHITE, 0.2)

	var cena := get_tree().current_scene
	if cena == null:
		return
	var gotas := CPUParticles2D.new()
	gotas.texture = _textura_gota()
	gotas.one_shot = true
	gotas.explosiveness = 1.0
	gotas.amount = GOTAS_IMPACTO
	gotas.lifetime = 0.5
	gotas.spread = 180.0
	gotas.gravity = Vector2.ZERO
	gotas.initial_velocity_min = 110.0
	gotas.initial_velocity_max = 320.0
	gotas.damping_min = 180.0
	gotas.damping_max = 300.0
	gotas.scale_amount_min = 0.35 * scale.x
	gotas.scale_amount_max = 1.0 * scale.x
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(COR_AGUA_CLARA, 0.9), Color(COR_AGUA, 0.0)])
	g.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	gotas.color_ramp = g
	gotas.z_index = 6
	cena.add_child(gotas)
	gotas.global_position = global_position
	gotas.finished.connect(gotas.queue_free)
	gotas.emitting = true


static func _textura_gota() -> Texture2D:
	if _tex_gota == null:
		var g := Gradient.new()
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		g.offsets = PackedFloat32Array([0.0, 0.55, 0.72])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 24
		t.height = 24
		_tex_gota = t
	return _tex_gota
