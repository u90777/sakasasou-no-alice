extends CanvasLayer
## 釣りの遊び。押している間だけ糸の力がたまり、明るい所で離すと引き寄せられる。片手でできる。
## 失敗しても、餌も、ほかの物も減らない。遊んでいる間、野は止まる。

const PANEL := preload("res://scripts/ui/panel_ui.gd")
const COL := preload("res://scripts/systems/collection.gd")
const C := preload("res://scripts/systems/content.gd")
const SETTINGS := preload("res://scripts/systems/settings_store.gd")

enum {OFF, WAIT, PULL, DONE}

var state: int = OFF
var rounds: int = 3
var got: int = 0
var missed: int = 0
var power: float = 0.0
var holding: bool = false
var zone: Vector2 = Vector2(0.5, 0.8)     # 明るい所の、始まりと終わり
var fish: Dictionary = {}
var _fill: float = 1.4
var _t: float = 0.0
var _bite: float = 1.5
var _cb: Callable
var _spot: String = ""
var _was_paused: bool = false
var _c: Control
var _label: Label
var _stop: Button
var _flash: float = 0.0
var _flash_ok: bool = true
var _msg: String = ""


func _ready() -> void:
	layer = 42
	process_mode = Node.PROCESS_MODE_ALWAYS
	_c = Control.new()
	_c.set_anchors_preset(Control.PRESET_FULL_RECT)
	_c.draw.connect(_draw_it)
	add_child(_c)
	_label = PANEL.make_label("", 22)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_c.add_child(_label)
	_stop = PANEL.make_button("やめる", func() -> void: finish(false), 130, 50)
	_c.add_child(_stop)
	visible = false


func open(f: Dictionary, spot: String, cb: Callable) -> void:
	fish = f
	_cb = cb
	_spot = spot
	var r := String(f.get("rarity", "普通"))
	rounds = int(COL.num("fish/rounds/" + r, 3))
	_fill = COL.num("fish/fill_sec/" + r, 1.4)
	got = 0
	missed = 0
	power = 0.0
	holding = false
	state = WAIT
	_t = 0.0
	_bite = randf_range(0.9, 2.2)
	_msg = "%sに、糸を垂らしました" % spot
	_was_paused = get_tree().paused
	get_tree().paused = true
	visible = true
	SETTINGS.apply_font(_c)


func is_open() -> bool:
	return visible


func _new_zone() -> void:
	var w := COL.num("fish/zone/" + String(fish.get("rarity", "普通")), 0.28)
	var a := randf_range(0.28, 0.94 - w)
	zone = Vector2(a, a + w)
	power = 0.0
	holding = false


func _input(ev: InputEvent) -> void:
	if not visible:
		return
	var press := -1
	var pos := Vector2.ZERO
	if ev is InputEventScreenTouch:
		press = 1 if ev.pressed else 0
		pos = ev.position
	elif ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.device != InputEvent.DEVICE_ID_EMULATION:
		press = 1 if ev.pressed else 0
		pos = ev.position
	elif ev is InputEventMouseButton:
		get_viewport().set_input_as_handled()
		return
	elif ev is InputEventKey and ev.keycode in [KEY_SPACE, KEY_J] and not ev.echo:
		press = 1 if ev.pressed else 0
	if press < 0:
		return
	get_viewport().set_input_as_handled()
	if press == 1 and _stop.get_global_rect().has_point(pos):
		finish(false)
	elif press == 1:
		hold()
	else:
		release()


func hold() -> void:
	if state == PULL and _t > 0.15:
		holding = true
	elif state == DONE and _t > 0.4:
		finish(got >= rounds)


func release() -> void:
	if state != PULL or not holding:
		return
	holding = false
	_judge(power >= zone.x and power <= zone.y)


func _judge(ok: bool) -> void:
	_flash = 0.35
	_flash_ok = ok
	if ok:
		got += 1
		AudioManager.play_sfx("pickup", 0.03)
	else:
		missed += 1
		AudioManager.play_sfx("ui_tap", 0.03)
	_t = 0.0
	if got >= rounds:
		state = DONE
		_msg = "釣れました"
		AudioManager.play_sfx("quest_done", 0.0)
	elif missed > int(COL.num("fish/misses", 2)):
		state = DONE
		_msg = "逃げられました。餌は、そのままです"
	else:
		_msg = "引き寄せました。もう一度" if ok else ("少し早いようです" if power < zone.x else "押しすぎました")
		_new_zone()


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	_flash = maxf(0.0, _flash - delta)
	match state:
		WAIT:
			if _t >= _bite:
				state = PULL
				_t = 0.0
				_msg = "引いています。画面を押し続け、明るい所で離してください"
				AudioManager.play_sfx("bell_call", 0.02, -6.0)
				_new_zone()
		PULL:
			if holding:
				power += delta / _fill
				if power >= 1.0:
					power = 1.0
					holding = false
					_judge(false)
	var vp := _c.get_viewport_rect().size
	_label.position = Vector2(vp.x * 0.1, vp.y * 0.16)
	_label.size = Vector2(vp.x * 0.8, 40)
	_label.text = _msg
	_stop.position = Vector2(vp.x - 160, 26)
	_stop.text = "やめる" if state != DONE else "閉じる"
	_c.queue_redraw()


func finish(ok: bool) -> void:
	if not visible:
		return
	visible = false
	state = OFF
	get_tree().paused = _was_paused
	var cb := _cb
	_cb = Callable()
	if cb.is_valid():
		cb.call(ok and got >= rounds)


func _draw_it() -> void:
	var vp := _c.get_viewport_rect().size
	_c.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.08, 0.07, 0.11, 0.62))
	var mid := Vector2(vp.x * 0.5, vp.y * 0.46)
	# 水面の代わりの、丸い口
	_c.draw_set_transform(mid, 0.0, Vector2(1, 0.42))
	_c.draw_circle(Vector2.ZERO, 190.0, Color("#1d1a26"))
	_c.draw_circle(Vector2.ZERO, 178.0, Color("#3f6f8c"))
	for i in range(3):
		_c.draw_arc(Vector2.ZERO, fposmod(_t * 40.0 + float(i) * 60.0, 178.0), 0.0, TAU, 40, Color(1, 1, 1, 0.22), 4.0)
	_c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var sink := 0.0
	if state == PULL:
		sink = 22.0 + sin(_t * 16.0) * 5.0
	var fl := mid + Vector2(sin(_t * 1.6) * 8.0, -20.0 + sink)
	_c.draw_line(Vector2(vp.x * 0.5, -10), fl + Vector2(0, -40), Color("#fff6e0"), 2.5)
	var tx := C.tex("fishing_float")
	if tx != null:
		_c.draw_texture_rect(tx, Rect2(fl + Vector2(-34, -48), Vector2(68, 68)), false)
	if state == DONE and got >= rounds:
		var ft := C.tex(String(fish.get("id", "")))
		if ft != null:
			_c.draw_texture_rect(ft, Rect2(mid + Vector2(-90, -150), Vector2(180, 180)), false)
	# 糸の力
	var bar := Rect2(vp.x * 0.5 - 330, vp.y * 0.76, 660, 46)
	_c.draw_rect(bar.grow(6), Color("#1d1a26"))
	_c.draw_rect(bar, Color("#4a4058"))
	if state == PULL:
		var z := Rect2(bar.position.x + bar.size.x * zone.x, bar.position.y, bar.size.x * (zone.y - zone.x), bar.size.y)
		_c.draw_rect(z, Color("#ffe7a8"))
		_c.draw_rect(z, Color("#fffdf2"), false, 5.0)
		_c.draw_rect(Rect2(bar.position + Vector2(0, 14), Vector2(bar.size.x * power, 18)), Color("#c9545c"))
		var x := bar.position.x + bar.size.x * power
		_c.draw_line(Vector2(x, bar.position.y - 10), Vector2(x, bar.end.y + 10), Color("#fffdf2"), 5.0)
	if _flash > 0.0:
		_c.draw_rect(bar.grow(10), Color(Color("#8ff0b3") if _flash_ok else Color("#ffb3a8"), _flash * 2.0), false, 8.0)
	for i in range(rounds):
		var p := Vector2(vp.x * 0.5 + (float(i) - float(rounds - 1) * 0.5) * 46.0, vp.y * 0.71)
		_c.draw_circle(p, 13.0, Color("#ffe7a8") if i < got else Color("#4a4058"))
		_c.draw_arc(p, 13.0, 0.0, TAU, 20, Color("#fff6e0"), 3.0)
	var f := ThemeDB.fallback_font
	_c.draw_string(f, Vector2(bar.position.x, bar.end.y + 34), "引き寄せた数 %d/%d   外した数 %d(%d回まで)" % [got, rounds, missed, int(COL.num("fish/misses", 2))], HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 18, Color("#cfc7bb"))
