extends RefCounted
## アイロンの雪原の真ん中にある、何も間違っていない台所。鳴っている電話が1台ある。
## 出ても、後にしても、罰はない。何度でも選び直せる。文は data/story.json と data/config/stage9.json。

const C := preload("res://scripts/systems/content.gd")

var fin: Node2D
var hub: Node2D
var main: Node
var ws: RefCounted
var lifted: bool = false
var said: int = 0
var ring_on: bool = true
var _drip: float = 2.0


func _init(p_fin: Node2D) -> void:
	fin = p_fin
	hub = fin.hub
	main = hub.main
	ws = hub.ws


static func cfg() -> Dictionary:
	return C.dict("config/stage9.json").get("kitchen", {})


static func door_pos() -> Vector2:
	var a: Array = C.field_of("iron").get("center_px", [0, 168480])
	return Vector2(float(a[0]) + float(cfg()["door_off"][0]), float(a[1]) + float(cfg()["door_off"][1]))


func active() -> bool:
	return hub.life.rooms.active() and bool(hub.life.rooms.spec.get("kitchen", false))


func ringing() -> bool:
	return ring_on


## 館内の電話の音
func ring(on: bool) -> void:
	ring_on = on
	if on:
		AudioManager.start_story_phone()
	else:
		AudioManager.stop_story_phone()


func enter() -> void:
	var p: Vector2 = hub.LIFE.ROOMS.POS
	var sz := Vector2(float(cfg()["size"][0]), float(cfg()["size"][1]))
	var it := []
	var put := func(k: String, off: Vector2, size: float, label: String) -> void:
		it.append({"key": "kt_" + k, "kind": "kt_look", "id": k, "pos": p + off, "tex": "kitchen_" + k, "label": label, "size": size})
	put.call("window", Vector2(-20, -205), 170.0, "窓の外を見る")
	put.call("fridge", Vector2(-390, -90), 210.0, "冷蔵庫を開ける")
	put.call("sink", Vector2(-225, -110), 170.0, "流しを見る")
	put.call("stove", Vector2(170, -110), 170.0, "鍋を見る")
	put.call("table", Vector2(-60, 60), 230.0, "食卓を見る")
	it.append({"key": "kt_phone", "kind": "kt_phone", "pos": p + Vector2(330, -40), "tex": "kitchen_phone", "label": "電話の前に立つ", "size": 170.0})
	if bool(ws.d["leaf"]):
		_leaf(it)
	hub.life.rooms.enter({"title": String(cfg()["title"]), "size": sz, "floor": "ground_kitchen", "wall": "#e8dcc2", "kitchen": true,
		"props": [{"tex": "kitchen_socket", "pos": p + Vector2(420, -168), "size": 66.0}], "items": it})
	AudioManager.stop_ambient()
	hub.deep.apply_music()
	hub._apply_phone()
	_drip = 2.0


func _leaf(it: Array) -> void:
	it.append({"key": "kt_leaf", "kind": "kt_look", "id": "leaf", "pos": hub.LIFE.ROOMS.POS + Vector2(180, 130), "tex": "leaf_one", "label": "葉を見る", "size": 76.0})


func tick(delta: float) -> void:
	if not active():
		if lifted:
			lifted = false
		return
	_drip -= delta
	if _drip <= 0.0:
		_drip = 5.0
		AudioManager.play_sfx("drip", 0.0, -8.0)
	for o in hub.life.rooms.spec["items"]:
		if String(o["key"]) == "kt_phone":
			o["rot"] = sin(float(hub.life.rooms.time_in) * 34.0) * 0.02 if ringing() and fmod(float(hub.life.rooms.time_in), 4.0) < 1.6 else 0.0


func interact(o: Dictionary) -> bool:
	match String(o["kind"]):
		"kitchen_door":
			enter()
		"kt_look":
			hub.dialogue.open("", "", cfg()["looks"][String(o["id"])])
		"kt_phone":
			phone()
		_:
			return false
	return true


func phone() -> void:
	var pick := {"v": 1}
	var choose := func(i: int) -> void: pick["v"] = i
	if bool(ws.d["answered"]):
		hub.dialogue.open("", "", cfg()["quiet"], func() -> void:
			if int(pick["v"]) == 0:
				ws.d["answered"] = false
				ring(true)
				hub._apply_phone()
				main.hud.show_banner(String(cfg()["again"]), 4.0)
				hub.save("kitchen")
			else:
				main.hud.show_toast(String(cfg()["quiet_later"]), Color("#e7d2a8"), 3.0), choose)
		return
	hub.dialogue.open("", "", C.dict("story.json").get("kitchen", []), func() -> void:
		if int(pick["v"]) == 0:
			answer()
		else:
			later(), choose)


func later() -> void:
	ws.d["laters"] = int(ws.d["laters"]) + 1
	hub.save("kitchen")
	hub.dialogue.open("受付係", "receptionist", C.dict("story.json").get("later", []))


## 気づいた合図のある場所
func noticed() -> Array:
	var out := []
	for x in C.array("lost_items.json"):
		if bool(x.get("sign", false)) and (ws.d["lost_carry"].has(x["id"]) or ws.d["lost_done"].has(x["id"])):
			out.append(String(x["field"]))
	return out


func answer() -> void:
	lifted = true
	said = 0
	ring(false)
	AudioManager.play_sfx("receiver_up", 0.0, -4.0)
	var left := noticed()
	if hub.story.finished():
		hub.dialogue.open("", "", hub.story.script(["@- " + String(cfg()["lift"][0])] + hub.story.data()["answer"]["ask"], "tomo"), func() -> void: _say(left, [], 0))
	elif left.is_empty():
		hub.dialogue.open("", "", cfg()["lift"] + [String(C.dict("story.json")["answer_none"]), cfg()["breath"][0]], _end)
	else:
		_say(left, cfg()["lift"], 0)


## 言うことを選ぶ。4つずつ出し、ほかのことへ替えられる。言わずに待ってもいい
func _say(left: Array, before: Array, page: int) -> void:
	var lines: Dictionary = C.dict("story.json")["answer_lines"]
	var n := left.size()
	var from := (page * 4) % maxi(1, n) if n > 4 else 0
	var show := left.slice(from, from + 4)
	var opts := show.map(func(f: String) -> String: return String(lines[f]))
	if n > 4:
		opts.append(String(cfg()["other"]))
	opts.append(String(cfg()["wait"]))
	var pick := {"v": opts.size() - 1}
	hub.dialogue.open("", "", before + [{"choices": opts}], func() -> void:
		var i := int(pick["v"])
		if i < show.size():
			var f := String(show[i])
			var br: Array = cfg()["breath"]
			ws.d["said"][f] = true
			var after: Array = hub.story.script(["@me " + String(lines[f]), String(C.dict("story.json")["answer_replies"][f]), "@- " + String(br[said % br.size()])], "tomo")
			said += 1
			AudioManager.play_sfx("breath", 0.0, -14.0)
			var rest := left.filter(func(x: String) -> bool: return x != f)
			if rest.is_empty():
				hub.dialogue.open("", "", after, _end)
			else:
				_say(rest, after, 0)
		elif n > 4 and i == show.size():
			_say(left, [], page + 1)
		else:
			_end(), func(i: int) -> void: pick["v"] = i)


func _end() -> void:
	AudioManager.play_sfx("line_end", 0.0, -8.0)
	var talk: Array = hub.story.script(hub.story.data()["answer"]["end"], "tomo") if hub.story.finished() else ["「%s」" % C.dict("story.json")["answer_end"]]
	hub.dialogue.open("", "", talk + cfg()["end"], func() -> void:
		lifted = false
		ws.d["answered"] = true
		ws.d["marks9"]["answered"] = true
		ws.d["story"]["kitchen"] = true
		if not bool(ws.d["leaf"]):
			ws.d["leaf"] = true
			if active():
				_leaf(hub.life.rooms.spec["items"])
			main.hud.show_banner(String(cfg()["leaf"]), 4.5)
		main.player_state.set_meta("leaf", true)
		ring(false)
		hub.save("kitchen"))
