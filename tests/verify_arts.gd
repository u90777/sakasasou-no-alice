extends "res://tests/live_base.gd"
## 敵の芸(いつもの攻撃の合間に使う攻撃)を確かめる。

var ART: GDScript


func left() -> int:
	var z: Node2D = h.hazards
	return z.shots.size() + z.drops.size() + z.lines.size() + z.waves.size() + z.sweeps.size() + z.pulls.size() + z.marks.size() + z.patches.size()


func fresh(id: String, n: int, dist: float) -> Array:
	h.hazards.clear()
	main.spawner.clear_all()
	await frames(2)
	var es: Array = await spawn(id, n, dist)
	for e in es:
		e.max_hp = 100000
		e.current_hp = 100000
		e._cooldown_timer = 99.0
	pl.max_hp = 100000
	pl.current_hp = 100000
	pl.is_dead = false
	pl._invuln_timer = 0.0
	return es


func run() -> Variant:
	ART = load("res://scripts/enemy/enemy_arts.gd")
	await start("new")
	var cfg: Dictionary = ART.cfg()
	var who: Dictionary = cfg["who"]
	var n := 0
	var pairs := {}
	for x in GD.enemies.values() if GD.enemies is Dictionary else GD.enemies:
		if String(x.get("class", "")) in ["main", "normal"]:
			n += 1
			var l: Array = who.get(x["id"], [])
			var k := l.duplicate()
			k.sort()
			pairs[str(k)] = int(pairs.get(str(k), 0)) + 1
			if l.size() != 2 or not cfg["arts"].has(l[0]) or not cfg["arts"].has(l[1]):
				check(false, "%s の芸は2つ" % x["id"])
	check(n == 72 and who.size() == 72, "普通の敵72種類の全部に、芸が2つある")
	check(pairs.values().max() == 1, "芸の組み合わせは、どの敵も違う")
	check(ART.of("parlor_01").size() == 2 and String(ART.of("parlor_01")[0]["how"]) != "", "図鑑に、よけ方が出る")
	main.teleport_to_world_pos(Vector2(9000, 3000))
	await frames(20)
	for id in cfg["arts"].keys():
		var es: Array = await fresh("parlor_01", 2, 130.0)
		var e: Node2D = es[0]
		e._cooldown_timer = 99.0
		es[1]._cooldown_timer = 99.0
		ART.begin(e, id)
		await frames(20)
		var seen := left() > 0
		var early: bool = pl.current_hp < pl.max_hp
		if id == "mirror":
			e.show_guard()
		var clean := true
		for i in range(260):
			await process_frame
			for o in es:
				o._cooldown_timer = 99.0
		check(seen and not early, "%s: 当たる前に、床へ予告が出る" % id)
		check(pl.current_hp < pl.max_hp, "%s: 立ち止まっていると当たる(%d回分)" % [id, (pl.max_hp - pl.current_hp) / maxi(1, e.attack_power)])
		check(not e.trk.has("art") and not e.visual.hush and e.is_active(), "%s: 終わると、いつもの動きに戻る" % id)
		# 途中で止める
		es = await fresh("parlor_01", 1, 130.0)
		e = es[0]
		ART.begin(e, id)
		await frames(8)
		e.apply_stun(3.0)
		await frames(3)
		clean = left() == 0
		check(clean and not e.trk.has("art"), "%s: 足止めすると、予告ごと消える" % id)
	# 自分から使う
	var es2: Array = await fresh("valley_02", 3, 130.0)
	var used := {}
	for e in es2:
		e.enemy_level = 9
		e._cooldown_timer = 0.0
	for i in range(1500):
		await process_frame
		pl.current_hp = pl.max_hp
		for e in es2:
			if e.trk.has("art"):
				used[e.trk["art"]["id"]] = true
	check(used.has("zigzag") and used.has("plus"), "戦っていると、2つとも自分から使う(%s)" % str(used.keys()))
	# 倒した時、街へ入った時
	es2 = await fresh("parlor_01", 1, 130.0)
	ART.begin(es2[0], "mines")
	await frames(5)
	es2[0].take_damage(999999, Vector2.ZERO, false, false)
	await frames(2)
	check(left() == 0, "倒すと、まだ出ていない攻撃も消える")
	es2 = await fresh("parlor_01", 1, 130.0)
	ART.begin(es2[0], "rain")
	await frames(5)
	pl.in_safe_zone = true
	ART.tick(es2[0], DT)
	check(not es2[0].trk.has("art"), "安全な場所へ入ると、やめて帰る")
	pl.in_safe_zone = false
	return true
