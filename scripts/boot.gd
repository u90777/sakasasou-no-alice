extends Control
## 起動時の自動更新確認画面。
## オンラインなら最新パッチ・データを確認し、オフラインならそのまま題名画面へ進む。

var _status_label: Label
var _progress_bar: ProgressBar
var _transitioned: bool = false


func _ready() -> void:
	_build_ui()
	OtaUpdater.status_changed.connect(_on_status)
	OtaUpdater.progress_changed.connect(_on_progress)
	OtaUpdater.check_finished.connect(_on_finished)
	OtaUpdater.check_and_update()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color("#1d1a26")
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(460, 180)
	vbox.add_theme_constant_override("separation", 16)
	center.add_child(vbox)

	var title := Label.new()
	title.text = GameData.app_title
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color("#f8f5ec"))
	vbox.add_child(title)

	_status_label = Label.new()
	_status_label.text = "館内のご案内を準備しております…"
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 16)
	_status_label.add_theme_color_override("font_color", Color("#d9d0bd"))
	vbox.add_child(_status_label)

	_progress_bar = ProgressBar.new()
	_progress_bar.min_value = 0
	_progress_bar.max_value = 100
	_progress_bar.value = 0
	_progress_bar.show_percentage = false
	_progress_bar.custom_minimum_size = Vector2(420, 10)
	vbox.add_child(_progress_bar)

	var skip_btn := Button.new()
	skip_btn.text = "更新を待たずに進む"
	skip_btn.custom_minimum_size = Vector2(200, 40)
	skip_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	skip_btn.pressed.connect(_go_to_title)
	vbox.add_child(skip_btn)


func _on_status(msg: String) -> void:
	if _status_label != null:
		_status_label.text = msg


func _on_progress(done: int, total: int) -> void:
	if _progress_bar != null and total > 0:
		_progress_bar.value = float(done) / float(total) * 100.0


func _on_finished(_updated: bool, _msg: String) -> void:
	if _progress_bar != null:
		_progress_bar.value = 100.0
	await get_tree().create_timer(0.35).timeout
	_go_to_title()


func _go_to_title() -> void:
	if _transitioned:
		return
	_transitioned = true
	get_tree().change_scene_to_file("res://scenes/title.tscn")
