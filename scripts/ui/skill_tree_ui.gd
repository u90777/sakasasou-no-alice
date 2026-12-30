extends CanvasLayer
## 段階3の「技の樹」画面（10個の節・22本の枝、育てるほど下へ伸びる逆さの樹）。
## 枝分かれ(節6・7・8・9)は2つの違いを動く図で見せてから選べ、いつでも無料で振り直せる。
## 真ん中の穴と最後の1点の欠けは見た目だけ置き、説明や固有名は一切画面に出さない。

signal closed

const JOB := preload("res://scripts/systems/job.gd")
const SKILL_TREE_SYS := preload("res://scripts/systems/skill_tree_system.gd")

var _state: RefCounted = null
var _root: Control
var _tree_canvas: Control
var _points_label: Label
var _node_title: Label
var _node_desc: RichTextLabel
var _action_box: VBoxContainer
var _preview_wrap: VBoxContainer
var _preview_left: Control
var _preview_right: Control
var _selected_node_id: int = 1
var _anim_t: float = 0.0


func _ready() -> void:
	layer = 32
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	visible = false


func bind_state(state: RefCounted) -> void:
	_state = state
	if _state != null and not _state.state_changed.is_connected(_refresh_if_open):
		_state.state_changed.connect(_refresh_if_open)


func open_tree() -> void:
	visible = true
	get_tree().paused = true
	refresh_all()


func close_tree() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = false
	closed.emit()


func is_open() -> bool:
	return visible


func _refresh_if_open() -> void:
	if visible:
		refresh_all()


func _process(delta: float) -> void:
	if not visible:
		return
	_anim_t += delta
	if _tree_canvas != null:
		_tree_canvas.queue_redraw()
	if _preview_left != null and _preview_left.visible:
		_preview_left.queue_redraw()
	if _preview_right != null and _preview_right.visible:
		_preview_right.queue_redraw()


func _make_style(bg: Color, border: Color, rad: int = 10, bw: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(rad)
	sb.set_content_margin_all(10)
	return sb


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "SkillTreeRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.05, 0.04, 0.08, 0.82)
	_root.add_child(backdrop)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	_root.add_child(margin)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_style(Color(0.10, 0.09, 0.14, 0.97), Color("#d9b77a"), 14, 2))
	margin.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	# ヘッダー
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	vbox.add_child(hdr)

	var title := Label.new()
	title.text = "技の成長"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color("#fff6e0"))
	hdr.add_child(title)

	_points_label = Label.new()
	_points_label.text = "残り 0 点"
	_points_label.add_theme_font_size_override("font_size", 18)
	_points_label.add_theme_color_override("font_color", Color("#ffd870"))
	hdr.add_child(_points_label)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(sp)

	var respec_btn := Button.new()
	respec_btn.text = "振り直す（無料）"
	respec_btn.custom_minimum_size = Vector2(156, 40)
	respec_btn.add_theme_font_size_override("font_size", 15)
	respec_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap", 0.02)
		if not _state.skill_ranks.is_empty():
			_state.respecs += 1
		SKILL_TREE_SYS.respec_free(_state)
		refresh_all()
	)
	hdr.add_child(respec_btn)

	var close_btn := Button.new()
	close_btn.text = "閉じる"
	close_btn.custom_minimum_size = Vector2(96, 40)
	close_btn.add_theme_font_size_override("font_size", 15)
	close_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap", 0.02)
		close_tree()
	)
	hdr.add_child(close_btn)

	# 本文：左=逆さの樹キャンバス、右=節の詳細＋動く枝プレビュー
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	vbox.add_child(body)

	var canvas_panel := PanelContainer.new()
	canvas_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas_panel.size_flags_stretch_ratio = 1.15
	canvas_panel.add_theme_stylebox_override("panel", _make_style(Color(0.08, 0.07, 0.11, 0.96), Color("#5c4e43"), 12, 1))
	body.add_child(canvas_panel)

	_tree_canvas = Control.new()
	_tree_canvas.name = "InvertedTreeCanvas"
	_tree_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tree_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree_canvas.draw.connect(_draw_tree)
	_tree_canvas.gui_input.connect(_on_tree_input)
	canvas_panel.add_child(_tree_canvas)

	var right_panel := PanelContainer.new()
	right_panel.custom_minimum_size = Vector2(440, 0)
	right_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_panel.add_theme_stylebox_override("panel", _make_style(Color(0.14, 0.11, 0.18, 0.95), Color("#c2a062"), 12, 1))
	body.add_child(right_panel)

	var r_vbox := VBoxContainer.new()
	r_vbox.add_theme_constant_override("separation", 8)
	right_panel.add_child(r_vbox)

	_node_title = Label.new()
	_node_title.text = "足元"
	_node_title.add_theme_font_size_override("font_size", 20)
	_node_title.add_theme_color_override("font_color", Color("#ffe7a8"))
	r_vbox.add_child(_node_title)

	_node_desc = RichTextLabel.new()
	_node_desc.bbcode_enabled = true
	_node_desc.fit_content = true
	_node_desc.scroll_active = false
	_node_desc.add_theme_font_size_override("normal_font_size", 14)
	r_vbox.add_child(_node_desc)

	# 枝分かれ用の動く比較図（2つを横並びでアニメーション表示）
	_preview_wrap = VBoxContainer.new()
	_preview_wrap.visible = false
	_preview_wrap.add_theme_constant_override("separation", 6)
	r_vbox.add_child(_preview_wrap)

	var pv_hdr := Label.new()
	pv_hdr.text = "2つの枝の違い（動きの見本）"
	pv_hdr.add_theme_font_size_override("font_size", 14)
	pv_hdr.add_theme_color_override("font_color", Color("#d9d0bd"))
	_preview_wrap.add_child(pv_hdr)

	var pv_row := HBoxContainer.new()
	pv_row.add_theme_constant_override("separation", 10)
	_preview_wrap.add_child(pv_row)

	var left_box := PanelContainer.new()
	left_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_box.custom_minimum_size = Vector2(0, 128)
	left_box.add_theme_stylebox_override("panel", _make_style(Color(0.08, 0.08, 0.12, 0.95), Color("#6eb4ff"), 8, 1))
	pv_row.add_child(left_box)
	_preview_left = Control.new()
	_preview_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview_left.draw.connect(func() -> void: _draw_branch_preview(_preview_left, _selected_node_id, 0))
	left_box.add_child(_preview_left)

	var right_box := PanelContainer.new()
	right_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_box.custom_minimum_size = Vector2(0, 128)
	right_box.add_theme_stylebox_override("panel", _make_style(Color(0.08, 0.08, 0.12, 0.95), Color("#f5c25b"), 8, 1))
	pv_row.add_child(right_box)
	_preview_right = Control.new()
	_preview_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview_right.draw.connect(func() -> void: _draw_branch_preview(_preview_right, _selected_node_id, 1))
	right_box.add_child(_preview_right)

	var sp2 := Control.new()
	sp2.size_flags_vertical = Control.SIZE_EXPAND_FILL
	r_vbox.add_child(sp2)

	_action_box = VBoxContainer.new()
	_action_box.add_theme_constant_override("separation", 8)
	r_vbox.add_child(_action_box)


func refresh_all() -> void:
	if _state == null:
		return
	var avail: int = SKILL_TREE_SYS.get_available_points(_state)
	var spent: int = SKILL_TREE_SYS.get_spent_points(_state)
	var total: int = SKILL_TREE_SYS.get_total_points_for_level(_state.level) + int(_state.bonus_points)
	_points_label.text = "　%s　残り %d 点（使用 %d / %d）" % [String(JOB.data(String(_state.job)).get("name", "")), avail, spent, total]
	_refresh_selected_node()
	if _tree_canvas != null:
		_tree_canvas.queue_redraw()


func _refresh_selected_node() -> void:
	var nd: Dictionary = JOB.node(_state, _selected_node_id)
	if nd.is_empty():
		return
	var cur_rank: int = int(_state.skill_ranks.get(_selected_node_id, 0))
	var is_br: bool = SKILL_TREE_SYS.is_branch_node(_selected_node_id)
	_node_title.text = "%s（%d / 2）" % [String(nd.get("name", "")), cur_rank]

	var lines: PackedStringArray = PackedStringArray()
	if is_br:
		var r1_arr: Array = nd.get("rank_1", [])
		lines.append("[color=#f2d08a]1段階目（どちらか1つを選ぶ）：[/color]")
		if r1_arr.size() >= 1:
			lines.append("  [color=#8ec8ff]① %s[/color]" % String(r1_arr[0]))
		if r1_arr.size() >= 2:
			lines.append("  [color=#ffd870]② %s[/color]" % String(r1_arr[1]))
		lines.append("[color=#f2d08a]2段階目：[/color]%s" % String(nd.get("rank_2", "")))
		if cur_rank >= 1:
			var ch: int = int(_state.skill_branches.get(_selected_node_id, 0))
			var chosen_txt: String = String(r1_arr[ch]) if ch < r1_arr.size() else ""
			lines.append("\n[color=#6ef09e]選択中：%s[/color]" % chosen_txt)
	else:
		lines.append("[color=#f2d08a]1段階目：[/color]%s" % String(nd.get("rank_1", "")))
		lines.append("[color=#f2d08a]2段階目：[/color]%s" % String(nd.get("rank_2", "")))

	_node_desc.text = "\n".join(lines)
	_preview_wrap.visible = is_br

	for c in _action_box.get_children():
		c.queue_free()

	var can_up: bool = SKILL_TREE_SYS.can_invest(_selected_node_id, _state, GameData)
	if cur_rank >= 2:
		var done_l := Label.new()
		done_l.text = "この節は最大まで育っています。"
		done_l.add_theme_font_size_override("font_size", 15)
		done_l.add_theme_color_override("font_color", Color("#6ef09e"))
		_action_box.add_child(done_l)
	elif is_br and cur_rank == 0:
		var r1_arr: Array = nd.get("rank_1", ["枝1", "枝2"])
		for idx in range(mini(2, r1_arr.size())):
			var short_name: String = String(r1_arr[idx]).split(":")[0]
			var btn := Button.new()
			btn.text = "① %s を選ぶ（1点）" % short_name if idx == 0 else "② %s を選ぶ（1点）" % short_name
			btn.custom_minimum_size = Vector2(0, 44)
			btn.add_theme_font_size_override("font_size", 15)
			btn.disabled = not can_up
			var choice_idx: int = idx
			btn.pressed.connect(func() -> void:
				if SKILL_TREE_SYS.invest(_selected_node_id, _state, GameData, choice_idx):
					AudioManager.play_sfx("level_up", 0.03)
					refresh_all()
			)
			_action_box.add_child(btn)
	else:
		var btn := Button.new()
		btn.text = "この節を育てる（1点）"
		btn.custom_minimum_size = Vector2(0, 48)
		btn.add_theme_font_size_override("font_size", 16)
		btn.disabled = not can_up
		btn.pressed.connect(func() -> void:
			if SKILL_TREE_SYS.invest(_selected_node_id, _state, GameData):
				AudioManager.play_sfx("level_up", 0.03)
				refresh_all()
		)
		_action_box.add_child(btn)
		if not can_up and SKILL_TREE_SYS.get_available_points(_state) > 0:
			var hint := Label.new()
			hint.text = "つながっている節を1段階以上育てると解放されます。"
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			hint.add_theme_font_size_override("font_size", 13)
			hint.add_theme_color_override("font_color", Color("#b8afa2"))
			_action_box.add_child(hint)


func _node_screen_pos(node_id: int) -> Vector2:
	var sz: Vector2 = _tree_canvas.size
	var norm: Vector2 = SKILL_TREE_SYS.NODE_POSITIONS.get(node_id, Vector2(0.5, 0.5))
	return Vector2(norm.x * sz.x, norm.y * sz.y)


func _on_tree_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		var click: Vector2 = ev.position
		for nid in SKILL_TREE_SYS.NODE_POSITIONS.keys():
			var p := _node_screen_pos(int(nid))
			if click.distance_to(p) <= 34.0:
				AudioManager.play_sfx("ui_tap", 0.02)
				_selected_node_id = int(nid)
				refresh_all()
				return


func _draw_tree() -> void:
	if _state == null:
		return
	var sz: Vector2 = _tree_canvas.size
	if sz.x < 20.0 or sz.y < 20.0:
		return
	var font := ThemeDB.fallback_font

	# 1. 22本の枝を描画（育つほど下へ金色の線が伸びる）
	var links: Array = GameData.skill_tree_data.get("links", [])
	for pair in links:
		if not (pair is Array) or pair.size() < 2:
			continue
		var a: int = int(pair[0])
		var b: int = int(pair[1])
		var pa := _node_screen_pos(a)
		var pb := _node_screen_pos(b)
		var ra: int = int(_state.skill_ranks.get(a, 0))
		var rb: int = int(_state.skill_ranks.get(b, 0))
		var col := Color("#3d3548", 0.72)
		var width := 2.4
		if ra > 0 and rb > 0:
			col = Color("#f0c66c", 0.92)
			width = 4.2
		elif ra > 0 or rb > 0:
			col = Color("#8f7c5c", 0.85)
			width = 3.0
		_tree_canvas.draw_line(pa, pb, col, width, true)

	# 2. 真ん中の穴（見た目だけ置き、この段階では説明を一切出さない）
	var hole_p := Vector2(SKILL_TREE_SYS.CENTER_HOLE_POS.x * sz.x, SKILL_TREE_SYS.CENTER_HOLE_POS.y * sz.y)
	_tree_canvas.draw_circle(hole_p, 16.0, Color(0.02, 0.02, 0.04, 0.96))
	_tree_canvas.draw_arc(hole_p, 17.0, 0.0, TAU, 24, Color("#494058", 0.65), 1.8)

	# 3. 10個の節を描画
	for nid_v in SKILL_TREE_SYS.NODE_POSITIONS.keys():
		var nid: int = int(nid_v)
		var p := _node_screen_pos(nid)
		var rank: int = int(_state.skill_ranks.get(nid, 0))
		var can_up: bool = SKILL_TREE_SYS.can_invest(nid, _state, GameData)
		var is_sel: bool = (nid == _selected_node_id)
		var r: float = 25.0 if SKILL_TREE_SYS.is_branch_node(nid) else 22.0

		var fill := Color("#1c1724")
		var border := Color("#635970")
		if rank >= 2:
			fill = Color("#4a3a1f")
			border = Color("#ffd870")
		elif rank == 1:
			fill = Color("#283938")
			border = Color("#74dfb4")
		elif can_up:
			fill = Color("#252035")
			border = Color("#c8b68c")

		if is_sel:
			_tree_canvas.draw_arc(p, r + 6.0, 0.0, TAU, 28, Color("#fff4cc", 0.92), 2.5)
		_tree_canvas.draw_circle(p, r, fill)
		_tree_canvas.draw_arc(p, r, 0.0, TAU, 28, border, 3.0)

		var nd: Dictionary = JOB.node(_state, nid)
		var nm: String = String(nd.get("name", str(nid)))
		_tree_canvas.draw_string(font, p + Vector2(-18, 5), "%d/2" % rank, HORIZONTAL_ALIGNMENT_CENTER, 36, 13, Color("#fff6e0"))
		_tree_canvas.draw_string(font, p + Vector2(-46, r + 15), nm, HORIZONTAL_ALIGNMENT_CENTER, 92, 12, Color("#ebe3d2"))


func _draw_branch_preview(ctrl: Control, node_id: int, branch_idx: int) -> void:
	var sz: Vector2 = ctrl.size
	if sz.x < 10.0 or sz.y < 10.0:
		return
	var font := ThemeDB.fallback_font
	var cy: float = sz.y * 0.56
	var t: float = fmod(_anim_t, 1.8) / 1.8
	var col: Color = Color("#8ec8ff") if branch_idx == 0 else Color("#ffd870")
	var nd: Dictionary = JOB.node(_state, node_id)
	var r1_arr: Array = nd.get("rank_1", ["", ""])
	var caption: String = String(r1_arr[branch_idx]).split(":")[0] if branch_idx < r1_arr.size() else ""
	ctrl.draw_string(font, Vector2(8, 18), ("① " if branch_idx == 0 else "② ") + caption, HORIZONTAL_ALIGNMENT_LEFT, sz.x - 16, 13, col)

	match node_id:
		6:
			# 強斬りの枝: 0=通過(縦長), 1=警報(足止め)
			var p0 := Vector2(28, cy)
			ctrl.draw_circle(p0, 9.0, Color("#fff2cc"))
			if branch_idx == 0:
				var len_x: float = lerpf(24.0, sz.x - 48.0, minf(1.0, t * 2.2))
				ctrl.draw_rect(Rect2(p0.x + 8, cy - 10, len_x, 20), Color(col.r, col.g, col.b, 0.38), true)
				ctrl.draw_rect(Rect2(p0.x + 8, cy - 10, sz.x - 48.0, 20), col, false, 2.0)
			else:
				var ex := Vector2(sz.x * 0.65, cy)
				ctrl.draw_circle(ex, 12.0, Color("#e45a5a"))
				ctrl.draw_arc(ex, 18.0 + sin(t * TAU) * 3.0, 0.0, TAU, 20, col, 3.0)
				ctrl.draw_string(font, ex + Vector2(-12, -22), "停止", HORIZONTAL_ALIGNMENT_CENTER, 24, 12, col)
		7:
			# 牛乳の枝: 0=特濃(半減盾), 1=こぼす(回復水たまり)
			var pc := Vector2(sz.x * 0.5, cy)
			ctrl.draw_circle(pc, 10.0, Color("#fff2cc"))
			if branch_idx == 0:
				ctrl.draw_arc(pc, 22.0 + sin(t * TAU) * 2.5, 0.0, TAU, 24, col, 4.0)
				ctrl.draw_string(font, pc + Vector2(-24, 34), "被ダメ半分", HORIZONTAL_ALIGNMENT_CENTER, 48, 11, col)
			else:
				ctrl.draw_set_transform(pc + Vector2(0, 8), 0.0, Vector2(1.0, 0.55))
				ctrl.draw_circle(Vector2.ZERO, 30.0, Color(0.95, 0.98, 1.0, 0.45))
				ctrl.draw_arc(Vector2.ZERO, 30.0, 0.0, TAU, 24, col, 2.5)
				ctrl.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				ctrl.draw_string(font, pc + Vector2(-20, -18 - t * 14.0), "+HP", HORIZONTAL_ALIGNMENT_CENTER, 40, 12, Color("#6ef09e"))
		8:
			# 回転斬りの枝: 0=大皿(広範囲), 1=おかわり(2回回転)
			var pc := Vector2(sz.x * 0.5, cy)
			ctrl.draw_circle(pc, 9.0, Color("#fff2cc"))
			if branch_idx == 0:
				var r_big: float = lerpf(16.0, 42.0, minf(1.0, t * 2.0))
				ctrl.draw_arc(pc, r_big, 0.0, TAU, 28, col, 3.5)
				ctrl.draw_arc(pc, 42.0, 0.0, TAU, 28, Color(col.r, col.g, col.b, 0.35), 2.0)
			else:
				var phase2: float = fmod(t * 2.0, 1.0)
				var r_spin: float = lerpf(12.0, 30.0, phase2)
				ctrl.draw_arc(pc, r_spin, t * TAU, t * TAU + PI * 1.4, 20, col, 3.5)
				var lbl := "1回目" if t < 0.5 else "おかわり!"
				ctrl.draw_string(font, pc + Vector2(-26, 38), lbl, HORIZONTAL_ALIGNMENT_CENTER, 52, 11, col)
		9:
			# 突進の枝: 0=長い廊下(1.5倍), 1=曲がり角(2〜3連続)
			if branch_idx == 0:
				var p1 := Vector2(22, cy)
				var p2 := Vector2(sz.x - 22, cy)
				ctrl.draw_line(p1, p2, Color(col.r, col.g, col.b, 0.35), 14.0)
				var cur := p1.lerp(p2, t)
				ctrl.draw_circle(cur, 9.0, col)
			else:
				var pts := PackedVector2Array([
					Vector2(26, cy + 16),
					Vector2(sz.x * 0.48, cy - 16),
					Vector2(sz.x * 0.72, cy + 14),
					Vector2(sz.x - 22, cy - 10),
				])
				ctrl.draw_polyline(pts, Color(col.r, col.g, col.b, 0.55), 3.0, true)
				var seg: float = t * 3.0
				var si: int = mini(2, int(floor(seg)))
				var cur := pts[si].lerp(pts[si + 1], seg - float(si))
				ctrl.draw_circle(cur, 8.5, col)
