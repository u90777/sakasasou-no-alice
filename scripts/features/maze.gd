extends RefCounted
## 引き出しの迷宮(段階8)。引き出しの中に箪笥があり、その中に部屋がある。入るたびに形が変わる。
## 5部屋で1区切り。区切りごとに、帰るか、続けるかを選ぶ。拾った物は包みに入り、帰ると全部、倒れても半分が届く。

const C := preload("res://scripts/systems/content.gd")
const DEPTH := preload("res://scripts/systems/depth.gd")

var deep: Node2D
var hub: Node2D
var main: Node
var ws: RefCounted
var seed_n: int = 0
var block: int = 0               # 何区切り目か(0から)
var plan: Array = []             # 今の区切りの形
var layer: int = -1
var room: int = 0
var cleared: bool = false
var foes: Array = []
var total: int = 0               # 通った部屋の数
var _on: bool = false
var _wait: float = 0.0


func _init(p_deep: Node2D) -> void:
	deep = p_deep
	hub = deep.hub
	main = hub.main
	ws = hub.ws


static func cfg(k: String, def: Variant = null) -> Variant:
	return C.dict("config/stage8.json").get("maze", {}).get(k, def)


func active() -> bool:
	return _on


# ---------------- 形を作る
## 1区切り(5部屋ぶんの段)の形。どの部屋にも、入口と出口が1つ以上ある。
## 返す物: [段][部屋] = {"exits": [次の段の部屋の番号], "kind": "foes"/"chest"/"quiet", "marks": [取っ手の名前の番号]}
static func generate(p_seed: int, b: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d_%d" % [p_seed, b])
	var n := int(cfg("rooms_between_rest", 5))
	var widths := []
	for i in range(n):
		widths.append(1 if i == 0 else rng.randi_range(2, 3) if i < n - 1 else rng.randi_range(1, 2))
	var out := []
	for i in range(n):
		var row := []
		for r in range(int(widths[i])):
			var kind := "foes"
			if i > 0 and i < n - 1:
				var v := rng.randf()
				kind = "chest" if v < 0.2 else ("quiet" if v < 0.32 else "foes")
			row.append({"exits": [], "kind": kind, "marks": [], "deco": rng.randi()})
		out.append(row)
	for i in range(n - 1):
		var nx := int(widths[i + 1])
		for r in range(out[i].size()):
			var ex: Array = out[i][r]["exits"]
			ex.append(rng.randi() % nx)
			if rng.randf() < 0.65 and nx > 1:
				var o := (int(ex[0]) + 1 + rng.randi() % (nx - 1)) % nx
				ex.append(o)
		# 入口のない部屋を残さない
		for t in range(nx):
			if not out[i].any(func(q: Dictionary) -> bool: return q["exits"].has(t)):
				out[i][rng.randi() % out[i].size()]["exits"].append(t)
	for row in out:
		for q in row:
			for e in q["exits"]:
				q["marks"].append(rng.randi() % cfg("marks", ["取っ手"]).size())
	return out


## 行き止まりがないか。最初の部屋からどう進んでも、最後の段に着く。使われない部屋もない
static func sound(p: Array) -> bool:
	var reach := {0: true}
	for i in range(p.size()):
		if reach.size() != p[i].size():
			return false
		var nx := {}
		for r in reach.keys():
			var q: Dictionary = p[i][r]
			if i < p.size() - 1 and q["exits"].is_empty():
				return false
			for e in q["exits"]:
				if int(e) < 0 or i + 1 >= p.size() or int(e) >= p[i + 1].size():
					return false
				nx[int(e)] = true
		reach = nx
	return true


# ---------------- 入る、進む、帰る
func ask_enter() -> void:
	var pick := {"v": 1}
	hub.dialogue.open("大きな引き出し", "maze_drawer", ["(引き出しが、少しだけ開いている。奥に、箪笥が見える)", "入るたびに、中の形が変わります。拾った物は包みに入り、お帰りの時に全部お渡しします。途中で倒れても、半分は届きます。いちばん奥は、%d部屋目でした。" % int(ws.d["maze_best"]) if int(ws.d["maze_best"]) > 0 else "入るたびに、中の形が変わります。拾った物は包みに入り、お帰りの時に全部お渡しします。途中で倒れても、半分は届きます。", {"choices": ["入る", "やめる"]}], func() -> void:
		if int(pick["v"]) == 0:
			enter(), func(i: int) -> void: pick["v"] = i)


func enter(p_seed: int = -1) -> void:
	seed_n = p_seed if p_seed >= 0 else randi() % 100000000
	block = 0
	total = 0
	_on = true
	_start_block()


func _start_block() -> void:
	plan = generate(seed_n, block)
	layer = 0
	room = 0
	_show()


func theme() -> int:
	return mini(2, (total) / int(cfg("rooms_between_rest", 5)))


func _show() -> void:
	var th := theme()
	var sz: Array = cfg("sizes")[th]
	var size := Vector2(float(sz[0]), float(sz[1]))
	var p: Vector2 = hub.LIFE.ROOMS.POS
	var q: Dictionary = plan[layer][room]
	var deco: Array = [["drawer_wall", "sewn_button"], ["clothes_rack", "drawer_wall"], ["sofa", "indoor_lamp"]][th]
	var props := []
	var n: int = 3 + int(q["deco"]) % 3
	for i in range(n):
		var side := -1.0 if i % 2 == 0 else 1.0
		props.append({"tex": deco[i % 2], "pos": p + Vector2(side * (size.x * 0.5 - 90.0 - 30.0 * float((int(q["deco"]) / (i + 3)) % 4)), -size.y * 0.32 + float(i) * size.y * 0.17), "size": 110.0 + 20.0 * float(i % 3), "flip": (int(q["deco"]) >> i) % 7 == 0})
	hub.life.rooms.enter({"title": "%s  %d部屋目" % [cfg("names")[th], total + 1], "size": size, "floor": cfg("floors")[th], "wall": cfg("walls")[th], "tint": Color(String(cfg("tints")[th])), "props": props, "items": [], "no_exit": true, "maze": true})
	cleared = false
	foes = []
	if String(q["kind"]) == "foes":
		_wait = 0.9
	else:
		_wait = 0.0
		_clear()


func _spawn() -> void:
	var fields := GameData.get_active_field_ids()
	var fid := String(fields[randi() % fields.size()])
	var may: Array = GameData.enemies_by_field.get(fid, []).filter(func(e: Dictionary) -> bool: return String(e["class"]) in ["main", "normal"] and int(e.get("stage", 99)) <= C.stage() and float(e["speed"]) > 5.0)
	var e: Dictionary = may[randi() % may.size()]
	var a: Array = cfg("wave", [5, 8])
	var n := mini(int(e.get("group", [5, 6])[1]) + 1, randi_range(int(a[0]), int(a[1])) + mini(3, block))
	var lv := clampi(int(main.player_state.level) + randi_range(-1, 0), 1, int(main.player_state.max_level))
	var before: Array = main.spawner.get_active_enemies()
	main.spawner.spawn_specific_group(e, hub.to_global(hub.LIFE.ROOMS.POS + Vector2(0, -70)), n, lv, fid)
	for x in main.spawner.get_active_enemies():
		if not before.has(x):
			x.scale_hp(pow(1.0 + float(cfg("hp_per_block_pct", 12)) / 100.0, float(block)))
			x.event_tag = "maze"
			foes.append(x)


func tick(delta: float) -> void:
	if not _on:
		return
	if not hub.life.rooms.active() or not bool(hub.life.rooms.spec.get("maze", false)):
		_finish(true)
		return
	if cleared or main.player.is_dead:
		return
	if _wait > 0.0:
		_wait -= delta
		if _wait <= 0.0:
			_spawn()
		return
	if not main.spawner.get_active_enemies().any(func(x: Node2D) -> bool: return true):
		_clear()


func _clear() -> void:
	cleared = true
	total += 1
	ws.d["maze_best"] = maxi(int(ws.d["maze_best"]), total)
	hub.quests.on_event("maze", "room")
	var q: Dictionary = plan[layer][room]
	var p: Vector2 = hub.LIFE.ROOMS.POS
	var r: Rect2 = hub.life.rooms.rect()
	var it: Array = hub.life.rooms.spec["items"]
	if String(q["kind"]) == "chest" or (String(q["kind"]) == "foes" and layer == 2):
		it.append({"key": "maze_chest", "kind": "maze_chest", "pos": p + Vector2(0, -10), "tex": "treasure_chest", "label": "宝箱を開ける", "size": 120.0})
	elif String(q["kind"]) == "quiet":
		it.append({"key": "maze_rest", "kind": "maze_rest", "pos": p + Vector2(0, -10), "tex": "warm_shelf", "label": "温かい棚に触れる", "size": 130.0})
	if layer >= plan.size() - 1:
		it.append({"key": "maze_go", "kind": "maze_go", "pos": p + Vector2(130, r.size.y * 0.5 - 90.0), "tex": "maze_drawer", "label": "もっと奥の引き出しへ", "size": 130.0, "caption": "続ける"})
		it.append({"key": "maze_home", "kind": "maze_home", "pos": p + Vector2(-130, r.size.y * 0.5 - 90.0), "tex": "door", "label": "包みを持って帰る", "size": 130.0, "caption": "帰る"})
		ws.d["maze_clears"] = int(ws.d["maze_clears"]) + 1
		hub.quests.on_event("maze", "rest")
		deep.maybe_key("maze")
		main.hud.show_banner("引き出しと引き出しの間です。包みの中は%d個。帰るか、続けるかを選べます" % ws.d["maze_bag"].size(), 5.0)
	else:
		var ex: Array = q["exits"]
		for i in range(ex.size()):
			var x := (float(i) - float(ex.size() - 1) * 0.5) * 210.0
			var kind := String(plan[layer + 1][int(ex[i])]["kind"])
			it.append({"key": "maze_exit_%d" % i, "kind": "maze_exit", "to": int(ex[i]), "pos": p + Vector2(x, -r.size.y * 0.5 + 96.0), "tex": "maze_drawer", "label": "引き出しへ入る", "size": 120.0, "caption": "%s%s" % [cfg("marks")[int(q["marks"][i])], {"chest": "(何か入っている音)", "quiet": "(静か)"}.get(kind, "")]})
		main.hud.show_toast("引き出しが開きました", Color("#ffe7a8"), 2.0)


func interact(o: Dictionary) -> bool:
	match String(o["kind"]):
		"maze_exit":
			layer += 1
			room = int(o["to"])
			_show()
		"maze_chest":
			o["gone"] = true
			AudioManager.play_sfx("door_open", 0.0)
			var it: Dictionary = hub.QUESTS.make_gear("希少" if block >= 1 or layer >= 3 else "上質", main.player_state, hub.field_id)
			if block >= int(cfg("legend_block", 4)) and randf() < 0.05:
				it = hub.QUESTS.make_gear("伝説", main.player_state, hub.field_id)
			deep.dress(it, "maze")
			put("gear", it)
			deep.add_coins(6 + 3 * mini(block, 6))
			main.hud.show_banner("宝箱: 【%s】%s、金貨+%d" % [it["rarity"], it["name"], 6 + 3 * mini(block, 6)], 3.4)
		"maze_rest":
			o["gone"] = true
			main.player.current_hp = main.player.max_hp
			main.player.hp_changed.emit(main.player.current_hp, main.player.max_hp)
			main.hud.show_toast("棚が温かい。体力が全部戻りました", Color("#ffe7a8"), 2.4)
		"maze_go":
			block += 1
			_start_block()
		"maze_home":
			hub.life.rooms.leave()
			_finish(true)
		_:
			return false
	return true


# ---------------- 包み
func put(kind: String, payload: Dictionary) -> void:
	ws.d["maze_bag"].append({"kind": kind, "payload": payload.duplicate(true)})


func on_died() -> void:
	if not _on:
		return
	# 倒れても、半分(端数は切り上げ)は残る。良い物から残す
	var bag: Array = ws.d["maze_bag"]
	var o := ["普通", "上質", "希少", "伝説"]
	bag.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return o.find(String(a["payload"].get("rarity", "普通"))) > o.find(String(b["payload"].get("rarity", "普通"))))
	ws.d["maze_bag"] = bag.slice(0, int(ceil(float(bag.size()) * float(cfg("keep_on_defeat_pct", 50)) / 100.0)))
	_finish(false)


func _finish(ok: bool) -> void:
	if not _on:
		return
	_on = false
	foes = []
	var n: int = ws.d["maze_bag"].size()
	deliver()
	main.hud.show_banner("引き出しから戻りました。%d部屋、包みの中は%d個" % [total, n] if ok else "引き出しの外で、起こされました。包みは半分、%d個残っています" % n, 5.0)
	hub.save("maze")


## 包みを開ける。持ち物がいっぱいなら、残りは包みに入れたままにする
func deliver() -> void:
	var left := []
	for x in ws.d["maze_bag"]:
		var pl: Dictionary = x["payload"]
		if String(x["kind"]) == "gear" and main.player_state.is_inventory_full():
			left.append(x)
			continue
		main.take_loot(String(x["kind"]), pl, true)
	ws.d["maze_bag"] = left


func tracker() -> Array:
	if _on:
		return ["%s %d部屋目  包み%d個%s" % [cfg("names")[theme()], total + (0 if cleared else 1), ws.d["maze_bag"].size(), "" if cleared else "  敵を全部倒すと、引き出しが開きます"]]
	if ws.d["maze_bag"].size() > 0:
		return ["引き出しの包みに、装備が%d個残っています。持ち物を空けると届きます" % ws.d["maze_bag"].size()]
	return []
