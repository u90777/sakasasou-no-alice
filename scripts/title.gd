extends Control
## 題名画面。assets/title/ の背景とロゴ、ステレオBGMワルツ、舞う光の粒、および balance.json の app.title を使用する。

var _mote_layer: Control
var _motes: Array[Dictionary] = []
var _time: float = 0.0


func _ready() -> void:
	_ensure_autoloads_upgraded()
	_build_ui()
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
	shade.color = Color(0.09, 0.07, 0.13, 0.44)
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
		logo.custom_minimum_size = Vector2(460, 260)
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
	sub.text = "本日も館内はおおむね静かです"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 17)
	sub.add_theme_color_override("font_color", Color("#f4f1ea"))
	sub.add_theme_color_override("font_outline_color", Color("#1d1a26"))
	sub.add_theme_constant_override("outline_size", 4)
	vbox.add_child(sub)

	var start_btn := Button.new()
	start_btn.text = "館内へ入る"
	start_btn.custom_minimum_size = Vector2(260, 58)
	start_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	start_btn.add_theme_font_size_override("font_size", 22)
	start_btn.add_theme_color_override("font_color", Color("#fff6e0"))
	var btn_sb := StyleBoxFlat.new()
	btn_sb.bg_color = Color(0.16, 0.12, 0.21, 0.90)
	btn_sb.border_color = Color("#e0bc72")
	btn_sb.set_border_width_all(2)
	btn_sb.set_corner_radius_all(12)
	start_btn.add_theme_stylebox_override("normal", btn_sb)
	var btn_hover := btn_sb.duplicate()
	btn_hover.bg_color = Color(0.24, 0.18, 0.30, 0.95)
	start_btn.add_theme_stylebox_override("hover", btn_hover)
	start_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap", 0.02)
		get_tree().change_scene_to_file("res://scenes/main.tscn")
	)
	vbox.add_child(start_btn)

	var ver := Label.new()
	var ver_str := OtaUpdater.applied_version if OtaUpdater.applied_version != "" else String(ProjectSettings.get_setting("application/config/version", "0.2.0"))
	ver.text = "%s  /  版: %s" % [GameData.app_title, ver_str]
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ver.add_theme_font_size_override("font_size", 13)
	ver.add_theme_color_override("font_color", Color("#d9d0bd", 0.9))
	vbox.add_child(ver)


func _draw_motes() -> void:
	var sz: Vector2 = _mote_layer.size
	for m in _motes:
		var x: float = float(m["nx"]) * sz.x
		var y: float = float(m["ny"]) * sz.y
		var a: float = 0.22 + 0.30 * (0.5 + 0.5 * sin(_time * 1.4 + float(m["phase"])))
		var r: float = float(m["r"])
		_mote_layer.draw_circle(Vector2(x, y), r * 2.1, Color(1.0, 0.89, 0.64, a * 0.25))
		_mote_layer.draw_circle(Vector2(x, y), r, Color(1.0, 0.94, 0.78, a))
