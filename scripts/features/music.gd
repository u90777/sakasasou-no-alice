extends RefCounted
## 曲の切り替え。強い敵(主、珍しい敵、裁判、背比べ)の曲 → 街の曲 → エリアの曲、の順で選ぶ。
## 鳴らすのは AudioManager の前からある関数だけ(古いAPKでも動くように)。

const NEAR := 1000.0        # 強い敵が、この近さにいる間は、強い敵の曲
const FADE := 0.9          # 曲が入れ替わる長さ(秒)
const LINGER := 3.0         # いなくなってから、元の曲へ戻るまで

var hub: Node2D
var now: String = "-"
var _t: float = 0.0
var _hot: float = 0.0
var _mix: float = 0.0


func _init(p_hub: Node2D) -> void:
	hub = p_hub


func strong_near() -> bool:
	if hub.court.running or hub.again.arena.running:
		return true
	var at: Vector2 = hub.main.player.global_position
	for e in hub.main.spawner.get_active_enemies():
		if e.is_big() and at.distance_to(e.global_position) < NEAR:
			return true
	return false


func want() -> String:
	if hub.fin.kitchen.active() or hub.events.quiet_left > 0.0 or hub.playing_record() or hub.is_performing():
		return ""
	if _hot > 0.0:
		return "bgm_strong"
	if hub.in_town:
		return "" if String(hub.ws.d["tune"]) != "" else "bgm_town"
	return "field:" + String(hub.field_id)


func tick(delta: float) -> void:
	_hot = maxf(0.0, _hot - delta)
	if _mix > 0.0:
		_mix = maxf(0.0, _mix - delta)
		_blend()
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.25
	if strong_near() and not hub.main.player.is_dead:
		_hot = LINGER
	var w := want()
	if w == now:
		return
	now = w
	if w == "":
		AudioManager.stop_bgm()
	elif w.begins_with("field:"):
		AudioManager.play_field_music(w.trim_prefix("field:"))
	else:
		AudioManager.play_bgm(w)
	_take_over()


## 曲の入れ替えを、ここで受け持つ。AudioManager の入れ替えは毎コマ音量を元に戻し、電話の近さと穴の静けさを消してしまうため
func _take_over() -> void:
	var tw: Variant = AudioManager.get("_bgm_tween")
	if tw is Tween and tw.is_valid():
		tw.kill()
	_mix = FADE
	_blend()


func _blend() -> void:
	var on: int = AudioManager._bgm_active_idx
	var k: float = 1.0 - _mix / FADE
	if AudioManager._current_bgm != "":
		AudioManager._bgm_fade_weights[on] = maxf(float(AudioManager._bgm_fade_weights[on]), k)
		AudioManager._bgm_fade_weights[1 - on] = minf(float(AudioManager._bgm_fade_weights[1 - on]), 1.0 - k)
		if _mix <= 0.0:
			AudioManager._bgm_players[1 - on].stop()
	hub._apply_phone()
