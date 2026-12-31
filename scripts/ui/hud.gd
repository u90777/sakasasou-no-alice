extends CanvasLayer
## 戦闘・探索の画面表示（HUD）とマルチタッチ操作（仮想スティック＋攻撃＋技4つ）。
## 段階2：レベル・経験値バー・持ち物ボタン(X/60)・確率ボタン・拾得トーストを追加。
## ノッチや丸角を避けるセーフエリア対応、複数指の同時操作に完全対応する。

signal move_vector_changed(vec: Vector2)
signal attack_held_changed(held: bool)
signal skill_pressed(skill_id: String)
signal roll_pressed
signal ult_pressed
signal kit_pressed                       # 技の型を切り替える
signal context_pressed                 # 攻撃ボタンが「話す」などになっている時
signal world_tapped(pos: Vector2)      # 何もない所を押した(そばの人や物に触れる)
signal pause_requested
signal inventory_requested(initial_tab: String)
signal skill_tree_requested
signal menu_pressed

const SOFT := preload("res://scripts/systems/soft.gd")
const SETTINGS_STORE := preload("res://scripts/systems/settings_store.gd")
const SETTINGS := preload("res://scripts/systems/settings_store.gd")
const STICK_RADIUS := 74.0
const STICK_KNOB_RADIUS := 30.0
const ATTACK_RADIUS := 64.0
const SKILL_RADIUS := 39.0
const ROLL_RADIUS := 46.0
const ULT_RADIUS := 44.0
# 攻撃ボタンの中心から見た、ほかのボタンの場所(右手用)
const SKILL_AT := [Vector2(-140, -46), Vector2(-93, -118), Vector2(-14, -147), Vector2(68, -132)]
const ROLL_AT := Vector2(-154, 48)
const ULT_AT := Vector2(-236, -18)
const KIT_AT := Vector2(-240, 71)       # 技の型の切り替え。技を入れ替えると出る
const KIT_RADIUS := 29.0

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

# マルチタッチ追跡（指IDごとに独立管理）
var _touch_layer: Control
var _stick_touch_id: int = -1
var _attack_touch_id: int = -1
var _stick_center: Vector2 = Vector2(145, 565)
var _stick_knob_offset: Vector2 = Vector2.ZERO
var _attack_center: Vector2 = Vector2(1135, 565)
const JOB := preload("res://scripts/systems/job.gd")
const KIT := preload("res://scripts/systems/kit.gd")
const FMT := preload("res://scripts/systems/fmt.gd")
var skill_names: Dictionary = {}       # 職業を変えた時の、技の名前
var _skill_centers: Dictionary = {}
var _skill_ids: Array[String] = ["skill_01", "skill_02", "skill_03", "skill_04"]
var _skill_icons: Dictionary = {}
var _skill_cd_rem: Dictionary = {}
var _skill_cd_tot: Dictionary = {}
var _attack_held: bool = false
var _roll_center: Vector2 = Vector2.ZERO
var _ult_center: Vector2 = Vector2.ZERO
var _stick_home: Vector2 = Vector2(145, 565)
var _icons: Dictionary = {}
var _gauge: float = 0.0
var _roll_left: float = 0.0
var _kit_center: Vector2 = Vector2.ZERO
var kit_on: int = -1                    # -1: ボタンを出さない / 0 / 1: 今の型
var _kit_glow: float = 0.0              # 切り替えた直後
var _roll_total: float = 1.0
var _press: Dictionary = {}             # ボタン -> 押した時の光の残り
var _t: float = 0.0
var context: String = ""                # 攻撃ボタンの代わりに出す言葉
var guide_shown: bool = false           # 道案内が出ている間は、目印の方角を出さない
var _slow_tint: ColorRect
var _chain_label: Label
var _chain_t: float = 0.0
var _mouse_stick_active: bool = false
var _tap_at: Vector2 = Vector2.ZERO
var _tap_ms: int = 0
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
	for k in ["attack", "roll", "ult", "kit", "talk", "look"]:
		_icons[k] = JOB.C.tex("ui_" + k)


func _make_hud_btn_style(border_col: Color = Color("#d9b77a")) -> StyleBox:
	return SOFT.box("btn_on" if border_col == Color("#ffd34d") else "btn", 6)


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "HudRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# ぎりぎりの回避の後、敵がゆっくりの間だけ、画面がうすい青になる(点滅はしない)
	_slow_tint = ColorRect.new()
	_slow_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	_slow_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slow_tint.color = Color(0.3, 0.42, 0.85, 0.0)
	_root.add_child(_slow_tint)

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

	# 左上: 体力を大きく、ほかは小さく
	var tl_style := SOFT.box("panel", 11)
	var top_left := PanelContainer.new()
	top_left.name = "TopLeft"
	top_left.position = Vector2(4, 2)
	top_left.custom_minimum_size = Vector2(316, 0)
	top_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_left.add_theme_stylebox_override("panel", tl_style)
	_safe_container.add_child(top_left)
	var tl_vbox := VBoxContainer.new()
	tl_vbox.add_theme_constant_override("separation", 4)
	top_left.add_child(tl_vbox)

	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 8)
	tl_vbox.add_child(hp_row)
	_lamp_indicator = ColorRect.new()
	_lamp_indicator.custom_minimum_size = Vector2(8, 20)
	_lamp_indicator.color = Color("#ffe7a8")
	hp_row.add_child(_lamp_indicator)
	_level_label = _plain_label(19, Color("#ffd870"), "Lv.1")
	hp_row.add_child(_level_label)
	_field_label = _plain_label(15, Color("#e6dcc8"), "応接間の野")
	_field_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_field_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_field_label.custom_minimum_size = Vector2(200, 0)
	hp_row.add_child(_field_label)

	_hp_bar = _bar(Vector2(294, 24), Color("#241f30"), Color("#e0a83e"), 7)
	_hp_bar.max_value = 100
	_hp_bar.value = 100
	tl_vbox.add_child(_hp_bar)
	_hp_label = _plain_label(17, Color("#ffffff"), "100 / 100")
	_hp_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hp_label.add_theme_constant_override("outline_size", 6)
	_hp_label.add_theme_color_override("font_outline_color", Color("#1d1a26"))
	_hp_bar.add_child(_hp_label)

	var exp_row := HBoxContainer.new()
	exp_row.add_theme_constant_override("separation", 6)
	tl_vbox.add_child(exp_row)
	_exp_bar = _bar(Vector2(190, 7), Color("#1d2330"), Color("#6eb4ff"), 3)
	_exp_bar.max_value = 250
	_exp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	exp_row.add_child(_exp_bar)
	_exp_label = _plain_label(13, Color("#b8d4f5"), "次まで 250")
	exp_row.add_child(_exp_label)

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

	# 右上: 絵のボタン4つ(持ち物、ワープ、寝台、メニュー)は hud_extra.gd が並べる
	var top_right := HBoxContainer.new()
	top_right.name = "TopRight"
	top_right.alignment = BoxContainer.ALIGNMENT_END
	top_right.add_theme_constant_override("separation", 8)
	_safe_container.add_child(top_right)
	_bag_btn = icon_button("bag", "持ち物", func() -> void: inventory_requested.emit("gear"))
	top_right.add_child(_bag_btn)
	_pause_btn = icon_button("menu", "メニュー", func() -> void: menu_pressed.emit())

	# 倒した数は「集めた物」の画面で見る。ここでは、続けて倒した数だけを大きく出す
	_kill_label = _plain_label(17, Color("#f8f5ec"), "討伐: 0")
	_kill_label.visible = false
	_safe_container.add_child(_kill_label)
	_combo_label = _plain_label(38, Color("#ffd34d"), "")
	_combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_combo_label.add_theme_constant_override("outline_size", 10)
	_combo_label.add_theme_color_override("font_outline_color", Color("#1d1a26"))
	_combo_label.size = Vector2(240, 52)
	_combo_label.pivot_offset = Vector2(240, 26)
	_safe_container.add_child(_combo_label)

	# お知らせバナー（レベルアップ・伝説ドロップ・50体討伐・目印発見・復活時）
	_banner_panel = PanelContainer.new()
	var b_style := SOFT.box("panel", 13)
	_banner_panel.add_theme_stylebox_override("panel", b_style)
	_banner_panel.visible = false
	_safe_container.add_child(_banner_panel)

	_banner_label = Label.new()
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner_label.add_theme_font_size_override("font_size", 17)
	_banner_label.add_theme_color_override("font_color", Color("#fff7dc"))
	_banner_panel.add_child(_banner_label)

	# 下部中央：拾得トースト（素材・装備）
	_toast_panel = PanelContainer.new()
	var t_style := SOFT.box("card", 9)
	_toast_panel.add_theme_stylebox_override("panel", t_style)
	_toast_panel.visible = false
	_safe_container.add_child(_toast_panel)

	_toast_label = Label.new()
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 15)
	_toast_label.add_theme_color_override("font_color", Color("#f8f3e4"))
	_toast_panel.add_child(_toast_label)


static func _plain_label(size: int, col: Color, text: String = "") -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


static func _bar(sz: Vector2, bg: Color, fill: Color, radius: int) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = sz
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if sz.y >= 18.0:
		b.add_theme_stylebox_override("background", SOFT.box("slot", 0))
		b.add_theme_stylebox_override("fill", SOFT.box("fill", 0, fill))
		return b
	for x in [["background", bg], ["fill", fill]]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = x[1]
		sb.set_corner_radius_all(radius)
		b.add_theme_stylebox_override(x[0], sb)
	return b


## 絵と短い言葉のボタン。押す所は、指で押しやすい大きさにする
func icon_button(icon: String, text: String, cb: Callable, border: Color = Color("#d9b77a")) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(74, 66)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", _make_hud_btn_style(border))
	b.add_theme_stylebox_override("hover", _make_hud_btn_style(border))
	b.add_theme_stylebox_override("pressed", SOFT.box("btn_down", 6))
	var pic := TextureRect.new()
	pic.name = "Pic"
	pic.texture = JOB.C.tex("ui_" + icon)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.position = Vector2(19, 4)
	pic.size = Vector2(36, 36)
	b.add_child(pic)
	var l := _plain_label(14, Color("#fff6e0"), text)
	l.name = "Text"
	l.position = Vector2(0, 41)
	l.size = Vector2(74, 20)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_child(l)
	b.draw.connect(func() -> void:
		var n := String(b.get_meta("badge", ""))
		if n != "":
			b.draw_circle(Vector2(66, 8), 12.0, Color("#1d1a26"))
			b.draw_circle(Vector2(66, 8), 10.0, Color("#d9626a"))
			b.draw_string(ThemeDB.fallback_font, Vector2(56, 13), n, HORIZONTAL_ALIGNMENT_CENTER, 20, 14, Color.WHITE))
	b.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap", 0.02)
		cb.call())
	return b


static func set_badge(b: Button, n: String) -> void:
	if String(b.get_meta("badge", "")) != n:
		b.set_meta("badge", n)
		b.queue_redraw()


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
		top_right.position = Vector2(_safe_container.size.x - 320.0, 136.0)
		top_right.size = Vector2(320.0, 66.0)
	_combo_label.position = Vector2(_safe_container.size.x - 250.0, 214.0)

	_compass_panel.position = Vector2((_safe_container.size.x - 250.0) * 0.5, 12.0)
	# お知らせは、戦いの邪魔にならないよう、上のふちの空いた所に出す
	var bw := clampf(_safe_container.size.x - 332.0 - 540.0, 340.0, 560.0)
	_banner_panel.position = Vector2(332.0, 2.0)
	_banner_panel.size = Vector2(bw, 54)
	_banner_panel.custom_minimum_size = Vector2(bw, 54)
	_toast_panel.position = Vector2((_safe_container.size.x - 360.0) * 0.5, _safe_container.size.y - 68.0)
	_toast_panel.custom_minimum_size = Vector2(360, 38)

	# 設定: 左右の入れ替え、ボタンの大きさと高さ
	_left = bool(SETTINGS.fetch("left_handed"))
	_k = clampf(float(SETTINGS.fetch("button_size")), 0.8, 1.4)
	margin_b += float(SETTINGS.fetch("button_raise")) * 90.0
	# 仮想スティック（左下）と攻撃・技ボタン（右下）をセーフエリア内へ配置
	_stick_home = Vector2(margin_l + 124.0, vp_size.y - margin_b - 118.0)
	_attack_center = Vector2(vp_size.x - margin_r - 112.0 * _k, vp_size.y - margin_b - 100.0 * _k)
	if _left:
		_stick_home.x = vp_size.x - margin_r - 124.0
		_attack_center.x = margin_l + 112.0 * _k
	_stick_center = _stick_home
	for i in range(_skill_ids.size()):
		_skill_centers[_skill_ids[i]] = _attack_center + _side(SKILL_AT[i])
	_roll_center = _attack_center + _side(ROLL_AT)
	_ult_center = _attack_center + _side(ULT_AT)
	_kit_center = _attack_center + _side(KIT_AT)
	_touch_layer.queue_redraw()
	laid_out.emit()


## 右手用の位置を、左利き用と大きさの設定に合わせる
func _side(v: Vector2) -> Vector2:
	return Vector2(-v.x if _left else v.x, v.y) * _k


func _on_blocking(pos: Vector2) -> bool:
	for c in blocking_controls:
		if is_instance_valid(c) and c.is_visible_in_tree() and c.get_global_rect().has_point(pos):
			return true
	return false


func _process(delta: float) -> void:
	_t += delta
	var redraw := false
	for k in _press.keys():
		_press[k] = float(_press[k]) - delta * 6.0
		redraw = true
		if float(_press[k]) <= 0.0:
			_press.erase(k)
	if _kit_glow > 0.0:
		_kit_glow = maxf(0.0, _kit_glow - delta / 2.5)
		_touch_layer.queue_redraw()
	if _roll_left > 0.0:
		_roll_left = maxf(0.0, _roll_left - delta)
		redraw = true
	if redraw or _gauge >= 100.0:
		_touch_layer.queue_redraw()
	if _chain_t > 0.0:
		_chain_t -= delta
		_combo_label.scale = _combo_label.scale.move_toward(Vector2.ONE, delta * 4.0)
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
		if _press_button(pos):
			return
		# 攻撃ボタン
		if pos.distance_to(_attack_center) <= ATTACK_RADIUS * _k + 14.0:
			if context != "":
				_press["attack"] = 1.0
				context_pressed.emit()
				return
			_attack_touch_id = ev.index
			_set_attack_held(true)
			return
		# 左下の広い所は、どこを押してもスティックになる
		var vp := get_viewport().get_visible_rect().size
		if _stick_touch_id == -1 and (pos.x > vp.x * 0.55 if _left else pos.x < vp.x * 0.45) and pos.y > vp.y * 0.35:
			_stick_touch_id = ev.index
			if pos.distance_to(_stick_home) > STICK_RADIUS * 1.25:
				_stick_center = pos      # 指を置いた所が、スティックの真ん中になる
			_update_stick(pos)
			_tap_at = pos
			_tap_ms = Time.get_ticks_msec()
			return
		world_tapped.emit(pos)
	else:
		if ev.index == _stick_touch_id:
			_stick_touch_id = -1
			_stick_knob_offset = Vector2.ZERO
			_stick_center = _stick_home
			move_vector_changed.emit(Vector2.ZERO)
			_touch_layer.queue_redraw()
			if pos.distance_to(_tap_at) < 14.0 and Time.get_ticks_msec() - _tap_ms < 260:
				world_tapped.emit(pos)   # 歩かずに、ちょんと押しただけ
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
		if _press_button(pos):
			return
		if pos.distance_to(_attack_center) <= ATTACK_RADIUS * _k + 12.0:
			if context != "":
				context_pressed.emit()
				return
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


## 技、回避、大技のボタン。いちばん近いボタンだけを押す
func _press_button(pos: Vector2) -> bool:
	var best := ""
	var bd := 1e9
	for sid in _skill_ids:
		var d := pos.distance_to(_skill_centers.get(sid, Vector2.ZERO)) - SKILL_RADIUS * _k
		if d < bd:
			bd = d
			best = sid
	for x in [["roll", _roll_center, ROLL_RADIUS], ["ult", _ult_center, ULT_RADIUS], ["kit", _kit_center, KIT_RADIUS]]:
		if x[0] == "kit" and kit_on < 0:
			continue
		var d := pos.distance_to(x[1]) - float(x[2]) * _k
		if d < bd:
			bd = d
			best = String(x[0])
	if bd > 10.0 or pos.distance_to(_attack_center) - ATTACK_RADIUS * _k < bd:
		return false
	_press[best] = 1.0
	match best:
		"roll":
			roll_pressed.emit()
		"ult":
			ult_pressed.emit()
		"kit":
			kit_pressed.emit()
		_:
			skill_pressed.emit(best)
	_touch_layer.queue_redraw()
	return true


func _update_stick(pos: Vector2) -> void:
	# 指が輪の外へ出たら、輪のほうが付いてくる
	var over := pos.distance_to(_stick_center) - STICK_RADIUS * 1.35
	if over > 0.0 and _stick_touch_id != -1:
		_stick_center = _stick_center.move_toward(pos, over)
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
	_stick_center = _stick_home
	_set_attack_held(false)
	move_vector_changed.emit(Vector2.ZERO)
	_touch_layer.queue_redraw()


func update_hp(cur: int, max_v: int) -> void:
	_hp_bar.max_value = max(max_v, 1)
	_hp_bar.value = cur
	_hp_label.text = "%s / %s" % [FMT.num(cur), FMT.num(max_v)]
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
	var full := count >= capacity
	var l: Label = _bag_btn.get_node("Text")
	l.text = "いっぱい" if full else "持ち物"
	l.add_theme_color_override("font_color", Color("#ff9a9a") if full else Color("#fff6e0"))


func update_kills(kills: int, combo: int) -> void:
	_kill_label.text = "討伐: %d" % kills
	_combo_label.text = ("%d 連続" % combo) if combo >= 2 else ""
	if combo >= 2:
		_chain_t = 1.0
		_combo_label.scale = Vector2(1.5, 1.5) if combo % 10 == 0 else Vector2(1.2, 1.2)


func update_gauge(v: float) -> void:
	if (v >= 100.0) != (_gauge >= 100.0) and v >= 100.0:
		AudioManager.play_sfx("landmark_found", 0.0, -6.0)
	_gauge = v
	_touch_layer.queue_redraw()


func update_roll(sec: float) -> void:
	_roll_left = sec
	_roll_total = maxf(sec, 0.01)
	_touch_layer.queue_redraw()


func set_slow(on: bool) -> void:
	var a := move_toward(_slow_tint.color.a, 0.2 if on else 0.0, 0.02)
	if a != _slow_tint.color.a:
		_slow_tint.color.a = a


## そばに人や物があって、敵がいない時は、攻撃ボタンが「話す」「調べる」になる
func set_context(text: String) -> void:
	if text != context:
		context = text
		if text != "" and _attack_held:
			_attack_touch_id = -1
			_set_attack_held(false)
		_touch_layer.queue_redraw()


func update_field_name(field_name: String) -> void:
	_field_label.text = field_name


func update_compass(has_target: bool, clock_hour: int, angle_rad: float, dist_px: float) -> void:
	_compass_panel.visible = has_target and not guide_shown
	if has_target:
		_compass_arrow.rotation = angle_rad
		var sec := int(round(dist_px / maxf(float(GameData.get_player_stat("speed", 180)), 1.0)))
		_compass_label.text = "%d時の方角に目印（徒歩%d秒）" % [clock_hour, sec]


## 職業に合わせて、技の名前と絵を変える
func set_job(ps: RefCounted) -> void:
	kit_on = KIT.on(ps) if KIT.has_two(ps) else -1
	skill_names.clear()
	_load_skill_icons()
	for sid in _skill_ids:
		skill_names[sid] = String(JOB.skill(ps, sid).get("name", ""))
		var ic := JOB.icon(ps, sid)
		if ic != "":
			_skill_icons[sid] = JOB.C.tex(ic)
	_touch_layer.queue_redraw()


## 型を切り替えた
func kit_changed(ps: RefCounted) -> void:
	set_job(ps)
	_kit_glow = 1.0
	for sid in _skill_ids:
		_press[sid] = 0.6


func update_skill_cooldown(skill_id: String, remaining: float, total: float) -> void:
	_skill_cd_rem[skill_id] = remaining
	_skill_cd_tot[skill_id] = maxf(total, 0.01)
	_touch_layer.queue_redraw()


## 知らなくても困らないお知らせ。設定で「全部出す」を選んだ時だけ出す(最初は出さない)
func whisper(text: String, color: Color = Color("#f8f3e4"), duration: float = 2.2) -> void:
	if int(SETTINGS_STORE.fetch("notes")) == 1:
		show_toast(text.replace("\n", " "), color, duration)


func show_banner(text: String, duration: float = 3.2) -> void:
	_banner_label.text = text
	_banner_panel.visible = true
	# 折り返しの高さは、幅が決まった後でないと正しく出ない
	var bw := _banner_panel.custom_minimum_size.x
	_banner_label.custom_minimum_size = Vector2(bw - 40.0, 0)
	_banner_label.size.x = bw - 40.0
	_banner_panel.size = Vector2(bw, 54)
	_banner_panel.set_deferred("size", Vector2(bw, 54))
	_banner_timer = duration


func show_toast(text: String, color: Color = Color("#f8f3e4"), duration: float = 2.2) -> void:
	_toast_label.text = text
	_toast_label.add_theme_color_override("font_color", color)
	_toast_panel.visible = true
	_toast_timer = duration


func _draw_touch_controls() -> void:
	var L := _touch_layer
	# スティック
	SOFT.disc(L, _stick_center, STICK_RADIUS, Color(0.12, 0.10, 0.17, 0.50), Color(1, 1, 1, 0.72))
	for i in range(4):
		var d := Vector2.from_angle(PI * 0.5 * float(i))
		var q := _stick_center + d * (STICK_RADIUS - 14.0)
		L.draw_colored_polygon(PackedVector2Array([q + d * 7.0, q + d.orthogonal() * 6.0, q - d.orthogonal() * 6.0]), Color("#e0bc72", 0.7))
	var knob := _stick_center + _stick_knob_offset
	SOFT.disc(L, knob, STICK_KNOB_RADIUS, Color("#cfc3ab", 0.97), Color(1, 1, 1, 0.9))

	# 攻撃(そばに人や物があれば、話す、調べる)
	var ar := ATTACK_RADIUS * _k * (0.93 if _attack_held or _press.has("attack") else 1.0)
	var act := context != ""
	SOFT.disc(L, _attack_center, ar, Color("#3f7d62", 0.98) if act else (Color("#e0626c", 1.0) if _attack_held else Color("#a8343f", 0.98)))
	var pic: Texture2D = _icons.get(("talk" if context == "話す" else "look") if act else "attack", null)
	var ps := 64.0 * _k
	if pic != null:
		L.draw_texture_rect(pic, Rect2(_attack_center + Vector2(-ps * 0.5, -ps * 0.5 - 9.0 * _k), Vector2(ps, ps)), false)
	_word(_attack_center + Vector2(0, 41.0 * _k), context if act else "攻撃", 18)

	# 技
	for sid in _skill_ids:
		var rem := float(_skill_cd_rem.get(sid, 0.0))
		_round(_skill_centers.get(sid, Vector2.ZERO), SKILL_RADIUS, _skill_icons.get(sid, null), String(skill_names.get(sid, GameData.skills_by_id.get(sid, {}).get("name", ""))), rem, float(_skill_cd_tot.get(sid, 1.0)), sid)
	_round(_roll_center, ROLL_RADIUS, _icons.get("roll", null), "回避", _roll_left if _roll_left > 0.05 else 0.0, _roll_total, "roll")

	# 技の型の切り替え。直後の1つ目の技が強い間は、輪が減っていく
	if kit_on >= 0:
		var kr := KIT_RADIUS * _k
		_round(_kit_center, KIT_RADIUS, null, "型%d" % (kit_on + 1), 0.0, 1.0, "kit")
		var kt: Texture2D = _icons.get("kit", null)
		if kt != null:
			var ks := kr * 1.45
			L.draw_texture_rect(kt, Rect2(_kit_center - Vector2(ks, ks) * 0.5 - Vector2(0, 3), Vector2(ks, ks)), false)
		if _kit_glow > 0.0:
			L.draw_arc(_kit_center, kr + 4.0, -PI * 0.5, -PI * 0.5 + TAU * _kit_glow, 32, Color("#ffd34d"), 5.0)

	# 大技。ふちの輪がいっぱいになると使える
	var full := _gauge >= 100.0
	var ur := ULT_RADIUS * _k * (0.93 if _press.has("ult") else 1.0)
	if full:
		SOFT.blob(L, _ult_center, ur * 1.9 + 5.0 * sin(_t * 3.0), Color("#ffd34d", 0.75))
	SOFT.disc(L, _ult_center, ur, Color("#6a4a9c", 0.98) if full else Color(0.15, 0.13, 0.2, 0.8), Color(1, 1, 1, 1.0 if full else 0.0))
	var ut: Texture2D = _icons.get("ult", null)
	var us := 50.0 * _k
	if ut != null:
		L.draw_texture_rect(ut, Rect2(_ult_center - Vector2(us, us) * 0.5, Vector2(us, us)), false, Color.WHITE if full else Color(0.6, 0.6, 0.68, 0.7))
	L.draw_arc(_ult_center, ur, 0.0, TAU, 32, Color("#777282", 0.6), 4.0)
	if _gauge > 0.5:
		L.draw_arc(_ult_center, ur, -PI * 0.5, -PI * 0.5 + TAU * _gauge / 100.0, 40, Color("#ffd34d"), 6.0)
	_word(_ult_center + Vector2(0, ur + 4.0), "大技" if full else "%d%%" % int(_gauge), 15)


func _word(at: Vector2, text: String, size: int) -> void:
	var f := ThemeDB.fallback_font
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := at + Vector2(-w * 0.5, float(size) * 0.36)
	_touch_layer.draw_string_outline(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 7, Color("#1d1a26"))
	_touch_layer.draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color("#fffaf0"))


func _round(c: Vector2, base_r: float, tex: Texture2D, text: String, rem: float, tot: float, key: String) -> void:
	var L := _touch_layer
	var ready := rem <= 0.01
	var r := base_r * _k * (0.92 if _press.has(key) else 1.0)
	SOFT.disc(L, c, r, Color("#6d5580", 0.98) if _press.has(key) else (Color(0.24, 0.19, 0.34, 0.97) if ready else Color(0.10, 0.10, 0.14, 0.85)), Color(1, 1, 1, 0.0))
	if tex != null:
		var tone := Color.WHITE if ready else Color(0.42, 0.42, 0.5, 0.8)
		if key == "roll":
			var q := r * 1.3
			L.draw_texture_rect(tex, Rect2(c - Vector2(q, q) * 0.5, Vector2(q, q)), false, tone)
		else:
			SOFT.medal(L, tex, c, r * 0.95, tone)
	if not ready:
		# 待ち時間は、時計の針のように減っていく影で見せる
		var pts := PackedVector2Array([c])
		var k := clampf(rem / maxf(tot, 0.01), 0.0, 1.0)
		for i in range(25):
			pts.append(c + Vector2.from_angle(-PI * 0.5 - TAU * k * float(i) / 24.0) * (r - 1.0))
		if k > 0.02:
			L.draw_colored_polygon(pts, Color(0.02, 0.02, 0.05, 0.55))
	SOFT.disc(L, c, r, Color(0, 0, 0, 0), Color.WHITE if ready else Color(0.55, 0.55, 0.62, 0.8))
	if not ready and key != "roll":
		_word(c, "%d" % int(ceil(rem)) if rem >= 1.0 else "%.1f" % rem, 24)
	elif text != "":
		_word(c + Vector2(0, r - 1.0), text, 14)
