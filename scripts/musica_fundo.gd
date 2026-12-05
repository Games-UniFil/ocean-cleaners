extends AudioStreamPlayer
## Música de fundo (autoload). O MP3 importado não repete por padrão,
## então a música tocava uma vez e parava. Aqui garantimos o loop.
##
## Também troca para a música do boss (com fade cruzado) e volta para a música
## normal depois:
##   MusicaFundo.silenciar(1.0)     # suspense: a música do mapa some
##   MusicaFundo.tocar_boss(1)      # fase 1 (gosma) / 2 (fábrica): troca suave
##   MusicaFundo.parar_boss(1.5)    # boss derrotado
##   MusicaFundo.voltar_normal()    # de volta ao mapa

const MUSICA_BOSS: Array[String] = [
	"res://assets/audio/musica/boss_fase1.wav",
	"res://assets/audio/musica/boss_fase2.wav",
]
const VOLUME_BOSS_DB: float = -3.0
const MUDO_DB: float = -50.0

var _volume_normal: float = 0.0
var _extras: Array[AudioStreamPlayer] = [] # dois tocadores, para um entrar enquanto o outro sai
var _atual: AudioStreamPlayer = null
var _fase_boss: int = 0
var _tw_normal: Tween = null


func _ready() -> void:
	_volume_normal = volume_db
	_ativar_loop(stream)
	# Plano B: se o loop do arquivo falhar, recomeça quando terminar
	finished.connect(play)
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.volume_db = MUDO_DB
		add_child(p)
		_extras.append(p)


# Recomeça a música do começo (usado ao iniciar ou reiniciar a partida).
# Só despausar faria ela continuar de onde parou.
func reiniciar() -> void:
	_parar_extras(0.0)
	_matar_tw_normal()
	volume_db = _volume_normal
	stream_paused = false
	stop()
	play(0.0)


## A música do mapa some aos poucos (entrando no portal do boss)
func silenciar(fade: float = 1.0) -> void:
	_fade_normal(MUDO_DB, fade, true)


## Toca a música do boss da fase pedida. Se já estiver numa fase, troca com fade cruzado.
func tocar_boss(fase: int, fade: float = 1.2) -> void:
	fase = clampi(fase, 1, MUSICA_BOSS.size())
	if fase == _fase_boss and _atual != null and _atual.playing:
		return
	_fase_boss = fase
	_fade_normal(MUDO_DB, fade, true)

	var novo: AudioStreamPlayer = _extras[0] if _atual != _extras[0] else _extras[1]
	var velho: AudioStreamPlayer = _atual
	var musica := load(MUSICA_BOSS[fase - 1]) as AudioStream
	_ativar_loop(musica)
	novo.stream = musica
	novo.volume_db = MUDO_DB
	novo.play()
	_atual = novo
	var tw := create_tween()
	tw.tween_property(novo, "volume_db", VOLUME_BOSS_DB, fade).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if velho != null and velho.playing:
		_sumir(velho, fade)


## A música do boss acaba (vitória): a do mapa continua calada até voltar_normal()
func parar_boss(fade: float = 1.5) -> void:
	_parar_extras(fade)


## Volta para a música do mapa (sai da arena)
func voltar_normal(fade: float = 2.0) -> void:
	_parar_extras(fade)
	stream_paused = false
	if not playing:
		play()
	_fade_normal(_volume_normal, fade, false)


func _parar_extras(fade: float) -> void:
	_fase_boss = 0
	_atual = null
	for p in _extras:
		if p.playing:
			if fade <= 0.0:
				p.stop()
			else:
				_sumir(p, fade)


func _sumir(p: AudioStreamPlayer, fade: float) -> void:
	var tw := create_tween()
	tw.tween_property(p, "volume_db", MUDO_DB, fade).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		if p != _atual:
			p.stop()
	)


func _fade_normal(alvo: float, fade: float, pausar_no_fim: bool) -> void:
	_matar_tw_normal()
	_tw_normal = create_tween()
	_tw_normal.tween_property(self, "volume_db", alvo, maxf(fade, 0.01)).set_trans(Tween.TRANS_SINE)
	if pausar_no_fim:
		_tw_normal.tween_callback(func() -> void: stream_paused = true)


func _matar_tw_normal() -> void:
	if _tw_normal and _tw_normal.is_valid():
		_tw_normal.kill()


func _ativar_loop(s: AudioStream) -> void:
	if s is AudioStreamMP3:
		s.loop = true
	elif s is AudioStreamOggVorbis:
		s.loop = true
	elif s is AudioStreamWAV:
		var w := s as AudioStreamWAV
		if w.loop_mode == AudioStreamWAV.LOOP_DISABLED:
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD
			w.loop_begin = 0
			w.loop_end = int(w.get_length() * w.mix_rate)
