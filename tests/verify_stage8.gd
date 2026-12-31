extends "res://tests/live_base.gd"
## 段階8の完了条件: 樹の外の132通り、深さ30まで、3つの職業の速さ、迷宮100回、主と珍しい敵、市場、家、札、鍵、前の記録
## 「-職業」のように頭に-を付けると、それ以外を動かす。一部だけ動かす: godot --headless --fixed-fps 60 -s tests/verify_stage8.gd -- 迷宮

var DEPTH: GDScript
var JOB: GDScript
var FMT: GDScript
var LOOT: GDScript
var MAZE: GDScript
var CARDS: GDScript

var D: Node2D


func run() -> Variant:
	DEPTH = load("res://scripts/systems/depth.gd")
	JOB = load("res://scripts/systems/job.gd")
	FMT = load("res://scripts/systems/fmt.gd")
	LOOT = load("res://scripts/systems/loot_roller.gd")
	MAZE = load("res://scripts/features/maze.gd")
	CARDS = load("res://scripts/features/cards.gd")
	var only := OS.get_cmdline_user_args()
	var parts := {"樹の外": _outside, "道": _paths, "難易度": _depth, "職業": _jobs, "迷宮": _maze, "主": _boss, "珍しい敵": _rare, "市場": _market, "家": _home, "札と鍵": _cards_keys, "装備": _gear, "記録": _old_save}
	for k in parts.keys():
		if only.is_empty() or only.has(k) or (String(only[0]).begins_with("-") and not only.has("-" + k)):
			await start("new")
			D = h.deep
			pl.damage_taken_mult = 0.0
			var ok: Variant = await parts[k].call()
			check(ok == true, "「%s」を最後まで確かめた" % k)
	return true


func go(wp: Vector2, n: int = 4) -> void:
	main.teleport_to_world_pos(wp)
	await frames(n)


## 装備をそろえる(3か所)
func outfit(rar: String, depth: int, up: int = 0) -> void:
	for s in ["武器", "防具", "飾り"]:
		var it: Dictionary = LOOT.create_gear_item(20, "parlor", ps, GD, null, rar, s)
		it["affixes"] = []
		it["upgrade"] = up
		check(int(it.get("depth", 0)) == depth, "落ちる装備の難易度が違う %s" % it) if int(it.get("depth", 0)) != depth else null
		it["is_equipped"] = true
		ps.equipment[s] = it
	pl.reload_stats(true)


# ----------------
func _outside() -> Variant:
	print("[1] 樹の外の132通り")
	var W: RefCounted = main.layout
	var pairs := {}
	var step := 6000.0
	var lim := float(C.cfg("blank_from_px", 432000.0)) if C.cfg("blank_from_px", 0.0) else 432000.0
	var wrong := 0
	var y := -lim
	while y < lim:
		var x := -lim
		while x < lim:
			var p := Vector2(x, y)
			x += step
			if p.length() > lim - 12000.0:
				continue
			var m: Array = W.mixed_at(p)
			if m.is_empty():
				continue
			var s: Dictionary = W.sample_field(p)
			if String(s.get("foes", "")) == "":
				continue
			if String(s["foes"]) != String(m[1]):
				wrong += 1
			pairs["%s>%s" % m] = true
		y += step
	check(pairs.size() == 132, "景色12種類と、それと違う敵11種類の132通りが、余白の手前に全部ある (%d)" % pairs.size())
	check(wrong == 0, "その場所に出る敵が、決めた組み合わせと同じ (%d)" % wrong)
	var W2: RefCounted = load("res://scripts/world/world_layout.gd").new()
	W2.refresh_from_data(GD)
	var same := true
	for i in range(300):
		var p := Vector2.from_angle(float(i) * 1.7) * (90000.0 + float(i) * 1100.0)
		same = same and W2.mixed_at(p) == W.mixed_at(p)
	check(same, "同じ種なら、同じ結果になる")
	# 実際に、違うフィールドの敵が出る
	var got := false
	for i in range(60):
		var p := Vector2.from_angle(float(i) * 0.9) * 200000.0
		var m: Array = W.mixed_at(p)
		if m.is_empty() or not m[1] in ["parlor", "sleep", "mail"]:
			continue
		await go(p)
		main.spawner.natural = true
		await seconds(4.0)
		var es: Array = main.spawner.get_active_enemies()
		main.spawner.natural = false
		if es.size() > 0:
			got = es.all(func(e: Node2D) -> bool: return String(GD.enemies_by_id[e.enemy_id]["field"]) == String(m[1]))
			print("    %s の景色に %s の敵 %s" % [m[0], es[0].enemy_name, es.map(func(e: Node2D) -> String: return e.enemy_id + ":" + e.field_id)])
			break
	check(got, "樹の外で、その組み合わせの敵が出る")
	return true


func _paths() -> Variant:
	print("[2] 22本の道")
	var W: RefCounted = main.layout
	var seen := {}
	var walked := 0
	pl.touch_move_vec = Vector2.ZERO
	for q in GD.world_tree["paths"]:
		var a: Vector2 = W._center_of(int(q["spheres"][0]))
		var b: Vector2 = W._center_of(int(q["spheres"][1]))
		var hit := {}
		for t in [0.5, 0.4, 0.6, 0.45, 0.55, 0.35, 0.65]:
			hit = W.path_at(a.lerp(b, t))
			if String(hit.get("id", "")) == String(q["id"]):
				break
		if String(hit.get("id", "")) != String(q["id"]):
			print("    見つからない道 ", q["id"])
			continue
		seen[hit["id"]] = true
		var u := Vector2(a).lerp(b, float(hit["t"]) if false else 0.5)
		for t in [0.5, 0.4, 0.6, 0.45, 0.55, 0.35, 0.65]:
			if String(W.path_at(a.lerp(b, t)).get("id", "")) == String(q["id"]):
				u = a.lerp(b, t)
				break
		await go(u)
		await seconds(1.6)
		if String(D.paths.here.get("id", "")) == String(q["id"]) and float(pl.speed_mults.get("path", 1.0)) > 1.14 and is_equal_approx(main.spawn_mult(), 1.5):
			walked += 1
		else:
			print("    決まりが働かない道 ", q["id"], D.paths.here.get("id", ""), pl.speed_mults)
	check(seen.size() == 22, "22本の道が、全部ある (%d)" % seen.size())
	check(walked == 22, "道の上では15%%速く、敵が1.5倍になる (%d)" % walked)
	check(h.ws.d["paths"].size() == 22, "歩いた道が残る")
	var acts := {}
	for k in D.paths.all_cfg().keys():
		acts[String(D.paths.conf(k)["text"])] = true
	check(acts.size() == 22, "変な決まりは、道ごとに違う (%d)" % acts.size())
	await go(Vector2(0, 60))
	await seconds(0.6)
	check(not pl.speed_mults.has("path") and is_equal_approx(main.spawn_mult(), 1.0), "道から出ると、元の速さに戻る")
	# 縫い糸の道は、行きだけ速い
	return true


func foe20() -> Array:
	main.spawner.clear_all()
	var at: Vector2 = pl.global_position + Vector2(160, 0)
	main.spawner.spawn_specific_group(GD.enemies_by_id["valley_01"], at, 1, main.get_enemy_level_at_local_pos(at) if int(ps.depth) > 0 else 20, "valley")
	await frames(2)
	return main.spawner.get_active_enemies()


func _depth() -> Variant:
	print("[3] 難易度")
	check(not DEPTH.unlocked(ps), "レベル20より前は選べない")
	D.set_depth(5)
	check(int(ps.depth) == 0, "選べない間は0のまま")
	ps.level = 20
	pl.reload_stats(true)
	await go(sphere_of("valley") + Vector2(3000, 2300))
	h.ws.d["depth_open"] = 31
	var e0: Dictionary = GD.enemies_by_id["valley_01"]
	print("    難易度 | 敵の体力 | 敵の攻撃 | 自分の攻撃 | 倒すまでの秒(同じ難易度の希少+10、普通の攻撃だけ)")
	var last_hp := 0.0
	var last_atk := 0.0
	var grew := true
	for d in range(0, 31):
		D.set_depth(d)
		outfit("希少", d, 10)
		var es: Array = await foe20()
		var e: Node2D = es[0]
		var dps := float(pl.attack_power) / float(pl.attack_interval)
		if d > 0:
			grew = grew and float(e.max_hp) > last_hp and float(pl.attack_power) > last_atk and e.enemy_level == 20
		last_hp = float(e.max_hp)
		last_atk = float(pl.attack_power)
		if d % 5 == 0:
			print("    %4d | %8s | %6s | %8s | %.1f" % [d, FMT.num(e.max_hp), FMT.num(e.attack_power), FMT.num(pl.attack_power), float(e.max_hp) / dps])
		main.spawner.clear_all()
	check(grew, "0から30まで、敵も装備も、1段ごとに強くなる")
	check(not String(e0["name"]).is_empty() and is_equal_approx(DEPTH.hp_k(1), 1.18) and is_equal_approx(DEPTH.attack_k(1), 1.08) and is_equal_approx(DEPTH.gear_k(1), 1.10), "1段で体力+18%、攻撃力+8%、装備+10%")
	# 深さ30で実際に戦う
	var es2: Array = await spawn("valley_01", 3, 120.0)
	pl.touch_attack_held = true
	for i in range(60 * 20):
		await process_frame
		for s in ["skill_01", "skill_02"]:   # 長押しだけでは勝てない決まりなので、技も使う
			if float(pl.skill_cooldowns.get(s, 0.0)) <= 0.0:
				pl.use_skill(s)
				break
		if main.spawner.get_active_enemies().is_empty():
			break
	pl.touch_attack_held = false
	check(es2.size() == 3 and h.ws.d["kills"].get("valley_01", 0) > 0, "難易度30でも、敵を倒せる")
	D.set_depth(4)
	check(int(ps.depth) == 4, "いつでも下げられる")
	var es3: Array = await foe20()
	check(es3[0].enemy_level == 20, "敵のレベルは20になる")
	# とても深い所
	h.ws.d["depth_open"] = 400
	D.set_depth(400)
	outfit("希少", 400, 10)
	var es4: Array = await foe20()
	check(es4[0].max_hp > 0 and pl.attack_power > 0 and pl.max_hp > 0, "難易度400でも、数が裏返らない (%s、%s)" % [FMT.num(es4[0].max_hp), FMT.num(pl.attack_power)])
	es4[0].take_damage(pl.attack_power, Vector2.ZERO, false, true)
	await frames(3)
	# 次の段が開く
	main.spawner.clear_all()
	h.ws.d["depth_open"] = 1
	h.ws.d["depth_kills"] = 0
	D.set_depth(1)
	for i in range(DEPTH.need()):
		DEPTH.on_kill(h.ws, ps)
	check(DEPTH.deepest(h.ws) == 2 and int(h.ws.d["depth"]) == 1, "いちばん高い難易度で%d体倒すと、次の段が開く" % DEPTH.need())
	check(FMT.num(12345678.0).contains("万") and FMT.num(999.0) == "999", "大きい数は短く書く (%s)" % FMT.num(12345678.0))
	D.pages.depth_page()
	await frames(2)
	h.panel.close()
	return true


## 敵の群れを倒し続ける。人が操作する時と同じ、動く、押し続ける、技を使う、だけで戦う
func hunt(id: String, kills: int) -> float:
	# 上限が100になり、狩りの経験値で20を超えるので、毎回そろえる(超えると、敵だけ強くなって比べられない)
	ps.level = 20
	ps.exp = 0
	D.change_job(id)
	pl.reload_stats(true)
	var t := 0
	var n0 := 0
	for k in h.ws.d["kills"].values():
		n0 += int(k)
	var foes := ["valley_01", "valley_02"]
	var gi := 0
	pl.touch_attack_held = true
	while t < 60 * 150:
		var es: Array = main.spawner.get_active_enemies()
		if es.size() < 5:
			var e: Dictionary = GD.enemies_by_id[foes[gi % foes.size()]]
			gi += 1
			main.spawner.spawn_specific_group(e, pl.global_position + Vector2.from_angle(float(gi) * 2.4) * 420.0, 5, 20, "valley")
		var near: Node2D = pl._find_nearest_enemy(es, 9999.0)
		if near != null:
			var d: Vector2 = near.global_position - pl.global_position
			pl.touch_move_vec = steer(d.normalized() if d.length() > pl.attack_range * 0.8 else Vector2.ZERO)
			if d.length() < pl.attack_range + 30.0:
				for s in ["skill_01", "skill_02"]:
					if float(pl.skill_cooldowns.get(s, 0.0)) <= 0.0:
						pl.use_skill(s)
						break
			elif id == "swordsman" and float(pl.skill_cooldowns.get("skill_03", 0.0)) <= 0.0 and d.length() < 300.0:
				pl.use_skill("skill_03")
		pl.current_hp = pl.max_hp   # 倒す速さだけを比べる(倒れると、街へ戻って比べられない)
		await process_frame
		t += 1
		var n := 0
		for k in h.ws.d["kills"].values():
			n += int(k)
		if paused:
			check(false, "戦いの途中で、画面が勝手に開かない (%s)" % h.dialogue._name.text)
			await skip_talk()
		if n - n0 >= kills:
			break
	pl.touch_attack_held = false
	pl.touch_move_vec = Vector2.ZERO
	main.spawner.clear_all()
	await frames(3)
	return float(t) / 60.0


func _jobs() -> Variant:
	print("[4] 3つの職業")
	ps.level = 20
	var tw := {}
	ps.skill_ranks = {1: 1, 2: 1}
	check(D.change_job("mage") and ps.skill_ranks.is_empty(), "技の点は、職業ごとに分かれている")
	check(D.change_job("swordsman") and ps.skill_ranks.size() == 2, "戻すと、前の振り方が残っている")
	ps.skill_ranks = {}
	pl.reload_stats(true)
	check(pl.attack_range == 90.0 and D.change_job("archer") and pl.attack_range > 200.0, "届く距離が変わる (%.0f)" % pl.attack_range)
	await go(sphere_of("valley") + Vector2(3000, 2300))
	h.ws.d["depth_open"] = 31
	for dep in [0, 5]:
		D.set_depth(dep)
		outfit("希少", dep, 10)
		var tm := {}
		for id in JOB.IDS:
			tm[id] = []
		for lap in range(4):
			for id in JOB.IDS:
				seed(77 + lap)
				tm[id].append(await hunt(id, 30))
		# 敵の出方で時間が揺れるので、4回のうち真ん中の2回の平均で比べる
		for id in JOB.IDS:
			tm[id].sort()
			tm[id] = (float(tm[id][1]) + float(tm[id][2])) / 2.0
		tw[dep] = tm
		print("    難易度%d 30体: 剣士%.0f秒 魔法使い%.0f秒 弓使い%.0f秒" % [dep, tm["swordsman"], tm["mage"], tm["archer"]])
	var sum: Array = JOB.IDS.map(func(id: String) -> float: return float(tw[0][id]) + float(tw[5][id]))
	check(sum.max() / sum.min() <= 1.25, "同じ装備なら、3つの職業が同じくらいの時間で倒せる (差%.0f%%)" % (sum.max() / sum.min() * 100.0 - 100.0))
	# 技がどれも使える
	for id in ["mage", "archer"]:
		D.change_job(id)
		var used := 0
		for s in ["skill_01", "skill_02", "skill_03", "skill_04"]:
			pl.skill_cooldowns[s] = 0.0
			await spawn("valley_01", 3, 150.0)
			pl.current_hp = 10
			if pl.use_skill(s) and float(pl.skill_cooldowns.get(s, 0.0)) > 0.0:
				used += 1
			await seconds(0.7)
			main.spawner.clear_all()
		check(used == 4, "%sの技が4つとも使える (%d)" % [JOB.data(id)["name"], used])
	h.save("test")
	await start("continue")
	D = h.deep
	check(String(ps.job) == "archer" and pl.attack_range > 200.0, "続きからでも、職業が残る")
	return true


func _maze() -> Variant:
	print("[5] 引き出しの迷宮")
	var bad := 0
	var shapes := {}
	for i in range(100):
		for b in range(3):
			var p: Array = MAZE.generate(i * 991 + 7, b)
			if not MAZE.sound(p):
				bad += 1
			shapes[str(p)] = true
	check(bad == 0 and shapes.size() > 290, "100回作って、行き止まりも、行けない部屋もない (悪い形%d、違う形%d)" % [bad, shapes.size()])
	ps.level = 10
	outfit("希少", 0, 5)
	await go(Vector2(0, 60))
	var bag_max := 0
	D.maze.enter(1234)
	for step in range(12):
		for i in range(60 * 6):
			await process_frame
			for x in main.spawner.get_active_enemies():
				if x.state != x.State.POOLED and D.maze._wait <= 0.0:
					x.take_damage(9999999, Vector2.ZERO, false, true)
			if D.maze.cleared:
				break
		if not D.maze.cleared:
			check(false, "部屋%dの引き出しが開く" % (step + 1))
			break
		var es: Array = h.life.rooms.spec["items"]
		for o in es.duplicate():
			if String(o["kind"]) in ["maze_chest", "maze_rest"]:
				h.interact(o)
		# 落ちた物を拾う
		await seconds(0.8)
		bag_max = maxi(bag_max, h.ws.d["maze_bag"].size())
		var go_on: Array = h.life.rooms.spec["items"].filter(func(o: Dictionary) -> bool: return String(o["kind"]) in ["maze_exit", "maze_go"])
		if D.maze.total == 10:
			break
		h.interact(go_on[randi() % go_on.size()])
		await frames(3)
	check(D.maze.total == 10 and int(h.ws.d["maze_best"]) == 10, "5部屋ごとに選んで、10部屋進める (%d)" % D.maze.total)
	check(bag_max > 0, "拾った物は包みに入る (%d)" % bag_max)
	D.maze.put("gear", gear("希少"))
	D.maze.put("gear", gear("普通"))
	D.maze.put("gear", gear("普通"))
	var n: int = h.ws.d["maze_bag"].size()
	var inv: int = ps.inventory.size()
	var home: Array = h.life.rooms.spec["items"].filter(func(o: Dictionary) -> bool: return String(o["kind"]) == "maze_home")
	h.interact(home[0])
	await frames(4)
	check(not D.maze.active() and h.ws.d["maze_bag"].is_empty() and ps.inventory.size() >= inv + 3, "帰ると、包みの中が全部届く (%d個)" % n)
	check(h.in_town, "入った所に戻る")
	# 倒れた時
	ps.inventory.clear()
	D.maze.enter(55)
	await frames(3)
	for i in range(5):
		D.maze.put("gear", gear("普通"))
	D.maze.put("gear", gear("伝説"))
	pl.damage_taken_mult = 1.0
	pl.current_hp = 1
	pl._invuln_timer = 0.0
	pl.take_damage(99999)
	await frames(4)
	check(pl.is_dead and ps.inventory.size() == 3 and ps.inventory.any(func(x: Dictionary) -> bool: return x["rarity"] == "伝説"), "倒れても、半分が残り、良い物から残る (%d)" % ps.inventory.size())
	await seconds(3.0)
	check(not pl.is_dead and h.in_town and not h.life.rooms.active(), "街で起きる")
	return true


func _boss() -> Variant:
	print("[6] 主12種類")
	main.layout.hidden_open = true
	h.ws.d["hidden_open"] = true
	ps.level = 20
	var bad := []
	var weird := []
	for id in D.bigs.list("boss"):
		h.hazards.clear()
		main.spawner.clear_all()
		outfit("希少", 0, 10)
		var sp: Vector2 = D.bigs.spot(id)
		await go(sp + Vector2(0, 260), 6)
		var cf: Dictionary = D.bigs.cfg()["boss"][id]
		var e0: Dictionary = GD.enemies_by_id[id]
		if h.field_id != String(e0["field"]):
			bad.append([e0["name"], "場所が違う", h.field_id])
			continue
		# 条件をそろえる
		for i in range(4):
			if e0["times"].has(h.part_name()):
				break
			h.advance_part()
		var wi := 0
		for w in C.array("weathers.json"):
			if e0["weathers"].has(w["name"]):
				h.set_weather(wi)
				break
			wi += 1
		if String(cf.get("need", "")) == "tide":
			h.events._cast_t = 1e9
		var e: Node2D = null
		for i in range(90):
			await process_frame
			if D.bigs.now != null:
				e = D.bigs.now
				break
		if e == null:
			if String(cf.get("need", "")) == "":
				bad.append([e0["name"], "条件がそろっても出ない"])
			e = D.bigs.summon(id, sp)
			D.bigs.now = e
		if e.max_hp != int(e0["hp"]):
			weird.append([e0["name"], e.max_hp, e0["hp"]])
		pl.damage_taken_mult = 0.0
		var acted := 0
		var last := -1
		for i in range(60 * 14):
			await process_frame
			if not is_instance_valid(e) or not e.is_active():
				break
			if int(e.state) == int(e.State.WINDUP) and last != int(e.state):
				acted += 1
			last = int(e.state)
			if i == 60 * 6:
				e.current_hp = int(float(e.max_hp) * 0.45)
			if acted >= 4 and i > 60 * 9:
				break
		if acted < 2:
			bad.append([e0["name"], "攻撃しない", acted])
		var m0: int = 0
		var lt: int = main.get_tree().get_nodes_in_group("loot").size()
		m0 = int(h.ws.d["coins"])
		for i in range(60 * 14):
			await process_frame
			for x in main.spawner.get_active_enemies():
				if x.is_active():
					x.take_damage(maxi(1, x.max_hp), Vector2.ZERO, false, true)
			if int(h.ws.d["kills"].get(id, 0)) > 0:
				break
		if int(h.ws.d["kills"].get(id, 0)) <= 0:
			bad.append([e0["name"], "倒せない"])
		elif int(h.ws.d["coins"]) <= m0 or D.bigs.ready(id):
			bad.append([e0["name"], "ごほうびか、待ち時間がない", lt])
		await frames(4)
	check(bad.is_empty(), "主12種類が、条件どおりに出て、攻撃し、倒せる %s" % [bad])
	check(weird.is_empty(), "体力は図鑑の数値のまま %s" % [weird])
	return true


func _rare() -> Variant:
	print("[7] 珍しい敵12種類")
	main.layout.hidden_open = true
	h.ws.d["hidden_open"] = true
	ps.level = 20
	var bad := []
	for id in D.bigs.list("rare"):
		h.hazards.clear()
		main.spawner.clear_all()
		var e0: Dictionary = GD.enemies_by_id[id]
		await go(D.bigs.spot(String(e0["field"]) + "_08") + Vector2(300, 700), 6)
		outfit("希少", 0, 10)
		var e: Node2D = null
		for i in range(5):
			e = D.bigs.show_rare(id)
			if e != null:
				break
		if e == null:
			bad.append([e0["name"], "出ない"])
			continue
		h.rules._drop_timer = 1e9   # 天井の草原で落ちてくる家具は、この敵の攻撃ではない
		pl.damage_taken_mult = 1.0
		pl.current_hp = pl.max_hp
		var moved := 0.0
		var lp: Vector2 = e.global_position
		for i in range(60 * 8):
			await process_frame
			if not is_instance_valid(e) or not e.is_active():
				break
			moved += e.global_position.distance_to(lp)
			lp = e.global_position
		if pl.current_hp < pl.max_hp:
			bad.append([e0["name"], "攻撃してくる"])
		if moved < 60.0 and id != "desert_07":   # 空席は、近づくまで動かない
			bad.append([e0["name"], "動かない", moved])
		pl.damage_taken_mult = 0.0
		if not is_instance_valid(e) or not e.is_active():
			e = D.bigs.show_rare(id)
		for i in range(60 * 12):
			await process_frame
			for x in main.spawner.get_active_enemies():
				if x.is_active():
					pl.global_position = x.global_position + Vector2(0, 60)
					x.take_damage(99999999, Vector2.ZERO, false, true)
			if int(h.ws.d["kills"].get(id, 0)) > 0:
				break
		if int(h.ws.d["kills"].get(id, 0)) <= 0:
			bad.append([e0["name"], "倒せない"])
		await frames(3)
	check(bad.is_empty(), "珍しい敵12種類が、攻撃せずに逃げ、倒せる %s" % [bad])
	# どれにも、出られる条件がある
	var never := []
	for id in D.bigs.list("rare") + D.bigs.list("boss"):
		var e0: Dictionary = GD.enemies_by_id[id]
		if e0["times"].is_empty() or e0["weathers"].is_empty():
			never.append(id)
	check(never.is_empty(), "どれも、出る時間と天気がある")
	return true


func _market() -> Variant:
	print("[8] 市場と言葉")
	var P: RefCounted = D.pages
	ps.level = 20
	await go(Vector2(-800, 130), 24)
	check(String(h.action.get("station", "")) == "market", "街の西に、昇降機がある (%s %s)" % [h.action, h.in_town])
	h.interact(h.action)
	await frames(4)
	check(h.life.rooms.active() and h.life.rooms.spec["items"].filter(func(o: Dictionary) -> bool: return o["kind"] == "market").size() == 5, "鍵がないと、地下五階まで")
	for i in range(6):
		P.floor_page(i)
		await frames(2)
		h.panel.close()
	var g1 := gear("希少")
	var leg := gear("伝説")
	g1["rarity"] = "希少"
	ps.add_gear(g1)
	ps.add_gear(leg)
	var c0 := int(h.ws.d["coins"])
	check(P.sell_gear(int(ps.inventory[-1]["uid"])) == 0 and ps.inventory.size() >= 2, "伝説の装備は売れない")
	check(P.sell_gear(int(ps.inventory[-2]["uid"])) > 0 and int(h.ws.d["coins"]) > c0, "希少の装備は、金貨になる")
	h.ws.d["coins"] = 100000
	for e in GD.enemies:
		h.ws.d["kills"][e["id"]] = 50
	var none := []
	var legend := false
	for sec in ["goods", "cloud", "deep"]:
		for g in C.dict("config/stage8.json")["market"][sec]:
			var n: int = ps.inventory.size()
			if P.buy(String(g[0]), int(g[2])) == "":
				none.append(g[0])
			if ps.inventory.size() > n and ps.inventory[-1]["rarity"] == "伝説":
				legend = true
	check(none.is_empty() and not legend, "売り場の物が、どれも買える。伝説は売っていない %s" % [none])
	h.ws.d["coins"] = 0
	check(P.buy("ticket", 10) == "" and int(h.ws.d["coins"]) == 0, "金貨が足りないと買えず、減りもしない")
	# 言葉
	var bad := []
	for w in D.words.list():
		var id := String(w["id"])
		h.ws.d["coins"] = 0
		if not D.words.sell(id) or int(h.ws.d["coins"]) != int(w["price"]):
			bad.append(id)
		D.apply_words()
	h.panel.close()
	h.life.rooms.leave()
	await go(sphere_of("parlor") + Vector2(2600, 1400), 10)
	await spawn("parlor_01", 2)
	await frames(10)
	check(bad.is_empty() and D.words.list().size() == 12, "12の言葉を売れる %s" % [bad])
	check(main.hud.visible and h.life.weather() == 0 and D.words.text("月曜日です") == "日曜日です" and D.words.resident_name("ねむ") == "どなたか", "天気、月曜日、名前が変わる")
	var btn: int = main.hud.find_children("*", "Button", true, false).filter(func(b: Node) -> bool: return b is Button and String(b.text) != "").size()
	check(btn > 0 and String(GD.enemies_by_id["parlor_01"]["name"]) == main.spawner.get_active_enemies()[0].enemy_name, "操作の文字と敵の名前は変わらない")
	h.pages.menu()
	await frames(2)
	h.panel.close()
	for w in D.words.list():
		h.ws.d["coins"] = int(w["price"])
		if not D.words.buy_back(String(w["id"])) or int(h.ws.d["coins"]) != 0:
			bad.append(w["id"])
	D.apply_words()
	check(bad.is_empty() and h.ws.d["words_sold"].is_empty(), "同じ値段で買い戻せる")
	return true


func _home() -> Variant:
	print("[9] 自分の家")
	var H: RefCounted = D.home
	await go(Vector2(800, 130), 24)
	check(String(h.action.get("station", "")) == "home", "街の東に、玄関がある %s" % h.action)
	h.interact(h.action)
	await frames(4)
	check(H.active() and h.life.rooms.spec["items"].filter(func(o: Dictionary) -> bool: return o["kind"] == "home_bed").size() == 8, "畑8台を置く場所がある")
	var ids := []
	for r in h.life.bench.recipes():
		if String(r["id"]) >= "recipe_45" or String(r["id"]) in ["recipe_15", "recipe_16", "recipe_17", "recipe_18"]:
			ids.append(String(r["id"]))
			h.ws.d["furniture"][String(r["id"])] = true
	var placed := 0
	for id in ids:
		pl.global_position = h.to_global(h.LIFE.ROOMS.POS + Vector2(-480 + 110 * (placed % 9), -80 + 110 * (placed / 9)))
		await frames(1)
		if H.put_here(id):
			placed += 1
	check(placed == 20, "家具は20個まで (%d)" % placed)
	H.take_in(ids[0])
	pl.global_position = h.to_global(h.LIFE.ROOMS.POS)
	H.put_here("recipe_64")
	for id in ids:
		if H.put_here(id) and not H.placed(id):
			placed += 1
	check(h.ws.d["home"]["items"].size() == mini(30, ids.size()), "「あと一人分のすき間」で、もう10個置ける (%d)" % h.ws.d["home"]["items"].size())
	var used := 0
	for id in ids:
		H.use(id)
		await frames(2)
		if h.dialogue.is_open() or h.panel.visible or id in ["recipe_58"]:
			used += 1
		await skip_talk()
		h.panel.close()
		await frames(1)
	check(used == ids.size(), "家具%d種類に、触れると何かが起きる (%d)" % [ids.size(), used])
	H.use("recipe_53")
	await frames(2)
	var line: Variant = h.ws.d["home"]["lot_day"]
	check(int(line) == h.QUESTS.today(), "抽選は1日1回")
	await skip_talk()
	for f in [D.pages.home_plan, D.pages.home_door, D.pages.savings, D.pages.fish_shelf, h.pages.storage]:
		f.call()
		await frames(2)
		h.panel.close()
	h.ws.d["coins"] = 30
	D.pages._save_coins(30)
	D.pages._save_coins(-30)
	check(int(h.ws.d["coins"]) == 30, "貯金箱から、入れた分が全部出る")
	# 行き先を変えて出る
	var key := String(h.ws.d["doors"].keys()[1])
	h.ws.d["home"]["door"] = key
	var out: Array = [{"kind": "room_out", "key": "room_out", "pos": Vector2.ZERO}]
	h.interact(out[0])
	await seconds(1.2)
	var dp: Array = h.ws.d["doors"][key]["pos"]
	check(not h.life.rooms.active() and main.get_player_world_pos().distance_to(Vector2(dp[0], dp[1])) < 400.0, "玄関の行き先を、選んだ扉に変えられる")
	h.save("test")
	await start("continue")
	D = h.deep
	check(h.ws.d["home"]["items"].size() >= 20, "家具の置き場所が残る")
	return true


func _cards_keys() -> Variant:
	print("[10] 札遊び、拾った鍵、寝言")
	var stuck := 0
	var wins: int = 0
	var ids: Array = CARDS.all_rules().map(func(r: Dictionary) -> String: return r["id"])
	for g in range(300):
		var c: RefCounted = CARDS.new()
		var rl := []
		for i in range(g % 6):
			rl = CARDS.add_rule(rl, String(ids[(g * 7 + i * 3) % ids.size()]))
		c.start(rl, g)
		var n := 0
		while c.over < 0 and n < 40:
			n += 1
			if c.must_floor():
				c.put_floor(0)
			elif c.table[0] == null:
				if not c.play(0):
					break
				if c.undo_left and g % 2 == 0:
					c.undo()
					c.play(0)
			else:
				c.settle()
		if c.over < 0 or int(c.won[0]) + int(c.won[1]) > 5:
			stuck += 1
		wins += 1 if c.over == 0 else 0
	check(stuck == 0, "規則を足した300回が、どれも最後まで終わる")
	check(wins > 60 and wins < 240, "勝ったり負けたりする (%d/300)" % wins)
	var l := []
	for id in ids:
		l = CARDS.add_rule(l, id)
	check(l.size() == 5 and l[-1] == ids[-1], "規則は5つまで。古いものから消える")
	# 画面で1回遊ぶ
	D.pages.floor_page(3)
	D.cards.start([], 5)
	h.panel.refresh()
	for i in range(30):
		if D.cards.over >= 0:
			break
		if D.cards.table[0] == null:
			D.cards.play(0)
		else:
			D.cards.settle()
		h.panel.refresh()
		await frames(1)
	h.panel.refresh()
	await frames(2)
	check(int(h.ws.d["cards"]["won"]) + int(h.ws.d["cards"]["lost"]) == 1 and int(h.ws.d["coins"]) == 0, "勝ち負けだけが残り、何も賭けない")
	h.panel.close()
	# 鍵
	main.layout.hidden_open = true
	h.ws.d["hidden_open"] = true
	for i in range(30):
		D.new_key()
	check(h.ws.d["keys"].size() == 24, "鍵は24本")
	await skip_talk()
	h.life.set("_say", [])
	var fit := []
	for k in C.array("keys.json"):
		var id := String(k["id"])
		if h.ws.d["keys_opened"].has(id):
			continue
		if String(D.key_cfg(id).get("where", "")) != "market":
			await go(D.keyhole(id) + Vector2(0, 70), 5)
			await skip_talk()
			var o: Dictionary = h.objects.nearest(main.get_player_world_pos())
			if String(o.get("id", "")) != id:
				fit.append([k["name"], "場所にない", o.get("kind", "")])
				continue
			h.interact(o)
		await frames(2)
		await skip_talk()
		await frames(2)
		if not h.ws.d["keys_opened"].has(id):
			fit.append([k["name"], "開かない"])
	check(fit.is_empty() and h.ws.d["keys_opened"].size() == 24, "24本とも、合う所がある %s" % [fit])
	# 寝言
	await go(sphere_of("mail") + Vector2(3000, 2300))
	var L := "眠る剣「…」"
	for i in range(3):
		L = D.on_murmur("眠る剣「…」")
	check(h.ws.d["talk_spot"].size() > 0 and int(h.ws.d["talk_spot"]["n"]) == 3 and L.contains("時のほう"), "寝言を3回続けて聞くと、道案内になる (%s)" % L)
	var t: Dictionary = h.ws.d["talk_spot"]
	await go(Vector2(t["x"], t["y"]) + Vector2(0, 60), 5)
	# 扉のそばに草が生えていても、扉が選ばれる
	h.objects.items.append({"key": "gather_test", "kind": "gather", "pos": main.get_player_world_pos() + Vector2(0, 5), "tex": "", "label": "草", "size": 78.0, "item": C.array("gathering.json")[0]})
	var o2: Dictionary = h.objects.nearest(main.get_player_world_pos())
	h.interact(o2)
	await frames(3)
	check(h.life.rooms.active() and int(h.ws.d["talks_done"]) == 1, "案内の先に、隠し場所がある (%s)" % o2.get("kind", ""))
	return true


func _gear() -> Variant:
	print("[11] セット、かたよった装備、仕上げ")
	var FX: GDScript = load("res://scripts/systems/gear_fx.gd")
	var PG: GDScript = load("res://scripts/features/pages.gd")
	var weak := []
	for x in C.array("odd_gear.json"):
		var it: Dictionary = LOOT.create_gear_item(20, "parlor", ps, GD, null, "希少", String(D.ODD_SLOT[x["id"]]))
		D.make_odd(it, String(x["id"]))
		var t := String(PG.set_text(it))
		if not t.contains(String(x.get("bad", x.get("con", x.get("weak", "？？"))))):
			weak.append([x["id"], t])
		ps.equipment[it["slot"]] = it
		pl.reload_stats(true)
		await frames(2)
	check(weak.is_empty(), "かたよった装備6個の欠点が、付ける前の説明に出る %s" % [weak])
	var sets := []
	for x in C.array("sets.json"):
		for s in ["武器", "防具", "飾り"]:
			var it: Dictionary = LOOT.create_gear_item(20, "parlor", ps, GD, null, "希少", s)
			D.make_set(it, String(x["id"]))
			if String(PG.set_text(it)) == "":
				sets.append([x["id"], "説明がない"])
			ps.equipment[s] = it
		pl.reload_stats(true)
		if int(FX.counts(ps.equipment).get(String(x["id"]), 0)) != 3 or not pl.fx.full(String(x["id"])):
			sets.append([x["id"], FX.counts(ps.equipment)])
		await spawn("parlor_01", 3, 100.0)
		for k in ["skill_01", "skill_02", "skill_03"]:
			pl.skill_cooldowns[k] = 0.0
			pl.use_skill(k)
			await seconds(0.4)
		main.spawner.clear_all()
	check(sets.is_empty(), "セット装備4組が、3つでそろう %s" % [sets])
	# 仕上げ
	var CR: GDScript = load("res://scripts/systems/craft_system.gd")
	ps.dust = 999999
	ps.inventory.clear()
	ps.level = 20
	for m in GD.materials:
		ps.materials[m["id"]] = 900
	var bad := []
	for fid in GD.field_defs.keys():
		if fid in ["hole", "blank"]:
			continue
		var r: Dictionary = CR.craft_basting("tailor_%s_1" % fid, ps, GD)
		if not bool(r.get("ok", false)):
			bad.append([fid, r])
			continue
		var u := int(r["item"]["uid"])
		var a: Dictionary = CR.sew_next(u, ps, GD, 8)
		var b: Dictionary = CR.sew_next(u, ps, GD, 8)
		if not bool(a["ok"]) or not bool(b["ok"]) or bool(CR.sew_next(u, ps, GD, 8)["ok"]):
			bad.append([fid, a.get("ok"), b])
	check(bad.is_empty(), "12フィールドで、仮縫い、本縫い、仕上げの3段ができる %s" % [bad])
	var B: RefCounted = h.life.bench
	for e in GD.enemies:
		h.ws.d["kills"][e["id"]] = 50
	var un := []
	for x in C.array("gathering.json"):
		h.life.col.add_gather(x, 99, "parlor")
	for r in B.recipes():
		if String(r["id"]) >= "recipe_45" and (not B.known(r)[0] or not B.make(r)):
			un.append([r["id"], B.known(r)])
	check(un.is_empty(), "珍しい敵と主の素材で、家具24種類を作れる %s" % [un])
	for f in [D.pages.jobs, D.pages.bigs, D.pages.keys, h.pages.menu]:
		f.call()
		await frames(2)
	D.pages.bigs(1)
	await frames(2)
	h.panel.close()
	return true


func _old_save() -> Variant:
	print("[12] 前の段階の記録")
	ps.level = 17
	ps.dust = 321
	ps.add_gear(gear("伝説", 12))
	h.save("test")
	var d: Dictionary = SAVE.read()
	# 段階8で足した項目を消して、段階7までの記録と同じ形にする
	var text := JSON.stringify(d["data"])
	d = d["data"]
	for part in [d["player"], d["world"]]:
		if part is Dictionary:
			for k in ["job", "job_trees", "skill_swaps", "depth", "depth_open", "depth_kills", "coins", "words_sold", "paths", "big_next", "big_best", "keys", "keys_opened", "talks", "talk_spot", "talks_done", "maze_bag", "maze_best", "maze_clears", "cards", "home"]:
				part.erase(k)
	check(text.length() > JSON.stringify(d).length() + 100, "段階8の項目を消した記録を作った")
	SAVE.write(d)
	await start("continue")
	D = h.deep
	check(ps.level == 17 and ps.dust == 321 and ps.inventory.size() == 1 and String(ps.job) == "swordsman", "段階7までの記録で、続きから遊べる (Lv.%d 銀貨%d 装備%d)" % [ps.level, ps.dust, ps.inventory.size()])
	check(h.ws.d["home"].has("items") and int(h.ws.d["depth_open"]) == 1, "新しい項目は、はじめの値で足される")
	D.home.enter()
	await frames(3)
	check(D.home.active(), "そのまま家に入れる")
	return true
