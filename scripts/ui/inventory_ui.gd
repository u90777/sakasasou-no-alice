extends CanvasLayer
## 段階2の持ち物画面（装備・素材・確率と天井の3タブ）。
## 60個の装備の並べ替え・現在装備との増減矢印比較・装備付け替え、
## 上限なしの素材と全用途一覧（未実装は準備中表示）、確率と天井の残り個数表示を提供する。

signal closed

const LOOT_ROLLER := preload("res://scripts/systems/loot_roller.gd")

var _state: RefCounted = null
var _root: Control
var _backdrop: ColorRect
var _panel: PanelContainer
var _tab_buttons: Dictionary = {}
var _tab_pages: Dictionary = {}
var _active_tab: String = "gear"
var _sort_mode: String = "newest"
var _selected_uid: int = -1

# 装備タブUI参照
var _bag_count_label: Label
var _equipped_box: VBoxContainer
var _stats_label: RichTextLabel
var _sort_buttons: Dictionary = {}
var _gear_list_vbox: VBoxContainer
var _detail_title: Label
var _detail_body: RichTextLabel
var _equip_btn: Button

# 素材タブUI参照
var _materials_vbox: VBoxContainer

# 確率・天井タブUI参照
var _prob_body: RichTextLabel
var _pity_bar: ProgressBar
var _pity_label: Label


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	visible = false


func bind_state(state: RefCounted) -> void:
	_state = state
	if _state != null:
		if not _state.state_changed.is_connected(_refresh_if_open):
			_state.state_changed.connect(_refresh_if_open)


func open_inventory(initial_tab: String = "gear") -> void:
	visible = true
	get_tree().paused = true
	_switch_tab(initial_tab)
	refresh_all()


func close_inventory() -> void:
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


func _make_card_style(bg: Color, border: Color, radius: int = 10, bw: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(10)
	return sb


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "InventoryRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	_backdrop = ColorRect.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.05, 0.04, 0.07, 0.78)
	_root.add_child(_backdrop)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	_root.add_child(margin)

	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", _make_card_style(Color(0.11, 0.09, 0.14, 0.97), Color("#d9b77a"), 14, 2))
	margin.add_child(_panel)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 10)
	_panel.add_child(main_vbox)

	# 上部ヘッダー（タブ＋閉じる）
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	main_vbox.add_child(header)

	var title := Label.new()
	title.text = "お持ち物・館内案内"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color("#fff6e0"))
	header.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	var tabs := [
		["gear", "装備"],
		["materials", "素材"],
		["probability", "確率・天井"],
	]
	for t in tabs:
		var tid: String = String(t[0])
		var btn := Button.new()
		btn.text = String(t[1])
		btn.custom_minimum_size = Vector2(124, 42)
		btn.add_theme_font_size_override("font_size", 16)
		btn.pressed.connect(func() -> void:
			AudioManager.play_sfx("ui_tap", 0.02)
			_switch_tab(tid)
		)
		header.add_child(btn)
		_tab_buttons[tid] = btn

	var close_btn := Button.new()
	close_btn.text = "閉じる"
	close_btn.custom_minimum_size = Vector2(96, 42)
	close_btn.add_theme_font_size_override("font_size", 16)
	close_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap", 0.02)
		close_inventory()
	)
	header.add_child(close_btn)

	# コンテンツ領域
	var content_stack := Control.new()
	content_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_vbox.add_child(content_stack)

	_build_gear_page(content_stack)
	_build_materials_page(content_stack)
	_build_probability_page(content_stack)


func _build_gear_page(parent: Control) -> void:
	var page := HBoxContainer.new()
	page.name = "GearPage"
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override("separation", 12)
	parent.add_child(page)
	_tab_pages["gear"] = page

	# 左列：装備中3部位＋現在の能力
	var left_panel := PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(280, 0)
	left_panel.add_theme_stylebox_override("panel", _make_card_style(Color(0.15, 0.12, 0.19, 0.9), Color("#6d5b49"), 10, 1))
	page.add_child(left_panel)

	var left_scroll := ScrollContainer.new()
	left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_panel.add_child(left_scroll)

	var left_vbox := VBoxContainer.new()
	left_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_vbox.add_theme_constant_override("separation", 8)
	left_scroll.add_child(left_vbox)

	var eq_hdr := Label.new()
	eq_hdr.text = "装備中（3部位）"
	eq_hdr.add_theme_font_size_override("font_size", 16)
	eq_hdr.add_theme_color_override("font_color", Color("#f2d08a"))
	left_vbox.add_child(eq_hdr)

	_equipped_box = VBoxContainer.new()
	_equipped_box.add_theme_constant_override("separation", 6)
	left_vbox.add_child(_equipped_box)

	var st_hdr := Label.new()
	st_hdr.text = "現在の能力"
	st_hdr.add_theme_font_size_override("font_size", 16)
	st_hdr.add_theme_color_override("font_color", Color("#f2d08a"))
	left_vbox.add_child(st_hdr)

	_stats_label = RichTextLabel.new()
	_stats_label.bbcode_enabled = true
	_stats_label.fit_content = true
	_stats_label.scroll_active = false
	_stats_label.add_theme_font_size_override("normal_font_size", 14)
	left_vbox.add_child(_stats_label)

	# 中央列：並べ替え＋60枠の装備一覧
	var mid_vbox := VBoxContainer.new()
	mid_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_vbox.size_flags_stretch_ratio = 1.25
	mid_vbox.add_theme_constant_override("separation", 8)
	page.add_child(mid_vbox)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	mid_vbox.add_child(bar)

	_bag_count_label = Label.new()
	_bag_count_label.text = "持ち物 0 / 60"
	_bag_count_label.add_theme_font_size_override("font_size", 16)
	_bag_count_label.add_theme_color_override("font_color", Color("#fff6e0"))
	bar.add_child(_bag_count_label)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(sp)

	var sorts := [
		["newest", "新しい順"],
		["rarity", "珍しさ順"],
		["level", "Lv順"],
		["slot", "部位別"],
	]
	for s in sorts:
		var sid: String = String(s[0])
		var sb := Button.new()
		sb.text = String(s[1])
		sb.custom_minimum_size = Vector2(78, 34)
		sb.add_theme_font_size_override("font_size", 13)
		sb.pressed.connect(func() -> void:
			AudioManager.play_sfx("ui_tap", 0.02)
			_sort_mode = sid
			_refresh_gear_list()
		)
		bar.add_child(sb)
		_sort_buttons[sid] = sb

	var list_panel := PanelContainer.new()
	list_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_panel.add_theme_stylebox_override("panel", _make_card_style(Color(0.09, 0.08, 0.12, 0.92), Color("#594c40"), 10, 1))
	mid_vbox.add_child(list_panel)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_panel.add_child(scroll)

	_gear_list_vbox = VBoxContainer.new()
	_gear_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gear_list_vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(_gear_list_vbox)

	# 右列：選択装備の詳細と増減比較＋装備するボタン
	var right_panel := PanelContainer.new()
	right_panel.custom_minimum_size = Vector2(315, 0)
	right_panel.add_theme_stylebox_override("panel", _make_card_style(Color(0.15, 0.12, 0.19, 0.94), Color("#c2a062"), 10, 1))
	page.add_child(right_panel)

	var r_vbox := VBoxContainer.new()
	r_vbox.add_theme_constant_override("separation", 8)
	right_panel.add_child(r_vbox)

	_detail_title = Label.new()
	_detail_title.text = "装備を選んでください"
	_detail_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_title.add_theme_font_size_override("font_size", 18)
	_detail_title.add_theme_color_override("font_color", Color("#fff6e0"))
	r_vbox.add_child(_detail_title)

	_detail_body = RichTextLabel.new()
	_detail_body.bbcode_enabled = true
	_detail_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_body.add_theme_font_size_override("normal_font_size", 14)
	r_vbox.add_child(_detail_body)

	_equip_btn = Button.new()
	_equip_btn.text = "この装備を身に着ける"
	_equip_btn.custom_minimum_size = Vector2(0, 48)
	_equip_btn.add_theme_font_size_override("font_size", 17)
	_equip_btn.disabled = true
	_equip_btn.pressed.connect(_on_equip_pressed)
	r_vbox.add_child(_equip_btn)


func _build_materials_page(parent: Control) -> void:
	var page := VBoxContainer.new()
	page.name = "MaterialsPage"
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override("separation", 8)
	parent.add_child(page)
	_tab_pages["materials"] = page

	var note := Label.new()
	note.text = "素材は近づくだけで自動で拾い、いくつでも持てます（持ち物60枠を使いません）。使い道に「（準備中）」とある仕組みは今後の段階で解放されます。"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 14)
	note.add_theme_color_override("font_color", Color("#dfd4be"))
	page.add_child(note)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(scroll)

	_materials_vbox = VBoxContainer.new()
	_materials_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_materials_vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(_materials_vbox)


func _build_probability_page(parent: Control) -> void:
	var page := VBoxContainer.new()
	page.name = "ProbabilityPage"
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override("separation", 12)
	parent.add_child(page)
	_tab_pages["probability"] = page

	var pity_panel := PanelContainer.new()
	pity_panel.add_theme_stylebox_override("panel", _make_card_style(Color(0.16, 0.13, 0.21, 0.95), Color("#f5c25b"), 10, 2))
	page.add_child(pity_panel)

	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 8)
	pity_panel.add_child(pv)

	_pity_label = Label.new()
	_pity_label.text = "伝説の確定（天井）まで：あと 120 個"
	_pity_label.add_theme_font_size_override("font_size", 19)
	_pity_label.add_theme_color_override("font_color", Color("#ffe49e"))
	pv.add_child(_pity_label)

	_pity_bar = ProgressBar.new()
	_pity_bar.min_value = 0
	_pity_bar.max_value = 120
	_pity_bar.value = 0
	_pity_bar.show_percentage = false
	_pity_bar.custom_minimum_size = Vector2(0, 18)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("#241e2e")
	bg.set_corner_radius_all(6)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("#f5c25b")
	fill.set_corner_radius_all(6)
	_pity_bar.add_theme_stylebox_override("background", bg)
	_pity_bar.add_theme_stylebox_override("fill", fill)
	pv.add_child(_pity_bar)

	var prob_panel := PanelContainer.new()
	prob_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	prob_panel.add_theme_stylebox_override("panel", _make_card_style(Color(0.10, 0.08, 0.13, 0.92), Color("#6d5b49"), 10, 1))
	page.add_child(prob_panel)

	_prob_body = RichTextLabel.new()
	_prob_body.bbcode_enabled = true
	_prob_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_prob_body.add_theme_font_size_override("normal_font_size", 16)
	prob_panel.add_child(_prob_body)


func _switch_tab(tab_id: String) -> void:
	_active_tab = tab_id
	for k in _tab_pages.keys():
		_tab_pages[k].visible = (k == tab_id)
	for k in _tab_buttons.keys():
		var b: Button = _tab_buttons[k]
		b.modulate = Color("#ffe7a8") if k == tab_id else Color(0.85, 0.82, 0.78, 1.0)
	refresh_all()


func refresh_all() -> void:
	if _state == null:
		return
	_refresh_equipped_and_stats()
	_refresh_gear_list()
	_refresh_materials()
	_refresh_probability()


func _refresh_equipped_and_stats() -> void:
	for c in _equipped_box.get_children():
		c.queue_free()

	for slot_key in ["武器", "防具", "飾り"]:
		var card := PanelContainer.new()
		var item: Variant = _state.equipment.get(slot_key, null)
		var b_col: Color = Color("#584c45")
		if item is Dictionary and not item.is_empty():
			b_col = LOOT_ROLLER.get_rarity_color(String(item.get("rarity", "普通")))
		card.add_theme_stylebox_override("panel", _make_card_style(Color(0.10, 0.08, 0.13, 0.92), b_col, 8, 1))
		_equipped_box.add_child(card)

		var lbl := Label.new()
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 14)
		if item is Dictionary and not item.is_empty():
			lbl.text = "%s：[%s] %s (Lv.%d)\n  %s +%s" % [
				slot_key,
				String(item.get("rarity", "普通")),
				String(item.get("name", "")),
				int(item.get("level", 1)),
				String(item.get("base_label", "")),
				_fmt_val(float(item.get("base_value", 0.0)), String(item.get("base_stat", ""))),
			]
			lbl.add_theme_color_override("font_color", b_col)
		else:
			lbl.text = "%s：なし" % slot_key
			lbl.add_theme_color_override("font_color", Color("#9a928a"))
		card.add_child(lbl)

	var st: Dictionary = _state.compute_stats(GameData)
	var need: int = _state.get_exp_to_next()
	var exp_line: String = "最大レベル" if _state.level >= _state.max_level else "%d / %d" % [_state.exp, need]
	_stats_label.text = (
		"[color=#f8f2e4]レベル：[/color]Lv.%d（経験値 %s）\n" % [_state.level, exp_line]
		+ "[color=#f8f2e4]攻撃力：[/color]%.1f\n" % float(st["attack"])
		+ "[color=#f8f2e4]最大HP：[/color]%d\n" % int(st["max_hp"])
		+ "[color=#f8f2e4]会心：[/color]%.1f%%（倍率 x%.2f）\n" % [float(st["crit_chance_pct"]), float(st["crit_multiplier"])]
		+ "[color=#f8f2e4]攻撃速度：[/color]+%.1f%%\n" % float(st["attack_speed_pct"])
		+ "[color=#f8f2e4]技の強さ：[/color]+%.1f%%\n" % float(st["skill_damage_pct"])
		+ "[color=#f8f2e4]待ち時間短縮：[/color]-%.1f%%\n" % float(st["cooldown_pct"])
		+ "[color=#f8f2e4]ダメージ軽減：[/color]%.1f%%\n" % float(st["damage_reduce_pct"])
		+ "[color=#f8f2e4]歩く速さ：[/color]%.0f\n" % float(st["move_speed"])
		+ "[color=#f8f2e4]倒すと回復：[/color]+%d\n" % int(st["heal_on_kill"])
		+ "[color=#f8f2e4]拾える範囲：[/color]+%.1f%%\n" % float(st["pickup_range_pct"])
		+ "[color=#f8f2e4]素材の量：[/color]+%.1f%%" % float(st["material_pct"])
	)


func _refresh_gear_list() -> void:
	_bag_count_label.text = "持ち物 %d / %d" % [_state.inventory.size(), _state.INVENTORY_CAPACITY]
	for sid in _sort_buttons.keys():
		var b: Button = _sort_buttons[sid]
		b.modulate = Color("#ffe7a8") if sid == _sort_mode else Color(0.84, 0.82, 0.80, 1.0)

	for c in _gear_list_vbox.get_children():
		c.queue_free()

	var sorted_items: Array[Dictionary] = _state.get_sorted_inventory(_sort_mode)
	if sorted_items.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "まだ装備をお持ちではありません。\n敵を倒すと12%の確率で装備が落ちます。"
		empty_lbl.add_theme_font_size_override("font_size", 15)
		empty_lbl.add_theme_color_override("font_color", Color("#b8afa2"))
		_gear_list_vbox.add_child(empty_lbl)
		_selected_uid = -1
		_refresh_detail_panel(null)
		return

	var selected_item: Variant = null
	for item in sorted_items:
		var uid: int = int(item.get("uid", -1))
		if uid == _selected_uid:
			selected_item = item
	if selected_item == null:
		selected_item = sorted_items[0]
		_selected_uid = int(selected_item.get("uid", -1))

	for item in sorted_items:
		var uid: int = int(item.get("uid", -1))
		var rarity: String = String(item.get("rarity", "普通"))
		var rcol: Color = LOOT_ROLLER.get_rarity_color(rarity)
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0, 44)
		btn.add_theme_font_size_override("font_size", 14)
		btn.add_theme_color_override("font_color", rcol)
		var affix_cnt: int = (item.get("affixes", []) as Array).size()
		btn.text = " [%s] %s   Lv.%d  (%s / 効果%d)" % [
			rarity,
			String(item.get("name", "")),
			int(item.get("level", 1)),
			String(item.get("slot", "")),
			affix_cnt,
		]
		if uid == _selected_uid:
			btn.add_theme_stylebox_override("normal", _make_card_style(Color(0.24, 0.20, 0.30, 0.96), rcol, 7, 2))
		else:
			btn.add_theme_stylebox_override("normal", _make_card_style(Color(0.14, 0.12, 0.18, 0.88), Color("#463d3c"), 7, 1))
		btn.pressed.connect(func() -> void:
			AudioManager.play_sfx("ui_tap", 0.02)
			_selected_uid = uid
			_refresh_gear_list()
		)
		_gear_list_vbox.add_child(btn)

	_refresh_detail_panel(selected_item)


func _refresh_detail_panel(item: Variant) -> void:
	if item == null or not (item is Dictionary) or item.is_empty():
		_detail_title.text = "装備を選んでください"
		_detail_title.add_theme_color_override("font_color", Color("#fff6e0"))
		_detail_body.text = "一覧から装備を選ぶと、今の装備との違いを矢印で確認できます。"
		_equip_btn.disabled = true
		return

	var rarity: String = String(item.get("rarity", "普通"))
	var rcol: Color = LOOT_ROLLER.get_rarity_color(rarity)
	_detail_title.text = "【%s】%s" % [rarity, String(item.get("name", ""))]
	_detail_title.add_theme_color_override("font_color", rcol)

	var lines: PackedStringArray = PackedStringArray()
	lines.append("[color=#dfd4be]部位：[/color]%s　　[color=#dfd4be]装備Lv：[/color]%d" % [
		String(item.get("slot", "")),
		int(item.get("level", 1)),
	])
	lines.append("[color=#ffe7a8]基本：%s +%s[/color]" % [
		String(item.get("base_label", "")),
		_fmt_val(float(item.get("base_value", 0.0)), String(item.get("base_stat", ""))),
	])

	var affs: Array = item.get("affixes", [])
	lines.append("\n[color=#f2d08a]追加効果（%d個）：[/color]" % affs.size())
	if affs.is_empty():
		lines.append("  なし")
	else:
		for af in affs:
			if af is Dictionary:
				lines.append("  ・%s +%s" % [
					String(af.get("name", "")),
					_fmt_val(float(af.get("value", 0.0)), String(af.get("stat", ""))),
				])

	if rarity == "伝説":
		var murmur: String = String(item.get("legendary_murmur", ""))
		if murmur != "":
			lines.append("\n[color=#f5c25b]「%s」[/color]" % murmur)
		lines.append("[color=#b5a898]※伝説の固有効果は段階3で解放予定です。[/color]")

	# 現在の装備との増減比較（緑▲ / 赤▼）
	var preview: Dictionary = _state.preview_equip_diff(item, GameData)
	var diff: Dictionary = preview.get("diff", {})
	lines.append("\n[color=#f2d08a]着替えたときの変化：[/color]")
	var checks := [
		["attack", "攻撃力", false],
		["max_hp", "最大HP", false],
		["crit_chance_pct", "会心率", true],
		["crit_damage_pct", "会心の強さ", true],
		["attack_speed_pct", "攻撃の速さ", true],
		["skill_damage_pct", "技の強さ", true],
		["cooldown_pct", "待ち時間短縮", true],
		["damage_reduce_pct", "ダメージ軽減", true],
		["move_speed", "歩く速さ", false],
		["heal_on_kill", "倒すと回復", false],
		["pickup_range_pct", "拾える範囲", true],
		["material_pct", "素材の量", true],
	]
	var any_diff: bool = false
	for ch in checks:
		var k: String = String(ch[0])
		var lbl: String = String(ch[1])
		var is_pct: bool = bool(ch[2])
		var d: float = float(diff.get(k, 0.0))
		if absf(d) < 0.05:
			continue
		any_diff = true
		var unit: String = "%" if is_pct else ""
		if d > 0.0:
			lines.append("  %s：[color=#6ef09e]▲ +%.1f%s[/color]" % [lbl, d, unit])
		else:
			lines.append("  %s：[color=#ff7b7b]▼ %.1f%s[/color]" % [lbl, d, unit])
	if not any_diff:
		lines.append("  変化なし")

	_detail_body.text = "\n".join(lines)
	_equip_btn.disabled = false


func _on_equip_pressed() -> void:
	if _state == null or _selected_uid <= 0:
		return
	if _state.equip_gear(_selected_uid):
		AudioManager.play_sfx("pickup", 0.03)
		refresh_all()


func _refresh_materials() -> void:
	for c in _materials_vbox.get_children():
		c.queue_free()

	# 所持している素材（または段階1で出る主要素材）を一覧表示し、materials.json の uses を全部見せる
	var display_ids: Array[String] = []
	for mid in _state.materials.keys():
		if int(_state.materials[mid]) > 0:
			display_ids.append(String(mid))
	# まだ拾っていない段階1の素材も案内用に薄く並べる
	for m in GameData.materials:
		if m is Dictionary and int(m.get("stage", 99)) == 1:
			var mid: String = String(m.get("id", ""))
			if not display_ids.has(mid):
				display_ids.append(mid)

	if display_ids.is_empty():
		var empty_l := Label.new()
		empty_l.text = "まだ素材をお持ちではありません。"
		empty_l.add_theme_font_size_override("font_size", 15)
		_materials_vbox.add_child(empty_l)
		return

	for mid in display_ids:
		var mdata: Dictionary = GameData.materials_by_id.get(mid, {})
		if mdata.is_empty():
			continue
		var cnt: int = _state.get_material_count(mid)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override(
			"panel",
			_make_card_style(
				Color(0.14, 0.12, 0.18, 0.94) if cnt > 0 else Color(0.10, 0.09, 0.13, 0.72),
				Color("#d9b77a") if cnt > 0 else Color("#4a4242"),
				9,
				1
			)
		)
		_materials_vbox.add_child(card)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		card.add_child(vb)

		var top_r := HBoxContainer.new()
		vb.add_child(top_r)

		var name_l := Label.new()
		name_l.text = "%s" % String(mdata.get("name", mid))
		name_l.add_theme_font_size_override("font_size", 17)
		name_l.add_theme_color_override("font_color", Color("#ffe7a8") if cnt > 0 else Color("#9e968b"))
		top_r.add_child(name_l)

		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_r.add_child(sp)

		var cnt_l := Label.new()
		cnt_l.text = "所持：%d 個（上限なし）" % cnt
		cnt_l.add_theme_font_size_override("font_size", 15)
		cnt_l.add_theme_color_override("font_color", Color("#fff6e0") if cnt > 0 else Color("#8a8278"))
		top_r.add_child(cnt_l)

		var desc_l := Label.new()
		desc_l.text = String(mdata.get("description", ""))
		desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_l.add_theme_font_size_override("font_size", 13)
		desc_l.add_theme_color_override("font_color", Color("#cfc5b4"))
		vb.add_child(desc_l)

		var uses_arr: Array = mdata.get("uses", [])
		if not uses_arr.is_empty():
			var use_parts: PackedStringArray = PackedStringArray()
			for u in uses_arr:
				if u is Dictionary:
					var sys_name: String = String(u.get("system", ""))
					var what: String = String(u.get("what", ""))
					# 段階2では素材消費系システムはすべて準備中
					use_parts.append("・%s（準備中）：%s" % [sys_name, what])
			var uses_l := Label.new()
			uses_l.text = "使い道：\n" + "\n".join(use_parts)
			uses_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			uses_l.add_theme_font_size_override("font_size", 12)
			uses_l.add_theme_color_override("font_color", Color("#b8c0ce"))
			vb.add_child(uses_l)


func _refresh_probability() -> void:
	var drop_pct: float = float(GameData.get_loot_setting("drop_pct", 12.0))
	var rar: Dictionary = GameData.get_loot_setting("rarity_pct", {})
	var pity_limit: int = int(GameData.get_loot_setting("pity_legendary_after", 120))
	var remaining: int = maxi(0, pity_limit - _state.pity_counter)

	_pity_bar.max_value = pity_limit
	_pity_bar.value = mini(_state.pity_counter, pity_limit)
	if remaining <= 0:
		_pity_label.text = "次の装備ドロップは「伝説」が確定いたします！（%d / %d）" % [_state.pity_counter, pity_limit]
	else:
		_pity_label.text = "「伝説」確定（天井）まで：あと %d 個（現在 %d / %d）" % [remaining, _state.pity_counter, pity_limit]

	_prob_body.text = (
		"[color=#f2d08a]■ 装備の落ちる確率[/color]\n"
		+ "　敵を1体倒すごとに [b]%.1f%%[/b] で装備が落ちます。\n" % drop_pct
		+ "　部位は「武器」「防具」「飾り」から均等に選ばれます。\n\n"
		+ "[color=#f2d08a]■ 珍しさの内訳（装備が落ちたとき）[/color]\n"
		+ "　・[color=#e6dfd3]普通[/color]：%.1f%%（追加効果 0個）\n" % float(rar.get("普通", 60.0))
		+ "　・[color=#6ad692]上質[/color]：%.1f%%（追加効果 1個）\n" % float(rar.get("上質", 30.0))
		+ "　・[color=#6eb4ff]希少[/color]：%.1f%%（追加効果 2〜3個）\n" % float(rar.get("希少", 9.5))
		+ "　・[color=#f5c25b]伝説[/color]：%.1f%%（追加効果 3個・特別な名前）\n\n" % float(rar.get("伝説", 0.5))
		+ "[color=#f2d08a]■ 天井のしくみ[/color]\n"
		+ "　伝説以外の装備が [b]%d個[/b] 連続で落ちると、次の装備は必ず「伝説」になります。\n" % pity_limit
		+ "　（今回の旅での装備ドロップ累計：%d個 ／ うち伝説：%d個）\n\n" % [_state.total_gear_drops, _state.total_legendary_drops]
		+ "[color=#f2d08a]■ 素材の落ちる確率[/color]\n"
		+ "　主な敵を倒すと [b]35%%[/b] でその敵の素材が落ちます。近づくだけで自動で拾われ、持ち物枠を使いません。"
	)


static func _fmt_val(v: float, stat_key: String) -> String:
	if stat_key.ends_with("_pct"):
		if absf(v - round(v)) < 0.05:
			return "%d%%" % int(round(v))
		return "%.1f%%" % v
	if absf(v - round(v)) < 0.05:
		return "%d" % int(round(v))
	return "%.1f" % v
