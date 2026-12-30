extends Control
## 題名画面。assets/title/ の背景とロゴ、および data/balance.json の app.title を使用する。


func _ready() -> void:
	_build_ui()
	AudioManager.play_ambient("ambient_parlor_loop")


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
	shade.color = Color(0.114, 0.102, 0.149, 0.36)
	add_child(shade)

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
	start_btn.custom_minimum_size = Vector2(240, 56)
	start_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	start_btn.add_theme_font_size_override("font_size", 22)
	start_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap", 0.02)
		get_tree().change_scene_to_file("res://scenes/main.tscn")
	)
	vbox.add_child(start_btn)

	var ver := Label.new()
	var ver_str := OtaUpdater.applied_version if OtaUpdater.applied_version != "" else String(ProjectSettings.get_setting("application/config/version", "0.1.0"))
	ver.text = "%s  /  版: %s" % [GameData.app_title, ver_str]
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ver.add_theme_font_size_override("font_size", 13)
	ver.add_theme_color_override("font_color", Color("#d9d0bd", 0.9))
	vbox.add_child(ver)
