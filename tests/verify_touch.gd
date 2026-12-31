extends "res://tests/live_base.gd"
## 会話の画面が指の操作だけで最後まで進むことと、ワープのボタンの確認。
## 端末と同じ「指の操作」を送り、画面の中の関数は直接呼ばない。

const TEXT_AT := Vector2(640, 560)


func run() -> Variant:
	await _first_start()
	await _plain("画面を押す", 0)
	Input.emulate_mouse_from_touch = false
	await _plain("指からマウスへの変換がない端末", 0)
	Input.emulate_mouse_from_touch = true
	await _second_finger()
	await _next_button()
	await _back_key()
	await _guards()
	await _big_font()
	await _continue()
	await _warp()
	await _guide()
	await _scroll()
	return true


func touch(pos: Vector2, down: bool, idx: int = 0) -> void:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = root.get_final_transform() * pos
	e.pressed = down
	Input.parse_input_event(e)
	await frames(2)


func tap(pos: Vector2, idx: int = 0) -> void:
	await touch(pos, true, idx)
	await touch(pos, false, idx)


## 実際の時計で待つ(会話の連打よけは、実際の時計で数えるため)
func rest(ms: int = 380) -> void:
	OS.delay_msec(ms)
	await frames(1)


func mid(b: Control) -> Vector2:
	return b.get_global_rect().get_center()


func talk_again() -> void:
	h.dialogue.close()
	h.ws.d["story"].erase("chapter1")
	h.chapter1()
	await frames(3)
	await rest()


## 指だけで最後まで進める。進んだ回数を返す。
func go_through(idx: int = 0) -> int:
	var n := 0
	while h.dialogue.is_open() and n < 12:
		var d: CanvasLayer = h.dialogue
		await tap(mid(d._choices.get_child(1)) if d._waiting else TEXT_AT, idx)
		await rest()
		n += 1
	return n


func done_ok(n: int) -> bool:
	return n == h.C.dict("story.json")["chapter1"].size() and not h.dialogue.is_open() and not paused and h.ws.d["story"].has("chapter1")


func _find(n: Node, t: String) -> Button:
	if n is Button and n.is_visible_in_tree() and n.text == t:
		return n
	for c in n.get_children():
		var r := _find(c, t)
		if r != null:
			return r
	return null


## 新しく始めて、身支度の画面のボタンを指で押し、会話を終えて歩き出すまで
func _first_start() -> void:
	SAVE.start_mode = "new"
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(6)
	h = main.features
	pl = main.player
	ps = main.player_state
	main.spawner.natural = false
	var ui: CanvasLayer = h.alice.ui
	check(ui.is_open(), "最初に、始まりの場面が出る")
	await rest()
	var slides := 0
	while ui.is_open() and slides < 20:
		await tap(TEXT_AT)
		await rest()
		slides += 1
	check(slides == ui.slides().size(), "始まりの場面を、指だけで最後まで進める(%d枚)" % slides)
	var b := _find(h.panel, "この姿で始める")
	check(b != null, "次に身支度の画面が出る")
	await tap(mid(b))
	check(h.dialogue.is_open() and h.dialogue._i == 0, "姿を決めると、受付係の会話が始まる")
	await rest()
	var n := await go_through()
	check(done_ok(n), "会話を指だけで最後まで進め、ゲームが動き出す(%d回)" % n)
	check(not main.hud._attack_held and main.hud._stick_touch_id == -1, "会話を閉じた指で、攻撃や移動をしない")
	var p0: Vector2 = main.get_player_world_pos()
	await touch(main.hud._stick_center + Vector2(60, 0), true)
	await seconds(0.5)
	await touch(main.hud._stick_center + Vector2(60, 0), false)
	check(main.get_player_world_pos().distance_to(p0) > 20.0, "会話の後、指で歩ける")


func _plain(label: String, idx: int) -> void:
	await talk_again()
	var n := await go_through(idx)
	check(done_ok(n), "%s: 最後まで進む(%d回)" % [label, n])


func _second_finger() -> void:
	await talk_again()
	await touch(Vector2(100, 200), true, 0)
	await rest()
	var at: int = h.dialogue._i
	await tap(TEXT_AT, 1)
	check(h.dialogue._i == at + 1, "1本目の指を置いたままでも、2本目の指で進む")
	await touch(Vector2(100, 200), false, 0)
	await rest()
	await go_through(1)
	check(not h.dialogue.is_open(), "2本目の指だけで、最後まで進む")


func _next_button() -> void:
	await talk_again()
	var b: Button = h.dialogue._next_btn
	check(b.is_visible_in_tree() and root.get_visible_rect().encloses(b.get_global_rect()), "「次へ」のボタンが画面の中に見える")
	await tap(mid(b))
	check(h.dialogue._i == 1, "「次へ」のボタンで、1つだけ進む")


func _back_key() -> void:
	await talk_again()
	for i in h.C.dict("story.json")["chapter1"].size():
		main._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		await rest()
	check(not h.dialogue.is_open() and h.ws.d["story"].has("chapter1"), "端末の「戻る」でも、最後まで進む")


func _guards() -> void:
	await talk_again()
	await tap(TEXT_AT)
	await tap(TEXT_AT)
	check(h.dialogue._i == 1, "素早い2度押しで、文を飛ばさない")
	var d: CanvasLayer = h.dialogue
	while not d._waiting and d.is_open():   # 選択肢の出る所まで進める
		await rest()
		await tap(TEXT_AT)
	check(d._waiting and d._hint.is_visible_in_tree() and "どれか" in d._hint.text, "選択肢では、選ぶことが文字で分かる")
	var n: int = d._i
	await rest()
	await tap(Vector2(640, 100))
	check(d._waiting and d._i == n, "選択肢の外を押しても、勝手に選ばない")
	for c in d._choices.get_children():
		check(root.get_visible_rect().encloses(c.get_global_rect()), "選択肢「%s」が画面の中にある" % c.text)
	main._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	await frames(3)
	await go_through()
	check(not d.is_open() and not paused, "途中でアプリを離れて戻っても、続きから進む")


func _big_font() -> void:
	SETTINGS.store("font", 99)
	await talk_again()
	var ok := true
	for i in 12:
		if not h.dialogue.is_open():
			break
		await frames(3)
		ok = ok and root.get_visible_rect().encloses((h.dialogue._root.get_node("Card") as Control).get_global_rect())
		await tap(mid(h.dialogue._choices.get_child(2)) if h.dialogue._waiting else TEXT_AT)
		await rest()
	check(ok and not h.dialogue.is_open(), "文字を一番大きくしても、画面に収まり、最後まで進む")
	SETTINGS.store("font", 0)


## 会話の途中でアプリを閉じた人が「続きから」で始めたとき
func _continue() -> void:
	h.dialogue.close()
	h.ws.d["story"].erase("chapter1")
	h.save("test")
	await close_main()
	SAVE.start_mode = "continue"
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(8)
	h = main.features
	main.spawner.natural = false
	check(h.dialogue.is_open(), "続きから始めると、受付係の会話がもう一度出る")
	await rest()
	var n := await go_through()
	check(done_ok(n), "続きからでも、最後まで進む(%d回)" % n)


## 「ワープ」のボタンで、始めたばかりの人が遠くへ行き、街へ帰り、元の場所へ戻る
func _warp() -> void:
	var hx: Control = h.hud_extra
	var fields: Array = GD.get_active_field_ids().filter(func(f: String) -> bool: return Vector2(C.field_of(f)["center_px"][0], C.field_of(f)["center_px"][1]).length() > 1.0)
	var spots: Array = h.ws.d["doors"].keys().filter(func(k: String) -> bool: return k.begins_with("door_s"))
	check(spots.size() == fields.size() and fields.size() >= 8, "遠くの場所%dか所の扉が、最初から開いている" % spots.size())
	for b in [hx.bed_btn, main.hud._bag_btn, main.hud._pause_btn, hx.map_area]:
		check(not b.get_global_rect().intersects(hx.warp_btn.get_global_rect()), "ワープのボタンが、ほかと重ならない")
	var bad: Array = []
	for f in fields:
		await tap(mid(hx.warp_btn))
		var row: Button = null
		for l in h.panel.find_children("*", "Label", true, false):
			if l.is_visible_in_tree() and l.text != "" and l.text in ["%sの真ん中" % C.field_of(f)["name"], String(h.TOWN.of_field(f).get("name", ""))]:
				row = _find(l.get_parent().get_parent(), "行く")
		if row == null:
			bad.append(f)
			h.panel.close()
			continue
		if row.disabled:
			bad.append(f + "(押せない)")
			h.panel.close()
			continue
		row.pressed.emit()
		await frames(4)
		if h.field_id != f or paused or main.player.is_dead:
			bad.append("%s→%s" % [f, h.field_id])
	check(bad.is_empty(), "どこからでも、%dか所すべてへ行ける %s" % [fields.size(), bad])
	var p0: Vector2 = main.get_player_world_pos()
	await tap(mid(hx.warp_btn))
	await tap(mid(_find(h.panel, "行く")))
	await frames(4)
	check(h.in_town, "指で「受付の街」を押すと、街へ帰れる")
	await tap(mid(hx.warp_btn))
	await tap(mid(_find(h.panel, "戻る")))
	await frames(4)
	check(main.get_player_world_pos().distance_to(p0) < 200.0, "「さっきの場所へ戻る」で、元の場所へ戻る")
	h.save("test")
	var raw: Dictionary = SAVE.read()["data"]["world"]
	check(raw.has("warp_back") and raw["doors"].size() >= fields.size(), "戻る場所と扉が、記録に残る")
	# 裁判の中身は作らず、印だけを立てて確かめる(同じコマのうちに戻す)
	h.court.running = true
	h.open_warp()
	h.court.running = false
	check(not h.panel.is_open(), "裁判の間は、扉を呼べない")


## 右上の道案内を指で押すと、一覧が開く。押しても、歩いたり攻撃したりしない
func _guide() -> void:
	h.panel.close()
	await frames(40)
	var gb: Button = h.hud_extra.guide_btn
	check(gb.visible, "右上に、次にすることが出ている")
	await tap(mid(gb))
	check(h.panel.visible and _find(h.panel, "話を聞ける人") != null, "押すと「依頼と物語」が開く")
	await tap(mid(_find(h.panel, "話を聞ける人")))
	var b := _find(h.panel, "案内する")
	check(b != null, "話を聞ける人が並ぶ")
	await tap(mid(b))
	check(h.guide.chosen().begins_with("side:"), "「案内する」で、案内が切り替わる")
	await tap(mid(_find(h.panel, "閉じる")))
	await frames(40)
	check(not h.panel.visible and h.hud_extra.guide_tag.text.begins_with("話"), "閉じると、右上に選んだ話が出ている")


func drag(from: Vector2, to: Vector2, steps: int = 12) -> void:
	await touch(from, true)
	for i in range(1, steps + 1):
		var e := InputEventScreenDrag.new()
		e.position = root.get_final_transform() * from.lerp(to, float(i) / steps)
		e.relative = root.get_final_transform().basis_xform((to - from) / steps)
		Input.parse_input_event(e)
		await frames(1)
	await touch(to, false)


## 長い画面を、棒でも、ボタンの上からでも、指で動かせる
func _scroll() -> void:
	print("[スクロール]")
	var hit := [0]
	h.panel.open("試し", func(p: CanvasLayer) -> void:
		for i in range(30):
			p.row("%d行目" % i, "説明", [["押す", func() -> void: hit[0] += 1]]))
	await frames(4)
	var sc: ScrollContainer = h.panel._scroll
	var bar := sc.get_v_scroll_bar()
	check(bar.is_visible_in_tree() and bar.size.x >= 40.0, "スクロールの棒が太い (%.0f)" % bar.size.x)
	var b := _find(h.panel, "押す")
	var p0 := mid(b) + Vector2(0, 250)
	await drag(p0, p0 - Vector2(0, 200))
	check(sc.scroll_vertical > 150 and hit[0] == 0, "ボタンの上からなぞっても動き、ボタンは押されない (%d)" % sc.scroll_vertical)
	await seconds(1.5)
	var s0 := sc.scroll_vertical
	var row := sc.get_global_rect().position + Vector2(160, 300)
	await drag(row, row + Vector2(0, 120))
	check(sc.scroll_vertical < s0 - 80, "行の上から、逆へも動く (%d→%d)" % [s0, sc.scroll_vertical])
	await seconds(1.5)
	sc.scroll_vertical = 0
	await frames(3)
	await tap(mid(b))
	check(hit[0] == 1, "動かした後も、ボタンは普通に押せる (%d)" % hit[0])
	await frames(3)
	var top := bar.get_global_rect().position + Vector2(bar.size.x * 0.5, 30)
	await drag(top, top + Vector2(0, 200))
	check(sc.scroll_vertical > 300, "棒をつまんで動かせる (%d)" % sc.scroll_vertical)
	h.panel.close()
	await frames(2)
