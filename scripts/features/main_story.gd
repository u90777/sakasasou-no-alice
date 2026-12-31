extends Node2D
## 本編(data/main_story.json)。第1話〜第12話が台所の電話まで、第13話からが第2部。話す、調べる、探す、足跡をたどる、
## 耳をすます、送って歩く、後をついて行く、並べ替える、話を聞いて返事を選ぶ、手がかりから見つける、思い出を見る、を順に進める。
## 戦わないと進めない段はない。住人の過去の話(tale_story.gd)も、この仕組みを使う。
## 記録は ws.d["main"] = {"ch": 何話目, "step": 何段目, "got": [済んだ番号], "flags": {選んだこと}}。レベルは目安で、足りなくても進める。

const C := preload("res://scripts/systems/content.gd")
const MEMORY := preload("res://scripts/ui/memory_ui.gd")
const PEOPLE := preload("res://scripts/features/residents.gd")
const NONE := Vector2.INF
const TRAIL_PX := 95.0
const WAIT_PX := 130.0
const WALK_WAIT_PX := 420.0
const LEAD_WAIT_PX := 280.0       # 前を歩く人が待つ距離。縦に歩いても画面から出ない
const WALK_GOAL_PX := 260.0
const DRAW_PX := 5000.0
const FIRST_PART := 12                  # 台所の電話までの話の数
const LEAD_SPEED := 175.0

var hub: Node2D
var main: Node
var ws: RefCounted
var memory: CanvasLayer
var walking: Dictionary = {}
var held: float = 0.0                   # 耳をすましている時間
var _t: float = 0.0
var _paused_spawn: bool = false
var _order: Array = []                  # 並べ替えで、出している順
var _picked: Array = []


func setup(p_hub: Node2D) -> void:
	hub = p_hub
	main = hub.main
	ws = hub.ws
	z_index = 6
	_ready_state()
	memory = MEMORY.new()
	add_child(memory)


func _ready_state() -> void:
	if not ws.d.has("main"):
		ws.d["main"] = {}
	var m: Dictionary = ws.d["main"]
	var first := {"ch": 0, "step": 0, "got": [], "flags": {}, "seen": {}}
	for k in first:
		if not m.has(k):
			m[k] = first[k]


# ================ 今の話
## 進み具合の記録。{"step", "got"}
func state() -> Dictionary:
	return ws.d["main"]


func flags() -> Dictionary:
	return ws.d["main"]["flags"]


static func data() -> Dictionary:
	return C.dict("main_story.json")


func chapters() -> Array:
	return data().get("chapters", [])


func at() -> int:
	return int(ws.d["main"]["ch"])


func finished() -> bool:
	return at() >= chapters().size()


## 落とし物の12話が終わって、電話の相手がわかっているか
func called() -> bool:
	return at() >= FIRST_PART


## いま進められる話。先に済ませることがある間は空
func chapter() -> Dictionary:
	if finished() or C.stage() < 9 or not ws.d["story"].has("chapter1"):
		return {}
	var c: Dictionary = chapters()[at()]
	var need := String(c.get("need", ""))
	return {} if need != "" and not ws.d["story"].has(need) else c


func step() -> Dictionary:
	var c := chapter()
	return {} if c.is_empty() else c["steps"][mini(int(state()["step"]), c["steps"].size() - 1)]


func kind() -> String:
	return String(step().get("do", ""))


func got() -> Array:
	return state()["got"]


func base_of(c: Dictionary) -> Vector2:
	var fid := String(c["field"])
	if fid == "inside_out":
		return main.layout.hidden_center
	var tw: Dictionary = hub.TOWN.of_field(fid)
	if not tw.is_empty():
		return hub.TOWN.center(tw)
	var a: Array = C.field_of(fid).get("center_px", [0, 0])
	return Vector2(float(a[0]), float(a[1]))


func spot(a: Array) -> Vector2:
	return base_of(chapter()) + Vector2(float(a[0]), float(a[1]))


## 画面右上の案内
func goal() -> Dictionary:
	var c := chapter()
	if c.is_empty():
		return {}
	var s := step()
	var pos := NONE
	var pr := ""
	match kind():
		"talk":
			pos = hub.guide._who_pos(String(s["who"]))
		"look", "wait", "listen":
			pos = spot(s["at"])
		"pick":
			pos = _near_left(s)
		"find":
			pr = "%d/%d" % [got().size(), s["points"].size()]
			pos = _near_left(s)
		"trail":
			pr = "%d/%d" % [got().size(), s["points"].size()]
			pos = spot(s["points"][mini(got().size(), s["points"].size() - 1)])
		"walk":
			pos = spot(s["from"]) if walking.is_empty() else spot(s["at"])
		"follow":
			pos = spot(s["from"]) if walking.is_empty() else Vector2(walking["pos"])
	var how := String(s.get("how", ""))
	if how == "" and int(main.player_state.level) < int(c["level"]) and pos != NONE:
		how = "目安はレベル%dです。戦わずに進んでも、かまいません" % int(c["level"])
	if kind() in ["order", "memory"]:
		how = "右上の案内を押すか、少し待つと始まります"
	return hub.guide._goal(key(), tag(), heading(c), String(s["goal"]), how, pos, pr)


func key() -> String:
	return hub.guide.MAIN


func tag() -> String:
	return "本編"


func heading(c: Dictionary) -> String:
	return "第%d話 %s" % [chapters().find(c) + 1, c["title"]]


## まだ調べていない所のうち、いちばん近い所
func _near_left(s: Dictionary) -> Vector2:
	var pos := NONE
	var here: Vector2 = main.get_player_world_pos()
	for i in range(s["points"].size()):
		var p := spot(s["points"][i]["at"])
		if not _has(i) and (pos == NONE or here.distance_to(p) < here.distance_to(pos)):
			pos = p
	return pos


func _has(i: int) -> bool:
	return got().has(i) or got().has(float(i))


# ================ 会話
## 台本を、画面へ渡す形にする。{"if"} は、前に選んだことで出す文を変える
func script(src: Array, who: String = "") -> Array:
	var out: Array = []
	for l in src:
		if l is Dictionary and l.has("if"):
			if int(flags().get(String(l["if"]), -1)) == int(l["is"]):
				out.append_array(script(l["lines"], who))
		elif l is Dictionary:
			var d: Dictionary = l.duplicate(true)
			var rs: Array = []
			for r in d.get("replies", []):
				rs.append(script(r, who))
			d["replies"] = rs
			out.append(d)
		else:
			var t := String(l)
			var id := who
			if t.begins_with("@"):
				var sp := t.find(" ")
				id = t.substr(1, sp - 1)
				t = t.substr(sp + 1)
			out.append({"text": t, "name": name_of(id), "tex": face_of(id)})
	return out


func name_of(id: String) -> String:
	if id == "me":
		return String(ws.d["name"])
	return "" if id in ["-", ""] else String(data()["names"].get(id, hub.FOLK.display_name(id)))


func face_of(id: String) -> String:
	return "" if id in ["-", "", "me"] else ("receptionist" if id == "receptionist" else "npc_" + id)


func say(lines: Array, who: String, done: Callable) -> void:
	var d: CanvasLayer = hub.dialogue
	if lines.is_empty():
		done.call()
		return
	d.open("", "", script(lines, who), done, func(i: int) -> void:
		var l: Variant = d._lines[d._i]
		if l is Dictionary and l.has("set"):
			flags()[String(l["set"])] = i)


# ================ 進める
func next() -> void:
	var c := chapter()
	if c.is_empty():
		return
	var m := state()
	if bool(step().get("open_hidden", false)) and not bool(ws.d["hidden_open"]):
		hub.life.open_hidden()
	m["step"] = int(m["step"]) + 1
	m["got"] = []
	held = 0.0
	_order = []
	_picked = []
	_peace(false)
	if int(m["step"]) >= c["steps"].size():
		_finish(c)
	else:
		AudioManager.play_sfx("stitch", 0.0, -8.0)
	hub.guide._look_t = 0.0
	hub.objects.rebuild()
	hub.save("story")


func _finish(c: Dictionary) -> void:
	var m: Dictionary = ws.d["main"]
	m["ch"] = int(m["ch"]) + 1
	m["step"] = 0
	var r: Dictionary = c["reward"]
	var ps: RefCounted = main.player_state
	ps.dust += int(r["dust"])
	ws.d["tickets"] = int(ws.d["tickets"]) + int(r["ticket"])
	ps.add_exp(ps.calc_kill_exp(maxi(int(ps.level), int(c["level"]))) * 15)
	ps.state_changed.emit()
	AudioManager.play_sfx("quest_done", 0.0, -4.0)
	var nx: String = "" if finished() else "\n次は、第%d話「%s」" % [at() + 1, chapters()[at()]["title"]] if not chapter().is_empty() else ""
	main.hud.show_banner("第%d話「%s」が終わりました\n銀貨+%d、縮尺の切符+%d%s" % [at(), c["title"], int(r["dust"]), int(r["ticket"]), nx], 6.0)


func _guard() -> bool:
	return hub.dialogue.is_open() or hub.panel.visible or hub.story.memory.is_open() or hub.tales.memory.is_open() or hub.is_busy() or main.player.is_dead


## 街の人に話しかけた時。本編の相手なら true
func talk(who: String) -> bool:
	if kind() != "talk" or String(step()["who"]) != who:
		return false
	if ws.d.has("met"):
		ws.d["met"][who] = true
	if int(state()["step"]) == 0:
		main.hud.show_banner(heading(chapter()), 4.0)
	say(step()["lines"], who, next)
	return true


func mark(who: String, other: String) -> String:
	return "story" if kind() == "talk" and String(step()["who"]) == who else other


func interact(o: Dictionary) -> bool:
	if String(o["kind"]) != "main_story":
		return false
	var s := step()
	match String(o["what"]):
		"look":
			say(s["lines"], "", next)
		"find":
			var i := int(o["i"])
			got().append(i)
			AudioManager.play_sfx("ui_tap", 0.0)
			var all: bool = got().size() >= s["points"].size()
			say(s["points"][i]["lines"] + (s["lines"] if all else []), "", func() -> void:
				if all:
					next()
				else:
					hub.objects.rebuild()
					hub.save("story"))
		"pick":
			var n := int(o["i"])
			AudioManager.play_sfx("ui_tap", 0.0)
			if n == int(s["right"]):
				say(s["points"][n]["lines"] + s["lines"], "", next)
			else:
				got().append(n)
				say(s["points"][n]["lines"] + ["@- (これでは、ないようだ)"], "", func() -> void:
					hub.objects.rebuild()
					hub.save("story"))
		"listen":
			_listen(0, s["open"])
		"walk", "follow":
			begin_walk()
	return true


## 相手の話を聞いて、返事を選ぶ。合わない返事の時は、相手が答えてから、同じ所をもう一度聞ける
func _listen(r: int, before: Array) -> void:
	var s := step()
	var who := String(s["who"])
	var rs: Array = s["rounds"]
	if r >= rs.size():
		say(before + s["lines"], who, next)
		return
	var q: Dictionary = rs[r]
	var pick := {"v": 0}
	var ask := script(before + q["ask"], who)
	ask.append({"choices": q["opts"].map(func(x: Dictionary) -> String: return String(x["t"]))})
	hub.dialogue.open("", "", ask, func() -> void:
		var i := int(pick["v"])
		var ok := i == int(q["ok"])
		var after: Array = q["opts"][i]["reply"] + ([] if ok else ["@- (別の返事を、考えてみよう)"])
		AudioManager.play_sfx("stitch" if ok else "ui_tap", 0.0, -8.0)
		_listen(r + 1 if ok else r, after),
		func(i: int) -> void: pick["v"] = i)


func objects(wp: Vector2) -> Array:
	var out: Array = []
	var s := step()
	if s.is_empty():
		return out
	var put := func(i: int, a: Array, what: String, tex: String, label: String, size: float) -> void:
		var p := spot(a)
		if p.distance_to(wp) < DRAW_PX:
			out.append({"key": "ms_%s_%d" % [what, i], "kind": "main_story", "what": what, "i": i, "pos": p, "tex": tex, "label": label, "size": size})
	match kind():
		"look":
			put.call(0, s["at"], "look", String(s["tex"]), String(s["label"]), float(s["size"]))
		"find":
			for i in range(s["points"].size()):
				if not _has(i):
					put.call(i, s["points"][i]["at"], "find", String(s["tex"]), String(s["label"]), float(s["size"]))
		"pick":
			for i in range(s["points"].size()):
				if not _has(i):
					put.call(i, s["points"][i]["at"], "pick", String(s["points"][i]["tex"]), String(s["label"]), float(s["size"]))
		"listen":
			put.call(0, s["at"], "listen", String(s["tex"]), String(s["label"]), float(s["size"]))
		"walk", "follow":
			if walking.is_empty():
				put.call(0, s["from"], kind(), "npc_" + String(s["who"]), "いっしょに歩く" if kind() == "walk" else "ついて行く", 130.0)
	return out


# ================ 毎コマ
func tick(delta: float) -> void:
	_t += delta
	queue_redraw()
	var s := step()
	if s.is_empty() or _guard():
		return
	var wp: Vector2 = main.get_player_world_pos()
	match kind():
		"trail":
			var i := got().size()
			if wp.distance_to(spot(s["points"][i])) < TRAIL_PX:
				got().append(i)
				AudioManager.play_sfx("ui_tap", 0.0)
				if got().size() >= s["points"].size():
					say(s["lines"], "", next)
		"wait":
			var near: bool = wp.distance_to(spot(s["at"])) < WAIT_PX
			_peace(wp.distance_to(spot(s["at"])) < 900.0)
			held = held + delta if near and main.player.velocity.length() < 8.0 else maxf(0.0, held - delta * 2.0)
			if held >= float(s["sec"]):
				say(s["lines"], "", next)
		"walk", "follow":
			_tick_walk(delta, wp, s)
		"order":
			held += delta
			if held > 0.6 and not main.player.in_fight():
				held = -10.0            # 閉じた時は、少し間を空ける
				open_order()
		"memory":
			held += delta
			if held > 0.4:
				show_memory()


## 静かに聞く時と、送って歩く時は、敵を出さない
func _peace(on: bool) -> void:
	if on == _paused_spawn:
		return
	_paused_spawn = on
	main.spawner.paused = on
	if on:
		main.spawner.clear_all()


func begin_walk() -> void:
	var s := step()
	walking = {"pos": spot(s["from"]), "i": 0, "say": "", "say_t": 0.0, "face": 1.0, "len": spot(s["from"]).distance_to(spot(s["at"]))}
	_peace(true)
	hub.objects.rebuild()
	main.hud.show_banner("並んで歩きます。右上の案内の方へ、進んでください" if kind() == "walk" else "前を歩く人に、ついて行ってください", 4.0)


func end_walk() -> void:
	walking = {}
	_peace(false)
	hub.objects.rebuild()


## 街を離れて、野で待っているか、いっしょに歩いている人か
func out_with(id: String) -> bool:
	var s := step()
	if s.is_empty() or String(s["do"]) in ["talk", "memory", "order", "trail", "find", "wait", "pick"]:
		return false
	return String(s.get("who", "")) == id or String(s.get("tex", "")) == "npc_" + id


func _tick_walk(delta: float, wp: Vector2, s: Dictionary) -> void:
	if walking.is_empty():
		return
	hub.dismount()
	var p: Vector2 = walking["pos"]
	if wp.distance_to(p) > 2600.0:
		end_walk()             # 遠くへ行った時は、元の所からやり直せる
		return
	walking["say_t"] = maxf(0.0, float(walking["say_t"]) - delta)
	if String(s["do"]) == "follow":
		_tick_lead(delta, wp, s)
		return
	var to := wp + Vector2(74, 12)
	if p.distance_to(wp) < WALK_WAIT_PX and p.distance_to(to) > 8.0:
		var v := (to - p).normalized() * minf(p.distance_to(to) * 4.0, float(main.player.move_speed) * 1.25)
		walking["pos"] = p + v * delta
		if absf(v.x) > 6.0:
			walking["face"] = signf(v.x)
	var says: Array = s["says"]
	var i := int(walking["i"])
	var left := wp.distance_to(spot(s["at"]))
	if i < says.size() and float(walking["say_t"]) <= 0.0 and p.distance_to(wp) < WALK_WAIT_PX:
		walking["i"] = i + 1
		walking["say"] = String(says[i])
		walking["say_t"] = 3.4
	if left < WALK_GOAL_PX and p.distance_to(wp) < WALK_WAIT_PX:
		end_walk()             # 歩きながら話しきれなかった分は、着いてから話す
		say(says.slice(i) + s["lines"], String(s["who"]), next)


## 相手が前を歩く。離れると、立ち止まって待つ
func _tick_lead(delta: float, wp: Vector2, s: Dictionary) -> void:
	var p: Vector2 = walking["pos"]
	if p.distance_to(wp) > LEAD_WAIT_PX:
		walking["face"] = signf(wp.x - p.x + 0.01)
		return
	var says: Array = s["says"]
	var i := int(walking["i"])
	if i < says.size() and float(walking["say_t"]) <= 0.0:
		walking["i"] = i + 1
		walking["say"] = String(says[i])
		walking["say_t"] = 3.4
	var leg := int(walking.get("leg", 0))
	var to := spot(s["path"][leg])
	if p.distance_to(to) > 10.0:
		var v := (to - p).normalized() * LEAD_SPEED
		walking["pos"] = p + v * minf(delta, p.distance_to(to) / LEAD_SPEED)
		if absf(v.x) > 6.0:
			walking["face"] = signf(v.x)
	elif leg + 1 < s["path"].size():
		walking["leg"] = leg + 1
	elif p.distance_to(wp) < WALK_GOAL_PX:
		var rest := says.slice(int(walking["i"]))
		end_walk()
		say(rest + s["lines"], String(s["who"]), next)


# ================ 並べ替え
func open_order() -> void:
	var s := step()
	if _order.is_empty():
		_order = range(s["pieces"].size())
		while _order == range(s["pieces"].size()):
			_order.shuffle()
	hub.panel.open(String(chapter()["title"]), func(p: CanvasLayer) -> void:
		p.text(String(s["ask"]), 20, Color("#ffe7a8"))
		var made := ""
		for i in _picked:
			made += String(s["pieces"][i])
		p.text("「%s」" % made if made != "" else "「(下の言葉を、順番に押してください)」", 24)
		for i in _order:
			if not _picked.has(i):
				p.row(String(s["pieces"][i]), "", [["選ぶ", func() -> void: _pick(i)]])
		p.buttons([["はじめから", func() -> void:
			_picked = []
			p.refresh()]]))


func _pick(i: int) -> void:
	var s := step()
	_picked.append(i)
	AudioManager.play_sfx("ui_tap", 0.0)
	if _picked.size() < s["pieces"].size():
		hub.panel.refresh()
	elif _picked == range(s["pieces"].size()):
		hub.panel.close()
		say(s["lines"], "", next)
	else:
		_picked = []
		hub.panel.refresh()
		hub.panel.note(String(s["wrong"]), false)


# ================ 思い出の場面
func show_memory() -> void:
	var s := step()
	memory.play(String(s["pic"]), s["lines"], func() -> void:
		var id := String(s.get("item", ""))
		if id == "":
			next()
			return
		if not ws.d["lost_carry"].has(id) and not ws.d["lost_done"].has(id):
			ws.d["lost_carry"].append(id)
		next()
		main.hud.show_banner("「%s」を手に入れました(%d/12)" % [String(C.by_id("lost_items.json", id)["name"]), hub.life.signs_found()], 3.6))


## 案内を押した時。すぐ始められる段なら true
func poke() -> bool:
	if _guard():
		return false
	match kind():
		"order":
			open_order()
		"memory":
			show_memory()
		_:
			return false
	return true


## 話が進むと変わる、街の人の一言。1つの話につき1度だけ
func react(id: String) -> String:
	var t := String(data().get("react", {}).get(str(at()), {}).get(id, ""))
	var seen: Dictionary = ws.d["main"]["seen"]
	if t == "" or int(seen.get(id, -1)) == at():
		return ""
	seen[id] = at()
	return t


## 物語の画面に出す、終わった話
func reread_list() -> Array:
	return chapters().slice(0, at())


func reread(c: Dictionary) -> Array:
	var out: Array = []
	for s in c["steps"]:
		var who := String(s.get("who", ""))
		if String(s["do"]) == "find":
			for q in s["points"]:
				out.append_array(script(q["lines"]))
		elif String(s["do"]) == "pick":
			out.append_array(script(s["points"][int(s["right"])]["lines"]))
		elif String(s["do"]) == "listen":
			out.append_array(script(s["open"], who))
			for q in s["rounds"]:
				var o: Dictionary = q["opts"][int(q["ok"])]
				out.append_array(script(q["ask"] + ["@me " + String(o["t"])] + o["reply"], who))
		elif String(s["do"]) in ["walk", "follow"]:
			out.append_array(script(s["says"], who))
		out.append_array(script(s["lines"].filter(func(l: Variant) -> bool: return l is String or l.has("if")), who))
	return out


func memory_of(c: Dictionary) -> Dictionary:
	for s in c["steps"]:
		if String(s["do"]) == "memory":
			return s
	return {}


# ================ 絵
func _draw() -> void:
	var s := step()
	if s.is_empty() or hub.life.rooms.active():
		return
	var gold := Color(1.0, 0.86, 0.45)
	match kind():
		"trail":
			var n := got().size()
			for i in range(s["points"].size()):
				var p := spot(s["points"][i])
				var on := i == n
				if i < n or i > n + 1:
					continue
				var a := 0.95 if on else 0.35
				for k in range(3):
					var q := p + Vector2(-26 + 26 * k, 10 if k % 2 == 0 else -10)
					draw_set_transform(q, 0.0, Vector2(1, 0.62))
					draw_circle(Vector2.ZERO, 12.0, Color(gold, a * 0.75))
					draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				if on:
					draw_arc(p, 54.0 + 6.0 * sin(_t * 3.0), 0.0, TAU, 30, Color(gold, 0.8), 4.0)
		"wait":
			var p2 := spot(s["at"])
			var tx := C.tex(String(s["tex"]))
			var sz := float(s["size"])
			if tx != null:
				draw_texture_rect(tx, Rect2(p2 + Vector2(-sz * 0.5, -sz * 0.93 - 40.0), Vector2(sz, sz)), false)
			draw_set_transform(p2, 0.0, Vector2(1, 0.5))
			draw_arc(Vector2.ZERO, WAIT_PX, 0.0, TAU, 40, Color(gold, 0.35 + 0.2 * sin(_t * 2.0)), 5.0)
			if held > 0.0:
				draw_arc(Vector2.ZERO, WAIT_PX, -PI * 0.5, -PI * 0.5 + TAU * clampf(held / float(s["sec"]), 0.0, 1.0), 40, Color(1.0, 0.95, 0.75), 10.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"walk", "follow":
			if String(s["do"]) == "walk":
				draw_set_transform(spot(s["at"]), 0.0, Vector2(1, 0.5))
				draw_arc(Vector2.ZERO, 120.0, 0.0, TAU, 36, Color(gold, 0.5 + 0.2 * sin(_t * 2.0)), 5.0)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			if not walking.is_empty():
				PEOPLE.draw_person(self, String(s["who"]), walking["pos"], float(walking["face"]), _t, 1)
				if float(walking["say_t"]) > 0.0:
					PEOPLE.draw_label(self, Vector2(walking["pos"]) + Vector2(0, -112), String(walking["say"]), 18, Color("#1d1a26"), Color("#fbf7ea", 0.96), true)
