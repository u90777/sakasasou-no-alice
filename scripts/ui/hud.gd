extends CanvasLayer
## 戦闘・探索の画面表示（HUD）とマルチタッチ操作（仮想スティック＋攻撃＋技4つ）。
## ノッチや丸角を避けるセーフエリア対応、複数指の同時操作に完全対応する。

signal move_vector_changed(vec: Vector2)
signal attack_held_changed(held: bool)
signal skill_pressed(skill_id: String)
signal pause_requested

const STICK_RADIUS := 74.0
const STICK_KNOB_RADIUS := 30.0
const ATTACK_RADIUS := 54.0
const SKILL_RADIUS := 36.0

var _root: Control
var _safe_container: Control
var _hp_bar: ProgressBar
var _hp_label: Label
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
var _pause_btn: Button

# マルチタッチ追跡（指IDごとに独立管理）
var _touch_layer: Control
var _stick_touch_id: int = -1
var _attack_touch_id: int = -1
var _stick_center: Vector2 = Vector2(145, 565)
var _stick_knob_offset: Vector2 = Vector2.ZERO
var _attack_center: Vector2 = Vector2(1135, 565)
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

	# 左上：HP・頭の明かり・フィールド名
	var top_left := PanelContainer.new()
	top_left.position = Vector2(16, 14)
	top_left.custom_minimum_size = Vector2(290, 88)
	var tl_style := StyleBoxFlat.new()
	tl_style.bg_color = Color(0.114, 0.102, 0.149, 0.78)
	tl_style.border_color = Color("#d9b77a")
	tl_style.set_border_width_all(2)
	tl_style.set_corner_radius_all(10)
	tl_style.set_content_margin_all(10)
	top_left.add_theme_stylebox_override("panel", tl_style)
	_safe_container.add_child(top_left)

	var tl_vbox := VBoxContainer.new()
	tl_vbox.add_theme_constant_override("separation", 6)
	top_left.add_child(tl_vbox)

	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 8)
	tl_vbox.add_child(hp_row)

	_lamp_indicator = ColorRect.new()
	_lamp_indicator.custom_minimum_size = Vector2(18, 18)
	_lamp_indicator.color = Color("#ffe7a8")
	hp_row.add_child(_lamp_indicator)

	_hp_label = Label.new()
	_hp_label.text = "HP 100 / 100"
	_hp_label.add_theme_font_size_override("font_size", 18)
	_hp_label.add_theme_color_override("font_color", Color("#f8f5ec"))
	hp_row.add_child(_hp_label)

	_hp_bar = ProgressBar.new()
	_hp_bar.min_value = 0
	_hp_bar.max_value = 100
	_hp_bar.value = 100
	_hp_bar.show_percentage = false
	_hp_bar.custom_minimum_size = Vector2(260, 14)
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = Color("#2a2636")
	bg_sb.set_corner_radius_all(4)
	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = Color("#e0b64e")
	fill_sb.set_corner_radius_all(4)
	_hp_bar.add_theme_stylebox_override("background", bg_sb)
	_hp_bar.add_theme_stylebox_override("fill", fill_sb)
	tl_vbox.add_child(_hp_bar)

	_field_label = Label.new()
	_field_label.text = "応接間の野"
	_field_label.add_theme_font_size_override("font_size", 15)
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
	_compass_label.add_theme_font_size_override("font_size", 16)
	_compass_label.add_theme_color_override("font_color", Color("#f8f5ec"))
	c_hbox.add_child(_compass_label)

	# 右上：討伐数・連続撃破数・一時停止ボタン
	var top_right := HBoxContainer.new()
	top_right.name = "TopRight"
	top_right.add_theme_constant_override("separation", 10)
	_safe_container.add_child(top_right)

	var stat_panel := PanelContainer.new()
	stat_panel.add_theme_stylebox_override("panel", tl_style.duplicate())
	top_right.add_child(stat_panel)

	var stat_v := VBoxContainer.new()
	stat_panel.add_child(stat_v)

	_kill_label = Label.new()
	_kill_label.text = "討伐: 0"
	_kill_label.add_theme_font_size_override("font_size", 18)
	_kill_label.add_theme_color_override("font_color", Color("#f8f5ec"))
	stat_v.add_child(_kill_label)

	_combo_label = Label.new()
	_combo_label.text = ""
	_combo_label.add_theme_font_size_override("font_size", 15)
	_combo_label.add_theme_color_override("font_color", Color("#ffd34d"))
	stat_v.add_child(_combo_label)

	_pause_btn = Button.new()
	_pause_btn.text = "一時停止"
	_pause_btn.custom_minimum_size = Vector2(96, 48)
	_pause_btn.add_theme_font_size_override("font_size", 16)
	_pause_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap", 0.02)
		pause_requested.emit()
	)
	top_right.add_child(_pause_btn)

	# お知らせバナー（50体討伐・目印発見・復活時）
	_banner_panel = PanelContainer.new()
	var b_style := StyleBoxFlat.new()
	b_style.bg_color = Color(0.114, 0.102, 0.149, 0.90)
	b_style.border_color = Color("#ffd34d")
	b_style.set_border_width_all(2)
	b_style.set_corner_radius_all(12)
	b_style.set_content_margin_all(14)
	_banner_panel.add_theme_stylebox_override("panel", b_style)
	_banner_panel.visible = false
	_safe_container.add_child(_banner_panel)

	_banner_label = Label.new()
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_label.add_theme_font_size_override("font_size", 22)
	_banner_label.add_theme_color_override("font_color", Color("#fff7dc"))
	_banner_panel.add_child(_banner_label)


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
		top_right.position = Vector2(_safe_container.size.x - 240.0, 14.0)

	_compass_panel.position = Vector2((_safe_container.size.x - 240.0) * 0.5, 14.0)
	_banner_panel.position = Vector2((_safe_container.size.x - 420.0) * 0.5, 108.0)
	_banner_panel.custom_minimum_size = Vector2(420, 56)

	# 仮想スティック（左下）と攻撃・技ボタン（右下）をセーフエリア内へ配置
	_stick_center = Vector2(margin_l + 118.0, vp_size.y - margin_b - 118.0)
	_attack_center = Vector2(vp_size.x - margin_r - 108.0, vp_size.y - margin_b - 108.0)

	# 攻撃ボタンの周りに4つの技ボタンを扇状に配置
	var ring_dist := 116.0
	var angles := [deg_to_rad(-165.0), deg_to_rad(-130.0), deg_to_rad(-95.0), deg_to_rad(-55.0)]
	for i in range(_skill_ids.size()):
		var sid := _skill_ids[i]
		_skill_centers[sid] = _attack_center + Vector2.from_angle(angles[i]) * ring_dist

	_touch_layer.queue_redraw()


func _process(delta: float) -> void:
	if _banner_timer > 0.0:
		_banner_timer -= delta
		if _banner_timer <= 0.0:
			_banner_panel.visible = false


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
	if ev.pressed:
		# 1. 技ボタン判定（先にチェック）
		for sid in _skill_ids:
			var sc: Vector2 = _skill_centers.get(sid, Vector2.ZERO)
			if pos.distance_to(sc) <= SKILL_RADIUS + 10.0:
				skill_pressed.emit(sid)
				_touch_layer.queue_redraw()
				return
		# 2. 攻撃ボタン判定
		if pos.distance_to(_attack_center) <= ATTACK_RADIUS + 16.0:
			_attack_touch_id = ev.index
			_set_attack_held(true)
			return
		# 3. 左下スティック領域（画面左半分・下半分）
		var vp := get_viewport().get_visible_rect().size
		if _stick_touch_id == -1 and pos.x < vp.x * 0.45 and pos.y > vp.y * 0.35:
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
	if ev.pressed:
		for sid in _skill_ids:
			var sc: Vector2 = _skill_centers.get(sid, Vector2.ZERO)
			if pos.distance_to(sc) <= SKILL_RADIUS + 8.0:
				skill_pressed.emit(sid)
				_touch_layer.queue_redraw()
				return
		if pos.distance_to(_attack_center) <= ATTACK_RADIUS + 12.0:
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
	_hp_label.text = "HP %d / %d" % [cur, max_v]
	var r := float(cur) / float(max(max_v, 1))
	_lamp_indicator.color = Color("#ffe7a8").darkened((1.0 - r) * 0.7)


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


func update_skill_cooldown(skill_id: String, remaining: float, total: float) -> void:
	_skill_cd_rem[skill_id] = remaining
	_skill_cd_tot[skill_id] = maxf(total, 0.01)
	_touch_layer.queue_redraw()


func show_banner(text: String, duration: float = 3.2) -> void:
	_banner_label.text = text
	_banner_panel.visible = true
	_banner_timer = duration


func _draw_touch_controls() -> void:
	var font := ThemeDB.fallback_font
	# 1. 左下：丸い仮想スティック
	_touch_layer.draw_circle(_stick_center, STICK_RADIUS, Color(0.114, 0.102, 0.149, 0.42))
	_touch_layer.draw_arc(_stick_center, STICK_RADIUS, 0.0, TAU, 36, Color("#f4f1ea", 0.72), 3.0)
	var knob_pos := _stick_center + _stick_knob_offset
	_touch_layer.draw_circle(knob_pos, STICK_KNOB_RADIUS, Color("#f4f1ea", 0.85))
	_touch_layer.draw_arc(knob_pos, STICK_KNOB_RADIUS, 0.0, TAU, 24, Color("#1d1a26", 0.9), 3.0)

	# 2. 右下：大きい攻撃ボタン
	var atk_col := Color("#e0b64e", 0.95) if _attack_held else Color("#a8434b", 0.85)
	_touch_layer.draw_circle(_attack_center, ATTACK_RADIUS, atk_col)
	_touch_layer.draw_arc(_attack_center, ATTACK_RADIUS, 0.0, TAU, 36, Color("#f4f1ea", 0.92), 3.5)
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

		_touch_layer.draw_circle(sc, SKILL_RADIUS, Color(0.15, 0.14, 0.20, 0.82) if ready else Color(0.08, 0.08, 0.11, 0.72))
		var tex: Texture2D = _skill_icons.get(sid, null)
		if tex != null:
			var r := Rect2(sc - Vector2(24, 24), Vector2(48, 48))
			_touch_layer.draw_texture_rect(tex, r, false, Color.WHITE if ready else Color(0.5, 0.5, 0.5, 0.65))
		_touch_layer.draw_arc(sc, SKILL_RADIUS, 0.0, TAU, 28, Color("#ffd34d", 0.9) if ready else Color("#777282", 0.7), 3.0)

		var sname := String(GameData.skills_by_id.get(sid, {}).get("name", ""))
		if not ready:
			var ratio := clampf(rem / tot, 0.0, 1.0)
			_touch_layer.draw_arc(sc, SKILL_RADIUS - 3.0, -PI * 0.5, -PI * 0.5 + TAU * ratio, 24, Color("#e4484d", 0.9), 4.0)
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
				sc + Vector2(-34, SKILL_RADIUS + 16),
				sname,
				HORIZONTAL_ALIGNMENT_CENTER,
				68,
				13,
				Color("#f8f5ec")
			)
