extends Inimigo
class_name InimigoLata
## Lata: inimigo corpo a corpo.
## Herda tudo do Inimigo (perseguir, atacar, vida, pool, XP) e só acrescenta
## as animações de "levar dano" (hurt) e de "morrer" (death).

const DURACAO_HURT: float = 0.24

var _tempo_hurt: float = 0.0


func _physics_process(delta: float) -> void:
	super(delta)

	# O Inimigo base troca a animação sozinho (andar/parar) a cada quadro de física.
	# Enquanto a lata está "machucada", devolvemos a animação de dano no ponto certo.
	if _tempo_hurt > 0.0:
		_tempo_hurt -= delta
		if _tempo_hurt > 0.0 and not is_attacking and animation_player.has_animation("hurt"):
			if animation_player.current_animation != "hurt":
				animation_player.play("hurt")
				animation_player.seek(DURACAO_HURT - _tempo_hurt, true)


func take_damage(amount: int) -> void:
	var vida_antes: int = health
	super(amount)

	if state != State.DEAD and health < vida_antes and not is_attacking:
		if animation_player.has_animation("hurt"):
			_tempo_hurt = DURACAO_HURT
			animation_player.play("hurt")


func renascer(posicao_spawn: Vector2, alvo: Node2D) -> void:
	_tempo_hurt = 0.0
	super(posicao_spawn, alvo)


# Troca o sumiço padrão (fade + encolher) pela animação de morte desenhada
func _die() -> void:
	super()
	_tempo_hurt = 0.0

	if not animation_player.has_animation("death"):
		return

	if _tween_morte and _tween_morte.is_valid():
		_tween_morte.kill()

	animation_player.play("death")

	var tween := create_tween()
	_tween_morte = tween
	tween.tween_interval(0.9) # animação (0.6 s) + um tempinho no chão
	tween.tween_property(self, "modulate:a", 0.0, 0.4)
	tween.finished.connect(hide)
