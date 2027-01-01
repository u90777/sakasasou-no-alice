extends "res://tests/live_base.gd"
## エリアの景色(大きな名所、地面、空を行く物)の検証。

var SCENERY: GDScript
var CHUNK_S: GDScript


func run() -> Variant:
	await start("new")
	SCENERY = load("res://scripts/world/scenery.gd")
	CHUNK_S = load("res://scripts/world/world_chunk.gd")
	var cfg: Dictionary = SCENERY.cfg()
	var bad: Array = []
	var seen: Dictionary = {}
	for fid in GD.get_active_field_ids() + ["parlor_night", "inside_out"]:
		var f: Dictionary = SCENERY.field(fid)
		if f.is_empty():
			bad.append(fid)
			continue
		var names: Array = [String(f["fly"]["tex"])]
		for p in f["pieces"]:
			names.append(String(p["tex"]))
			for q in p["parts"]:
				names.append(String(q["tex"]))
			if not bool(p["flat"]) and (p["col"] as Array).is_empty():
				bad.append(p["tex"])
		for n in names:
			if SCENERY.C.tex(n) == null:
				bad.append(n)
		if fid != "parlor_night":
			seen[JSON.stringify([f["river"]["fill"], f["air"]["shape"], f["air"]["light"], names])] = true
	check(bad.is_empty(), "全エリアに、景色の決まりと絵がある %s" % [bad])
	check(seen.size() == (GD.get_active_field_ids() as Array).size() + 1, "川の色、舞う物、名所の組は、エリアごとに違う (%d通り)" % seen.size())

	check(SCENERY.material().shader.get_shader_uniform_list().size() >= 40, "地面の描画の決まりが、正しく読める")

	# 名所の数、置き場所、いつも同じになること
	var c: Node2D = CHUNK_S.new()
	root.add_child(c)
	var pieces := 0
	var in_town := 0
	var zones: Dictionary = {}
	var kinds: Dictionary = {}
	var snap: Array = []
	for pass_i in 2:
		var line: Array = []
		for i in 240:
			var center: Vector2 = main.layout._spheres[i % main.layout._spheres.size()]["center"]
			var o := Vector2i(int(center.x / 1024.0) + (i / 10) % 6 - 3, int(center.y / 1024.0) + (i / 60) * 2 - 3)
			c.configure(o.x, o.y, main.layout, Vector2.ZERO, {})
			var n: int = c._pieces.size()
			line.append([n, c._large_items.size(), c._zone])
			if pass_i == 0:
				pieces += n
				zones[c._zone] = true
				for pc in c._pieces:
					kinds[pc["node"].texture] = true
					for r in CHUNK_S.town_rects:
						if (r as Rect2).has_point(Vector2(o) * 1024.0 + Vector2(pc["pos"])):
							in_town += 1
		if pass_i == 0:
			snap = line
		else:
			check(line == snap, "同じ場所の景色は、いつ来ても同じ")
	check(pieces >= 40 and kinds.size() >= 20, "大きな名所が、ほどよく出る (240区画に%d、%d種類)" % [pieces, kinds.size()])
	check(in_town == 0, "街の中には、名所を置かない (%d)" % in_town)
	check(zones.size() == 3, "広場、ふつう、茂みの3つがある")

	# 地面の境目: となりの区画と、縁の点のエリアが同じ
	var seams := 0
	var mixed := 0
	for i in 60:
		var o := Vector2i(3 + i % 6, i / 6 - 5)
		c.configure(o.x, o.y, main.layout, Vector2.ZERO, {})
		var a := _edge(c, 2)
		if c._keys.size() > 1:
			mixed += 1
		c.configure(o.x + 1, o.y, main.layout, Vector2.ZERO, {})
		if a != _edge(c, 0) and a.all(func(k: String) -> bool: return k != ""):
			seams += 1
	check(mixed > 0 and seams == 0, "エリアの境目が、区画の縁でずれない (混ざる区画 %d、ずれ %d)" % [mixed, seams])

	# 足元の円だけが当たる。後ろへ回ると透ける
	var found := false
	for i in 400:
		c.configure(20 + i % 20, i / 20, main.layout, Vector2.ZERO, {})
		if c._pieces.size() == 1 and not bool(c._pieces[0]["flat"]):
			found = true
			break
	check(found, "背の高い名所が見つかる")
	if found:
		var pc: Dictionary = c._pieces[0]
		for i in 30:
			c.animate(float(i) / 60.0, Vector2(pc["pos"]) - Vector2(0, 150))
		check(pc["node"].modulate.a < 0.6 and pc["node"].z_index > 0, "後ろに立つと、手前で透ける (濃さ%.2f)" % pc["node"].modulate.a)
		for i in 30:
			c.animate(1.0, Vector2(pc["pos"]) + Vector2(0, 150))
		check(pc["node"].modulate.a > 0.95 and pc["node"].z_index == 0, "前に立つと、元に戻る")
	c.deactivate()
	check(c._movers.is_empty() and c._pieces.is_empty(), "離れた区画は、動く物も片付ける")
	c.queue_free()

	await _behind()
	await _finish()
	return true


## 描き直した絵、枠、仕上げの設定
func _finish() -> void:
	var bad: Array = []
	for fid in GD.get_active_field_ids() + ["parlor_night", "inside_out"]:
		var t: Texture2D = SCENERY.C.tex(String(SCENERY.field(fid).get("decor", "")))
		if t == null or t.get_width() < 128 * 6:
			bad.append(fid)
	for n in ["panel", "card", "btn", "btn_on", "btn_down", "disc", "ring", "slot", "fill", "paving", "counter", "rug"]:
		if SCENERY.C.tex("uf_" + n) == null:
			bad.append(n)
	check(bad.is_empty(), "全エリアに草花の絵、画面に枠の絵がある %s" % [bad])
	var store: GDScript = load("res://scripts/systems/settings_store.gd")
	var was: Variant = store.fetch("finish")
	var fl: CanvasLayer = main.finish_layer
	check(fl.layer < main.hud.layer, "仕上げは、ボタンと文字に掛からない")
	store.store("finish", false)
	h.apply_settings()
	check(not fl.visible, "「絵の仕上げ」を切ると、消える")
	store.store("finish", true)
	h.apply_settings()
	check(fl.visible, "入れると、戻る")
	store.store("finish", was)
	h.apply_settings()


## いちばん横に広い名所をはさんでも、敵は回り込んで来る
func _behind() -> void:
	for fid in ["sewn", "iron", "desert"]:
		var o := Vector2i(sphere_of(fid) / 1024.0)
		var c: Node2D = CHUNK_S.new()
		root.add_child(c)
		var at := Vector2.INF
		for i in 500:
			c.configure(o.x + i % 23 - 11, o.y + i / 23 - 10, main.layout, Vector2.ZERO, {})
			if not c._pieces.is_empty() and c.primary_field_id == fid and SCENERY.field(fid)["pieces"][0]["tex"] == c._pieces[0]["node"].texture.resource_path.get_file().get_basename():
				at = Vector2(c.chunk_coord) * 1024.0 + Vector2(c._pieces[0]["pos"])
				break
		c.deactivate()
		c.queue_free()
		main.spawner.clear_all()
		main.teleport_to_world_pos(at + Vector2(0, 150))
		await frames(4)
		var es: Array = await spawn("valley_01", 1, 200.0)
		es[0].global_position = pl.global_position - Vector2(0, 300)
		var ok := false
		for k in 60 * 12:
			pl.current_hp = pl.max_hp
			main.spawner.note_fight()   # 戦っている間の追い方を見る
			await process_frame
			if not is_instance_valid(es[0]) or es[0].global_position.distance_to(pl.global_position) < 105.0:
				ok = true
				break
		check(ok, "%s: 名所の真裏の敵が、回り込んで来る" % fid)
	main.spawner.clear_all()


## 縁(x=0か2)の3点に出るエリアの名前
func _edge(c: Node2D, x: int) -> Array:
	var out: Array = []
	for y in 3:
		var v: Vector3 = c._ground.material.get_shader_parameter("w%d" % y)
		out.append(String(c._keys[int(v[x])]) if c._keys.size() > int(v[x]) else "")
	return out
