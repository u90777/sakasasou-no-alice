extends CanvasLayer
## 確認用の軽量オーバーレイ（FPS表示、乾いた海底・境目・世界の端への瞬間移動、2.5倍速切替）。
## 後で簡単に外せるよう、main.gd の1行から切り離せる独立モジュールにしている。

signal teleport_requested(world_pos: Vector2)

var _panel: PanelContainer
var _info_label: Label
var _speed_btn: Button
var _expanded: bool = false


func _ready() -> void:
	layer = 20
	visible = false   # 設定の「確認用」から出す
	_build_ui()


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var vbox := VBoxContainer.new()
	vbox.position = Vector2(18, 300)
	vbox.add_theme_constant_override("separation", 6)
	root.add_child(vbox)

	var toggle := Button.new()
	toggle.text = "検証ツール"
	toggle.custom_minimum_size = Vector2(110, 34)
	toggle.add_theme_font_size_override("font_size", 14)
	toggle.pressed.connect(func() -> void:
		_expanded = not _expanded
		_panel.visible = _expanded
	)
	vbox.add_child(toggle)

	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.114, 0.102, 0.149, 0.85)
	sb.border_color = Color("#9cc3d8")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(10)
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.visible = false
	vbox.add_child(_panel)

	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 6)
	_panel.add_child(inner)

	_info_label = Label.new()
	_info_label.text = "FPS: 60"
	_info_label.add_theme_font_size_override("font_size", 13)
	_info_label.add_theme_color_override("font_color", Color("#f4f1ea"))
	inner.add_child(_info_label)

	var btn_seabed := Button.new()
	btn_seabed.text = "乾いた海底へ移動"
	btn_seabed.pressed.connect(func() -> void: teleport_requested.emit(Vector2(7600, 0)))
	inner.add_child(btn_seabed)

	var btn_border := Button.new()
	btn_border.text = "境目へ移動"
	btn_border.pressed.connect(func() -> void: teleport_requested.emit(Vector2(4300, 0)))
	inner.add_child(btn_border)

	var btn_edge := Button.new()
	btn_edge.text = "世界の端へ移動"
	btn_edge.pressed.connect(func() -> void:
		var r := float(GameData.get_world_setting("radius_px", 524288.0))
		teleport_requested.emit(Vector2(r - 900.0, 0))
	)
	inner.add_child(btn_edge)

	var btn_center := Button.new()
	btn_center.text = "中心(0,0)へ戻る"
	btn_center.pressed.connect(func() -> void: teleport_requested.emit(Vector2.ZERO))
	inner.add_child(btn_center)

	_speed_btn = Button.new()
	_speed_btn.text = "移動速度: 1.0倍"
	_speed_btn.pressed.connect(func() -> void:
		if GameData.debug_speed_multiplier < 1.5:
			GameData.debug_speed_multiplier = 2.5
			_speed_btn.text = "移動速度: 2.5倍"
		else:
			GameData.debug_speed_multiplier = 1.0
			_speed_btn.text = "移動速度: 1.0倍"
	)
	inner.add_child(_speed_btn)


func update_stats(world_pos: Vector2, field_name: String, chunks: int, enemies: int) -> void:
	if _info_label == null:
		return
	var fps := Engine.get_frames_per_second()
	_info_label.text = "FPS: %d\n座標: (%d, %d)\n場所: %s\n区画: %d / 敵: %d" % [
		fps,
		int(round(world_pos.x)),
		int(round(world_pos.y)),
		field_name,
		chunks,
		enemies,
	]
