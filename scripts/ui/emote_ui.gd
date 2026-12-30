extends PanelContainer
## 身ぶりの輪と演奏。ゲームを止めずに出すので、敵が来たらすぐ戦える(戦うと閉じる)。

const C := preload("res://scripts/systems/content.gd")
const PANEL := preload("res://scripts/ui/panel_ui.gd")
const SETTINGS := preload("res://scripts/systems/settings_store.gd")
const NOTES := ["ド", "レ", "ミ", "ファ", "ソ", "ラ", "シ", "ド"]
const STEPS := [0, 2, 4, 5, 7, 9, 11, 12]
const REC_MAX := 30.0

var hub: Node2D
var main: Node
var instrument: int = 0
var recording: bool = false
var take: Array = []
var _rec_t: float = 0.0
var _box: VBoxContainer
var _mode: String = "gesture"
var _rec_btn: Button
var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0


func setup(p_hub: Node2D) -> void:
	hub = p_hub
	main = hub.main
	add_theme_stylebox_override("panel", PANEL.style(Color(0.11, 0.09, 0.15, 0.94), Color("#d9b77a"), 12))
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 8)
	add_child(_box)
	visible = false
	for i in range(8):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)


func open(mode: String = "gesture") -> void:
	_mode = mode
	visible = true
	_rebuild()


func close() -> void:
	if recording:
		stop_recording()
	visible = false


func _rebuild() -> void:
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	_box.add_child(top)
	top.add_child(PANEL.make_button("身ぶり", func() -> void: open("gesture"), 110, 44, true, Color("#ffd34d") if _mode == "gesture" else Color("#6d6478")))
	top.add_child(PANEL.make_button("演奏", func() -> void: open("play"), 110, 44, true, Color("#ffd34d") if _mode == "play" else Color("#6d6478")))
	top.add_child(PANEL.make_button("閉じる", func() -> void: hub.cancel_gesture(); close(), 110, 44))
	if _mode == "gesture":
		var g := GridContainer.new()
		g.columns = 4
		g.add_theme_constant_override("h_separation", 8)
		g.add_theme_constant_override("v_separation", 8)
		_box.add_child(g)
		for x in C.dict("emotes.json").get("gestures", []):
			var id := String(x["id"])
			g.add_child(PANEL.make_button(String(x["name"]), func() -> void: hub.do_gesture(id); close(), 142, 46))
	else:
		var ins := HBoxContainer.new()
		ins.add_theme_constant_override("separation", 8)
		_box.add_child(ins)
		var list: Array = C.dict("emotes.json").get("instruments", [])
		for i in range(list.size()):
			ins.add_child(PANEL.make_button(String(list[i]["name"]), func() -> void: instrument = i; _rebuild(), 142, 44, true, Color("#ffd34d") if i == instrument else Color("#6d6478")))
		var keys := HBoxContainer.new()
		keys.add_theme_constant_override("separation", 6)
		_box.add_child(keys)
		for i in range(8):
			var b := PANEL.make_button(NOTES[i], func() -> void: pass, 70, 78, true, Color("#9cc3d8"))
			b.button_down.connect(func() -> void: play_note(i))
			keys.add_child(b)
		var recs := HBoxContainer.new()
		recs.add_theme_constant_override("separation", 8)
		_box.add_child(recs)
		_rec_btn = PANEL.make_button("録音する(30秒まで)", _toggle_rec, 220, 44, true, Color("#e4848a"))
		recs.add_child(_rec_btn)
		var n: int = hub.ws.d["recordings"].size()
		recs.add_child(PANEL.make_button("録音を聞く", func() -> void: hub.play_recording(hub.ws.d["recordings"].size() - 1), 150, 44, n > 0))
	SETTINGS.apply_font(_box)
	reset_size()
	var vp: Vector2 = get_parent().size
	position = Vector2((vp.x - get_combined_minimum_size().x) * 0.5, 122)


func play_note(i: int, ins: int = -1, record: bool = true) -> void:
	var k := instrument if ins < 0 else ins
	var p := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	p.stream = AudioManager._get_stream("inst_%02d" % (k + 1))
	p.pitch_scale = pow(2.0, float(STEPS[i]) / 12.0)
	p.volume_db = linear_to_db(maxf(0.0001, float(SETTINGS.fetch("sfx"))))
	p.play()
	if record:
		if recording:
			take.append([snappedf(_rec_t, 0.01), k, i])
		hub.on_note()


func _toggle_rec() -> void:
	if recording:
		stop_recording()
		_rebuild()
	else:
		recording = true
		take = []
		_rec_t = 0.0
		_rec_btn.text = "録音を止める"


func stop_recording() -> void:
	recording = false
	if take.size() > 0:
		var rs: Array = hub.ws.d["recordings"]
		rs.append({"notes": take.duplicate(true), "sec": snappedf(_rec_t, 0.1)})
		while rs.size() > 5:
			rs.pop_front()
		main.hud.show_toast("録音しました。この端末の中だけに残ります", Color("#c7f5d9"), 2.6)
	take = []


func _process(delta: float) -> void:
	if recording:
		_rec_t += delta
		if _rec_btn != null and is_instance_valid(_rec_btn):
			_rec_btn.text = "録音を止める(%d秒)" % int(_rec_t)
		if _rec_t >= REC_MAX:
			stop_recording()
			if visible:
				_rebuild()
