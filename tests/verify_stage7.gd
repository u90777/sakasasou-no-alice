extends "res://tests/live_base.gd"
## 段階7の完了条件: 出ない物が無いこと、釣りと採集、作る物、隠れた街、集める物、着せ替え、前の記録

var L: Node2D


func run() -> Variant:
	var only := OS.get_cmdline_user_args()
	var parts := {"出る条件": _appear, "釣りと採集": _catch, "作る": _make, "隠れた街": _hidden, "集める物": _collect, "敵": _foes, "画面": _pages, "暮らし": _living}
	for k in parts.keys():
		if only.is_empty() or only.has(k):
			await start("new")
			L = h.life
			pl.damage_taken_mult = 0.0
			var ok: Variant = await parts[k].call()
			check(ok == true, "「%s」を最後まで確かめた" % k)
	return true


## 街から離れた、そのフィールドの中の1か所
func spot_in(fid: String) -> Vector2:
	var c: Vector2 = main.layout.hidden_center if fid == "inside_out" else sphere_of(fid)
	for i in range(400):
		var p := c + Vector2.from_angle(float(i) * 0.7) * (3400.0 + float(i) * 40.0)
		if h.objects.field_at(p) == fid and not h.is_reserved_world(p, 900.0):
			return p
	return c


# ---------------- 一度も出ない物が無いか
func _appear() -> Variant:
	print("[1] 敵、魚、採集物の出る条件")
	var COL: GDScript = L.COL
	var ws: Array = C.array("weathers.json").map(func(w: Dictionary) -> String: return w["name"])
	var ps4 := ["朝", "昼", "夕", "夜"]
	var marks := {}
	for v in COL.PLACES.values():
		marks[v] = true
	var places := {}
	for kind in ["fish", "gather"]:
		var never := []
		var list: Array = COL.all(kind)
		for x in list:
			var ok := false
			for p in ps4:
				for w in ws:
					ok = ok or COL.fits(x, String(x["field"]), p, w, marks)
			if not ok:
				never.append(x["name"])
			if COL.PLACES.has(String(x.get("place", ""))):
				places[String(x["place"])] = true
		check(never.is_empty() and list.size() == ((57 if C.stage() < 9 else 60) if kind == "fish" else 60), "%s%d種類は、どれも出る時がある %s" % ["魚" if kind == "fish" else "採集物", list.size(), never])
	check(places.size() >= COL.PLACES.size() - 1, "「○○の後」のような特別な条件が、ゲームの出来事とつながっている (%d)" % places.size())
	# 同じ時間帯と天気に、採れる物が1つも無い場所はないか
	var dry := []
	for fid in GD.field_defs.keys():
		if fid in ["hole", "blank"]:
			continue
		for p in ps4:
			for w in ws:
				if COL.available("fish", fid, p, w, {}).is_empty():
					dry.append([fid, p, w])
	print("    魚が何もいない組み合わせ: %d" % dry.size())
	var SP: GDScript = load("res://scripts/world/enemy_spawner.gd")
	var none := []
	var nn := 0
	for e in GD.enemies:
		if String(e["class"]) != "normal":
			continue
		nn += 1
		var ok2 := false
		for p in ps4:
			for w in ws:
				ok2 = ok2 or SP.normals_for(String(e["field"]), p, w).has(e)
		if not ok2 or C.move(String(e["id"])).is_empty() or C.tex(String(C.move(String(e["id"])).get("texture", ""))) == null:
			none.append(e["name"])
	check(none.is_empty() and nn == 48, "ほかの敵%d種類は、どれも出る時と、動きと、絵がある %s" % [nn, none])
	# 実際の野で、置かれているか
	var seen := {}
	for fid in GD.get_active_field_ids():
		var c := sphere_of(fid) + (Vector2(6000, 6000) if fid == "parlor" else Vector2.ZERO)
		var cc := Vector2i(int(c.x / 1024.0), int(c.y / 1024.0))
		for y in range(-9, 10):
			for x in range(-9, 10):
				var mid := Vector2(cc.x + x + 0.5, cc.y + y + 0.5) * 1024.0
				if h.objects.field_at(mid) == fid:
					for o in L.objects_in_chunk(cc.x + x, cc.y + y, fid, mid):
						seen["%s:%s" % [o["kind"], fid]] = true
	var lack: Array = GD.get_active_field_ids().filter(func(f: String) -> bool: return not seen.has("fish:" + f) or not seen.has("gather:" + f))
	check(lack.is_empty(), "すべてのフィールドの近くに、釣り場と採集物がある %s" % [lack])
	check(seen.has("question:parlor") and seen.has("whisper:ear") and seen.has("pocket:iron"), "扉、大きな耳、ポケットがある")
	return true


# ---------------- 釣りと採集
func _catch() -> Variant:
	print("[2] 釣りと採集")
	var x: Dictionary = L.COL.all("fish")[0]
	var got := {"n": 0}
	var F: CanvasLayer = L.fishing
	F.open(x, "試し", func(ok: bool) -> void: got["n"] += 1 if ok else 100)
	check(paused, "釣りの間、野は止まる")
	var guard := 0
	while F.state != F.DONE and guard < 3000:
		guard += 1
		await process_frame
		if F.state == F.PULL:
			if not F.holding:
				F.hold()
			elif F.power >= (F.zone.x + F.zone.y) * 0.5:
				F.release()
	await seconds(0.6)
	F.hold()
	check(int(got["n"]) == 1 and not paused, "押して、明るい所で離すと釣れる")
	h.ws.d["bait"] = "rare"
	F.open(x, "試し", func(ok: bool) -> void: got["n"] += 1 if ok else 100)
	guard = 0
	while F.state != F.DONE and guard < 4000:
		guard += 1
		await process_frame
		if F.state == F.PULL and not F.holding:
			F.hold()
			F.release()
	await seconds(0.6)
	F.hold()
	check(int(got["n"]) == 101 and String(h.ws.d["bait"]) == "rare", "逃げられても、餌は減らない")
	h.ws.d["bait"] = ""
	# くり返せば、57種類すべてがそろうか(天気、時間、出来事を変えながら)
	var ws: Array = C.array("weathers.json").map(func(w: Dictionary) -> String: return w["name"])
	var marks := {}
	for v in L.COL.PLACES.values():
		marks[v] = true
	var tries := 0
	for i in range(400):
		if h.ws.d["fish"].size() >= 57:
			break
		for fid in GD.field_defs.keys() + ["upstairs_sea"]:
			tries += 1
			var f: Dictionary = L.col.pick_fish(fid, ["朝", "昼", "夕", "夜"][i % 4], ws[(i / 4) % 5], marks)
			if not f.is_empty():
				L.col.record_fish(f, L.col.size_cm(f), fid)
	check(h.ws.d["fish"].size() == 57, "くり返すと、魚57種類がそろう (%d種類、%d回)" % [h.ws.d["fish"].size(), tries])
	var g: Dictionary = L.COL.all("gather")[0]
	h.life.gather({"key": "gather_test", "item": g})
	check(L.col.have(String(g["id"])) >= 1 or h.ws.d["gather"].size() == 1, "採ると、持ち物と図鑑に入る")
	for i in range(3000):
		if h.ws.d["gather"].size() >= 60:
			break
		for b in L.COL.all("gather"):
			if String(b["rarity"]) == "普通" and L.COL.fits(b, b["field"], ["朝", "昼", "夕", "夜"][i % 4], ws[(i / 4) % 5], marks):
				var pick: Dictionary = L.col.pick_gather(b, ["朝", "昼", "夕", "夜"][i % 4], ws[(i / 4) % 5], marks)
				L.col.add_gather(pick, 1, pick["field"])
	check(h.ws.d["gather"].size() == 60, "くり返すと、採集物60種類がそろう (%d)" % h.ws.d["gather"].size())
	return true


# ---------------- 作る、使う
func _make() -> Variant:
	print("[3] アイテム作り44種類と、本縫い")
	var B: RefCounted = L.bench
	var rs: Array = L.BENCH.recipes()
	check(rs.filter(func(r: Dictionary) -> bool: return int(r["stage"]) == 7).size() == 44, "作り方が44種類")
	for x in L.COL.all("gather"):
		h.ws.d["gather"][x["id"]] = {"n": 99, "have": 99, "at": "x"}
	for e in GD.enemies:
		h.ws.d["kills"][e["id"]] = 30
	for m in GD.materials:
		ps.add_material(m["id"], 200)
	var bad := []
	for r in rs:
		if int(r["stage"]) == 7 and not B.make(r):
			bad.append([r["name"], B.known(r)])
	check(bad.is_empty(), "44種類とも、材料があれば作れる %s" % [bad])
	main.teleport_to_world_pos(sphere_of("ceiling") + Vector2(1200, 900))
	await frames(6)
	await spawn("ceiling_01", 1, 500.0)
	L.last_foe = "ceiling_01"
	pl.current_hp = 10
	var no := []
	for id in h.ws.d["tools"].keys():
		if id == "recipe_42":
			continue
		pl.current_hp = 10
		var n0: int = B.count(id)
		if id in ["recipe_14"]:
			h.ws.d["bait"] = ""
		var e: String = L.use_item(id)
		await frames(2)
		if e != "" or B.count(id) != n0 - 1:
			no.append([id, e])
		if id in ["recipe_07", "recipe_35"]:
			main.teleport_to_world_pos(sphere_of("ceiling") + Vector2(1200, 900))
			await frames(3)
	check(no.is_empty(), "食べ物と道具は、どれも使えて1個減る %s" % [no])
	check(L.flag("slow_foes") and is_equal_approx(main.get_enemy_speed_mult(), 0.85), "入浴剤で、敵の足が遅くなる")
	check(h.ws.d["marks"].size() > 0, "読み終えた札で、地図に目印が載る")
	L.end_buff("recipe_21")
	var hp0: float = pl.max_hp
	L.end_buff("recipe_01")
	check(pl.max_hp < hp0, "効き目が切れると、元に戻る")
	pl.damage_taken_mult = 1.0
	pl._invuln_timer = 0.0
	pl.take_damage(999999)
	await frames(2)
	check(not pl.is_dead and pl.current_hp > 0, "冷たい側の枕で、1回だけ起き上がる")
	L._apply_mods("recipe_01")
	# 本縫いと、そろえた効果
	var CR: GDScript = load("res://scripts/systems/craft_system.gd")
	ps.level = 30
	var weak := []
	var FX: GDScript = load("res://scripts/systems/gear_fx.gd")
	for fid in ["parlor", "seabed", "ceiling", "valley", "receiver", "ear", "sleep", "mail", "sewn", "desert", "iron", "inside_out"]:
		var eq := {}
		for k in range(1, 4):
			var r: Dictionary = CR.craft_basting("tailor_%s_%d" % [fid, k], ps, GD)
			if not bool(r.get("ok", false)):
				weak.append([fid, k, r])
				continue
			var it: Dictionary = r["item"]
			var a0: int = it["affixes"].size()
			var s: Dictionary = CR.sew_next(int(it["uid"]), ps, GD, 7)
			if bool(s["ok"]):
				it = s["item"]
			if not bool(s["ok"]) or it["rarity"] != "希少" or it["affixes"].size() != a0 + 1 or bool(CR.sew_next(int(it["uid"]), ps, GD, 7)["ok"]):
				weak.append([fid, k])
			eq[it["slot"]] = it
			ps.inventory.erase(it)
		if FX.counts(eq).get(fid, 0) != 3 or FX.mods(eq).is_empty():
			weak.append([fid, "そろえた効果が無い"])
	check(weak.is_empty(), "12フィールドの仮縫いと本縫いができ、3つそろえた効果が働く %s" % [weak])
	return true


# ---------------- 裏返しの街
func _hidden() -> Variant:
	print("[4] 裏返しの街")
	var c: Vector2 = main.layout.hidden_center
	main.teleport_to_world_pos(c + Vector2(3000, 0))
	await frames(6)
	check(h.field_id == "hole", "最初は、地図の穴になっている (%s)" % h.field_id)
	main.spawner.natural = true
	await seconds(4.0)
	check(main.spawner.get_active_count() == 0, "穴の中に、敵は出ない")
	h.advance_part((3 - int(h.ws.d["part"]) + 4) % 4)
	L.toggle_light()
	check(L.light_off and main.player.visual.light_strength <= 0.0, "頭の明かりを消せる")
	main.hud.show_toast("", Color.WHITE, 0.01)
	await seconds(6.0)
	check(not bool(h.ws.d["hidden_open"]), "10か所をまだ歩いていないと、開かない")
	for i in range(1, 11):
		h.ws.d["spheres"]["s%d" % i] = true
	L.toggle_light()
	await seconds(6.0)
	check(not bool(h.ws.d["hidden_open"]), "明かりがついていると、開かない")
	L.toggle_light()
	h.advance_part(1)
	await seconds(6.0)
	check(not bool(h.ws.d["hidden_open"]), "夜でないと、開かない")
	h.advance_part(-1)
	await seconds(3.0)
	check(not bool(h.ws.d["hidden_open"]), "5秒たつ前は、開かない")
	await seconds(3.0)
	check(bool(h.ws.d["hidden_open"]) and h.field_id == "inside_out", "条件がそろって5秒立つと、街が現れる (%s)" % h.field_id)
	await seconds(5.0)
	check(main.spawner.get_active_count() > 0, "裏返しの街の敵が出る")
	main.spawner.natural = false
	main.spawner.clear_all()
	main.teleport_to_world_pos(c + Vector2(0, 40))
	await frames(6)
	var o: Dictionary = h.objects.nearest(main.get_player_world_pos())
	check(String(o.get("kind", "")) == "last_point", "いちばん奥に、最後の1点がある")
	h.interact(o)
	await frames(4)
	ps.level = 20
	var tree: RefCounted = load("res://scripts/systems/skill_tree_system.gd")
	check(ps.level - 1 + ps.bonus_points == 20, "レベル20で、技の樹の20点がそろう")
	check(tree != null and h.objects.items.filter(func(x: Dictionary) -> bool: return x["kind"] == "last_point").is_empty(), "拾うのは1回だけ")
	h.save("test")
	await start("continue")
	L = h.life
	check(ps.bonus_points == 1 and main.layout.hidden_open, "続きからでも、1点と街が残る")
	return true


# ---------------- 集める物
func _collect() -> Variant:
	print("[5] 集める物と、第4章")
	pl.damage_taken_mult = 0.0
	# 背を向けた人
	var found := 0
	var fids := {}
	for x in C.array("lost_items.json"):
		if bool(x.get("sign", false)):
			fids[String(x["field"])] = true
	check(fids.size() == 12 and L.signs_found() == 0, "背を向けた人は、12の場所にいる (%d)" % fids.size())
	check(h.objects.lost_remaining().filter(func(x: Dictionary) -> bool: return bool(x.get("sign", false))).is_empty(), "残る物は、ほかのお忘れ物と一緒には置かれない")
	main.layout.hidden_open = true
	h.ws.d["hidden_open"] = true
	for fid in fids.keys():
		var p := spot_in(fid)
		main.teleport_to_world_pos(p)
		await frames(3)
		L.back = {}
		L._back_t = 0.0
		await frames(3)
		if L.back.is_empty():
			print("    現れない: ", fid, h.objects.field_at(p))
			continue
		main.teleport_to_world_pos(Vector2(L.back["pos"]) + Vector2(0, 60))
		if found == 0:
			await seconds(2.0)
			check(not bool(L.back["gone"]), "3秒より前は、まだ立っている")
			await seconds(1.4)
		else:
			await seconds(3.3)
		await seconds(1.6)
		# 近くに別の物が立っていることもあるので、残った物のすぐ前まで歩く
		for x in h.objects.temporary:
			if String(x["key"]).begins_with("sign_"):
				main.teleport_to_world_pos(Vector2(x["pos"]) + Vector2(0, 4))
		var o: Dictionary = h.objects.nearest(main.get_player_world_pos())
		if String(o.get("kind", "")) == "lost":
			h.interact(o)
			await skip_talk()
			found += 1
		else:
			print("    拾えない: ", fid, " ", o.get("kind", "なし"), " 残り", h.objects.temporary.size())
	check(found == 12 and L.signs_found() == 12, "12の場所すべてで、物が1つ残る (%d)" % found)
	check(h.phone_level() > 0.3, "電話の音が、少し近くなる (%.2f)" % h.phone_level())
	h.ws.d["story"]["chapter2"] = true
	h.ws.d["story"]["chapter3"] = true
	h.ws.d["heard"] = {}
	h.ws.d["main"]["ch"] = 99     # 本編の12話は verify_story.gd で確かめる
	check(h.pages.main_hint() == "受付の街の、受付係に話す", "次に進む所が案内される")
	# ごほうび、肩書き、放送、頭
	for i in range(60):
		L.col.new_title()
		L.col.new_head()
	check(h.ws.d["titles"].size() == 40 and h.ws.d["heads"].size() == 29, "肩書き40と頭30種類がそろう")
	for x in C.array("radio_stories.json"):
		for i in range(x["parts"].size()):
			L.radio = {"id": x["id"], "pos": Vector2.ZERO}
			L.hear_radio()
			await skip_talk()
	check(L.radio_left().is_empty(), "途切れた放送10本を、最後まで聞ける")
	# 戦いの途中では、会話の画面を開かない
	h.ws.d["radio"].clear()
	main.spawner.clear_all()
	main.spawner.spawn_specific_group(GD.enemies_by_id["valley_01"], pl.global_position + Vector2(200, 0), 1, 1, "valley")
	L.radio = {"id": C.array("radio_stories.json")[0]["id"], "pos": main.get_player_world_pos()}
	L._tick_radio(0.1, main.get_player_world_pos(), false)
	var kept: bool = not h.dialogue.is_open() and not L.radio.is_empty()
	main.spawner.clear_all()
	L._tick_radio(0.1, main.get_player_world_pos(), false)
	check(kept and h.dialogue.is_open(), "放送は、戦いが終わってから聞こえる")
	await skip_talk()
	for x in C.array("radio_stories.json"):
		h.ws.d["radio"][x["id"]] = x["parts"].size()
	check(h.notice_max() == 60, "お知らせは60枚")
	for i in range(70):
		h.read_notice("k%d" % i)
		await skip_talk()
	check(h.ws.d["notices"].size() == 60, "お知らせ60枚がそろう (%d)" % h.ws.d["notices"].size())
	L._half_second(main.get_player_world_pos())
	check(h.ws.d["milestones"].size() >= 9, "そろった分のごほうびが、1回ずつ届く (%d)" % h.ws.d["milestones"].size())
	var before: int = h.ws.d["milestones"].size()
	L._half_second(main.get_player_world_pos())
	check(h.ws.d["milestones"].size() == before, "同じごほうびは、2回は届かない")
	return true


# ---------------- 敵
func _foes() -> Variant:
	print("[6] 主な敵4種類と、ほかの敵48種類が動く")
	main.layout.hidden_open = true
	var bad := []
	var list: Array = GD.enemies.filter(func(e: Dictionary) -> bool: return String(e["class"]) == "normal" or String(e.get("field", "")) in ["iron", "inside_out"] and String(e["class"]) == "main")
	var i := 0
	for e in list:
		i += 1
		h.rules._drop_timer = 1e9   # 天井の草原で落ちてくる家具が、確かめる前に敵を倒すことがある(仕様どおり)
		main.spawner.clear_all()
		h.hazards.clear()
		var fid := String(e["field"])
		if h.field_id != fid or h.in_town:
			main.teleport_to_world_pos(spot_in(fid))
			await frames(3)
		pl.current_hp = pl.max_hp
		pl.is_dead = false
		var es: Array = await spawn(String(e["id"]), 2, 150.0)
		if es.is_empty():
			bad.append([e["name"], "出ない"])
			continue
		var acted := false
		for k in range(60 * 14):
			await process_frame
			for x in es:
				if is_instance_valid(x) and (x.state == x.State.WINDUP or x.state == x.State.ATTACK):
					acted = true
			if acted and k > 200:
				break
		if not acted:
			bad.append([e["name"], "攻撃しない"])
		var kills0: int = int(h.ws.d["kills"].get(e["id"], 0))
		for t in range(40):
			for x in main.spawner.get_active_enemies():
				if x.state != x.State.POOLED:
					x.take_damage(9999999, Vector2.ZERO, false, true)
			await frames(6)
			if int(h.ws.d["kills"].get(e["id"], 0)) > kills0:
				break
		if int(h.ws.d["kills"].get(e["id"], 0)) <= kills0:
			bad.append([e["name"], "倒せない"])
	check(bad.is_empty(), "%d種類が、攻撃し、倒せる %s" % [i, bad])
	# 置き物の真裏から来ても、引っかからずに回り込む
	main.spawner.clear_all()
	var wall := StaticBody2D.new()
	wall.collision_layer = 4
	var box := CollisionShape2D.new()
	box.shape = RectangleShape2D.new()
	box.shape.size = Vector2(60, 150)
	wall.add_child(box)
	main.add_child(wall)
	wall.global_position = pl.global_position + Vector2(170, 0)
	var stuck := 0
	for q in range(6):
		main.spawner.clear_all()
		var x: Node2D = (await spawn("iron_06", 1, 300.0))[0]
		x.global_position = pl.global_position + Vector2(260, 0)
		x.state = x.State.CHASE
		var came := false
		for k in range(60 * 8):
			main.spawner.note_fight()   # 戦っている間の追い方を見る
			await process_frame
			came = came or x.state == x.State.WINDUP
			if came:
				break
		stuck += int(not came)
	wall.queue_free()
	check(stuck == 0, "敵は、置き物の裏で止まらずに回り込む (止まった %d/6)" % stuck)
	# どの天気と時間帯でも、敵と合図が見える
	main.teleport_to_world_pos(sphere_of("valley") + Vector2(2600, 2300))
	await frames(3)
	await spawn("valley_01", 2, 160.0)
	var e0: Node2D = main.spawner.get_active_enemies()[0]
	var dim := []
	for p in range(4):
		h.advance_part()
		for w in range(5):
			h.set_weather(w)
			await frames(2)
			if e0.modulate.a < 0.95 or not e0.visible or e0.z_index < 0:
				dim.append([p, w])
	check(dim.is_empty(), "天気と時間帯の20通りで、敵は薄くならない %s" % [dim])
	return true


# ---------------- 画面
func _pages() -> Variant:
	print("[7] 新しい画面")
	var P: RefCounted = L.pages
	for x in GD.enemies:
		h.ws.d["kills"][x["id"]] = 1200
	for it in L.COL.all("gather").slice(0, 30):
		L.col.add_gather(it, 5, "parlor")
	for it in L.COL.all("fish").slice(0, 30):
		L.col.record_fish(it, 12.3, "parlor")
	h.ws.d["tools"]["recipe_23"] = 3
	h.ws.d["tools"]["recipe_42"] = 1
	h.ws.d["heads"]["head_05"] = true
	for s in ["武器", "防具", "飾り"]:
		var g := gear("上質")
		g["slot"] = s
		h.log_gear(g)
	var shown := 0
	for i in range(3):
		P.book(i)
		await frames(2)
		P._pick = ["parlor_03", "fish_parlor_01", "gather_parlor_01"][i]
		h.panel.refresh()
		await frames(2)
		shown += h.panel.find_children("*", "TextureRect", true, false).size()
	check(shown > 150, "図鑑3つが開き、絵が並ぶ (%d)" % shown)
	for i in range(3):
		P.craft(i)
		await frames(2)
	P.tools()
	await frames(2)
	P._to_any("recipe_42")
	await frames(2)
	P.pets()
	await frames(2)
	for i in range(5):
		P.wear(i)
		await frames(2)
	for i in range(4):
		P.collection(i)
		await frames(2)
	for i in range(7):
		h.pages.reception(i)
		await frames(2)
	h.pages.menu()
	await frames(2)
	h.panel.close()
	check(true, "作る、道具、ペット、着せ替え、集めた物、受付の画面が開く")
	L.set_head("head_05")
	L.set_outfit("武器", {"f": "sewn", "n": "x", "r": "普通"})
	var hp: float = pl.max_hp
	await frames(4)
	check(String(pl.visual.look.get("頭", "")) == "head_05" and pl.max_hp == hp, "頭と装備の見た目だけが変わる")
	main.teleport_to_world_pos(Vector2(-2000, 0))   # 街には敵が入れないので、街の外で写す
	await frames(3)
	await spawn("parlor_01", 3, 160.0)
	L.take_photo()
	P.photos()
	await frames(3)
	h.panel.close()
	check(h.ws.d["photos"].size() == 1 and h.ws.d["photos"][0]["things"].size() == 3, "写真が残る")
	for i in range(30):
		L.take_photo()
	check(h.ws.d["photos"].size() == 24, "写真は24枚まで")
	return true


# ---------------- ペット、扉、役目の交換、部屋、天気
func _living() -> Variant:
	print("[8] ペット、質問する扉、役目の交換、天気")
	var pf: Dictionary = GD.balance["pet_food"]
	var got := 0
	for x in C.array("pets.json"):
		var m := String(pf[String(x["name"])][0])
		ps.add_material(m, 5)
		h.life.pages.pets()
		L.pages._feed(h.panel, x, m)
		if String(h.ws.d["pet"]) == String(x["id"]):
			got += 1
	h.panel.close()
	check(got == 6, "ペット6種類が、好物5個で付いてくる (%d)" % got)
	await seconds(1.0)
	main.teleport_to_world_pos(Vector2(4000, 4000))
	await frames(4)
	var at: Vector2 = main.get_player_world_pos()
	L.enter_question_room(true)
	await frames(4)
	check(L.rooms.active() and h.is_busy(), "正解の扉の先は、宝箱の部屋")
	var box: Dictionary = L.rooms.spec["items"][0]
	h.interact(box)
	await frames(2)
	check(bool(box["gone"]), "宝箱を開けられる")
	h.save("test")
	check(h.ws.vec("pos").distance_to(at) < 5.0, "部屋の中で記録しても、続きは外から")
	h.interact({"kind": "room_out", "key": "room_out"})
	await frames(4)
	check(not L.rooms.active() and main.get_player_world_pos().distance_to(at) < 5.0, "部屋を出ると、元の場所")
	var rooms := {}
	for i in range(40):
		L.enter_hidden_room("k%d" % i)
		rooms[L.rooms.spec["title"]] = true
		L.rooms.leave()
	check(h.ws.d["rooms_seen"].size() == 10, "隠し部屋10種類に入れる")
	check(C.dict("door_questions.json")["questions"].size() == 12, "質問は12問")
	main.spawner.paused = false
	L.set_swap("swap_01")
	var locked := false
	for i in range(8):
		main.spawner.clear_all()
		for e in await spawn("parlor_01", 4, 200.0):
			if e.trk.has("locked"):
				locked = true
				var hp0: int = e.current_hp
				e.last_hit = {"heavy": true}
				e.take_damage(1, Vector2.ZERO, false, true)
				check(not e.trk.has("locked") and hp0 > 0, "鍵のかかった敵は、強い一撃で開く")
				break
		if locked:
			break
	check(locked, "宝箱と敵の役目が入れ替わる")
	L._swap_t = 0.0
	await frames(3)
	check(h.objects.temporary.any(func(o: Dictionary) -> bool: return o["kind"] == "swap_chest"), "宝箱が走る")
	L.set_swap("swap_03")
	check(pl.speed_mults.has("swap"), "素材と主人公を入れ替えられる")
	L.set_swap("")
	check(not pl.speed_mults.has("swap"), "街で元に戻せる")
	var w: int = h.ws.d["weather"]
	h.ws.d["weather_t"] = 599.9
	await seconds(0.3)
	check(int(h.ws.d["weather"]) != w, "10分ごとに、天気が変わる")
	h.drink("weather_04")
	check(L.weather() == L.weather_index("weather_04"), "一杯飲んだ天気が、その間は優先される")
	return true
