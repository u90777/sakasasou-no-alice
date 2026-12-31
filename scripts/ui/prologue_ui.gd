extends CanvasLayer
## 始まりの場面。ここがどこで、アリスがだれで、逆さ葬が何なのかを、絵と短い文で見せる。押すと次へ。いつでも飛ばせる。

signal finished

const C := preload("res://scripts/systems/content.gd")
const PANEL := preload("res://scripts/ui/panel_ui.gd")
const SETTINGS := preload("res://scripts/systems/settings_store.gd")
const LOOK := preload("res://scripts/player/hero_look.gd")
const FLOWER := preload("res://scripts/effects/flower.gd")
const GAP_MS := 200

var _root: Control
var _pic: Control
var _text: Label
var _dots: Label
var _next_btn: Button
var _skip_btn: Button
var _i: int = 0
var _t: float = 0.0
var _at: int = -10000
var _done: Callable
var _look: Dictionary = {}
var _was_paused: bool = false


func _ready() -> void:
	layer = 39
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	_pic = Control.new()
	_pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pic.draw.connect(_draw_pic)
	_root.add_child(_pic)
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel", PANEL.SOFT.box("panel", 20))
	card.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	card.offset_left = 90
	card.offset_right = -90
	card.offset_top = -232
	card.offset_bottom = -22
	_root.add_child(card)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)
	_text = PANEL.make_label("", 24)
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_text)
	var foot := HBoxContainer.new()
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_theme_constant_override("separation", 12)
	v.add_child(foot)
	_dots = PANEL.make_label("", 16, Color("#a9a1b3"))
	_dots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dots.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(_dots)
	_skip_btn = PANEL.make_button("飛ばす", skip, 130, 52)
	foot.add_child(_skip_btn)
	_next_btn = PANEL.make_button("次へ ▶", advance, 190, 52, true, Color("#ffd34d"))
	foot.add_child(_next_btn)


func slides() -> Array:
	return C.dict("alice.json").get("prologue", [])


func open(look: Dictionary, done: Callable = Callable()) -> void:
	if slides().is_empty():
		if done.is_valid():
			done.call()
		return
	_look = look
	_done = done
	_i = 0
	_was_paused = get_tree().paused
	get_tree().paused = true
	visible = true
	_show()


func is_open() -> bool:
	return visible


func _show() -> void:
	_t = 0.0
	_at = Time.get_ticks_msec()
	_text.text = String(slides()[_i]["text"])
	_dots.text = "%d / %d" % [_i + 1, slides().size()]
	_next_btn.text = "始める ▶" if _i == slides().size() - 1 else "次へ ▶"
	SETTINGS.apply_font(_root)


func advance() -> void:
	if not visible or Time.get_ticks_msec() - _at < GAP_MS:
		return
	_i += 1
	if _i >= slides().size():
		skip()
	else:
		_show()


func skip() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = _was_paused
	var d := _done
	_done = Callable()
	finished.emit()
	if d.is_valid():
		d.call()


## 指の操作は、直接受け取る(会話の画面と同じ)
func _input(ev: InputEvent) -> void:
	if not visible:
		return
	var p := Vector2.INF
	if ev is InputEventScreenTouch and ev.pressed:
		p = ev.position
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and ev.device != InputEvent.DEVICE_ID_EMULATION:
		p = ev.position
	elif not (ev is InputEventMouseButton and ev.pressed):
		return
	get_viewport().set_input_as_handled()
	if p != Vector2.INF:
		if _skip_btn.get_global_rect().grow(8.0).has_point(p):
			skip()
		else:
			advance()


func _process(delta: float) -> void:
	if visible:
		_t += delta
		_pic.queue_redraw()


func _tex(id: String, at: Vector2, sz: float, rot: float = 0.0, a: float = 1.0, col: Color = Color.WHITE) -> void:
	var tx := C.tex(id)
	if tx == null:
		return
	_pic.draw_set_transform(at, rot, Vector2.ONE)
	_pic.draw_texture_rect(tx, Rect2(-sz * 0.5, -sz * 0.5, sz, sz), false, Color(col, a))
	_pic.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _hero(at: Vector2, k: float) -> void:
	PANEL.SOFT.blob(_pic, at + Vector2(0, -110.0 * k), 250.0 * k, Color(1.0, 0.86, 0.55, 0.42))
	LOOK.draw(_pic, at + Vector2(0, -17), _look, "idle", false, k)
	_pic.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_pic() -> void:
	var z := _pic.size
	var fl := 96.0        # 上の階の床
	var cx := z.x * 0.5
	var gy := z.y - 244.0  # 絵の下のふち
	var e := smoothstep(0.0, 0.9, _t)
	var back := C.tex_path("res://assets/title/prologue_back.png")
	if back != null:
		_pic.draw_texture_rect_region(back, Rect2(0, 0, z.x, 100), Rect2(0, 0, 1280, 100))
		_pic.draw_texture_rect_region(back, Rect2(0, 100, z.x, z.y - 100.0), Rect2(0, 100, 1280, 620))
	else:
		_pic.draw_rect(Rect2(Vector2.ZERO, z), Color("#141a33"))
	_tex("prologue_shoes", Vector2(z.x * 0.2, fl - 30.0), 66)
	match String(slides()[_i]["scene"]):
		"house":
			var things := ["clock", "book_pile", "blanket_chair", "en_iron_01", "boiled_egg", "alarm_clock", "en_ceiling_05", "camera"]
			for i in range(things.size()):
				var x := z.x * (0.08 + 0.12 * float(i))
				_tex(things[i], Vector2(x, gy - 50.0 - float((i * 53) % 90) + sin(_t * 1.2 + float(i)) * 5.0), 116, 0.12 * float((i % 3) - 1), e, Color(0.62, 0.66, 0.85))
		"foes":
			for i in range(5):
				var hop := absf(sin(_t * 5.0 + float(i) * 1.3)) * 26.0
				_tex(_foe(i), Vector2(z.x * (0.14 + 0.18 * float(i)), gy - 60.0 - hop), 150, sin(_t * 5.0 + float(i)) * 0.14, e)
		"alice":
			var y := lerpf(fl - 60.0, gy, 1.0 - pow(1.0 - clampf(_t / 1.1, 0.0, 1.0), 3.0))
			_pic.draw_colored_polygon(PackedVector2Array([Vector2(cx - 60, fl + 4), Vector2(cx + 60, fl + 4), Vector2(cx + 130, gy + 10), Vector2(cx - 130, gy + 10)]), Color(1.0, 0.9, 0.62, 0.10))
			_pic.draw_rect(Rect2(cx - 62, fl - 7, 124, 16), Color("#1a1f3e"))
			_hero(Vector2(cx, y), 1.0)
		"send", "flower":
			var loop := fmod(_t, 2.6) / 2.6
			var show_send := String(slides()[_i]["scene"]) == "send"
			if not show_send:
				for i in range(15):
					var o := clampf(_t * 2.2 - float((i * 7) % 15) * 0.2, 0.0, 1.0)
					if o > 0.0:
						FLOWER.draw(_pic, Vector2(z.x * (float(i) + 0.5) / 15.0, fl + 4), 1.5 + 0.35 * float((i * 5) % 3), o, o)
				loop = 0.0
			_hero(Vector2(cx - 210.0 if show_send else cx, gy), 0.85)
			if show_send:
				for i in range(2):
					var u := fmod(loop + 0.5 * float(i), 1.0)
					var p := Vector2(cx + 60.0 + 180.0 * float(i), lerpf(gy - 60.0, fl - 60.0, smoothstep(0.3, 1.0, u)))
					_tex(_foe(i), p, 140, PI * smoothstep(0.1, 0.45, u), 1.0 - smoothstep(0.85, 1.0, u))
				if back != null:
					var part := Rect2((cx - 30.0) * 1280.0 / z.x, 0, 400.0 * 1280.0 / z.x, 100)
					_pic.draw_texture_rect_region(back, Rect2(cx - 30.0, 0, 400, 100), part, Color(1, 1, 1, 0.75))
		"phone":
			var ring := sin(_t * 34.0) * 0.07 * (1.0 if fmod(_t, 1.8) < 0.9 else 0.0)
			PANEL.SOFT.blob(_pic, Vector2(z.x * 0.76, gy - 80), 230.0, Color(1.0, 0.86, 0.55, 0.36))
			_tex("kitchen_phone", Vector2(z.x * 0.76, gy - 80), 190, ring)
			_hero(Vector2(z.x * 0.27, gy), 0.7)


func _foe(i: int) -> String:
	return ["bathtub", "umbrella", "phone_horse_run1", "falling_chair", "clothespin_crab"][i]
