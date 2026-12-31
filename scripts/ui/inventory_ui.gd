extends CanvasLayer
## 段階2〜3の持ち物・仕立て・素材・確率と天井画面（4タブ）。
## 装備の並べ替え・矢印比較・お気に入り・分解＆まとめて分解＆自動分解・+10強化・上げ直し・縫い込み、
## 仮縫い6種の制作、上限なし素材の全用途表示＆お気に入り＆ほどく（すべて実行前に確認表示付き）を提供する。

signal closed
signal buttons_requested(item: Dictionary)      # この装備に飾りボタンを付ける(段階10)

const TOUCH_SCROLL := preload("res://scripts/ui/touch_scroll.gd")
const BUTTONS := preload("res://scripts/systems/buttons.gd")
const LOOT_ROLLER := preload("res://scripts/systems/loot_roller.gd")
const CONTENT := preload("res://scripts/systems/content.gd")
const FMT := preload("res://scripts/systems/fmt.gd")
const CRAFT_SYS := preload("res://scripts/systems/craft_system.gd")
const PAGES := preload("res://scripts/features/pages.gd")

var _state: RefCounted = null
var _root: Control
var _backdrop: ColorRect
var _panel: PanelContainer
var _dust_label: Label
var _tab_buttons: Dictionary = {}
var _tab_pages: Dictionary = {}
var _active_tab: String = "gear"
var _sort_mode: String = "newest"
var _selected_uid: int = -1

# 装備タブ
var _bag_count_label: Label
var _auto_dismantle_btn: Button
var _best_btn: Button                   # 今より強い装備を、まとめて着ける
const BEST := preload("res://scripts/systems/best_gear.gd")
var _bulk_dismantle_btn: Button
var _equipped_box: VBoxContainer
var _stats_label: RichTextLabel
var _sort_buttons: Dictionary = {}
var _gear_list_vbox: VBoxContainer
var _detail_title: Label
var _detail_body: RichTextLabel
var _equip_btn: Button
var _fav_btn: Button
var _upgrade_btn: Button
var _hole_btn: Button
var _retailor_btn: Button
var _sew_field: String = "parlor"
var _sew_field_btn: Button
var _sew_btn: Button
var _revert_sew_btn: Button
var _dismantle_btn: Button

# 仕立てタブ
var _tailor_vbox: VBoxContainer

# 素材タブ
var _materials_vbox: VBoxContainer
var _bulk_unravel_btn: Button

# 確率・天井タブ
var _prob_body: RichTextLabel
var _pity_bar: ProgressBar
var _pity_label: Label

# 確認モーダル（素材・分解の実行前に消費数と結果を見せて確認）
var _confirm_overlay: Control
var _confirm_title: Label
var _confirm_body: Label
var _confirm_callback: Callable = Callable()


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
	if _confirm_overlay != null:
		_confirm_overlay.visible = false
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
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	_root.add_child(margin)

	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", _make_card_style(Color(0.11, 0.09, 0.14, 0.97), Color("#d9b77a"), 14, 2))
	margin.add_child(_panel)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 8)
	_panel.add_child(main_vbox)

	# 上部ヘッダー
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	main_vbox.add_child(header)

	var title := Label.new()
	title.text = "お持ち物・仕立て"
	title.add_theme_font_size_override("font_size", 21)
	title.add_theme_color_override("font_color", Color("#fff6e0"))
	header.add_child(title)

	_dust_label = Label.new()
	_dust_label.text = "銀貨：0"
	_dust_label.add_theme_font_size_override("font_size", 17)
	_dust_label.add_theme_color_override("font_color", Color("#ffd870"))
	header.add_child(_dust_label)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	var tabs := [
		["gear", "装備・強化"],
		["tailoring", "仮縫い"],
		["materials", "素材"],
		["probability", "確率・天井"],
	]
	for t in tabs:
		var tid: String = String(t[0])
		var btn := Button.new()
		btn.text = String(t[1])
		btn.custom_minimum_size = Vector2(114, 40)
		btn.add_theme_font_size_override("font_size", 15)
		btn.pressed.connect(func() -> void:
			AudioManager.play_sfx("ui_tap", 0.02)
			_switch_tab(tid)
		)
		header.add_child(btn)
		_tab_buttons[tid] = btn

	var close_btn := Button.new()
	close_btn.text = "閉じる"
	close_btn.custom_minimum_size = Vector2(88, 40)
	close_btn.add_theme_font_size_override("font_size", 15)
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
	_build_tailoring_page(content_stack)
	_build_materials_page(content_stack)
	_build_probability_page(content_stack)
	_build_confirm_dialog()
	_dress_buttons(_root)


## 押せる物が、ひと目でボタンだと分かる見た目にそろえる
func _dress_buttons(n: Node) -> void:
	if n is Button:
		for x in [["normal", "#33283f", "#e0bc72"], ["hover", "#43344f", "#e0bc72"], ["pressed", "#5a4668", "#fff6e0"], ["disabled", "#241f2e", "#5c5668"]]:
			var sb := _make_card_style(Color(String(x[1])), Color(String(x[2])), 8, 2)
			sb.set_content_margin_all(5)
			n.add_theme_stylebox_override(x[0], sb)
		n.focus_mode = Control.FOCUS_NONE
		n.add_theme_color_override("font_disabled_color", Color("#9a93a5"))
	for c in n.get_children():
		_dress_buttons(c)


func _build_confirm_dialog() -> void:
	_confirm_overlay = Control.new()
	_confirm_overlay.name = "ConfirmOverlay"
	_confirm_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm_overlay.visible = false
	_root.add_child(_confirm_overlay)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.02, 0.04, 0.72)
	_confirm_overlay.add_child(dim)

	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm_overlay.add_child(cc)

	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(460, 220)
	box.add_theme_stylebox_override("panel", _make_card_style(Color(0.14, 0.11, 0.19, 0.99), Color("#ffd870"), 12, 2))
	cc.add_child(box)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	box.add_child(vb)

	_confirm_title = Label.new()
	_confirm_title.text = "確認"
	_confirm_title.add_theme_font_size_override("font_size", 19)
	_confirm_title.add_theme_color_override("font_color", Color("#ffe7a8"))
	vb.add_child(_confirm_title)

	_confirm_body = Label.new()
	_confirm_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_confirm_body.add_theme_font_size_override("font_size", 15)
	_confirm_body.add_theme_color_override("font_color", Color("#f5efe2"))
	vb.add_child(_confirm_body)

	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_END
	btns.add_theme_constant_override("separation", 10)
	vb.add_child(btns)

	var cancel_b := Button.new()
	cancel_b.text = "やめる"
	cancel_b.custom_minimum_size = Vector2(110, 42)
	cancel_b.add_theme_font_size_override("font_size", 15)
	cancel_b.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap", 0.02)
		_confirm_overlay.visible = false
	)
	btns.add_child(cancel_b)

	var ok_b := Button.new()
	ok_b.text = "実行する"
	ok_b.custom_minimum_size = Vector2(126, 42)
	ok_b.add_theme_font_size_override("font_size", 15)
	ok_b.pressed.connect(func() -> void:
		AudioManager.play_sfx("pickup", 0.03)
		_confirm_overlay.visible = false
		if _confirm_callback.is_valid():
			_confirm_callback.call()
		refresh_all()
	)
	btns.add_child(ok_b)


func _ask_confirm(title_text: String, body_text: String, on_confirm: Callable) -> void:
	_confirm_title.text = title_text
	_confirm_body.text = body_text
	_confirm_callback = on_confirm
	_confirm_overlay.visible = true


func _build_gear_page(parent: Control) -> void:
	var page := HBoxContainer.new()
	page.name = "GearPage"
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override("separation", 10)
	parent.add_child(page)
	_tab_pages["gear"] = page

	# 左列：装備中3部位（タップして強化・縫い込み対象に選択可）＋現在能力
	var left_panel := PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(268, 0)
	left_panel.add_theme_stylebox_override("panel", _make_card_style(Color(0.15, 0.12, 0.19, 0.9), Color("#6d5b49"), 10, 1))
	page.add_child(left_panel)

	var left_scroll := ScrollContainer.new()
	left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_panel.add_child(left_scroll)
	TOUCH_SCROLL.attach(left_scroll, 26.0)

	var left_vbox := VBoxContainer.new()
	left_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_vbox.add_theme_constant_override("separation", 6)
	left_scroll.add_child(left_vbox)

	var eq_hdr := Label.new()
	eq_hdr.text = "装備中（押して強化可）"
	eq_hdr.add_theme_font_size_override("font_size", 15)
	eq_hdr.add_theme_color_override("font_color", Color("#f2d08a"))
	left_vbox.add_child(eq_hdr)

	_equipped_box = VBoxContainer.new()
	_equipped_box.add_theme_constant_override("separation", 5)
	left_vbox.add_child(_equipped_box)

	var st_hdr := Label.new()
	st_hdr.text = "現在の能力"
	st_hdr.add_theme_font_size_override("font_size", 15)
	st_hdr.add_theme_color_override("font_color", Color("#f2d08a"))
	left_vbox.add_child(st_hdr)

	_stats_label = RichTextLabel.new()
	_stats_label.bbcode_enabled = true
	_stats_label.fit_content = true
	_stats_label.scroll_active = false
	_stats_label.add_theme_font_size_override("normal_font_size", 13)
	left_vbox.add_child(_stats_label)

	# 中央列：自動分解・まとめ分解・並べ替え・60枠一覧
	var mid_vbox := VBoxContainer.new()
	mid_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_vbox.size_flags_stretch_ratio = 1.2
	mid_vbox.add_theme_constant_override("separation", 6)
	page.add_child(mid_vbox)

	var util_row := HBoxContainer.new()
	util_row.add_theme_constant_override("separation", 6)
	mid_vbox.add_child(util_row)

	_bag_count_label = Label.new()
	_bag_count_label.text = "持ち物 0 / 60"
	_bag_count_label.add_theme_font_size_override("font_size", 15)
	_bag_count_label.add_theme_color_override("font_color", Color("#fff6e0"))
	util_row.add_child(_bag_count_label)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	util_row.add_child(sp)

	_best_btn = Button.new()
	_best_btn.text = "おすすめを着ける"
	_best_btn.custom_minimum_size = Vector2(170, 44)
	_best_btn.add_theme_font_size_override("font_size", 16)
	_best_btn.pressed.connect(_on_best_pressed)
	util_row.add_child(_best_btn)

	_auto_dismantle_btn = Button.new()
	_auto_dismantle_btn.text = "自動分解：なし"
	_auto_dismantle_btn.custom_minimum_size = Vector2(142, 34)
	_auto_dismantle_btn.add_theme_font_size_override("font_size", 13)
	_auto_dismantle_btn.pressed.connect(_cycle_auto_dismantle)
	util_row.add_child(_auto_dismantle_btn)

	_bulk_dismantle_btn = Button.new()
	_bulk_dismantle_btn.text = "まとめて分解"
	_bulk_dismantle_btn.custom_minimum_size = Vector2(116, 34)
	_bulk_dismantle_btn.add_theme_font_size_override("font_size", 13)
	_bulk_dismantle_btn.pressed.connect(_on_bulk_dismantle_pressed)
	util_row.add_child(_bulk_dismantle_btn)

	var sort_row := HBoxContainer.new()
	sort_row.add_theme_constant_override("separation", 6)
	mid_vbox.add_child(sort_row)
	for s in [["newest", "新しい順"], ["rarity", "珍しさ順"], ["level", "Lv順"], ["slot", "部位別"]]:
		var sid: String = String(s[0])
		var sb := Button.new()
		sb.text = String(s[1])
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.custom_minimum_size = Vector2(0, 32)
		sb.add_theme_font_size_override("font_size", 13)
		sb.pressed.connect(func() -> void:
			AudioManager.play_sfx("ui_tap", 0.02)
			_sort_mode = sid
			_refresh_gear_list()
		)
		sort_row.add_child(sb)
		_sort_buttons[sid] = sb

	var list_panel := PanelContainer.new()
	list_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_panel.add_theme_stylebox_override("panel", _make_card_style(Color(0.09, 0.08, 0.12, 0.92), Color("#594c40"), 10, 1))
	mid_vbox.add_child(list_panel)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_panel.add_child(scroll)
	TOUCH_SCROLL.attach(scroll)

	_gear_list_vbox = VBoxContainer.new()
	_gear_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gear_list_vbox.add_theme_constant_override("separation", 5)
	scroll.add_child(_gear_list_vbox)

	# 右列：選択装備の詳細・比較・強化・お気に入り・分解・上げ直し・縫い込み
	var right_panel := PanelContainer.new()
	right_panel.custom_minimum_size = Vector2(342, 0)
	right_panel.add_theme_stylebox_override("panel", _make_card_style(Color(0.15, 0.12, 0.19, 0.94), Color("#c2a062"), 10, 1))
	page.add_child(right_panel)

	var r_vbox := VBoxContainer.new()
	r_vbox.add_theme_constant_override("separation", 6)
	right_panel.add_child(r_vbox)

	_detail_title = Label.new()
	_detail_title.text = "装備を選んでください"
	_detail_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_title.add_theme_font_size_override("font_size", 17)
	_detail_title.add_theme_color_override("font_color", Color("#fff6e0"))
	r_vbox.add_child(_detail_title)

	_detail_body = RichTextLabel.new()
	_detail_body.bbcode_enabled = true
	_detail_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_body.add_theme_font_size_override("normal_font_size", 13)
	r_vbox.add_child(_detail_body)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 6)
	r_vbox.add_child(row1)

	_equip_btn = Button.new()
	_equip_btn.text = "装備する"
	_equip_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_equip_btn.custom_minimum_size = Vector2(0, 40)
	_equip_btn.add_theme_font_size_override("font_size", 15)
	_equip_btn.pressed.connect(_on_equip_pressed)
	row1.add_child(_equip_btn)

	_fav_btn = Button.new()
	_fav_btn.text = "★お気に入り"
	_fav_btn.custom_minimum_size = Vector2(114, 40)
	_fav_btn.add_theme_font_size_override("font_size", 13)
	_fav_btn.pressed.connect(_on_favorite_pressed)
	row1.add_child(_fav_btn)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 6)
	r_vbox.add_child(row2)

	_upgrade_btn = Button.new()
	_upgrade_btn.text = "強化"
	_upgrade_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_upgrade_btn.custom_minimum_size = Vector2(0, 38)
	_upgrade_btn.add_theme_font_size_override("font_size", 14)
	_upgrade_btn.pressed.connect(_on_upgrade_pressed)
	row2.add_child(_upgrade_btn)

	_dismantle_btn = Button.new()
	_dismantle_btn.text = "分解"
	_dismantle_btn.custom_minimum_size = Vector2(114, 38)
	_dismantle_btn.add_theme_font_size_override("font_size", 14)
	_dismantle_btn.pressed.connect(_on_dismantle_pressed)
	row2.add_child(_dismantle_btn)

	_hole_btn = Button.new()
	_hole_btn.text = "飾りボタンを付ける"
	_hole_btn.custom_minimum_size = Vector2(0, 40)
	_hole_btn.add_theme_font_size_override("font_size", 14)
	_hole_btn.visible = false
	_hole_btn.pressed.connect(func() -> void:
		var it := _state_item(_selected_uid)
		if not it.is_empty():
			close_inventory()
			buttons_requested.emit(it))
	r_vbox.add_child(_hole_btn)

	_retailor_btn = Button.new()
	_retailor_btn.text = "レベルを上げ直す"
	_retailor_btn.custom_minimum_size = Vector2(0, 34)
	_retailor_btn.add_theme_font_size_override("font_size", 13)
	_retailor_btn.visible = false
	_retailor_btn.pressed.connect(_on_retailor_pressed)
	r_vbox.add_child(_retailor_btn)

	_sew_field_btn = Button.new()
	_sew_field_btn.custom_minimum_size = Vector2(0, 34)
	_sew_field_btn.add_theme_font_size_override("font_size", 12)
	_sew_field_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap", 0.02)
		var fs: Array[String] = GameData.get_active_field_ids()
		_sew_field = fs[(fs.find(_sew_field) + 1) % fs.size()]
		refresh_all()
	)
	r_vbox.add_child(_sew_field_btn)

	var sew_row := HBoxContainer.new()
	sew_row.add_theme_constant_override("separation", 6)
	r_vbox.add_child(sew_row)

	_sew_btn = Button.new()
	_sew_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sew_btn.custom_minimum_size = Vector2(0, 34)
	_sew_btn.add_theme_font_size_override("font_size", 12)
	_sew_btn.pressed.connect(func() -> void: _on_sew_in_pressed(_sew_field))
	sew_row.add_child(_sew_btn)

	_revert_sew_btn = Button.new()
	_revert_sew_btn.text = "直前の縫い込みを元に戻す"
	_revert_sew_btn.custom_minimum_size = Vector2(0, 32)
	_revert_sew_btn.add_theme_font_size_override("font_size", 12)
	_revert_sew_btn.visible = false
	_revert_sew_btn.pressed.connect(func() -> void:
		if CRAFT_SYS.revert_last_sew_in(_selected_uid, _state):
			AudioManager.play_sfx("ui_tap", 0.02)
			refresh_all()
	)
	r_vbox.add_child(_revert_sew_btn)


func _build_tailoring_page(parent: Control) -> void:
	var page := VBoxContainer.new()
	page.name = "TailoringPage"
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override("separation", 8)
	parent.add_child(page)
	_tab_pages["tailoring"] = page

	var note := Label.new()
	note.text = "仕立て「仮縫い」（フィールドごとに武器・防具・飾り）：敵の素材から確実に望みの装備を作れます。作った時のレベルになり、レベルが上がったら半分の材料で上げ直せます。"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 14)
	note.add_theme_color_override("font_color", Color("#dfd4be"))
	page.add_child(note)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(scroll)
	TOUCH_SCROLL.attach(scroll)

	_tailor_vbox = VBoxContainer.new()
	_tailor_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tailor_vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(_tailor_vbox)


func _build_materials_page(parent: Control) -> void:
	var page := VBoxContainer.new()
	page.name = "MaterialsPage"
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override("separation", 8)
	parent.add_child(page)
	_tab_pages["materials"] = page

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	page.add_child(top)

	var note := Label.new()
	note.text = "素材は上限なく持てます。★お気に入りの素材は、まとめて「ほどく」や「縫い込み」の対象から外れます。"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.add_theme_font_size_override("font_size", 13)
	note.add_theme_color_override("font_color", Color("#dfd4be"))
	top.add_child(note)

	_bulk_unravel_btn = Button.new()
	_bulk_unravel_btn.text = "お気に入り以外をまとめてほどく"
	_bulk_unravel_btn.custom_minimum_size = Vector2(230, 38)
	_bulk_unravel_btn.add_theme_font_size_override("font_size", 13)
	_bulk_unravel_btn.pressed.connect(_on_bulk_unravel_pressed)
	top.add_child(_bulk_unravel_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(scroll)
	TOUCH_SCROLL.attach(scroll)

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
	_prob_body.add_theme_font_size_override("normal_font_size", 15)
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
	_dust_label.text = "　銀貨：%d" % _state.dust
	_refresh_equipped_and_stats()
	_refresh_gear_list()
	_refresh_tailoring()
	_refresh_materials()
	_refresh_probability()


func _refresh_equipped_and_stats() -> void:
	for c in _equipped_box.get_children():
		c.queue_free()

	for slot_key in ["武器", "防具", "飾り"]:
		var item: Variant = _state.equipment.get(slot_key, null)
		var b_col: Color = Color("#584c45")
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0, 48)
		btn.add_theme_font_size_override("font_size", 13)
		if item is Dictionary and not item.is_empty():
			var uid: int = int(item.get("uid", -1))
			var upg: int = int(item.get("upgrade_level", 0))
			var upg_s: String = " +%d" % upg if upg > 0 else ""
			var fav_s: String = "★" if bool(item.get("is_favorite", false)) else ""
			b_col = LOOT_ROLLER.get_rarity_color(String(item.get("rarity", "普通")))
			var eff_v: float = CRAFT_SYS.get_effective_base_value(item, GameData)
			btn.text = "%s：%s%s%s (%s)\n %s +%s" % [
				slot_key, fav_s, String(item.get("name", "")), upg_s,
				FMT.lv(item), String(item.get("base_label", "")),
				_fmt_val(eff_v, String(item.get("base_stat", ""))),
			]
			btn.add_theme_color_override("font_color", b_col)
			btn.add_theme_stylebox_override("normal", _make_card_style(Color(0.11, 0.09, 0.15, 0.94), b_col, 8, 2 if uid == _selected_uid else 1))
			btn.pressed.connect(func() -> void:
				AudioManager.play_sfx("ui_tap", 0.02)
				_selected_uid = uid
				refresh_all()
			)
		else:
			btn.text = "%s：なし" % slot_key
			btn.disabled = true
			btn.add_theme_color_override("font_color", Color("#9a928a"))
			btn.add_theme_stylebox_override("normal", _make_card_style(Color(0.10, 0.08, 0.13, 0.8), Color("#453d3d"), 8, 1))
		_equipped_box.add_child(btn)

	var st: Dictionary = _state.compute_stats(GameData)
	var need: int = _state.get_exp_to_next()
	var exp_line: String = "MAX" if _state.level >= _state.max_level else "%d / %d" % [_state.exp, need]
	_stats_label.text = (
		"Lv.%d（EXP %s）\n" % [_state.level, exp_line]
		+ "攻撃力：%s　最大HP：%s\n" % [FMT.base(float(st["attack"])), FMT.num(float(st["max_hp"]))]
		+ "会心：%.1f%% (x%.2f)\n" % [float(st["crit_chance_pct"]), float(st["crit_multiplier"])]
		+ "攻速：+%.1f%%　技：+%.1f%%\n" % [float(st["attack_speed_pct"]), float(st["skill_damage_pct"])]
		+ "短縮：-%.1f%%　軽減：%.1f%%\n" % [float(st["cooldown_pct"]), float(st["damage_reduce_pct"])]
		+ "速度：%.0f　撃破回復：+%d\n" % [float(st["move_speed"]), int(st["heal_on_kill"])]
		+ "拾得：+%.1f%%　素材：+%.1f%%" % [float(st["pickup_range_pct"]), float(st["material_pct"])]
	)


func _refresh_gear_list() -> void:
	_bag_count_label.text = "持ち物 %d / %d" % [_state.inventory.size(), _state.INVENTORY_CAPACITY]
	var auto_r: String = String(_state.auto_dismantle_max_rarity)
	_auto_dismantle_btn.text = "自動分解：%s" % ("なし" if auto_r == "" else auto_r + "以下")

	for sid in _sort_buttons.keys():
		var b: Button = _sort_buttons[sid]
		b.modulate = Color("#ffe7a8") if sid == _sort_mode else Color(0.84, 0.82, 0.80, 1.0)

	for c in _gear_list_vbox.get_children():
		c.queue_free()

	var sorted_items: Array[Dictionary] = _state.get_sorted_inventory(_sort_mode)
	var selected_item: Dictionary = CRAFT_SYS.find_item_ref_by_uid(_selected_uid, _state)
	if selected_item.is_empty() and not sorted_items.is_empty():
		selected_item = sorted_items[0]
		_selected_uid = int(selected_item.get("uid", -1))

	var now := BEST.score(_state, _state.equipment)
	var ups := 0
	if sorted_items.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "持ち物袋に装備はありません。"
		empty_lbl.add_theme_font_size_override("font_size", 14)
		empty_lbl.add_theme_color_override("font_color", Color("#b8afa2"))
		_gear_list_vbox.add_child(empty_lbl)
	else:
		for item in sorted_items:
			var uid: int = int(item.get("uid", -1))
			var rarity: String = String(item.get("rarity", "普通"))
			var rcol: Color = LOOT_ROLLER.get_rarity_color(rarity)
			var upg: int = int(item.get("upgrade_level", 0))
			var upg_s: String = " +%d" % upg if upg > 0 else ""
			var fav_s: String = "★" if bool(item.get("is_favorite", false)) else ""
			var btn := Button.new()
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.custom_minimum_size = Vector2(0, 48)
			btn.add_theme_font_size_override("font_size", 15)
			btn.add_theme_color_override("font_color", rcol)
			var up := BEST.is_better(_state, item, now)
			ups += int(up)
			btn.text = " %s%s[%s] %s%s  %s (%s)" % [
				"▲ " if up else "", fav_s, rarity, String(item.get("name", "")), upg_s,
				FMT.lv(item), String(item.get("slot", "")),
			]
			if uid == _selected_uid:
				btn.add_theme_stylebox_override("normal", _make_card_style(Color(0.24, 0.20, 0.30, 0.96), rcol, 7, 2))
			else:
				btn.add_theme_stylebox_override("normal", _make_card_style(Color(0.14, 0.12, 0.18, 0.88), Color("#463d3c"), 7, 1))
			btn.pressed.connect(func() -> void:
				AudioManager.play_sfx("ui_tap", 0.02)
				_selected_uid = uid
				refresh_all()
			)
			_gear_list_vbox.add_child(btn)

	_best_btn.disabled = ups == 0
	_best_btn.text = "おすすめを着ける" if ups > 0 else "今がいちばん強い"
	_refresh_detail_panel(selected_item)


func _state_item(uid: int) -> Dictionary:
	for s in _state.SLOTS:
		if _state.equipment[s] is Dictionary and int(_state.equipment[s].get("uid", -1)) == uid:
			return _state.equipment[s]
	for x in _state.inventory:
		if int(x.get("uid", -1)) == uid:
			return x
	return {}


func _on_best_pressed() -> void:
	var names := BEST.wear_best(_state)
	AudioManager.play_sfx("quest_done" if names.size() > 0 else "ui_tap", 0.02)
	if names.size() > 0:
		_selected_uid = int(_state.equipment["武器"]["uid"]) if _state.equipment["武器"] is Dictionary else -1
	refresh_all()


func _refresh_detail_panel(item: Dictionary) -> void:
	if item.is_empty():
		_detail_title.text = "装備を選んでください"
		_detail_body.text = "一覧または装備中から選ぶと、比較・強化・分解・縫い込みができます。"
		_equip_btn.disabled = true
		_fav_btn.disabled = true
		_upgrade_btn.disabled = true
		_dismantle_btn.disabled = true
		_retailor_btn.visible = false
		_hole_btn.visible = false
		_sew_btn.disabled = true
		_revert_sew_btn.visible = false
		return

	var rarity: String = String(item.get("rarity", "普通"))
	var rcol: Color = LOOT_ROLLER.get_rarity_color(rarity)
	var upg: int = int(item.get("upgrade_level", 0))
	var is_eq: bool = String(item.get("storage_location", "bag")) == "equipped"
	var is_fav: bool = bool(item.get("is_favorite", false))
	var eff_v: float = CRAFT_SYS.get_effective_base_value(item, GameData)

	_detail_title.text = "%s【%s】%s%s" % [
		"★" if is_fav else "", rarity, String(item.get("name", "")),
		" +%d" % upg if upg > 0 else "",
	]
	_detail_title.add_theme_color_override("font_color", rcol)

	var lines: PackedStringArray = PackedStringArray()
	lines.append("部位：%s　%s　%s" % [String(item.get("slot", "")), FMT.lv(item), "（装備中）" if is_eq else ""])
	lines.append("[color=#ffe7a8]基本：%s +%s（強化 +%d / 10）[/color]" % [
		String(item.get("base_label", "")),
		_fmt_val(eff_v, String(item.get("base_stat", ""))),
		upg,
	])

	var affs: Array = item.get("affixes", [])
	lines.append("[color=#f2d08a]追加効果（%d個）：[/color]" % affs.size())
	if affs.is_empty():
		lines.append("  なし")
	else:
		for af in affs:
			if af is Dictionary:
				lines.append("  ・%s +%s" % [String(af.get("name", "")), _fmt_val(float(af.get("value", 0.0)), String(af.get("stat", "")))])

	_hole_btn.visible = BUTTONS.holes(item) > 0
	if BUTTONS.holes(item) > 0:
		var sl := BUTTONS.sewn(item)
		_hole_btn.text = "飾りボタンを付ける・外す (%d/%d)" % [sl.size(), BUTTONS.holes(item)]
		lines.append("[color=#ffd34d]飾りボタンの穴（%d/%d）：[/color]" % [sl.size(), BUTTONS.holes(item)])
		for x in sl:
			lines.append("  ・" + BUTTONS.line(String(x["id"]), int(x["g"])))

	if rarity == "伝説":
		var eff_txt: String = String(item.get("legendary_effect_note", ""))
		var lid: String = String(item.get("legendary_id", ""))
		if eff_txt == "" and GameData.legendaries_by_id.has(lid):
			eff_txt = String(GameData.legendaries_by_id[lid].get("effect", ""))
		if eff_txt != "":
			lines.append("[color=#ffd870]固有効果：%s[/color]" % eff_txt)
		var murmur: String = String(item.get("legendary_murmur", ""))
		if murmur != "":
			lines.append("[color=#c9b896]「%s」[/color]" % murmur)

	var set_txt: String = PAGES.set_text(item) if int(item.get("tailor_step", 0)) >= 1 else ""
	if item.has("odd_id"):
		var od := PAGES.set_text(item).split("\n")
		lines.append("[color=#ffd870]%s[/color]" % od[0])
		lines.append("[color=#ff7b7b]%s[/color]" % od[1])
	elif item.has("set_id"):
		lines.append("[color=#a9e0c4]そろえた効果：%s[/color]" % PAGES.set_text(item))
	if set_txt != "" and not item.has("odd_id") and not item.has("set_id"):
		lines.append("[color=#a9e0c4]そろえた効果%s：%s[/color]" % ["" if int(item.get("tailor_step", 0)) >= 2 else "（本縫いの後に働きます。本縫いは街の受付の「仕立て」）", set_txt])
	if not is_eq:
		var preview: Dictionary = _state.preview_equip_diff(item, GameData)
		var diff: Dictionary = preview.get("diff", {})
		lines.append("[color=#f2d08a]着替えたときの変化：[/color]")
		var any_d := false
		for ch in [["attack", "攻撃力", false], ["max_hp", "最大HP", false], ["crit_chance_pct", "会心率", true], ["crit_damage_pct", "会心強さ", true], ["attack_speed_pct", "攻速", true], ["skill_damage_pct", "技強さ", true], ["cooldown_pct", "短縮", true], ["damage_reduce_pct", "軽減", true], ["move_speed", "速度", false], ["heal_on_kill", "撃破回復", false]]:
			var d: float = float(diff.get(String(ch[0]), 0.0))
			if absf(d) < 0.05:
				continue
			any_d = true
			var unit := "%" if bool(ch[2]) else ""
			if d > 0.0:
				lines.append("  %s：[color=#6ef09e]▲ +%.1f%s[/color]" % [String(ch[1]), d, unit])
			else:
				lines.append("  %s：[color=#ff7b7b]▼ %.1f%s[/color]" % [String(ch[1]), d, unit])
		if not any_d:
			lines.append("  変化なし")

	_detail_body.text = "\n".join(lines)

	_equip_btn.disabled = is_eq
	_equip_btn.text = "装備中" if is_eq else "装備する"
	_fav_btn.disabled = false
	_fav_btn.text = "★解除" if is_fav else "★お気に入り"

	var max_u: int = CRAFT_SYS.get_max_upgrade(GameData)
	if upg >= max_u:
		_upgrade_btn.text = "強化最大 (+10)"
		_upgrade_btn.disabled = true
	else:
		var u_cost: int = CRAFT_SYS.get_upgrade_dust_cost(upg, GameData)
		_upgrade_btn.text = "強化 +%d (銀貨%d)" % [upg + 1, u_cost]
		_upgrade_btn.disabled = (_state.dust < u_cost)

	var dust_gain: int = CRAFT_SYS.get_disassemble_dust(item, GameData)
	_dismantle_btn.text = "分解 (+%d)" % dust_gain
	_dismantle_btn.disabled = not CRAFT_SYS.can_disassemble(item)

	var tid: String = String(item.get("tailor_id", ""))
	if tid != "" and int(item.get("level", 1)) < _state.level:
		_retailor_btn.visible = true
		_retailor_btn.text = "仕立てをLv.%dへ上げ直す" % _state.level
	else:
		_retailor_btn.visible = false

	var has_affix: bool = not affs.is_empty()
	var pts: int = CRAFT_SYS.get_field_available_sew_points(_sew_field, _state, GameData)
	_sew_field_btn.text = "縫い込む素材: %s(押すと次のフィールドへ)" % GameData.get_field_name(_sew_field)
	_sew_btn.text = "縫い込み → %s (%d/20)" % [_mark_name(_sew_field), pts]
	_sew_btn.disabled = (not has_affix) or pts < 20
	_revert_sew_btn.visible = item.has("last_sew_in_backup")


func _cycle_auto_dismantle() -> void:
	AudioManager.play_sfx("ui_tap", 0.02)
	var order := ["", "普通", "上質", "希少"]
	var idx: int = order.find(_state.auto_dismantle_max_rarity)
	_state.auto_dismantle_max_rarity = order[(idx + 1) % order.size()]
	_state.state_changed.emit()
	refresh_all()


func _on_bulk_dismantle_pressed() -> void:
	var target_rar: String = _state.auto_dismantle_max_rarity if _state.auto_dismantle_max_rarity != "" else "普通"
	var prev := CRAFT_SYS.preview_bulk_disassemble(target_rar, _state, GameData)
	if int(prev["count"]) <= 0:
		return
	_ask_confirm(
		"まとめて分解の確認",
		"%s以下の装備 %d 個を分解し、銀貨 +%d を得ます。\n（装備中と★お気に入りは分解されません）" % [target_rar, int(prev["count"]), int(prev["dust"])],
		func() -> void: CRAFT_SYS.execute_bulk_disassemble(target_rar, _state, GameData)
	)


func _on_equip_pressed() -> void:
	if _state.equip_gear(_selected_uid):
		AudioManager.play_sfx("pickup", 0.03)
		refresh_all()


func _on_favorite_pressed() -> void:
	AudioManager.play_sfx("ui_tap", 0.02)
	_state.toggle_gear_favorite(_selected_uid)
	refresh_all()


func _on_upgrade_pressed() -> void:
	var res := CRAFT_SYS.upgrade_item(_selected_uid, _state, GameData)
	if bool(res.get("ok", false)):
		AudioManager.play_sfx("level_up", 0.04)
		refresh_all()


func _on_dismantle_pressed() -> void:
	var item := CRAFT_SYS.find_item_ref_by_uid(_selected_uid, _state)
	if not CRAFT_SYS.can_disassemble(item):
		return
	var gain: int = CRAFT_SYS.get_disassemble_dust(item, GameData)
	_ask_confirm(
		"装備を分解しますか？",
		"「%s」を分解して、銀貨 +%d を得ます。" % [String(item.get("name", "")), gain],
		func() -> void:
			CRAFT_SYS.disassemble_item(_selected_uid, _state, GameData)
			_selected_uid = -1
	)


func _on_retailor_pressed() -> void:
	var item := CRAFT_SYS.find_item_ref_by_uid(_selected_uid, _state)
	var tid: String = String(item.get("tailor_id", ""))
	if tid == "" or not GameData.tailoring_by_id.has(tid):
		return
	var recipe: Dictionary = GameData.tailoring_by_id[tid]
	var ings := CRAFT_SYS.get_retailor_ingredients(recipe, GameData, int(item.get("tailor_step", 1)))
	var parts := PackedStringArray()
	for ing in ings:
		parts.append("%s ×%d（所持%d）" % [String(ing["name"]), int(ing["count"]), _state.get_material_count(String(ing["id"]))])
	if not CRAFT_SYS.has_ingredients(ings, _state):
		return
	_ask_confirm(
		"仕立ての上げ直し確認",
		"消費素材：%s\n結果：「%s」を Lv.%d → Lv.%d に上げ直します。" % [", ".join(parts), String(item.get("name", "")), int(item.get("level", 1)), _state.level],
		func() -> void: CRAFT_SYS.retailor_item(_selected_uid, _state, GameData)
	)


func _on_sew_in_pressed(field_id: String) -> void:
	var item := CRAFT_SYS.find_item_ref_by_uid(_selected_uid, _state)
	var plan := CRAFT_SYS.plan_sew_in_consumption(field_id, _state, GameData, 20)
	if not bool(plan["ok"]):
		return
	var parts := PackedStringArray()
	for sp in plan["spend"]:
		parts.append("%s ×%d" % [String(sp["name"]), int(sp["count"])])
	var mark_name := _mark_name(field_id)
	_ask_confirm(
		"縫い込みの確認",
		"消費素材（20点分）：%s\n結果：「%s」の追加効果1つを「%s」に付け直します。\n※結果が低ければ「元に戻す」で戻せます。" % [", ".join(parts), String(item.get("name", "")), mark_name],
		func() -> void: CRAFT_SYS.execute_sew_in(_selected_uid, 0, field_id, _state, GameData)
	)


func _mark_name(field_id: String) -> String:
	var stat := String(CRAFT_SYS.FIELD_MARK_AFFIX.get(field_id, ""))
	for a in GameData.affixes:
		if String(a.get("stat", "")) == stat or String(a.get("id", "")) == stat:
			return String(a.get("name", stat))
	return stat


func _refresh_tailoring() -> void:
	for c in _tailor_vbox.get_children():
		c.queue_free()

	var recipes := CRAFT_SYS.get_tailoring_recipes(GameData, CONTENT.stage())
	for rec in recipes:
		var rid: String = String(rec.get("id", ""))
		var ings := CRAFT_SYS.get_basting_ingredients(rec)
		var enough: bool = CRAFT_SYS.has_ingredients(ings, _state) and not _state.is_inventory_full()
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _make_card_style(Color(0.14, 0.12, 0.19, 0.94), Color("#6ad692") if enough else Color("#4e4648"), 9, 1))
		_tailor_vbox.add_child(card)

		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		card.add_child(hb)

		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_theme_constant_override("separation", 3)
		hb.add_child(vb)

		var mark_lbl := _mark_name(String(rec.get("field_id", rec.get("field", ""))))
		var t_lbl := Label.new()
		t_lbl.text = "【仮縫い・上質】%s（%s ／ Lv.%dで制作 ／ 印：%s）" % [
			String(rec.get("name", "")), String(rec.get("slot", "")), _state.level, mark_lbl,
		]
		t_lbl.add_theme_font_size_override("font_size", 16)
		t_lbl.add_theme_color_override("font_color", Color("#8ff0b3"))
		vb.add_child(t_lbl)

		var ing_parts := PackedStringArray()
		for ing in ings:
			ing_parts.append("%s %d / %d" % [String(ing["name"]), _state.get_material_count(String(ing["id"])), int(ing["count"])])
		var ing_lbl := Label.new()
		ing_lbl.text = "必要素材：" + "　".join(ing_parts)
		ing_lbl.add_theme_font_size_override("font_size", 13)
		ing_lbl.add_theme_color_override("font_color", Color("#dfd4be"))
		vb.add_child(ing_lbl)

		var craft_b := Button.new()
		craft_b.text = "仮縫いを作る"
		craft_b.custom_minimum_size = Vector2(132, 42)
		craft_b.add_theme_font_size_override("font_size", 14)
		craft_b.disabled = not enough
		var rec_copy: Dictionary = rec
		craft_b.pressed.connect(func() -> void:
			var confirm_ings := PackedStringArray()
			for ing in ings:
				confirm_ings.append("%s ×%d" % [String(ing["name"]), int(ing["count"])])
			_ask_confirm(
				"仮縫いの確認",
				"消費素材：%s\n結果：【上質】%s（Lv.%d・印：%s）を作ります。" % [", ".join(confirm_ings), String(rec_copy.get("name", "")), _state.level, mark_lbl],
				func() -> void: CRAFT_SYS.craft_basting(rid, _state, GameData)
			)
		)
		hb.add_child(craft_b)


func _on_bulk_unravel_pressed() -> void:
	var prev := CRAFT_SYS.preview_bulk_unravel(_state, GameData)
	if not bool(prev["ok"]):
		return
	_ask_confirm(
		"まとめて「ほどく」の確認",
		"お気に入り以外の素材 計 %d 個をほどき、銀貨 +%d にします。\n（★お気に入りの素材は残ります）" % [int(prev["total_consumed"]), int(prev["total_dust"])],
		func() -> void: CRAFT_SYS.execute_bulk_unravel(_state, GameData)
	)


func _refresh_materials() -> void:
	for c in _materials_vbox.get_children():
		c.queue_free()

	var bulk_prev := CRAFT_SYS.preview_bulk_unravel(_state, GameData)
	_bulk_unravel_btn.disabled = not bool(bulk_prev["ok"])

	var display_ids: Array[String] = []
	for mid in _state.materials.keys():
		if int(_state.materials[mid]) > 0:
			display_ids.append(String(mid))
	for m in GameData.materials:
		if m is Dictionary and int(m.get("stage", 99)) == 1:
			var mid: String = String(m.get("id", ""))
			if not display_ids.has(mid):
				display_ids.append(mid)

	for mid in display_ids:
		var mdata: Dictionary = GameData.materials_by_id.get(mid, {})
		if mdata.is_empty():
			continue
		var cnt: int = _state.get_material_count(mid)
		var is_fav: bool = _state.is_material_favorite(mid)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _make_card_style(Color(0.14, 0.12, 0.18, 0.94) if cnt > 0 else Color(0.10, 0.09, 0.13, 0.72), Color("#ffd870") if is_fav else (Color("#d9b77a") if cnt > 0 else Color("#4a4242")), 9, 1))
		_materials_vbox.add_child(card)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		card.add_child(vb)

		var top_r := HBoxContainer.new()
		top_r.add_theme_constant_override("separation", 8)
		vb.add_child(top_r)

		var name_l := Label.new()
		name_l.text = "%s%s（所持：%d個・上限なし）" % ["★" if is_fav else "", String(mdata.get("name", mid)), cnt]
		name_l.add_theme_font_size_override("font_size", 16)
		name_l.add_theme_color_override("font_color", Color("#ffe7a8") if cnt > 0 else Color("#9e968b"))
		top_r.add_child(name_l)

		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_r.add_child(sp)

		var fav_b := Button.new()
		fav_b.text = "★解除" if is_fav else "★保護"
		fav_b.custom_minimum_size = Vector2(78, 30)
		fav_b.add_theme_font_size_override("font_size", 12)
		var mid_cap := mid
		fav_b.pressed.connect(func() -> void:
			AudioManager.play_sfx("ui_tap", 0.02)
			_state.toggle_material_favorite(mid_cap)
			refresh_all()
		)
		top_r.add_child(fav_b)

		var rate := CRAFT_SYS.get_unravel_rate(mdata)
		var need_u: int = int(rate["need"])
		var dust_u: int = int(rate["dust"])
		var unrav_b := Button.new()
		unrav_b.text = "ほどく(%d→+%d)" % [need_u, dust_u]
		unrav_b.custom_minimum_size = Vector2(126, 30)
		unrav_b.add_theme_font_size_override("font_size", 12)
		unrav_b.disabled = (cnt < need_u)
		unrav_b.pressed.connect(func() -> void:
			var p := CRAFT_SYS.preview_unravel_material(mid_cap, 1, _state, GameData, true)
			if bool(p["ok"]):
				_ask_confirm(
					"「ほどく」の確認",
					"%s を %d 個消費し、銀貨 +%d にします。（残り %d 個）" % [String(p["material_name"]), int(p["consumed"]), int(p["dust"]), int(p["remaining"])],
					func() -> void: CRAFT_SYS.execute_unravel_material(mid_cap, 1, _state, GameData, true)
				)
		)
		top_r.add_child(unrav_b)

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
					var unlocked: bool = (sys_name == "ほどく" or sys_name == "縫い込み" or (sys_name == "仕立て" and what.find("仮縫い") != -1))
					var tag := "（解放済み）" if unlocked else "（準備中）"
					use_parts.append("・%s%s：%s" % [sys_name, tag, what])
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
		+ "　・[color=#e6dfd3]普通[/color]：%.1f%%（追加効果 0個 ／ 分解で銀貨 1）\n" % float(rar.get("普通", 60.0))
		+ "　・[color=#6ad692]上質[/color]：%.1f%%（追加効果 1個 ／ 分解で銀貨 3）\n" % float(rar.get("上質", 30.0))
		+ "　・[color=#6eb4ff]希少[/color]：%.1f%%（追加効果 2〜3個 ／ 分解で銀貨 10）\n" % float(rar.get("希少", 9.5))
		+ "　・[color=#f5c25b]伝説[/color]：%.1f%%（追加効果 3個・固有効果あり ／ 分解で銀貨 60）\n\n" % float(rar.get("伝説", 0.5))
		+ "[color=#f2d08a]■ 天井のしくみ[/color]\n"
		+ "　伝説以外の装備が [b]%d個[/b] 連続で落ちると、次の装備は必ず「伝説」になります。\n" % pity_limit
		+ "　（装備ドロップ累計：%d個 ／ うち伝説：%d個）\n\n" % [_state.total_gear_drops, _state.total_legendary_drops]
		+ "[color=#f2d08a]■ 強化のしくみ[/color]\n"
		+ "　銀貨を使って最大 +10 まで強化でき、1段階ごとに基本性能が +8% 上がります（失敗なし）。"
	)


static func _fmt_val(v: float, stat_key: String) -> String:
	if stat_key.ends_with("_pct"):
		if absf(v - round(v)) < 0.05:
			return "%d%%" % int(round(v))
		return "%.1f%%" % v
	if absf(v - round(v)) < 0.05:
		return "%d" % int(round(v))
	return "%.1f" % v
