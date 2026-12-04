extends Node
## Аудио: музыка с плавным переходом, пул SFX с живой рандомизацией,
## голос с приглушением музыки и корректным ожиданием окончания реплики.

signal voice_finished

const SFX_POOL := 8
const VOICE_DUCK := 0.32  # музыка тише во время речи

var music_player: AudioStreamPlayer
var voice_player: AudioStreamPlayer
var sfx_players: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0
var _ducked: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

	music_player = AudioStreamPlayer.new()
	music_player.bus = "Music"
	add_child(music_player)

	for i in range(SFX_POOL):
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		sfx_players.append(p)

	voice_player = AudioStreamPlayer.new()
	voice_player.bus = "Voice"
	add_child(voice_player)
	voice_player.finished.connect(_on_voice_finished)


func _on_voice_finished() -> void:
	_unduck()
	voice_finished.emit()


# ------------------------------------------------------------------ музыка

func play_music(path: String, fade: float = 1.2) -> void:
	if not ResourceLoader.exists(path):
		return
	var stream = load(path)
	if stream is AudioStreamWAV:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = int(stream.get_length() * stream.mix_rate)
	if music_player.stream == stream and music_player.playing:
		return
	if music_player.playing and fade > 0.0:
		var tw := create_tween()
		tw.tween_property(music_player, "volume_db", -40.0, fade * 0.5)
		await tw.finished
	music_player.stream = stream
	music_player.volume_db = 0.0
	music_player.play()


func stop_music(fade: float = 0.8) -> void:
	if not music_player.playing:
		return
	var tw := create_tween()
	tw.tween_property(music_player, "volume_db", -40.0, fade)
	await tw.finished
	music_player.stop()
	music_player.volume_db = 0.0


# ------------------------------------------------------------------ sfx

func play_sfx(path: String, pitch_variation: float = 0.06, volume_db: float = 0.0) -> void:
	if not ResourceLoader.exists(path):
		return
	var p := sfx_players[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % sfx_players.size()
	p.stream = load(path)
	p.pitch_scale = clampf(1.0 + randf_range(-pitch_variation, pitch_variation), 0.5, 2.0)
	p.volume_db = volume_db + randf_range(-0.8, 0.8)
	p.play()


func play_sfx_at(path: String, world_pos: Vector3, volume_db: float = 0.0) -> void:
	# Позиционный звук в мире — чтобы шаги и стуки шли из нужной комнаты.
	if not ResourceLoader.exists(path):
		return
	var node := AudioStreamPlayer3D.new()
	node.stream = load(path)
	node.bus = "SFX"
	node.position = world_pos
	node.volume_db = volume_db
	node.unit_size = 6.0
	node.max_distance = 30.0
	var scene := get_tree().current_scene
	if scene == null:
		return
	scene.add_child(node)
	node.play()
	node.finished.connect(node.queue_free)


# ------------------------------------------------------------------ голос

func play_voice(path: String) -> void:
	if path == "" or not ResourceLoader.exists(path):
		return
	voice_player.stop()
	voice_player.stream = load(path)
	voice_player.volume_db = 0.0
	voice_player.play()
	_duck()


func is_voice_playing() -> bool:
	return voice_player.playing


func stop_voice() -> void:
	if voice_player.playing:
		voice_player.stop()
	_unduck()


## Проигрывает реплику и ЖДЁТ её окончания (или таймаута).
## Именно это синхронизирует субтитры, анимацию рта и кнопки.
func speak(path: String, fallback_seconds: float = 1.0) -> void:
	var start := Time.get_ticks_msec()
	if path != "" and ResourceLoader.exists(path):
		play_voice(path)
		while voice_player.playing and Time.get_ticks_msec() - start < 25000:
			await get_tree().process_frame
		await get_tree().create_timer(0.15).timeout
	else:
		var wait_ms := int(maxf(fallback_seconds, 0.7) * 1000.0)
		while Time.get_ticks_msec() - start < wait_ms:
			await get_tree().process_frame


func _duck() -> void:
	if _ducked:
		return
	_ducked = true
	var idx := AudioServer.get_bus_index("Music")
	if idx != -1:
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(GameState.music_volume * VOICE_DUCK, 0.0001)))


func _unduck() -> void:
	if not _ducked:
		return
	_ducked = false
	var idx := AudioServer.get_bus_index("Music")
	if idx != -1:
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(GameState.music_volume, 0.0001)))
