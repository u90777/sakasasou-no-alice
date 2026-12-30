extends CanvasLayer
## 戦闘・探索の画面表示（HUD）とマルチタッチ操作（仮想スティック＋攻撃＋技4つ）。
## 段階2：レベル・経験値バー・持ち物ボタン(X/60)・確率ボタン・拾得トーストを追加。
## ノッチや丸角を避けるセーフエリア対応、複数指の同時操作に完全対応する。

signal move_vector_changed(vec: Vector2)
signal attack_held_changed(held: bool)
signal skill_pressed(skill_id: String)
signal pause_requested
signal inventory_requested(initial_tab: String)
signal skill_tree_requested

const SETTINGS := preload("res://scripts/systems/settings_store.gd")
const STICK_RADIUS := 74.0
const STICK_KNOB_RADIUS := 30.0
const ATTACK_RADIUS := 54.0
const SKILL_RADIUS := 36.0

signal laid_out

# 押すボタンの上では、スティックや技を反応させない
var blocking_controls: Array[Control] = []
var _k: float = 1.0                  # 設定のボタンの大きさ
var _left: bool = false              # 左利き用の配置

var _root: Control
var _safe_container: Control
var _hp_bar: ProgressBar
var _hp_label: Label
var _level_label: Label
var _exp_bar: ProgressBar
var _exp_label: Label
var _lamp_indicator: ColorRect
var _kill_label: Label
var _combo_label: Label
var _field_label: Label
var _compass_panel: PanelContainer
var _compass_arrow: Label
var _compass_label: Label
var _banner_panel: PanelContainer
var _banner_label: Label
var _banner_timer: float = 0.0
var _toast_panel: PanelContainer
var _toast_label: Label
var _toast_timer: float = 0.0
var _pause_btn: Button
var _bag_btn: Button
var _prob_btn: Button
var _tree_btn: Button

# マルチタッチ追跡（指IDごとに独立管理）
var _touch_layer: Control
var _stick_touch_id: int = -1
var _attack_touch_id: int = -1
var _stick_center: Vector2 = Vector2(145, 565)
var _stick_knob_offset: Vector2 = Vector2.ZERO
var _attack_center: Vector2 = Vector2(1135, 565)
const JOB := preload("res://scripts/systems/job.gd")
const FMT := preload("res://scripts/systems/fmt.gd")
var skill_names: Dictionary = {}       # 職業を変えた時の、技の名前
var _skill_centers: Dictionary = {}
var _skill_ids: Array[String] = ["skill_01", "skill_02", "skill_03", "skill_04"]
var _skill_icons: Dictionary = {}
var _skill_cd_rem: Dictionary = {}
var _skill_cd_tot: Dictionary = {}
var _attack_held: bool = false
var _mouse_stick_active: bool = false
var _mouse_attack_active: bool = false


func _ready() -> void:
	layer = 10
	_load_skill_icons()
	_build_ui()
	get_viewport().size_changed.connect(_layout_controls)
	_layout_controls()


func _load_skill_icons() -> void:
	var paths := {
		"skill_01": "res://assets/placeholder/skill_1_strong.png",
		"skill_02": "res://assets/placeholder/skill_2_spin.png",
		"skill_03": "res://assets/placeholder/skill_3_dash.png",
		"skill_04": "res://assets/placeholder/skill_4_milk.png",
	}
	for sid in paths.keys():
		_skill_icons[sid] = GameData.load_texture(paths[sid])
		_skill_cd_rem[sid] = 0.0
		_skill_cd_tot[sid] = 1.0


func _make_hud_btn_style(border_col: Color = Color("#d9b77a")) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.11, 0.18, 0.86)
	sb.border_color = border_col
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(9)
	sb.set_content_margin_all(6)
	return sb


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "HudRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# 仮想スティック・攻撃・技ボタンの描画とタッチ受信層
	_touch_layer = Control.new()
	_touch_layer.name = "TouchLayer"
	_touch_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_touch_layer.mouse_filter = Control.MOUSE_FILTER_PASS
	_touch_layer.draw.connect(_draw_touch_controls)
	_root.add_child(_touch_layer)

	# セーフエリア内コンテナ
	_safe_container = Control.new()
	_safe_container.name = "SafeArea"
	_safe_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_safe_container)

	# 左上：レベル・HP・経験値・頭の明かり・フィールド名
	var top_left := PanelContainer.new()
	top_left.position = Vector2(14, 12)
	top_left.custom_minimum_size = Vector2(316, 114)
	var tl_style := StyleBoxFlat.new()
	tl_style.bg_color = Color(0.11, 0.09, 0.15, 0.84)
	tl_style.border_color = Color("#d9b77a")
	tl_style.set_border_width_all(2)
	tl_style.set_corner_radius_all(12)
	tl_style.set_content_margin_all(10)
	top_left.add_theme_stylebox_override("panel", tl_style)
	_safe_container.add_child(top_left)

	var tl_vbox := VBoxContainer.new()
	tl_vbox.add_theme_constant_override("separation", 5)
	top_left.add_child(tl_vbox)

	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 8)
	tl_vbox.add_child(hp_row)

	_lamp_indicator = ColorRect.new()
	_lamp_indicator.custom_minimum_size = Vector2(16, 16)
	_lamp_indicator.color = Color("#ffe7a8")
	hp_row.add_child(_lamp_indicator)

	_level_label = Label.new()
	_level_label.text = "Lv.1"
	_level_label.add_theme_font_size_override("font_size", 18)
	_level_label.add_theme_color_override("font_color", Color("#ffd870"))
	hp_row.add_child(_level_label)

	_hp_label = Label.new()
	_hp_label.text = "HP 100 / 100"
	_hp_label.add_theme_font_size_override("font_size", 17)
	_hp_label.add_theme_color_override("font_color", Color("#f8f5ec"))
	hp_row.add_child(_hp_label)

	_hp_bar = ProgressBar.new()
	_hp_bar.min_value = 0
	_hp_bar.max_value = 100
	_hp_bar.value = 100
	_hp_bar.show_percentage = false
	_hp_bar.custom_minimum_size = Vector2(286, 13)
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = Color("#241f30")
	bg_sb.set_corner_radius_all(4)
	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = Color("#e0b64e")
	fill_sb.set_corner_radius_all(4)
	_hp_bar.add_theme_stylebox_override("background", bg_sb)
	_hp_bar.add_theme_stylebox_override("fill", fill_sb)
	tl_vbox.add_child(_hp_bar)

	var exp_row := HBoxContainer.new()
	exp_row.add_theme_constant_override("separation", 6)
	tl_vbox.add_child(exp_row)

	_exp_bar = ProgressBar.new()
	_exp_bar.min_value = 0
	_exp_bar.max_value = 250
	_exp_bar.value = 0
	_exp_bar.show_percentage = false
	_exp_bar.custom_minimum_size = Vector2(180, 8)
	_exp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var exp_bg := StyleBoxFlat.new()
	exp_bg.bg_color = Color("#1d2330")
	exp_bg.set_corner_radius_all(3)
	var exp_fill := StyleBoxFlat.new()
	exp_fill.bg_color = Color("#6eb4ff")
	exp_fill.set_corner_radius_all(3)
	_exp_bar.add_theme_stylebox_override("background", exp_bg)
	_exp_bar.add_theme_stylebox_override("fill", exp_fill)
	exp_row.add_child(_exp_bar)

	_exp_label = Label.new()
	_exp_label.text = "次まで 250"
	_exp_label.add_theme_font_size_override("font_size", 12)
	_exp_label.add_theme_color_override("font_color", Color("#b8d4f5"))
	exp_row.add_child(_exp_label)

	_field_label = Label.new()
	_field_label.text = "応接間の野"
	_field_label.add_theme_font_size_override("font_size", 14)
	_field_label.add_theme_color_override("font_color", Color("#d9d0bd"))
	tl_vbox.add_child(_field_label)

	# 中央上：最寄り未訪問目印のコンパス（時計文字盤方角＋矢印）
	_compass_panel = PanelContainer.new()
	_compass_panel.add_theme_stylebox_override("panel", tl_style.duplicate())
	_compass_panel.visible = false
	_safe_container.add_child(_compass_panel)

	var c_hbox := HBoxContainer.new()
	c_hbox.add_theme_constant_override("separation", 8)
	_compass_panel.add_child(c_hbox)

	_compass_arrow = Label.new()
	_compass_arrow.text = "➤"
	_compass_arrow.pivot_offset = Vector2(12, 14)
	_compass_arrow.custom_minimum_size = Vector2(24, 28)
	_compass_arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_compass_arrow.add_theme_font_size_override("font_size", 20)
	_compass_arrow.add_theme_color_override("font_color", Color("#ffd34d"))
	c_hbox.add_child(_compass_arrow)

	_compass_label = Label.new()
	_compass_label.text = "3時の方角に目印"
	_compass_label.add_theme_font_size_override("font_size", 15)
	_compass_label.add_theme_color_override("font_color", Color("#f8f5ec"))
	c_hbox.add_child(_compass_label)

	# 右上：討伐数・持ち物・確率・一時停止ボタン
	var top_right := VBoxContainer.new()
	top_right.name = "TopRight"
	top_right.add_theme_constant_override("separation", 6)
	_safe_container.add_child(top_right)

	var top_row := HBoxContainer.new()
	top_row.alignment = BoxContainer.ALIGNMENT_END
	top_row.add_theme_constant_override("separation", 8)
	top_right.add_child(top_row)

	var stat_panel := PanelContainer.new()
	stat_panel.add_theme_stylebox_override("panel", tl_style.duplicate())
	top_row.add_child(stat_panel)

	var stat_v := VBoxContainer.new()
	stat_panel.add_child(stat_v)

	_kill_label = Label.new()
	_kill_label.text = "討伐: 0"
	_kill_label.add_theme_font_size_override("font_size", 17)
	_kill_label.add_theme_color_override("font_color", Color("#f8f5ec"))
	stat_v.add_child(_kill_label)

	_combo_label = Label.new()
	_combo_label.text = ""
	_combo_label.add_theme_font_size_override("font_size", 14)
	_combo_label.add_theme_color_override("font_color", Color("#ffd34d"))
	stat_v.add_child(_combo_label)

	_pause_btn = Button.new()
	_pause_btn.text = "一時停止"
	_pause_btn.custom_minimum_size = Vector2(92, 48)
	_pause_btn.add_theme_font_size_override("font_size", 15)
	_pause_btn.add_theme_color_override("font_color", Color("#fff6e0"))
	_pause_btn.add_theme_stylebox_override("normal", _make_hud_btn_style())
	_pause_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap", 0.02)
		pause_requested.emit()
	)
	top_row.add_child(_pause_btn)

	var menu_row := HBoxContainer.new()
	menu_row.alignment = BoxContainer.ALIGNMENT_END
	menu_row.add_theme_constant_override("separation", 8)
	top_right.add_child(menu_row)

	_bag_btn = Button.new()
	_bag_btn.text = "持ち物 0/60"
	_bag_btn.custom_minimum_size = Vector2(128, 40)
	_bag_btn.add_theme_font_size_override("font_size", 14)
	_bag_btn.add_theme_color_override("font_color", Color("#ffe7a8"))
	_bag_btn.add_theme_stylebox_override("normal", _make_hud_btn_style(Color("#e0bc72")))
	_bag_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap", 0.02)
		inventory_requested.emit("gear")
	)
	menu_row.add_child(_bag_btn)

	_prob_btn = Button.new()
	_prob_btn.text = "確率"
	_prob_btn.custom_minimum_size = Vector2(68, 40)
	_prob_btn.add_theme_font_size_override("font_size", 14)
	_prob_btn.add_theme_color_override("font_color", Color("#d8e8ff"))
	_prob_btn.add_theme_stylebox_override("normal", _make_hud_btn_style(Color("#6eb4ff")))
	_prob_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap", 0.02)
		inventory_requested.emit("probability")
	)
	menu_row.add_child(_prob_btn)

	_tree_btn = Button.new()
	_tree_btn.text = "技の樹"
	_tree_btn.custom_minimum_size = Vector2(78, 40)
	_tree_btn.add_theme_font_size_override("font_size", 14)
	_tree_btn.add_theme_color_override("font_color", Color("#c7f5d9"))
	_tree_btn.add_theme_stylebox_override("normal", _make_hud_btn_style(Color("#6ad692")))
	_tree_btn.visible = false  # 段階3で有効化
	_tree_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap", 0.02)
		skill_tree_requested.emit()
	)
	menu_row.add_child(_tree_btn)

	# お知らせバナー（レベルアップ・伝説ドロップ・50体討伐・目印発見・復活時）
	_banner_panel = PanelContainer.new()
	var b_style := StyleBoxFlat.new()
	b_style.bg_color = Color(0.11, 0.09, 0.15, 0.92)
	b_style.border_color = Color("#ffd34d")
	b_style.set_border_width_all(2)
	b_style.set_corner_radius_all(12)
	b_style.set_content_margin_all(12)
	_banner_panel.add_theme_stylebox_override("panel", b_style)
	_banner_panel.visible = false
	_safe_container.add_child(_banner_panel)

	_banner_label = Label.new()
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner_label.add_theme_font_size_override("font_size", 20)
	_banner_label.add_theme_color_override("font_color", Color("#fff7dc"))
	_banner_panel.add_child(_banner_label)

	# 下部中央：拾得トースト（素材・装備）
	_toast_panel = PanelContainer.new()
	var t_style := StyleBoxFlat.new()
	t_style.bg_color = Color(0.10, 0.08, 0.14, 0.86)
	t_style.border_color = Color("#c8b080")
	t_style.set_border_width_all(1)
	t_style.set_corner_radius_all(9)
	t_style.set_content_margin_all(8)
	_toast_panel.add_theme_stylebox_override("panel", t_style)
	_toast_panel.visible = false
	_safe_container.add_child(_toast_panel)

	_toast_label = Label.new()
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 15)
	_toast_label.add_theme_color_override("font_color", Color("#f8f3e4"))
	_toast_panel.add_child(_toast_label)


func set_skill_tree_button_visible(v: bool, points_label: String = "") -> void:
	if _tree_btn != null:
		_tree_btn.visible = v
		if points_label != "":
			_tree_btn.text = points_label


func _layout_controls() -> void:
	if _safe_container == null:
		return
	var vp_size := get_viewport().get_visible_rect().size
	if vp_size.x <= 10 or vp_size.y <= 10:
		vp_size = Vector2(1280, 720)

	# Androidのカメラ穴・丸角を確実に避けるため、セーフエリアを取得して余白へ変換
	var win_size := Vector2(DisplayServer.window_get_size())
	var safe := DisplayServer.get_display_safe_area()
	var margin_l := 16.0
	var margin_r := 16.0
	var margin_t := 12.0
	var margin_b := 12.0
	if win_size.x > 0 and win_size.y > 0 and safe.size.x > 0 and safe.size.y > 0:
		var sx := vp_size.x / win_size.x
		var sy := vp_size.y / win_size.y
		margin_l = maxf(16.0, float(safe.position.x) * sx + 8.0)
		margin_t = maxf(12.0, float(safe.position.y) * sy + 8.0)
		margin_r = maxf(16.0, (win_size.x - float(safe.end.x)) * sx + 8.0)
		margin_b = maxf(12.0, (win_size.y - float(safe.end.y)) * sy + 8.0)

	_safe_container.position = Vector2(margin_l, margin_t)
	_safe_container.size = Vector2(vp_size.x - margin_l - margin_r, vp_size.y - margin_t - margin_b)

	var top_right := _safe_container.get_node_or_null("TopRight")
	if top_right != null:
		top_right.position = Vector2(_safe_container.size.x - 310.0, 12.0)
		top_right.custom_minimum_size = Vector2(300.0, 96.0)

	_compass_panel.position = Vector2((_safe_container.size.x - 250.0) * 0.5, 12.0)
	_banner_panel.position = Vector2((_safe_container.size.x - 460.0) * 0.5, 120.0)
	_banner_panel.custom_minimum_size = Vector2(460, 54)
	_toast_panel.position = Vector2((_safe_container.size.x - 360.0) * 0.5, _safe_container.size.y - 68.0)
	_toast_panel.custom_minimum_size = Vector2(360, 38)

	# 設定: 左右の入れ替え、ボタンの大きさと高さ
	_left = bool(SETTINGS.fetch("left_handed"))
	_k = clampf(float(SETTINGS.fetch("button_size")), 0.8, 1.4)
	margin_b += float(SETTINGS.fetch("button_raise")) * 90.0
	# 仮想スティック（左下）と攻撃・技ボタン（右下）をセーフエリア内へ配置
	_stick_center = Vector2(margin_l + 118.0, vp_size.y - margin_b - 118.0)
	_attack_center = Vector2(vp_size.x - margin_r - 108.0 * _k, vp_size.y - margin_b - 108.0 * _k)
	if _left:
		_stick_center.x = vp_size.x - margin_r - 118.0
		_attack_center.x = margin_l + 108.0 * _k

	# 攻撃ボタンの周りに4つの技ボタンを扇状に配置
	var ring_dist := 116.0 * _k
	var angles := [deg_to_rad(-165.0), deg_to_rad(-130.0), deg_to_rad(-95.0), deg_to_rad(-55.0)]
	for i in range(_skill_ids.size()):
		var sid := _skill_ids[i]
		var dir := Vector2.from_angle(angles[i])
		if _left:
			dir.x = -dir.x
		_skill_centers[sid] = _attack_center + dir * ring_dist

	_touch_layer.queue_redraw()
	laid_out.emit()


func _on_blocking(pos: Vector2) -> bool:
	for c in blocking_controls:
		if is_instance_valid(c) and c.is_visible_in_tree() and c.get_global_rect().has_point(pos):
			return true
	return false


func _process(delta: float) -> void:
	if _banner_timer > 0.0:
		_banner_timer -= delta
		if _banner_timer <= 0.0:
			_banner_panel.visible = false
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_panel.visible = false


func _input(event: InputEvent) -> void:
	if get_tree().paused:
		return

	if event is InputEventScreenTouch:
		_handle_touch(event)
	elif event is InputEventScreenDrag:
		_handle_drag(event)
	elif event is InputEventMouseButton:
		_handle_mouse_button(event)
	elif event is InputEventMouseMotion:
		_handle_mouse_motion(event)


func _handle_touch(ev: InputEventScreenTouch) -> void:
	var pos := ev.position
	if ev.pressed and _on_blocking(pos):
		return
	if ev.pressed:
		# 1. 技ボタン判定（先にチェック）
		for sid in _skill_ids:
			var sc: Vector2 = _skill_centers.get(sid, Vector2.ZERO)
			if pos.distance_to(sc) <= SKILL_RADIUS * _k + 10.0:
				skill_pressed.emit(sid)
				_touch_layer.queue_redraw()
				return
		# 2. 攻撃ボタン判定
		if pos.distance_to(_attack_center) <= ATTACK_RADIUS * _k + 16.0:
			_attack_touch_id = ev.index
			_set_attack_held(true)
			return
		# 3. 左下スティック領域（画面左半分・下半分）
		var vp := get_viewport().get_visible_rect().size
		if _stick_touch_id == -1 and (pos.x > vp.x * 0.55 if _left else pos.x < vp.x * 0.45) and pos.y > vp.y * 0.35:
			_stick_touch_id = ev.index
			_update_stick(pos)
	else:
		if ev.index == _stick_touch_id:
			_stick_touch_id = -1
			_stick_knob_offset = Vector2.ZERO
			move_vector_changed.emit(Vector2.ZERO)
			_touch_layer.queue_redraw()
		elif ev.index == _attack_touch_id:
			_attack_touch_id = -1
			_set_attack_held(false)


func _handle_drag(ev: InputEventScreenDrag) -> void:
	if ev.index == _stick_touch_id:
		_update_stick(ev.position)


func _handle_mouse_button(ev: InputEventMouseButton) -> void:
	if ev.button_index != MOUSE_BUTTON_LEFT:
		return
	var pos := ev.position
	if ev.pressed and _on_blocking(pos):
		return
	if ev.pressed:
		for sid in _skill_ids:
			var sc: Vector2 = _skill_centers.get(sid, Vector2.ZERO)
			if pos.distance_to(sc) <= SKILL_RADIUS * _k + 8.0:
				skill_pressed.emit(sid)
				_touch_layer.queue_redraw()
				return
		if pos.distance_to(_attack_center) <= ATTACK_RADIUS * _k + 12.0:
			_mouse_attack_active = true
			_set_attack_held(true)
			return
		if pos.distance_to(_stick_center) <= STICK_RADIUS + 36.0:
			_mouse_stick_active = true
			_update_stick(pos)
	else:
		if _mouse_stick_active:
			_mouse_stick_active = false
			_stick_knob_offset = Vector2.ZERO
			move_vector_changed.emit(Vector2.ZERO)
			_touch_layer.queue_redraw()
		if _mouse_attack_active:
			_mouse_attack_active = false
			_set_attack_held(false)


func _handle_mouse_motion(ev: InputEventMouseMotion) -> void:
	if _mouse_stick_active:
		_update_stick(ev.position)


func _update_stick(pos: Vector2) -> void:
	var diff := pos - _stick_center
	var dist := diff.length()
	var clamped := diff.limit_length(STICK_RADIUS)
	_stick_knob_offset = clamped
	var norm := clamped / STICK_RADIUS if dist > 8.0 else Vector2.ZERO
	move_vector_changed.emit(norm)
	_touch_layer.queue_redraw()


func _set_attack_held(held: bool) -> void:
	_attack_held = held
	attack_held_changed.emit(held)
	_touch_layer.queue_redraw()


func reset_inputs() -> void:
	_stick_touch_id = -1
	_attack_touch_id = -1
	_mouse_stick_active = false
	_mouse_attack_active = false
	_stick_knob_offset = Vector2.ZERO
	_set_attack_held(false)
	move_vector_changed.emit(Vector2.ZERO)
	_touch_layer.queue_redraw()


func update_hp(cur: int, max_v: int) -> void:
	_hp_bar.max_value = max(max_v, 1)
	_hp_bar.value = cur
	_hp_label.text = "HP %s / %s" % [FMT.num(cur), FMT.num(max_v)]
	var r := float(cur) / float(max(max_v, 1))
	_lamp_indicator.color = Color("#ffe7a8").darkened((1.0 - r) * 0.7)


func update_level_exp(lv: int, cur_exp: int, next_exp: int, max_lv: int = 20) -> void:
	_level_label.text = "Lv.%d" % lv
	if lv >= max_lv or next_exp <= 0:
		_exp_bar.max_value = 1
		_exp_bar.value = 1
		_exp_label.text = "MAX"
	else:
		_exp_bar.max_value = next_exp
		_exp_bar.value = clampi(cur_exp, 0, next_exp)
		_exp_label.text = "次まで %d" % maxi(0, next_exp - cur_exp)


func update_bag_count(count: int, capacity: int = 60) -> void:
	if _bag_btn != null:
		_bag_btn.text = "持ち物 %d/%d" % [count, capacity]
		var col := Color("#ff8a8a") if count >= capacity else Color("#ffe7a8")
		_bag_btn.add_theme_color_override("font_color", col)


func update_kills(kills: int, combo: int) -> void:
	_kill_label.text = "討伐: %d" % kills
	_combo_label.text = ("%d 連続" % combo) if combo >= 2 else ""


func update_field_name(field_name: String) -> void:
	_field_label.text = field_name


func update_compass(has_target: bool, clock_hour: int, angle_rad: float, dist_px: float) -> void:
	_compass_panel.visible = has_target
	if has_target:
		_compass_arrow.rotation = angle_rad
		var sec := int(round(dist_px / maxf(float(GameData.get_player_stat("speed", 180)), 1.0)))
		_compass_label.text = "%d時の方角に目印（徒歩%d秒）" % [clock_hour, sec]


## 職業に合わせて、技の名前と絵を変える
func set_job(ps: RefCounted) -> void:
	skill_names.clear()
	_load_skill_icons()
	for sid in _skill_ids:
		skill_names[sid] = String(JOB.skill(ps, sid).get("name", ""))
		var ic := JOB.icon(ps, sid)
		if ic != "":
			_skill_icons[sid] = JOB.C.tex(ic)
	_touch_layer.queue_redraw()


func update_skill_cooldown(skill_id: String, remaining: float, total: float) -> void:
	_skill_cd_rem[skill_id] = remaining
	_skill_cd_tot[skill_id] = maxf(total, 0.01)
	_touch_layer.queue_redraw()


func show_banner(text: String, duration: float = 3.2) -> void:
	_banner_label.text = text
	_banner_panel.visible = true
	_banner_timer = duration


func show_toast(text: String, color: Color = Color("#f8f3e4"), duration: float = 2.2) -> void:
	_toast_label.text = text
	_toast_label.add_theme_color_override("font_color", color)
	_toast_panel.visible = true
	_toast_timer = duration


func _draw_touch_controls() -> void:
	var font := ThemeDB.fallback_font
	# 1. 左下：丸い仮想スティック（アンティーク真鍮リング）
	_touch_layer.draw_circle(_stick_center, STICK_RADIUS, Color(0.11, 0.09, 0.15, 0.46))
	_touch_layer.draw_arc(_stick_center, STICK_RADIUS, 0.0, TAU, 36, Color("#e0bc72", 0.78), 3.0)
	var knob_pos := _stick_center + _stick_knob_offset
	_touch_layer.draw_circle(knob_pos, STICK_KNOB_RADIUS, Color("#f7f0e2", 0.88))
	_touch_layer.draw_arc(knob_pos, STICK_KNOB_RADIUS, 0.0, TAU, 24, Color("#231c28", 0.9), 3.0)

	# 2. 右下：大きい攻撃ボタン
	var atk_col := Color("#e0b64e", 0.95) if _attack_held else Color("#a63e48", 0.88)
	_touch_layer.draw_circle(_attack_center, ATTACK_RADIUS * _k, atk_col)
	_touch_layer.draw_arc(_attack_center, ATTACK_RADIUS * _k, 0.0, TAU, 36, Color("#f4e4bf", 0.94), 3.5)
	_touch_layer.draw_string(
		font,
		_attack_center + Vector2(-22, 8),
		"攻撃",
		HORIZONTAL_ALIGNMENT_CENTER,
		44,
		22,
		Color("#ffffff")
	)

	# 3. 攻撃ボタンの周りの4つの技ボタン
	for sid in _skill_ids:
		var sc: Vector2 = _skill_centers.get(sid, Vector2.ZERO)
		var rem: float = float(_skill_cd_rem.get(sid, 0.0))
		var tot: float = float(_skill_cd_tot.get(sid, 1.0))
		var ready := rem <= 0.01

		_touch_layer.draw_circle(sc, SKILL_RADIUS * _k, Color(0.14, 0.12, 0.20, 0.86) if ready else Color(0.08, 0.08, 0.11, 0.74))
		var tex: Texture2D = _skill_icons.get(sid, null)
		if tex != null:
			var r := Rect2(sc - Vector2(24, 24), Vector2(48, 48))
			_touch_layer.draw_texture_rect(tex, r, false, Color.WHITE if ready else Color(0.5, 0.5, 0.5, 0.65))
		_touch_layer.draw_arc(sc, SKILL_RADIUS * _k, 0.0, TAU, 28, Color("#e8c373", 0.94) if ready else Color("#777282", 0.7), 3.0)

		var sname := String(skill_names.get(sid, GameData.skills_by_id.get(sid, {}).get("name", "")))
		if not ready:
			var ratio := clampf(rem / tot, 0.0, 1.0)
			_touch_layer.draw_arc(sc, SKILL_RADIUS * _k - 3.0, -PI * 0.5, -PI * 0.5 + TAU * ratio, 24, Color("#e4484d", 0.9), 4.0)
			_touch_layer.draw_string(
				font,
				sc + Vector2(-24, 7),
				"%.1f" % rem,
				HORIZONTAL_ALIGNMENT_CENTER,
				48,
				18,
				Color("#ffffff")
			)
		elif sname != "":
			_touch_layer.draw_string(
				font,
				sc + Vector2(-34, SKILL_RADIUS * _k + 16),
				sname,
				HORIZONTAL_ALIGNMENT_CENTER,
				68,
				13,
				Color("#f8f5ec")
			)
