extends Node
## BGM（ステレオOGGクロスフェード）・効果音・環境音・遠くの電話の音を管理する共通サウンドマネージャ。
## 同じ効果音の同時再生は最大4つまでに制限し、3系統（音楽・効果音・電話）の音量を個別に調整できる。

const MAX_SAME_SOUND := 4
const SFX_POOL_SIZE := 16
const BGM_CROSSFADE_SEC := 0.85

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
var _bgm_players: Array[AudioStreamPlayer] = []
var _bgm_active_idx: int = 0
var _bgm_fade_weights: Array[float] = [1.0, 0.0]
var _bgm_tween: Tween = null
var _current_bgm: String = ""
var _current_ambient: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# 旧版APKからのOTAホット差し替え時に既存の旧プレイヤーを重複させない
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_stream_cache.clear()
	_sfx_players.clear()
	_sfx_sound_id.clear()
	_bgm_players.clear()
	_bgm_active_idx = 0
	_bgm_fade_weights = [1.0, 0.0]
	_current_bgm = ""
	_current_ambient = ""

	for i in range(SFX_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "SfxPlayer_%d" % i
		add_child(p)
		_sfx_players.append(p)
		_sfx_sound_id.append("")

	for i in range(2):
		var b := AudioStreamPlayer.new()
		b.name = "BgmPlayer_%d" % i
		add_child(b)
		_bgm_players.append(b)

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
	var stream := _get_stream(sound_name, false)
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


func play_bgm(track_name: String, fade_sec: float = BGM_CROSSFADE_SEC) -> void:
	if track_name == "":
		stop_bgm()
		return
	if _current_bgm == track_name and _bgm_players[_bgm_active_idx].playing:
		return
	var stream := _get_music_stream(track_name)
	if stream == null:
		return
	_current_bgm = track_name

	var prev_idx: int = _bgm_active_idx
	var next_idx: int = 1 - prev_idx
	_bgm_active_idx = next_idx

	var next_player := _bgm_players[next_idx]
	var prev_player := _bgm_players[prev_idx]
	next_player.stream = stream
	_bgm_fade_weights[next_idx] = 0.0 if (prev_player.playing and fade_sec > 0.05) else 1.0
	if not prev_player.playing:
		_bgm_fade_weights[prev_idx] = 0.0
	_apply_volumes()
	if music_volume > 0.001:
		next_player.play()

	if _bgm_tween != null and _bgm_tween.is_valid():
		_bgm_tween.kill()
	if prev_player.playing and fade_sec > 0.05:
		_bgm_tween = create_tween()
		_bgm_tween.set_parallel(true)
		_bgm_tween.tween_method(func(w: float) -> void:
			_bgm_fade_weights[next_idx] = w
			_apply_volumes()
		, 0.0, 1.0, fade_sec)
		_bgm_tween.tween_method(func(w: float) -> void:
			_bgm_fade_weights[prev_idx] = w
			_apply_volumes()
		, _bgm_fade_weights[prev_idx], 0.0, fade_sec)
		_bgm_tween.chain().tween_callback(func() -> void:
			if _bgm_active_idx != prev_idx:
				prev_player.stop()
		)
	else:
		prev_player.stop()
		_bgm_fade_weights[prev_idx] = 0.0
		_bgm_fade_weights[next_idx] = 1.0
		_apply_volumes()


func stop_bgm() -> void:
	_current_bgm = ""
	if _bgm_tween != null and _bgm_tween.is_valid():
		_bgm_tween.kill()
	for i in range(_bgm_players.size()):
		_bgm_players[i].stop()
		_bgm_fade_weights[i] = 0.0


func play_field_music(field_id: String) -> void:
	var track := "bgm_parlor"
	if field_id == "seabed" or field_id == "dry_seabed":
		track = "bgm_seabed"
	elif GameData.field_defs.has(field_id):
		var def: Dictionary = GameData.field_defs[field_id]
		if def.has("bgm"):
			track = String(def["bgm"])
	play_bgm(track)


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
	for i in range(_bgm_players.size()):
		var b := _bgm_players[i]
		var eff: float = music_volume * _bgm_fade_weights[i]
		if eff <= 0.001:
			b.volume_db = -80.0
		else:
			b.volume_db = linear_to_db(eff) - 3.5
			if i == _bgm_active_idx and _current_bgm != "" and not b.playing and b.stream != null:
				b.play()

	if _ambient_player:
		# BGMの下で空気感だけをそっと支える控えめな音量にする
		if music_volume <= 0.001:
			_ambient_player.volume_db = -80.0
		else:
			var amb_offset: float = -18.0 if _current_bgm != "" else -8.0
			_ambient_player.volume_db = linear_to_db(music_volume) + amb_offset
			if _current_ambient != "" and not _ambient_player.playing and _ambient_player.stream != null:
				_ambient_player.play()

	if _phone_player:
		# 戦いの合図より大きくせず、遠くにこもって聞こえる音量に抑える
		if phone_volume <= 0.001:
			_phone_player.volume_db = -80.0
		else:
			_phone_player.volume_db = linear_to_db(phone_volume) - 16.0


func _get_music_stream(track_name: String) -> AudioStream:
	var key := "bgm_%s" % track_name
	if _stream_cache.has(key):
		return _stream_cache[key]
	var path := track_name
	if not path.begins_with("res://") and not path.begins_with("user://"):
		if not path.ends_with(".ogg"):
			path = "res://assets/music/%s.ogg" % track_name
		else:
			path = "res://assets/music/%s" % track_name
	var resolved := GameData.resolve_asset_path(path)
	var stream: AudioStream = null
	if resolved.begins_with("user://") and FileAccess.file_exists(resolved):
		stream = AudioStreamOggVorbis.load_from_file(resolved)
	elif ResourceLoader.exists(path):
		var loaded: Variant = load(path)
		if loaded is AudioStream:
			stream = loaded.duplicate()
	if stream is AudioStreamOggVorbis:
		stream.loop = true
	if stream != null:
		_stream_cache[key] = stream
	return stream


func _get_stream(sound_name: String, loop: bool = false) -> AudioStream:
	var key := "%s_%s" % [sound_name, str(loop)]
	if _stream_cache.has(key):
		return _stream_cache[key]
	var path := sound_name
	if not path.begins_with("res://") and not path.begins_with("user://"):
		if not path.ends_with(".wav") and not path.ends_with(".ogg"):
			path = "res://assets/sounds/%s.wav" % sound_name
		else:
			path = "res://assets/sounds/%s" % sound_name
	var resolved := GameData.resolve_asset_path(path)
	var stream: AudioStream = null
	if resolved.begins_with("user://") and FileAccess.file_exists(resolved):
		if resolved.ends_with(".ogg"):
			stream = AudioStreamOggVorbis.load_from_file(resolved)
		else:
			stream = AudioStreamWAV.load_from_file(resolved)
	elif ResourceLoader.exists(path):
		var loaded: Variant = load(path)
		if loaded is AudioStream:
			stream = loaded.duplicate()
	if stream is AudioStreamWAV and loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	elif stream is AudioStreamOggVorbis and loop:
		stream.loop = true
	if stream != null:
		_stream_cache[key] = stream
	return stream
