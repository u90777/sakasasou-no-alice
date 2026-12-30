extends Node
## 効果音・環境音・遠くの電話の音を管理する共通サウンドマネージャ。
## 同じ音の同時再生は最大4つまでに制限し、3系統の音量を個別に調整できる。

const MAX_SAME_SOUND := 4
const SFX_POOL_SIZE := 16

var music_volume: float = 0.65:
	set(v):
		music_volume = clampf(v, 0.0, 1.0)
		_apply_volumes()

var sfx_volume: float = 0.85:
	set(v):
		sfx_volume = clampf(v, 0.0, 1.0)
		_apply_volumes()

var phone_volume: float = 0.35:
	set(v):
		phone_volume = clampf(v, 0.0, 1.0)
		_apply_volumes()

var _stream_cache: Dictionary = {}
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_sound_id: Array[String] = []
var _ambient_player: AudioStreamPlayer
var _phone_player: AudioStreamPlayer
var _current_ambient: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in range(SFX_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "SfxPlayer_%d" % i
		add_child(p)
		_sfx_players.append(p)
		_sfx_sound_id.append("")

	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.name = "AmbientPlayer"
	add_child(_ambient_player)

	_phone_player = AudioStreamPlayer.new()
	_phone_player.name = "PhonePlayer"
	add_child(_phone_player)

	_apply_volumes()


func play_sfx(sound_name: String, pitch_jitter: float = 0.05, volume_offset_db: float = 0.0) -> void:
	if sfx_volume <= 0.001:
		return
	var stream := _get_stream(sound_name)
	if stream == null:
		return

	# 同じ音の同時再生数を4つまでに制限
	var playing_same := 0
	for i in range(_sfx_players.size()):
		if _sfx_players[i].playing and _sfx_sound_id[i] == sound_name:
			playing_same += 1
	if playing_same >= MAX_SAME_SOUND:
		return

	var chosen_idx := -1
	for i in range(_sfx_players.size()):
		if not _sfx_players[i].playing:
			chosen_idx = i
			break
	if chosen_idx == -1:
		chosen_idx = 0

	var p := _sfx_players[chosen_idx]
	_sfx_sound_id[chosen_idx] = sound_name
	p.stream = stream
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.volume_db = linear_to_db(maxf(sfx_volume, 0.001)) + volume_offset_db
	p.play()


func play_ambient(sound_name: String) -> void:
	if _current_ambient == sound_name and _ambient_player.playing:
		return
	_current_ambient = sound_name
	var stream := _get_stream(sound_name, true)
	if stream == null:
		_ambient_player.stop()
		return
	_ambient_player.stream = stream
	_apply_volumes()
	if music_volume > 0.001:
		_ambient_player.play()


func stop_ambient() -> void:
	_current_ambient = ""
	_ambient_player.stop()


func start_story_phone() -> void:
	var stream := _get_stream("story_ring_loop", true)
	if stream == null:
		return
	if _phone_player.stream != stream:
		_phone_player.stream = stream
	_apply_volumes()
	if phone_volume > 0.001 and not _phone_player.playing:
		_phone_player.play()


func stop_story_phone() -> void:
	_phone_player.stop()


func _apply_volumes() -> void:
	if _ambient_player:
		if music_volume <= 0.001:
			_ambient_player.volume_db = -80.0
		else:
			_ambient_player.volume_db = linear_to_db(music_volume) - 8.0
			if _current_ambient != "" and not _ambient_player.playing and _ambient_player.stream != null:
				_ambient_player.play()
	if _phone_player:
		# 戦いの合図より大きくせず、遠くにこもって聞こえる音量に抑える
		if phone_volume <= 0.001:
			_phone_player.volume_db = -80.0
		else:
			_phone_player.volume_db = linear_to_db(phone_volume) - 16.0


func _get_stream(sound_name: String, loop: bool = false) -> AudioStream:
	var key := "%s_%s" % [sound_name, str(loop)]
	if _stream_cache.has(key):
		return _stream_cache[key]
	var path := sound_name
	if not path.begins_with("res://") and not path.begins_with("user://"):
		if not path.ends_with(".wav"):
			path = "res://assets/sounds/%s.wav" % sound_name
		else:
			path = "res://assets/sounds/%s" % sound_name
	var resolved := GameData.resolve_asset_path(path)
	var stream: AudioStream = null
	if resolved.begins_with("user://") and FileAccess.file_exists(resolved):
		stream = AudioStreamWAV.load_from_file(resolved)
	elif ResourceLoader.exists(path):
		var loaded := load(path)
		if loaded is AudioStream:
			stream = loaded.duplicate()
	if stream is AudioStreamWAV and loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	if stream != null:
		_stream_cache[key] = stream
	return stream
