extends "res://tests/live_base.gd"
## 名所めぐり、曲の切り替え、体力が少ない時の知らせの検証。


## その絵の名所を探して、そばに立つ
func go_to(fid: String, k: String, skip: int = 0) -> Dictionary:
	var c: Node2D = load("res://scripts/world/world_chunk.gd").new()
	root.add_child(c)
	var b := sphere_of(fid)
	if fid == "parlor":
		b = Vector2(5000, 4000)
	var o := Vector2i((b / 1024.0).floor())
	var hit := Vector2.INF
	for i in 900:
		var q := o + Vector2i(i % 30 - 15, i / 30 - 15)
		c.configure(q.x, q.y, main.layout, Vector2.ZERO, {})
		if c._pieces.size() == 1 and String(c._pieces[0]["tex"]) == "sc_%s_%s" % [fid, k]:
			if skip == 0:
				hit = Vector2(q) * 1024.0 + (Vector2(c._pieces[0]["node"].position) if k == "c" else Vector2(c._pieces[0]["pos"]))
				break
			skip -= 1
	c.free()
	if hit == Vector2.INF:
		return {}
	main.teleport_to_world_pos(hit + Vector2(0, 90))
	await frames(40)
	return h.sights.nearest(main.get_player_world_pos())


func run() -> Variant:
	await start("new", true)
	await skip_talk()
	var S: Node2D = h.sights
	var C: GDScript = load("res://scripts/systems/content.gd")
	print("[1] 名所の決まり")
	var bad := []
	var names := {}
	var sc: Dictionary = C.dict("config/scenery.json")["fields"]
	for fid in sc.keys():
		for p in sc[fid]["pieces"]:
			var x: Dictionary = S.info(String(p["tex"]))
			if x.is_empty() or C.tex(String(p["tex"])) == null:
				bad.append(p["tex"])
			else:
				names[x["name"]] = true
	check(bad.is_empty() and names.size() == 36, "36の名所すべてに、名前と言葉がある (%d) %s" % [names.size(), bad])

	print("[2] 見渡す")
	var o := await go_to("parlor", "a")
	check(String(o.get("kind", "")) == "sight", "高い名所に届く %s" % [o.get("label", "")])
	check(String(h.action.get("kind", "")) == "sight", "そばに立つと、操作のボタンに出る")
	var dust: int = main.player_state.dust
	var cells: int = h.ws.d["cells"].size()
	h.interact(o)
	check(h.ws.d["cells"].size() >= cells + 10, "まわりの地図が分かる (%d→%d)" % [cells, h.ws.d["cells"].size()])
	check(S.count("parlor") == 1 and int(main.player_state.dust) == dust + 25, "名所帳に残り、ごほうびが出る")
	check(S.nearest(main.get_player_world_pos()).is_empty(), "同じ場所は、同じ時間帯に2回使えない")
	h.advance_part()
	o = S.nearest(main.get_player_world_pos())
	h.interact(o)
	check(int(main.player_state.dust) == dust + 25, "2回目は、初めてのごほうびは出ない")

	print("[3] ひと休み")
	o = await go_to("parlor", "b")
	main.player.current_hp = 5
	main.player.gauge = 0.0
	await frames(30)
	check(h.hud_extra.danger.visible and h.hud_extra.danger.modulate.a > 0.2, "体力が少ないと、画面の縁で知らせる (濃さ%.2f)" % h.hud_extra.danger.modulate.a)
	var lo := 1.0
	var hi := 0.0
	for i in 200:
		await process_frame
		main.player.current_hp = 5
		lo = minf(lo, h.hud_extra.danger.modulate.a) if i > 60 else lo
		hi = maxf(hi, h.hud_extra.danger.modulate.a)
	check(hi - lo < 0.35, "縁の濃淡は、ゆるやか (差%.2f)" % (hi - lo))
	h.interact(o)
	check(main.player.current_hp == main.player.max_hp and main.player.gauge >= 30.0, "体力が全部戻り、大技がたまる")
	await frames(90)
	check(not h.hud_extra.danger.visible, "体力が戻ると、消える")

	print("[4] 宝を守る敵")
	o = await go_to("parlor", "c")
	h.interact(o)
	await seconds(1.5)
	var mine: Array = main.spawner.get_active_enemies().filter(func(e: Node2D) -> bool: return e.trk.has("sight"))
	check(mine.size() == 4 and mine.any(func(e: Node2D) -> bool: return e.is_chief()), "敵が4体、1体は班長 (%d)" % mine.size())
	check(S.nearest(main.get_player_world_pos()).is_empty(), "戦っている間は、重ねて呼べない")
	main.spawner.clear_all()
	await frames(20)
	check(S.fight.is_empty() and not S.nearest(main.get_player_world_pos()).is_empty(), "敵がいなくなったら、また触れる")
	h.interact(S.nearest(main.get_player_world_pos()))
	await seconds(1.5)
	for e in main.spawner.get_active_enemies():
		if e.trk.has("sight"):
			e.current_hp = 1
			e.take_damage(9999, Vector2.RIGHT, false, false)
	await seconds(1.0)
	check(h.objects.temporary.any(func(x: Dictionary) -> bool: return String(x["kind"]) == "chest"), "全部倒すと、宝箱が出る")
	check(S.count("parlor") == 3 and h.ws.d["sight_areas"].has("parlor"), "3つそろうと、エリアのごほうび")
	S.book()
	await frames(3)
	check(h.panel.visible, "名所帳が開く")
	h.panel.close()
	check(not S.all_seen(), "全部そろうまで、肩書きは出ない")
	for f in S.cfg()["places"].keys():
		if f != "inside_out":
			for k in ["a", "b", "c"]:
				h.ws.d["sights"]["sc_%s_%s" % [f, k]] = true
	check(S.all_seen(), "隠れたエリアの分が無くても、肩書きがもらえる")

	print("[5] 曲")
	var AM: Node = root.get_node("AudioManager")
	var tracks := {}
	for f in GD.get_active_field_ids() + ["inside_out"]:
		var b := String(GD.get_field_def(f).get("bgm", "bgm_seabed" if f == "seabed" else "bgm_parlor"))
		tracks[b] = true
		if AM._get_music_stream(b) == null:
			bad.append(b)
	check(tracks.size() == GD.get_active_field_ids().size() + 1 and bad.is_empty(), "曲は、エリアごとに違う (%d曲) %s" % [tracks.size(), bad])
	main.teleport_to_world_pos(sphere_of("sleep") + Vector2(5000, 0))
	await seconds(1.0)
	check(AM._current_bgm == "bgm_sleep", "エリアの曲 (%s)" % AM._current_bgm)
	main.teleport_to_world_pos(Vector2(0, 60))
	await seconds(1.0)
	check(AM._current_bgm == "bgm_town", "街の曲 (%s)" % AM._current_bgm)
	main.teleport_to_world_pos(sphere_of("mail") + Vector2(5000, 0))
	await seconds(1.0)
	var rare: Node2D = h.deep.bigs.show_rare(String(h.deep.bigs.list("rare")[0]))
	await seconds(1.0)
	check(rare != null and AM._current_bgm == "bgm_strong", "強い敵が近いと、強い敵の曲 (%s)" % AM._current_bgm)
	main.spawner.clear_all()
	await seconds(4.0)
	check(AM._current_bgm == "bgm_mail", "いなくなると、エリアの曲へ戻る (%s)" % AM._current_bgm)
	return true
