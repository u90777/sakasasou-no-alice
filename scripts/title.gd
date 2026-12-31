extends Control
## 題名画面。assets/title/ の背景とロゴ、ステレオBGMワルツ、舞う光の粒、および balance.json の app.title を使用する。

const SOFT := preload("res://scripts/systems/soft.gd")
const ART := preload("res://scripts/systems/art_pack.gd")
const SAVE := preload("res://scripts/systems/save_system.gd")
const SETTINGS := preload("res://scripts/systems/settings_store.gd")
const PANEL := preload("res://scripts/ui/panel_ui.gd")
const SETTINGS_PAGE := preload("res://scripts/ui/settings_page.gd")

var _panel: CanvasLayer
var _menu: VBoxContainer
var _mote_layer: Control
var _motes: Array[Dictionary] = []
var _time: float = 0.0


func _ready() -> void:
	_ensure_autoloads_upgraded()
	await _spread_art()
	SETTINGS.load_all()
	SETTINGS.apply_weight()
	_build_ui()
	_panel = PANEL.new()
	_panel.pause_game = false
	add_child(_panel)
	_panel.closed.connect(_fill_menu)
	AudioManager.play_bgm("bgm_title")
	AudioManager.play_ambient("ambient_parlor_loop")


func _ensure_autoloads_upgraded() -> void:
	# 旧版APK（例: v0.1.6）からOTA更新で遷移した際、起動済みオートロードを最新スクリプトへ差し替える
	if not GameData.has_method("get_loot_setting") or not ("combat_feel" in GameData):
		var gd_sc: Variant = ResourceLoader.load("res://scripts/autoload/game_data.gd", "", ResourceLoader.CACHE_MODE_IGNORE)
		if gd_sc is Script:
			GameData.set_script(gd_sc)
			GameData.reload_all()
	if not AudioManager.has_method("play_bgm"):
		var am_sc: Variant = ResourceLoader.load("res://scripts/autoload/audio_manager.gd", "", ResourceLoader.CACHE_MODE_IGNORE)
		if am_sc is Script:
			AudioManager.set_script(am_sc)
			AudioManager._ready()


## 自動更新で届いた絵のまとめを広げる(更新の直後だけ。数秒)
func _spread_art() -> void:
	if ART.waiting().is_empty():
		return
	var l := Label.new()
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 22)
	l.text = "新しい絵に入れ替えております…"
	add_child(l)
	await get_tree().process_frame
	await ART.unpack(get_tree(), func(k: float) -> void: l.text = "新しい絵に入れ替えております… %d%%" % int(k * 100.0))
	l.queue_free()


func _process(delta: float) -> void:
	_time += delta
	for m in _motes:
		m["nx"] = fposmod(float(m["nx"]) + float(m["vx"]) * delta, 1.0)
		m["ny"] = fposmod(float(m["ny"]) + float(m["vy"]) * delta, 1.0)
	if _mote_layer != null:
		_mote_layer.queue_redraw()


func _build_ui() -> void:
	var bg := TextureRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var bg_tex := GameData.load_texture("res://assets/title/title_background.png")
	if bg_tex != null:
		bg.texture = bg_tex
	add_child(bg)

	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.07, 0.05, 0.12, 0.26)
	add_child(shade)

	_mote_layer = Control.new()
	_mote_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mote_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mote_layer.draw.connect(_draw_motes)
	add_child(_mote_layer)

	var rng := RandomNumberGenerator.new()
	rng.seed = 90777
	for _i in range(32):
		_motes.append({
			"nx": rng.randf(),
			"ny": rng.randf(),
			"vx": rng.randf_range(-0.012, 0.015),
			"vy": rng.randf_range(-0.025, -0.008),
			"r": rng.randf_range(1.8, 4.4),
			"phase": rng.randf() * TAU,
		})

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 18)
	center.add_child(vbox)

	var logo_tex := GameData.load_texture("res://assets/title/logo_light.png")
	if logo_tex != null:
		var logo := TextureRect.new()
		logo.texture = logo_tex
		logo.custom_minimum_size = Vector2(420, 230)
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		vbox.add_child(logo)
	else:
		var title_lbl := Label.new()
		title_lbl.text = GameData.app_title
		title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title_lbl.add_theme_font_size_override("font_size", 46)
		vbox.add_child(title_lbl)

	var sub := Label.new()
	sub.text = String(preload("res://scripts/systems/content.gd").dict("alice.json").get("tagline", ""))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 17)
	sub.add_theme_color_override("font_color", Color("#f4f1ea"))
	sub.add_theme_color_override("font_outline_color", Color("#1d1a26"))
	sub.add_theme_constant_override("outline_size", 4)
	vbox.add_child(sub)

	_menu = VBoxContainer.new()
	_menu.add_theme_constant_override("separation", 10)
	_menu.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(_menu)
	_fill_menu()

	var ver := Label.new()
	var ver_str := OtaUpdater.applied_version if OtaUpdater.applied_version != "" else String(ProjectSettings.get_setting("application/config/version", "0.2.0"))
	ver.text = "%s  /  版: %s" % [GameData.app_title, ver_str]
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ver.add_theme_font_size_override("font_size", 13)
	ver.add_theme_color_override("font_color", Color("#d9d0bd", 0.9))
	vbox.add_child(ver)


func _fill_menu() -> void:
	for c in _menu.get_children():
		_menu.remove_child(c)
		c.queue_free()
	var has := SAVE.exists()
	if has:
		_menu.add_child(PANEL.make_button("続きから", func() -> void: _go("continue"), 340, 60, true, Color("#ffd34d")))
	_menu.add_child(PANEL.make_button("新しく始める", _ask_new, 340, 50 if has else 60, true, Color("#e0bc72") if has else Color("#ffd34d")))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_menu.add_child(row)
	row.add_child(PANEL.make_button("設定", func() -> void: _panel.open("設定", func(p: CanvasLayer) -> void: SETTINGS_PAGE.build(p)), 165, 48))
	row.add_child(PANEL.make_button("記録の控え", func() -> void: _panel.open("記録の書き出しと読み込み", func(p: CanvasLayer) -> void: SETTINGS_PAGE.build_records(p, _fill_menu)), 165, 48))
	SETTINGS.apply_font(_menu)


func _ask_new() -> void:
	if not SAVE.exists():
		_go("new")
		return
	_panel.open("新しく始める", func(p: CanvasLayer) -> void:
		p.text("今ある記録は、新しい記録に置き換わります。残したい時は、先に「記録の控え」から書き出してください。", 19)
		p.buttons([["新しく始める", func() -> void: p.confirm("今の記録は消えます。新しく始めますか。", "始める", func() -> void:
			SAVE.keep_before_new()
			_go("new"))], ["やめる", func() -> void: p.close(), true, "#ffd34d"]]))


func _go(mode: String) -> void:
	SAVE.start_mode = mode
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _draw_motes() -> void:
	var sz: Vector2 = _mote_layer.size
	for m in _motes:
		var x: float = float(m["nx"]) * sz.x
		var y: float = float(m["ny"]) * sz.y
		var a: float = 0.22 + 0.30 * (0.5 + 0.5 * sin(_time * 1.4 + float(m["phase"])))
		var r: float = float(m["r"])
		SOFT.blob(_mote_layer, Vector2(x, y), r * 3.6, Color(1.0, 0.92, 0.72, a * 1.5))
