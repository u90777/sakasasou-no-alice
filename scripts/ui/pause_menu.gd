extends CanvasLayer
## 一時停止画面。スマホの「戻る」操作や電話での切り替え時に自動で開く。
## 案内、設定、OTA自動更新の手動確認、お忘れ物の確認(やめる時)を備える。

signal resumed
signal return_to_title
signal quit_app
signal menu_requested
signal settings_requested

var _main_box: VBoxContainer
var _quit_box: VBoxContainer
var _quit_label: Label

var _panel: Control
var _ota_label: Label
var _ota_btn: Button


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	visible = false
	OtaUpdater.status_changed.connect(_on_ota_status)
	OtaUpdater.check_finished.connect(_on_ota_finished)


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.08, 0.07, 0.11, 0.78)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(480, 330)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#1d1a26")
	sb.border_color = Color("#d9b77a")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	sb.set_content_margin_all(24)
	card.add_theme_stylebox_override("panel", sb)
	center.add_child(card)
	_panel = card

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	card.add_child(vbox)
	_main_box = vbox

	var title := Label.new()
	title.text = GameData.get_text("pause", "ただいま、床を停止しております")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color("#f8f5ec"))
	vbox.add_child(title)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(row)
	row.add_child(_btn("館内のご案内", func() -> void: menu_requested.emit()))
	row.add_child(_btn("設定", func() -> void: settings_requested.emit()))

	# 自動更新（OTA）の確認欄
	var sep := HSeparator.new()
	vbox.add_child(sep)

	_ota_label = Label.new()
	_ota_label.text = "自動更新の状態: %s" % OtaUpdater.last_status
	_ota_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ota_label.add_theme_font_size_override("font_size", 14)
	_ota_label.add_theme_color_override("font_color", Color("#d9d0bd"))
	vbox.add_child(_ota_label)

	_ota_btn = Button.new()
	_ota_btn.text = "今すぐ最新データを確認する"
	_ota_btn.custom_minimum_size = Vector2(0, 40)
	_ota_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap", 0.02)
		_ota_btn.disabled = true
		OtaUpdater.check_and_update()
	)
	vbox.add_child(_ota_btn)

	# 操作ボタン
	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 12)
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(btn_row)

	var resume_btn := Button.new()
	resume_btn.text = "遊びに戻る"
	resume_btn.custom_minimum_size = Vector2(180, 48)
	resume_btn.add_theme_font_size_override("font_size", 18)
	resume_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap", 0.02)
		close_pause()
	)
	btn_row.add_child(resume_btn)

	var title_btn := Button.new()
	title_btn.text = "題名へ戻る"
	title_btn.custom_minimum_size = Vector2(160, 48)
	title_btn.add_theme_font_size_override("font_size", 18)
	title_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap", 0.02)
		_ask_quit()
	)
	btn_row.add_child(title_btn)

	# お忘れ物の確認。1回だけ出し、やめるボタンはすぐ押せる
	_quit_box = VBoxContainer.new()
	_quit_box.add_theme_constant_override("separation", 22)
	_quit_box.visible = false
	card.add_child(_quit_box)
	_quit_label = Label.new()
	_quit_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_quit_label.add_theme_font_size_override("font_size", 24)
	_quit_label.add_theme_color_override("font_color", Color("#f8f5ec"))
	_quit_box.add_child(_quit_label)
	var qr := HBoxContainer.new()
	qr.alignment = BoxContainer.ALIGNMENT_CENTER
	qr.add_theme_constant_override("separation", 12)
	_quit_box.add_child(qr)
	qr.add_child(_btn("やめて題名へ", func() -> void:
		get_tree().paused = false
		visible = false
		return_to_title.emit()))
	qr.add_child(_btn("アプリを終える", func() -> void: quit_app.emit()))
	qr.add_child(_btn("遊びに戻る", func() -> void: close_pause()))


func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(170, 52)
	b.add_theme_font_size_override("font_size", 18)
	b.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap", 0.02)
		cb.call())
	return b


func _ask_quit() -> void:
	var t: Variant = GameData.system_text.get("quit_check", ["お忘れ物は、ございませんか。"])
	_quit_label.text = String(t[randi() % t.size()]) if t is Array and t.size() > 0 else "お忘れ物は、ございませんか。"
	_main_box.visible = false
	_quit_box.visible = true


func open_pause() -> void:
	_main_box.visible = true
	_quit_box.visible = false
	visible = true
	get_tree().paused = true
	_ota_label.text = "自動更新の状態: %s" % OtaUpdater.last_status


func close_pause() -> void:
	visible = false
	get_tree().paused = false
	resumed.emit()


func _on_ota_status(msg: String) -> void:
	if _ota_label != null:
		_ota_label.text = "自動更新の状態: %s" % msg


func _on_ota_finished(_updated: bool, msg: String) -> void:
	if _ota_label != null:
		_ota_label.text = "自動更新の状態: %s" % msg
	if _ota_btn != null:
		_ota_btn.disabled = false
