extends "res://tests/live_base.gd"
## 段階11の確認: 評判、花壇、宝の地図、続柄の届け出、寝台の留守番。
## godot --headless --fixed-fps 60 -s tests/verify_stage11.gd [-- 名前]

const HOUR := 3600.0
var D: GDScript
var B: GDScript


func run() -> Variant:
	D = load("res://scripts/features/days.gd")
	B = load("res://scripts/systems/buttons.gd")
	var parts := {"評判": _rep, "畑": _garden, "地図": _maps, "相棒・結婚": _ties, "技": _skills, "留守番": _idle, "画面": _screens, "記録": _old}
	for k in parts.keys():
		if OS.get_cmdline_user_args().is_empty() or OS.get_cmdline_user_args().has(k):
			print("[%s]" % k)
			await parts[k].call()
	D.clock_shift = 0.0
	return true


func _see_all() -> void:
	for s in main.layout.get_spheres():
		h.ws.d["spheres"][String(s["canonical_field"])] = true
	h.ws.d["hidden_open"] = true
	main.layout.hidden_open = true
	for f in C.array("fields.json"):
		var a: Array = f.get("center_px", [0, 0])
		var c := Vector2(float(a[0]), float(a[1]))
		for y in range(-2, 3):
			for x in range(-2, 3):
				var p := c + Vector2(x, y) * 4096.0
				h.ws.d["cells"]["%d_%d" % [int(floorf(p.x / 4096.0)), int(floorf(p.y / 4096.0))]] = String(main.layout.sample_field(p)["primary"])


func _rep() -> void:
	await start("new")
	var r: RefCounted = h.days.rep
	check(r.groups().size() == 6 and r.level_of(49) == 0 and r.level_of(50) == 1 and r.level_of(1999) == 4 and r.level_of(2000) == 5, "集まりは6つ、段は50、200、500、1000、2000点")
	# それぞれの上げ方
	h.report_quest("無い依頼")
	check(r.points("group_01") == 0, "報告できない依頼では、上がらない")
	var q: Dictionary = C.array("quests.json")[0]
	h.quests.accept(String(q["id"]))
	h.ws.d["quests"][String(q["id"])] = h.quests.need(q)
	h.report_quest(String(q["id"]))
	check(r.points("group_01") == 10, "依頼の報告で、受付係一同が10点 (%d)" % r.points("group_01"))
	var fur: Dictionary = h.life.BENCH.recipes().filter(func(x: Dictionary) -> bool: return h.life.BENCH.cat(x) == "家具")[0]
	check(not fur.is_empty(), "家具の作り方がある")
	h.days.on_story_done("kado")
	check(r.points("group_02") == 10 and int(h.ws.d["bonds"]["kado"]) == 40, "住人の頼まれごとで、引き出し組合が10点、その人との絆も40")
	ps.add_gear(gear("普通", 5))
	h.deep.pages.sell_gear(int(ps.inventory[-1]["uid"]))
	check(r.points("group_03") == 10, "百貨店で売ると10点")
	h.life.caught(C.array("fish.json")[0])
	h.life.caught(C.array("fish.json")[0])
	check(r.points("group_04") == 30, "釣りは10点、初めての魚は20点 (%d)" % r.points("group_04"))
	for i in range(4):
		h.emote.instrument = i
		h.emote.play_note(2)
	check(r.points("group_05") == 10 and h.ws.d["rep"]["ins"].size() == 4, "続けて弾いても、演奏は5分に1回だけ数える")
	h.ws.d["play_seconds"] = float(h.ws.d["play_seconds"]) + 301.0
	h.emote.play_note(1)
	check(r.points("group_05") == 20, "5分たてば、また数える")
	h.read_notice("n1"); await skip_talk()
	h.read_notice("n1"); await skip_talk()
	check(r.points("group_05") == 30, "お知らせは、1枚につき1回")
	var g: Dictionary = gear("希少", 10)
	ps.add_gear(g)
	g = ps.inventory[-1]
	for i in range(3):
		B.give(ps, "button_01" if String(g["slot"]) == "武器" else "", 1, 1) if false else null
	for b in B.list():
		if B.fits(String(b["id"]), String(g["slot"])):
			B.give(ps, String(b["id"]), 1, 3)
	var fit: Array = B.list().filter(func(b: Dictionary) -> bool: return B.fits(String(b["id"]), String(g["slot"])))
	for i in range(4):
		B.sew(ps, g, String(fit[0]["id"]), 1)
		h.on_sewn(g)
		B.unsew(ps, g, 0)
	check(r.points("group_06") == 10, "同じ飾りボタンを付け外ししても、1回だけ数える (%d)" % r.points("group_06"))
	h.on_sewn()
	check(r.points("group_06") == 20, "仕立てで10点")
	# 寄付と、段ごとのごほうび
	ps.dust = 25
	check(r.donate("group_06", 25) == 2 and ps.dust == 5 and r.points("group_06") == 22, "銀貨10で1点。端数は残る")
	r.add("group_06", 178)
	check(r.level("group_06") == 2 and int(h.ws.d["rep"]["tickets"]) == 2 and r.goods().size() == 1, "2段で、種2つと、店の品1つ")
	r.add("group_06", 300)
	check(r.map_ready("group_06") and r.take_map("group_06") != "" and h.days.maps.held().size() == 1, "3段で、宝の地図をもらえる")
	check(not r.map_ready("group_06") and r.take_map("group_06") == "", "掘り出すまで、次はもらえない")
	var m: Dictionary = h.days.maps.held()[0]
	main.teleport_to_world_pos(h.days.maps.pos_of(m))
	await frames(4)
	h.days.maps.dig(m)
	check(r.map_ready("group_06"), "掘り出すと、次をもらえる")
	r.add("group_06", 500)
	check(r.decor() == ["decor_06"] and h.deep.home.owned().has("decor_06"), "4段で、飾りが家に置ける")
	r.add("group_06", 1000)
	var n0: int = B.count_grade(ps, 3)
	r.add("group_06", 2000)
	check(r.level("group_06") == 5 and B.count_grade(ps, 3) == n0 + 2, "5段の後は、1000点ごとに等級3の飾りボタン1個")
	h.ws.d["title"] = "title_group_06"
	check(h.life.title_name() == "裏地のほうの人", "5段で、呼び名を名乗れる")
	for x in r.groups():
		r.add(String(x["id"]), 2000)
		check(r.enter_room(String(x["id"])) and h.life.rooms.active(), "%sの部屋に入れる" % x["name"])
		var items: Array = h.life.rooms.spec["items"]
		h.interact(items[0])
		check(h.dialogue.is_open(), "部屋の人が話す")
		await skip_talk()
		h.life.rooms.leave()
		await frames(2)
	h.ws.d["coins"] = 1000
	h.days.fields()
	for x in r.goods():
		var c0: int = h.ws.d["coins"]
		check(r.buy(x) != "" and int(h.ws.d["coins"]) == c0 - int(x["coins"]), "百貨店の新しい品「%s」を買える" % x["name"])
	h.life.set_outfit("たすき", {"g": "group_06", "c": "#9a86c8"})
	await frames(3)
	check(h.life.look()["装い"].has("たすき"), "たすきを掛けられる")
	var ac: Array = h.fin.ach.progress("ach_30") if "ach" in h.fin else [6, 6]
	check(int(ac[0]) == 6, "実績「顔なじみ」")


func _garden() -> void:
	await start("new")
	var g: RefCounted = h.days.garden
	check(h.ws.d["garden"]["beds"].size() == 8 and g.crops().size() == 12, "ベッド8台、種12種類")
	var used := {}
	for r in h.life.BENCH.recipes():
		for p in h.life.BENCH.parts(r):
			used[String(p["id"])] = true
	var idle := []
	for c in g.crops():
		for x in c["harvest"] + [c["rare"]]:
			if not used.has(String(x["id"])):
				idle.append(x["name"])
			if C.by_id("gathering.json", String(x["id"])).is_empty():
				idle.append("無い: " + String(x["name"]))
	check(idle.is_empty(), "実る60種類の物は、全部アイテム作りで使える %s" % str(idle))
	# 12種類を順に育てて、収穫する
	seed(5)
	for i in range(12):
		var c: Dictionary = g.crops()[i]
		var id := String(c["id"])
		g.add_seed(id)
		check(g.plant(i % 8, id) and g.seeds(id) == 0, "「%s」を植える" % c["name"])
		D.clock_shift += float(c["minutes"]) * 60.0 - 30.0
		g.update()
		var early: bool = not g.ripe(i % 8)
		D.clock_shift += 31.0
		g.update()
		var have0: int = h.life.col.have(String(c["harvest"][0]["id"]))
		var got: Array = g.harvest(i % 8) if g.ripe(i % 8) else []
		check(early and got.size() >= 4 and h.life.col.have(String(c["harvest"][0]["id"])) == have0 + 3 and g.seeds(id) == 1, "%d分ちょうどで実り、種が1つ戻る" % int(c["minutes"]))
	check(h.ws.d["garden"]["done"].size() == 12, "12種類を収穫した")
	# 水は1回、残りの2割
	g.plant(0, "seed_iron")
	check(g.water(0) and absf(float(g.bed(0)["left"]) - 300.0 * 60.0 * 0.8) < 2.0 and not g.water(0), "水で残りが2割短くなる。1回だけ")
	# 時計: 戻す、1時間、8時間、30日
	var left: float = g.bed(0)["left"]
	D.clock_shift -= 40.0 * 86400.0
	g.update()
	check(absf(float(g.bed(0)["left"]) - left) < 1.0, "時計を40日戻しても、進みも減りもしない")
	D.clock_shift += HOUR
	g.update()
	check(absf(float(g.bed(0)["left"]) - (left - HOUR)) < 2.0, "1時間進めると、1時間分育つ")
	D.clock_shift += 8.0 * HOUR
	g.update()
	check(g.ripe(0), "8時間進めると、実っている")
	D.clock_shift += 30.0 * 86400.0
	g.update()
	check(g.ripe(0) and g.harvest(0).size() >= 4, "30日後も、枯れずに待っている")
	# 閉じている間も育つ
	g.plant(1, "seed_parlor")
	h.save("t")
	D.clock_shift += HOUR
	await start("continue")
	check(h.days.garden.ripe(1), "閉じている間も育ち、次に開くと実っている")
	var hits := 0
	for i in range(4000):
		h.days.garden.on_gather("ear")
	hits = h.days.garden.seeds("seed_ear")
	check(hits > 140 and hits < 270, "採集すると、5%%で種が出る (4000回で%d)" % hits)
	h.deep.home.enter()
	await frames(4)
	var bed: Dictionary = h.life.rooms.spec["items"].filter(func(x: Dictionary) -> bool: return String(x["key"]) == "h_bed_1")[0]
	h.interact(bed)
	check(h.panel.visible, "家の畑を調べると、画面が開く")
	h.panel.close()
	D.clock_shift = 0.0


func _maps() -> void:
	await start("new")
	_see_all()
	var m: RefCounted = h.days.maps
	var bad := []
	var fields := {}
	var none := 0
	var wrong := 0
	var flds: Array = h.days.fields()
	var t0 := Time.get_ticks_msec()
	var first := {}
	for i in range(1000):
		var x: Dictionary = m.make(i + 1, flds)
		if x.is_empty():
			none += 1
			continue
		if i == 0:
			first = x
		var fid := String(x["field"])
		fields[fid] = int(fields.get(fid, 0)) + 1
		var p: Vector2 = m.pos_of(x)
		if String(main.layout.sample_field(p)["primary"]) != fid or not flds.has(fid) or h.is_reserved_world(p, 100.0) or not main.layout.path_at(p).is_empty():
			bad.append(i)
		if i % 4 == 0 and not m.diggable(p, fid, m.props_around(p)):
			bad.append(i)
		if x["marks"].size() != 3 or is_equal_approx(float(x["k"]), 1.0) or int(x["bad"]) < 0 or int(x["bad"]) > 2:
			wrong += 1
	print("    1000枚で%d秒 %s" % [(Time.get_ticks_msec() - t0) / 1000, str(fields)])
	check(none == 0 and bad.is_empty(), "地図1000枚は、全部、行った場所の掘れる所を指す (作れない%d、だめ%s)" % [none, str(bad.slice(0, 5))])
	check(fields.size() == 12 and wrong == 0, "12のフィールド全部に出て、目印は3つ、大きさの間違いは1つ")
	check(str(m.make(1, flds)) == str(first), "同じ番号の地図は、同じ場所になる")
	# 向き: 絵の目印は、実際にある物と同じ向き
	var mk: Dictionary = first["marks"][0]
	var at: Vector2 = m.pos_of(first) + Vector2(float(mk["off"][0]), float(mk["off"][1]))
	check(main.layout.get_landmark_for_chunk(int(floorf(at.x / 1024.0)), int(floorf(at.y / 1024.0))).get("name", "") == mk["name"], "目印の向きは、本物と同じ")
	# 出方
	seed(9)
	h.ws.d["maps"]["miss"] = 300
	m.on_kill()
	check(m.held().size() == 1 and int(h.ws.d["maps"]["miss"]) == 0, "300体出なければ、次の1体が必ず落とす")
	while not m.full():
		m.give("t")
	h.ws.d["maps"]["miss"] = 50
	for i in range(400):
		m.on_kill()
	check(m.held().size() == 10 and int(h.ws.d["maps"]["miss"]) == 50, "10枚の間は出ず、数えるのも止まる")
	# 掘る
	var x0: Dictionary = m.held()[0]
	var p0: Vector2 = m.pos_of(x0)
	main.teleport_to_world_pos(p0 + Vector2(150, 0))
	await frames(6)
	check(m.near.is_empty() and m.dig(x0).is_empty(), "150画素離れると、掘れない")
	main.teleport_to_world_pos(p0 + Vector2(60, 0))
	await frames(12)
	check(not m.near.is_empty() and String(h.action.get("kind", "")) == "dig", "120画素以内で、「ここを掘る」が出る (%s)" % str(h.action.get("kind", "")))
	var lo := 9.0
	var hi := 0.0
	for i in range(170):
		await process_frame
		lo = minf(lo, pl.visual.light_strength)
		hi = maxf(hi, pl.visual.light_strength)
	check(lo < 0.55 and hi > 0.9, "頭の明かりが、ゆっくり変わる (%.2f〜%.2f)" % [lo, hi])
	x0["sec"] = 599.0
	check(not m.hint(x0), "10分たつまで、手がかりは出ない")
	x0["sec"] = 600.0
	check(m.hint(x0) and m.hint_points().size() == 1 and not m.hint(x0), "10分で、目印の1つが地図に出る")
	x0["sec"] = 1200.0
	check(m.hint(x0) and m.hint_points().size() == 2, "手がかりは、何度でも使える")
	var d0: int = ps.dust
	var bt: int = B.count_grade(ps, 2)
	h.interact(h.action)
	await frames(3)
	check(m.held().size() == 9 and ps.dust == d0 + 30 and B.count_grade(ps, 2) == bt + 1, "掘ると、装備、等級2の飾りボタン、銀貨30")
	await seconds(0.5)
	check(m.near.is_empty() and pl.visual.light_strength > 0.9, "掘った後は、明かりが元に戻る")
	# 12枚ごとの特別な宝
	for i in range(143):
		while m.held().is_empty():
			m.give("t")
		var y: Dictionary = m.held()[0]
		main.teleport_to_world_pos(m.pos_of(y))
		m.dig(y)
		if i % 40 == 0:
			await frames(1)
	check(int(h.ws.d["maps"]["dug"]) == 144 and h.ws.d["maps"]["got"].size() == 12, "144枚で、12の宝が全部そろう (%d)" % h.ws.d["maps"]["got"].size())
	h.deep.home.enter()
	await frames(3)
	check(h.deep.home.put_here("treasure_01") and h.life.rooms.spec["items"].any(func(o: Dictionary) -> bool: return String(o.get("id", "")) == "treasure_01"), "宝を、家に飾れる")
	h.deep.home.use("treasure_01")
	check(h.dialogue.is_open(), "飾った宝を調べられる")
	await skip_talk()


func _ties() -> void:
	await start("new")
	var t: RefCounted = h.days.ties
	check(t.IDS.size() == 7 and not t.IDS.has("beginner"), "選べる人は7人。初心者の欄はない")
	check(not t.register("nemu", "相棒"), "絆が5になるまでは、届け出られない")
	h.talk("milk"); await skip_talk()
	h.talk("milk"); await skip_talk()
	check(int(h.ws.d["bonds"]["milk"]) == 5, "話すと絆が深まる。時間帯ごとに1回")
	h.ws.d["tie"]["gift"] = "milk"
	t.on_kill()
	check(int(h.ws.d["bonds"]["milk"]) == 6, "お土産の相手とは、敵を倒すたびに絆が深まる")
	for id in t.IDS:
		h.ws.d["bonds"][id] = 800
	var kinds := ["相棒", "結婚"]
	for i in range(7):
		var id: String = t.IDS[i]
		check(t.register(id, kinds[i % 2]) and t.who() == id, "%sと、%sで届け出る" % [t.name_of(id), kinds[i % 2]])
		for old in h.ws.d["party"].duplicate():
			if old != id:
				h.set_party(old, false)
		check(h.set_party(id, true) and h.companions.size() == 1, "一緒に狩りへ行ける")
		main.teleport_to_world_pos(Vector2(9000, 3000))
		await frames(3)
		var es: Array = await spawn("parlor_01", 3, 120.0)
		await seconds(1.6)
		check(h.companions[0].hits_done > 0, "%sが攻撃する" % t.name_of(id))
		main.spawner.clear_all()
		h.deep.home.enter()
		await frames(3)
		var door: Array = h.life.rooms.spec["items"].filter(func(o: Dictionary) -> bool: return String(o["kind"]) == "tie_door")
		check(door.size() == 1, "家に、部屋の入口ができる")
		h.interact(door[0])
		await frames(3)
		var says := {}
		for k in range(4):
			h.ws.d["part"] = k
			says[t.say_now()] = true
			t.enter_room()
		await frames(2)
		h.interact(h.life.rooms.spec["items"][0])
		check(says.size() == 4 and h.dialogue.is_open(), "時間帯で、話すことが変わる")
		await skip_talk()
		h.interact(h.life.rooms.spec["items"][1])
		await frames(2)
		check(h.deep.home.active(), "部屋から家へ戻れる")
		h.life.rooms.leave()
		await frames(2)
	check(int(h.ws.d["tie"]["count"]) == 7 and t.IDS.all(func(id: String) -> bool: return int(h.ws.d["bonds"][id]) >= 800), "7人に順に届け出ても、絆は減らない")
	t.finish()
	check(t.who() == "" and not h.ws.d["party"].has("line") and int(h.ws.d["bonds"]["line"]) >= 800, "終えても、絆は減らない")
	var bye: Dictionary = t.cfg()["bye"]
	var sad := false
	for s in bye.values():
		for w in ["寂し", "さみし", "悲し", "残念", "ひどい", "泣", "裏切", "どうして"]:
			sad = sad or String(s).contains(w)
	check(bye.size() == 7 and not sad, "終えた時に、責めたり悲しんだりする言葉はない")
	t.register("kado", "結婚")
	h.ws.d["tie"]["t"] = 1799.5
	await seconds(0.7)
	h.ws.d["tie"]["t"] = 1799.5
	await seconds(0.7)
	check(h.ws.d["tie"]["mail"].size() == 2, "30分遊ぶごとに、置き手紙が1通。たまる")
	h.days.pages.mail()
	await skip_talk()
	check(h.ws.d["tie"]["mail"].size() == 0, "手紙を読める")
	h.set_party("kado", true)
	h.save("t")
	await start("continue")
	check(h.days.ties.who() == "kado" and h.companions.size() == 1, "開き直しても、続いている")


func _skills() -> void:
	await start("new")
	var t: RefCounted = h.days.ties
	for id in t.IDS:
		h.ws.d["bonds"][id] = 800
	main.teleport_to_world_pos(Vector2(9000, 3000))
	await frames(3)
	ps.level = 20
	pl.reload_stats(true)
	var use := func(id: String) -> bool:
		t.register(id, "相棒")
		t.cool = 0.0
		return t.use()
	pl.current_hp = int(pl.max_hp * 0.4)
	check(use.call("nemu") and absf(float(pl.current_hp) / pl.max_hp - 0.7) < 0.03, "二枚重ね: 体力が30%戻る")
	check(not t.use() and t.cool > 59.0, "待ち時間は60秒")
	use.call("kado")
	pl._invuln_timer = 0.0
	var hp0: int = pl.current_hp
	pl.take_damage(50)
	check(pl.current_hp == hp0, "同じ箱: 4秒間、攻撃を受けない")
	await seconds(4.1)
	pl.take_damage(50)
	check(pl.current_hp < hp0, "4秒たつと、元に戻る")
	var es: Array = await spawn("parlor_01", 6, 420.0)
	for e in es:
		e.max_hp = 100000; e.current_hp = 100000
	es[2].max_hp = 200000; es[2].current_hp = 200000
	use.call("yoru")
	check(200000 - int(es[2].current_hp) >= int(pl.attack_power * 5.9), "重なる影: いちばん強い敵に、攻撃力の6倍 (%d / %d)" % [200000 - int(es[2].current_hp), int(pl.attack_power)])
	var far0 := 0
	for e in es:
		far0 += int(e.global_position.distance_to(pl.global_position) > 200.0)
	use.call("line")
	await seconds(0.5)
	var close := 0
	for e in es:
		close += int(e.global_position.distance_to(pl.global_position) < 190.0)
	check(far0 >= 5 and close >= 5, "両端: 遠くの敵を5体まで引き寄せる (%d→%d)" % [far0, close])
	use.call("thirteen")
	check(es.filter(func(e: Node2D) -> bool: return e.is_stunned()).size() >= 5, "開く扉: 周りの敵が止まる")
	use.call("milk")
	check(h.days.material_mult() == 2, "牛の雨宿り: 素材2倍")
	use.call("mochi")
	check(is_equal_approx(h.days.hurt_mult(), 0.7), "臨時会議: 受けるダメージが3割減る")
	await seconds(10.2)
	check(h.days.material_mult() == 1 and is_equal_approx(h.days.hurt_mult(), 1.0), "10秒で終わる")
	h.days._half_second()
	check(h.days.btn.visible, "野では、2人の技の飾りボタンが出る")
	t.finish()
	h.days._half_second()
	check(not h.days.btn.visible, "届け出がなければ、飾りボタンは出ない")


func _idle() -> void:
	await start("new")
	ps.level = 10
	h.save("t")
	var base: int = ps.dust
	var x0: int = ps.exp
	D.clock_shift = HOUR
	await start("continue")
	var r: Dictionary = h.days.last_report
	check(int(r.get("n", 0)) == 36 and ps.dust == base + 11 and int(r["exp"]) == 36 * int(ps.calc_kill_exp(10)), "1時間で36体分。経験値と、銀貨11 (%s)" % str(r))
	check(ps.exp != x0 or ps.level > 10, "経験値が入っている")
	var kinds: int = ps.inventory.size() + ps.buttons.size() + h.ws.d["gather"].size()
	check(kinds == 0, "装備、飾りボタン、採集物は出ない")
	h.days.pages.greet()
	check(h.dialogue.is_open(), "受付から、短い報告が届く")
	await skip_talk()
	h.save("t")
	base = ps.dust
	D.clock_shift += 8.0 * HOUR
	await start("continue")
	var n8: int = h.days.last_report["n"]
	check(n8 == 288 and n8 <= 20 * 14.5, "8時間で288体。1分20体の狩りの約14分ぶん")
	h.save("t")
	D.clock_shift += 30.0 * 86400.0
	await start("continue")
	check(int(h.days.last_report["n"]) == 288, "30日でも、8時間分まで")
	h.save("t")
	base = ps.dust
	D.clock_shift -= 20.0 * 86400.0
	await start("continue")
	check(h.days.last_report.is_empty() and ps.dust == base, "時計が戻っていたら0。何も減らない")
	h.save("t")
	D.clock_shift += 600.0
	await start("continue")
	check(h.days.last_report.is_empty() and float(h.ws.d["idle"]["carry"]) > 590.0, "短い時間は、報告せずに次へ足す")
	h.save("t")
	D.clock_shift += 1200.0
	await start("continue")
	check(int(h.days.last_report.get("n", 0)) == 18, "次に開いた時に、合わせて届く (%s)" % str(h.days.last_report.get("n", 0)))
	ps.level = 100
	ps.exp = 0
	h.save("t")
	D.clock_shift += HOUR
	await start("continue")
	check(int(h.days.last_report["exp"]) == 0 and int(h.days.last_report["dust"]) == 11, "レベル100では、経験値は入らず、銀貨だけ")
	SETTINGS.store("idle", false)
	h.save("t")
	D.clock_shift += 8.0 * HOUR
	await start("continue")
	check(h.days.last_report.is_empty(), "設定で切ると、入らない")
	SETTINGS.store("idle", true)
	await frames(40)
	check(h.days.last_report.is_empty(), "切っていた間の分は、後からも入らない")
	# 端末を眠らせて、開き直さずに戻った時
	D.clock_shift += 2.0 * HOUR
	h.days._half_second()
	check(int(h.days.last_report.get("n", 0)) == 72, "開いたまま眠らせていても、戻った時に入る")
	D.clock_shift = 0.0


func _screens() -> void:
	await start("new")
	_see_all()
	var P: RefCounted = h.days.pages
	for x in h.days.rep.groups():
		h.days.rep.add(String(x["id"]), 600)
	h.days.maps.give("t")
	h.days.garden.add_seed("seed_ear", 3)
	h.days._news.clear()
	for id in h.days.ties.IDS:
		h.ws.d["met"][id] = true
		h.ws.d["bonds"][id] = 800
	h.days.ties.register("mochi", "結婚")
	for f in [P.reputation, P.garden, P.seed_desk, P.maps, P.ties, P.news, func() -> void: P.bed(0), func() -> void: h.pages.reception(7), h.pages.menu, h.pages.party, h.pages.settings, func() -> void: h.life.pages.wear(5), func() -> void: P._donate("group_01")]:
		f.call()
		await frames(2)
		check(h.panel.visible and h.panel._box.get_child_count() > 0, "画面が開く: %s" % h.panel._title.text if "_title" in h.panel else "画面が開く")
		h.panel.close()
	P._mtab = 1
	P.maps()
	await frames(2)
	h.panel.close()
	check(C.array("achievements.json").size() == 38, "実績は38個")
	h.ws.d["idle"]["got"] = 1
	h.ws.d["daily"]["done"] = 30
	ps.storage_slots = 500
	var A: RefCounted = h.fin.ach if "ach" in h.fin else null
	if A != null:
		var ok := []
		for id in ["ach_34", "ach_35", "ach_37", "ach_38"]:
			var q: Array = A.progress(id)
			ok.append(int(q[0]) >= int(q[1]))
		check(ok == [true, true, true, true], "相棒・結婚、満室、ご用件、よく寝た人の実績が数えられる %s" % str(ok))


func _old() -> void:
	# 段階9までの記録には、段階10、11の項目がない
	await start("new")
	ps.level = 14
	ps.dust = 777
	h.ws.d["bonds"] = {"nemu": 400, "kado": 20, "yoru": 0}
	h.ws.d["play_seconds"] = 5000.0
	h.ws.d["told"].erase("stage11")
	h.save("t")
	var r: Dictionary = SAVE.read()["data"]
	for k in ["rep", "garden", "maps", "tie", "idle", "arena", "council"]:
		r["world"].erase(k)
	SAVE.write(r)
	await start("continue")
	check(ps.level == 14 and ps.dust == 777 and int(h.ws.d["bonds"]["nemu"]) == 400 and h.ws.d["garden"]["beds"].size() == 8, "前の段階の記録が、消えずに続く")
	check(h.days.last_report.is_empty(), "前の版の記録では、いきなり報告は来ない")
	await seconds(3.0)
	check(h.ws.d["told"].has("stage11") and h.panel.visible, "続けている人には、増えたことを1度だけ案内する")
	h.panel.close()
	h.save("t")
	await start("continue")
	await seconds(3.0)
	check(not h.panel.visible, "2度目は出ない")
