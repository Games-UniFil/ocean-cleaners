extends RefCounted
class_name EfeitosAtaque
## Efeitos visuais usados pelos ataques do jogador. Segue a mesma receita de fluidez
## do projétil do suco: clarão forte (modulate ~2.2) voltando ao normal, crescer com
## TRANS_BACK e um leque de gotinhas saindo do ponto de impacto.

static var _tex_gota: Texture2D = null
static var _tex_nuvem: Texture2D = null


static func _radial(offsets: Array, cores: Array, tamanho: int) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offsets)
	g.colors = PackedColorArray(cores)
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = tamanho
	t.height = tamanho
	return t


## Gotinha branca (pinte com color_ramp ou modulate)
static func textura_gota() -> Texture2D:
	if _tex_gota == null:
		_tex_gota = _radial([0.0, 0.55, 1.0], [Color(1, 1, 1, 1), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0)], 12)
	return _tex_gota


## Mancha macia e redonda (nuvem de tinta, sombra, brilho)
static func textura_nuvem() -> Texture2D:
	if _tex_nuvem == null:
		_tex_nuvem = _radial([0.0, 0.45, 1.0], [Color(1, 1, 1, 1), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)], 128)
	return _tex_nuvem


## Leque de gotinhas saindo de `pos` (sem gravidade, freiam sozinhas, como na água)
static func respingo(pai: Node, pos: Vector2, cor_clara: Color, cor_escura: Color,
		quantidade: int = 22, forca: float = 1.0, z: int = 6) -> void:
	if pai == null:
		return
	var p := CPUParticles2D.new()
	p.texture = textura_gota()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = maxi(4, quantidade)
	p.lifetime = 0.5
	p.spread = 180.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 90.0 * forca
	p.initial_velocity_max = 280.0 * forca
	p.damping_min = 200.0
	p.damping_max = 340.0
	p.scale_amount_min = 0.5 * forca
	p.scale_amount_max = 1.3 * forca
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1.6, 1.6, 1.8, 1.0), cor_clara, Color(cor_escura, 0.0)])
	g.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	p.color_ramp = g
	p.z_index = z
	pai.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.emitting = true


## "Estouro": clarão que volta à cor normal e, se crescer > 1, cresce com TRANS_BACK e volta.
static func estourar(s: CanvasItem, crescer: float = 1.0, duracao: float = 0.2) -> void:
	if not is_instance_valid(s):
		return
	var a: float = s.modulate.a
	s.modulate = Color(2.2, 2.1, 2.5, a)
	var tw := s.create_tween()
	tw.tween_property(s, "modulate", Color(1, 1, 1, a), duracao)
	if crescer > 1.0 and s is Node2D:
		var n := s as Node2D
		var base: Vector2 = n.scale
		tw.parallel().tween_property(n, "scale", base * crescer, duracao * 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(n, "scale", base, duracao).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Ponto do alvo mais perto de `de` (os ataques medem a distância até ele).
## Alvos grandes (o boss) têm forma própria, corpo + sombra, e respondem com
## ponto_mais_perto(); os inimigos comuns usam `padrao` (o centro deles).
static func ponto_alvo(alvo: Object, de: Vector2, padrao: Vector2) -> Vector2:
	if alvo != null and alvo.has_method("ponto_mais_perto"):
		return alvo.ponto_mais_perto(de)
	return padrao


## Dano das zonas (água-viva, tinta). O boss é um alvo enorme que não sai de dentro
## delas, então leva só uma parte: senão ele derrete parado sem chegar a lutar.
const PARCELA_DANO_ZONA_BOSS: float = 0.35

static func dano_continuo(alvo: Node, dano: int) -> void:
	if not alvo.has_method("take_damage"):
		return
	if not (alvo is Inimigo):
		dano = maxi(1, roundi(dano * PARCELA_DANO_ZONA_BOSS))
	alvo.take_damage(dano)


## Raio "quebrado" entre dois pontos (para choques elétricos)
static func zigue_zague(de: Vector2, ate: Vector2, desvio: float = 9.0, partes: int = 6) -> PackedVector2Array:
	var pts := PackedVector2Array([de])
	var normal: Vector2 = (ate - de).orthogonal().normalized()
	for i in range(1, partes):
		var f: float = float(i) / partes
		pts.append(de.lerp(ate, f) + normal * randf_range(-desvio, desvio))
	pts.append(ate)
	return pts
