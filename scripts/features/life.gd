extends Node2D
## 段階7「戦わない日」。天気の移り変わり、釣り、採集、作った物の効き目、隠れた街、背を向けた人、途切れた放送など。
## 決まりは systems/collection.gd と systems/workbench.gd、画面は life_pages.gd。

const C := preload("res://scripts/systems/content.gd")
const COL := preload("res://scripts/systems/collection.gd")
const BENCH := preload("res://scripts/systems/workbench.gd")
const ROOMS := preload("res://scripts/features/rooms.gd")
const PET := preload("res://scripts/features/pet.gd")
const FISHING := preload("res://scripts/ui/fishing_ui.gd")
const PAGES := preload("res://scripts/features/life_pages.gd")
const LABEL := preload("res://scripts/features/residents.gd")

var hub: Node2D
var main: Node
var ws: RefCounted
var ps: RefCounted
var col: RefCounted
var bench: RefCounted
var rooms: Node2D
var pet: Node2D
var fishing: CanvasLayer
var pages: RefCounted
var clock: float = 0.0
var marks: Dictionary = {}              # 出来事 -> いつまで「直後」か
var light_off: bool = false
var back: Dictionary = {}               # 背を向けた人 { pos, fid, item, t, fade }
var radio: Dictionary = {}              # 聞こえている放送 { pos, id }
var storm_left: float = 0.0
var turned_left: float = 0.0
var iron_run: Dictionary = {}
var last_foe: String = ""
var _last_skill: float = 0.0
var _passing: Dictionary = {}
var _hold_t: float = -1.0
var _stand_t: float = 0.0
var _back_t: float = 0.0
var _radio_t: float = 0.0
var _radio_ping: float = 0.0
var _storm_t: float = 60.0
var _turn_t: float = 60.0
var _hill_t: float = 60.0
var _iron_t: float = 8.0
var _swap_t: float = 20.0
var _call_t: float = 10.0
var _sec: float = 0.0
var _tune_t: float = 0.0
var _tune_i: int = 0
var _hp_area: Control
var _gifts: Array[String] = []
var _gift_t: float = 0.0
var _bell: float = 0.0
var _wanted: Dictionary = {}            # 近くの、まだ持っていない物(半秒ごとに調べ直す)


func setup(p_hub: Node2D) -> void:
	hub = p_hub
	main = hub.main
	ws = hub.ws
	ps = main.player_state
	col = COL.new(ws)
	bench = BENCH.new(ws, ps, col)
	rooms = ROOMS.new()
	hub.add_child(rooms)
	hub.move_child(rooms, 0)
	rooms.setup(hub)
	pet = PET.new()
	hub.add_child(pet)
	hub.move_child(pet, hub.hazards.get_index())
	pet.setup(hub)
	fishing = FISHING.new()
	main.add_child(fishing)
	pages = PAGES.new(self)
	_back_t = COL.num("back/wait_sec", 25)
	_radio_t = COL.num("radio/first_sec", 45)
	main.layout.hidden_open = bool(ws.d["hidden_open"])
	_hp_area = main.hud._hp_bar.get_parent()
	main.hud.blocking_controls.append(_hp_area)


## 続きから始めた時、効き目を戻す
func begin() -> void:
	for id in ws.d["buffs"].keys():
		_apply_mods(id)
	if String(ws.d["swap"]) != "":
		apply_swap()
	ps.bonus_points = 1 if bool(ws.d["last_point"]) else 0
	main.player.visual.set_look(look())


# ---------------- 天気
static func weather_index(id: String) -> int:
	var i := 0
	for w in C.array("weathers.json"):
		if String(w["id"]) == id:
			return i
		i += 1
	return 0


func weather() -> int:
	if hub.deep != null and hub.deep.words.sold("word_10"):
		return 0   # 「天気」を売ると、いつも晴れ
	return weather_index(String(ws.d["drink"])) if String(ws.d["drink"]) != "" else int(ws.d["weather"])


func weather_name() -> String:
	return String(C.array("weathers.json")[weather()]["name"])


func _tick_weather(delta: float) -> void:
	ws.d["weather_t"] = float(ws.d["weather_t"]) + delta
	var every := COL.num("weather_seconds", 600) * (0.5 if String(ws.d["swap"]) == "swap_02" else 1.0)
	if float(ws.d["weather_t"]) >= every:
		ws.d["weather_t"] = 0.0
		hub.set_weather(int(ws.d["weather"]) + 1 + randi() % 4)
		if String(ws.d["drink"]) == "":
			var id := String(C.array("weathers.json")[int(ws.d["weather"])]["id"])
			main.hud.whisper(String(COL.cfg("weather_lines/" + id, "天気が変わりました")), Color("#cfe6f2"), 3.4)


# ---------------- 「直後」の印と、出る条件
func mark(k: String) -> void:
	marks[k] = clock + COL.num("special_sec/" + k, 60)
	hub.objects.rebuild()


func conditions() -> Dictionary:
	var out := {}
	for k in marks.keys():
		out[k] = float(marks[k]) > clock
	out["tide"] = bool(out.get("tide", false)) or hub.rules.tide_left > 0.0
	out["ignored"] = int(ws.d["ignored_calls"]) >= 3
	out["quiet"] = clock - _last_skill >= COL.num("special_sec/quiet", 60)
	out["all_fish"] = ws.d["fish"].size() >= 59
	return out


func on_skill(id: String) -> void:
	_last_skill = clock
	if id == "skill_02":
		hub.hazards.scrub(main.get_player_world_pos(), 190.0)
	elif id == "skill_01":
		hub.hazards.kick_bags(main.get_player_world_pos(), int(main.player.attack_power * 2.0))


func ignore_call(key: String) -> void:
	if not hub.objects.used(key):
		hub.objects.mark_used(key)
		ws.d["ignored_calls"] = int(ws.d["ignored_calls"]) + 1


# ---------------- 1コマごと
func tick(delta: float, blocked: bool) -> void:
	clock += delta
	var wp: Vector2 = main.get_player_world_pos()
	rooms.tick(delta)
	if hub.again == null or not hub.again.arena.running:
		pet.tick(delta)
	_tick_weather(delta)
	_tick_buffs(delta)
	_tick_light(delta, wp)
	_tick_field(delta, wp, blocked)
	_tick_back(delta, wp, blocked)
	_tick_radio(delta, wp, blocked)
	_tick_swap(delta, wp, blocked)
	_tick_tune(delta)
	_sec += delta
	if _sec >= 0.5:
		_sec = 0.0
		_half_second(wp)
	_gift_t -= delta
	if _gifts.size() > 0 and _gift_t <= 0.0:
		_gift_t = 4.6
		main.hud.whisper(_gifts.pop_front(), Color("#e7d2a8"), 4.2)
	queue_redraw()


func _half_second(wp: Vector2) -> void:
	# 鳴っている電話のそばを通り過ぎた数
	for o in hub.objects.items:
		if String(o["kind"]) == "phone" and not hub.objects.used(o["key"]):
			var d := wp.distance_to(o["pos"])
			if d < 300.0:
				_passing[o["key"]] = true
			elif d > 700.0 and _passing.has(o["key"]):
				_passing.erase(o["key"])
				ignore_call(String(o["key"]))
	_give_due()
	_wanted.clear()
	var near := {}
	for k in ["notice", "title", "gather", "fish"]:
		near[k] = col.nearly(k)
	if near.values().has(true):
		for o in hub.objects.items:
			if _is_wanted(o, near):
				_wanted[o["key"]] = true
	# 残りが少ない物は、近くで鈴が鳴る
	_bell -= 0.5
	if _bell <= 0.0 and not hub.in_town:
		_bell = 4.0
		for o in hub.objects.items:
			if wp.distance_to(o["pos"]) < 1100.0 and wanted(o):
				AudioManager.play_sfx("bell_call", 0.02, -16.0)
				break


## 残りが4分の1を切った集め物で、まだ持っていない物か
func wanted(o: Dictionary) -> bool:
	return _wanted.has(o.get("key", ""))


func _is_wanted(o: Dictionary, near: Dictionary) -> bool:
	match String(o["kind"]):
		"notice":
			return not ws.d["notice_spots"].has(o["key"]) and near["notice"]
		"whisper":
			return not hub.objects.used(o["key"]) and near["title"]
		"gather":
			return not ws.d["gather"].has(o["item"]["id"]) and near["gather"]
		"fish":
			return near["fish"] and COL.available("fish", String(o["field"]), hub.part_name(), weather_name(), conditions()).any(func(x: Dictionary) -> bool: return not ws.d["fish"].has(x["id"]))
	return false


func _give_due() -> void:
	for x in col.due():
		var g: Dictionary = x[0]
		var t := int(x[1])
		ws.d["milestones"]["%s_%d" % [g["id"], t]] = true
		var got := PackedStringArray()
		for r in COL.cfg("rewards", [])[t - 1]:
			match String(r):
				"head":
					var h: Dictionary = col.new_head()
					if h.is_empty():
						ps.dust += 30
						got.append("銀貨+30")
					else:
						got.append("頭「%s」" % h["name"])
				"title":
					var tt: Dictionary = col.new_title()
					if tt.is_empty():
						ps.dust += 30
						got.append("銀貨+30")
					else:
						got.append("肩書き「%s」" % tt["name"])
				"tickets":
					ws.d["tickets"] = int(ws.d["tickets"]) + 3
					got.append("縮尺の切符3枚")
		_gifts.append("%sが%s集まりました\n%s" % [g["name"], ["4分の1", "半分", "全部"][t - 1], "、".join(got)])


func say_later(t: String) -> void:
	_gifts.append(t)


# ---------------- 野に置く物(world_objects から呼ばれる)
func every(k: String) -> int:
	return maxi(1, int(COL.num("every_chunks/" + k, 6)))


func objects_in_chunk(cx: int, cy: int, fid: String, mid: Vector2) -> Array:
	var out := []
	if C.stage() < 7:
		return out
	var ob: Node2D = hub.objects
	var h: int = absi(main.layout.hash_coords(cx, cy, 7007))
	var id := "%d_%d" % [cx, cy]
	if fid in ["", "hole", "blank"]:
		return out
	var fdef: Dictionary = C.field_of(fid)
	if h % every("fish") == 0:
		out.append({"key": "fish_" + id, "kind": "fish", "pos": ob._spot(cx, cy, 711), "tex": "", "label": "%sで釣る" % spot_name(fid), "size": 110.0, "field": fid})
	if (h / 11) % every("gather") == 0:
		_add_gather(out, "gather_" + id, ob._spot(cx, cy, 712), fid, h)
	if fid == "parlor" and (h / 5) % every("house") == 0:
		out.append({"key": "house_" + id, "kind": "fish", "pos": ob._spot(cx, cy, 713), "tex": "walking_house", "label": "民家の二階の海で釣る", "size": 190.0, "field": "upstairs_sea"})
	if (h / 17) % every("question") == 0:
		out.append({"key": "q_" + id, "kind": "question", "pos": ob._spot(cx, cy, 714), "tex": "question_door", "label": "扉に話しかける", "size": 140.0})
	if (h / 23) % every("hidden_wall") == 0:
		out.append({"key": "wall_" + id, "kind": "hidden_wall", "pos": ob._spot(cx, cy, 715), "tex": "hidden_wall", "label": "壁をめくる", "size": 130.0})
	if fid == "ear" and (h / 29) % every("whisper") == 0:
		out.append({"key": "ear_" + id, "kind": "whisper", "pos": ob._spot(cx, cy, 716), "tex": "ear_sapling", "label": "耳をすます", "size": 110.0})
	if fid == "iron" and (h / 31) % every("pocket") == 0:
		out.append({"key": "pocket_" + id, "kind": "pocket", "pos": ob._spot(cx, cy, 717), "tex": "giant_pocket", "label": "ポケットの中で休む", "size": 180.0})
	if fid == "inside_out" and (h / 37) % every("front_door") == 0:
		out.append({"key": "home_" + id, "kind": "front_door", "pos": ob._spot(cx, cy, 718), "tex": "front_door", "label": "玄関に入る", "size": 150.0})
	if not fdef.is_empty():
		var lm: Dictionary = main.layout.get_landmark_for_chunk(cx, cy)
		if not lm.is_empty():
			var rare: Array = COL.available("gather", fid, hub.part_name(), weather_name(), conditions()).filter(func(x: Dictionary) -> bool: return String(x["rarity"]) != "普通")
			if rare.size() > 0:
				_put_gather(out, "rare_" + id, Vector2(lm["world_pos"]) + Vector2(-150, 120), rare[0])
	return out.filter(func(o: Dictionary) -> bool: return not hub.is_reserved_world(o["pos"], 60.0))


func _add_gather(out: Array, key: String, p: Vector2, fid: String, h: int) -> void:
	var list: Array = COL.available("gather", fid, hub.part_name(), weather_name(), conditions()).filter(func(x: Dictionary) -> bool: return String(x["rarity"]) == "普通")
	if list.size() > 0:
		_put_gather(out, key, p, list[(h / 7 + hub.part_serial()) % list.size()])


func _put_gather(out: Array, key: String, p: Vector2, x: Dictionary) -> void:
	if not hub.objects.used(key):
		out.append({"key": key, "kind": "gather", "pos": p, "tex": String(x["id"]), "label": "「%s」を採る" % (x["name"] if ws.d["gather"].has(x["id"]) else "見慣れない物"), "size": 78.0, "item": x})


static func spot_name(fid: String) -> String:
	for x in C.array("fish.json"):
		if String(x["field"]) == fid and String(x.get("spot", "")) != "":
			return String(x["spot"])
	return "二階の海"


## 穴の真ん中など、決まった所の物
func fixed_objects(wp: Vector2) -> Array:
	var out := []
	if main.layout.hidden_open and not bool(ws.d["last_point"]) and wp.distance_to(main.layout.hidden_center) < 5000.0:
		out.append({"key": "last_point", "kind": "last_point", "pos": main.layout.hidden_center, "tex": "last_point", "label": "拾い上げる", "size": 110.0})
	return out


# ---------------- 触れた時。扱ったら true
func interact(o: Dictionary) -> bool:
	var key := String(o.get("key", ""))
	match String(o["kind"]):
		"gather":
			gather(o)
		"fish":
			fish_at(o)
		"question":
			ask(key)
		"hidden_wall":
			if hub.objects.used(key):
				main.hud.show_toast("壁の裏は、片付け中です", Color("#d8ccb4"), 2.2)
			else:
				hub.objects.mark_used(key)
				enter_hidden_room(key)
		"room_chest":
			o["gone"] = true
			open_box(String(o.get("rarity", "普通")), o["pos"])
		"room_out":
			var to: Vector2 = hub.deep.home.door_pos() if hub.deep.home.active() else Vector2.INF
			rooms.leave()
			if to != Vector2.INF:
				hub.warp(to)
		"room_look":
			hub.dialogue.open(String(o.get("name", "")), String(o.get("face", "")), o["lines"])
		"whisper":
			whisper(key)
		"pocket":
			main.player.current_hp = main.player.max_hp
			main.player.hp_changed.emit(main.player.current_hp, main.player.max_hp)
			main.hud.whisper("ポケットの中で、温まりました", Color("#ffe7a8"), 2.4)
		"front_door":
			_other_home(o)
		"last_point":
			ws.d["last_point"] = true
			ps.bonus_points = 1
			ps.state_changed.emit()
			AudioManager.play_sfx("level_up", 0.0)
			main.hud.show_banner("最後の一点を拾いました(技の樹 +1点)", 5.0)
			hub.objects.rebuild()
			hub.save("last_point")
		"swap_chest":
			hub.objects.remove_temporary(key)
			hub.open_chest(o["pos"])
		_:
			return false
	return true


func gather(o: Dictionary) -> void:
	var x: Dictionary = col.pick_gather(o["item"], hub.part_name(), weather_name(), conditions())
	var a: Array = COL.cfg("gather/count", [1, 2])
	var n := randi_range(int(a[0]), int(a[1])) if String(x["rarity"]) == "普通" else 1
	var fresh: bool = col.add_gather(x, n, hub.field_id)
	hub.objects.mark_used(String(o["key"]))
	hub.objects.rebuild()
	AudioManager.play_sfx("pickup", 0.03)
	hub.quests.on_event("gather", String(x["field"]), n)
	hub.days.on_gather(String(x["field"]))
	if fresh:
		main.hud.show_banner("採集物の図鑑に「%s」\n%s" % [x["name"], x["description"]], 4.6)
		_check_recipes()
	else:
		main.hud.show_toast("%s +%d(持っている数 %d)" % [x["name"], n, col.have(String(x["id"]))], Color("#d3efb8"), 2.2)


func _check_recipes() -> void:
	for r in BENCH.recipes():
		var k := "r_" + String(r["id"])
		if not ws.d["told"].has(k) and bench.known(r)[0]:
			ws.d["told"][k] = true
			say_later("作り方を覚えました「%s」\n%s" % [r["name"], r["effect"]])


func fish_at(o: Dictionary) -> void:
	var c := conditions()
	var x: Dictionary = col.pick_fish(String(o["field"]), hub.part_name(), weather_name(), c, String(ws.d["bait"]))
	if x.is_empty():
		main.hud.show_toast("今は、何もいないようです", Color("#d8ccb4"), 2.2)
		return
	fishing.open(x, String(o["label"]).trim_suffix("で釣る"), func(ok: bool) -> void:
		main.hud.reset_inputs()
		if ok:
			caught(x))


func caught(x: Dictionary) -> void:
	var cm: float = col.size_cm(x)
	var r: Dictionary = col.record_fish(x, cm, hub.field_id)
	var d := int(COL.num("fish/dust/" + String(x["rarity"]), 1))
	ps.dust += d
	ps.state_changed.emit()
	ws.d["bait"] = ""
	if String(x["id"]) == "fish_receiver_04":
		ws.d["ignored_calls"] = 0
	hub.quests.on_event("fish", String(x["id"]))
	hub.days.on_fish(bool(r["new"]))
	if r["new"]:
		main.hud.show_banner("魚の図鑑に「%s」 %.1fcm\n%s" % [x["name"], cm, x["description"]], 5.0)
	else:
		main.hud.show_banner("「%s」 %.1fcm%s  銀貨+%d" % [x["name"], cm, "(いちばん大きい)" if r["best"] else "", d], 3.4)
	hub.save("fish")


# ---------------- 質問する扉と、部屋
func ask(key: String) -> void:
	if hub.objects.used(key):
		main.hud.show_toast("扉は、考えごとをしています。時間帯が変わると、また話せます", Color("#d8ccb4"), 2.8)
		return
	var list: Array = C.dict("door_questions.json").get("questions", [])
	var left := list.filter(func(q: Dictionary) -> bool: return not ws.d["questions"].has(q["id"]))
	if left.is_empty():
		left = list
	var q: Dictionary = left[randi() % left.size()]
	var pick := {"v": 0}
	hub.dialogue.open("扉", "question_door", [String(q["question"]), {"choices": q["answers"]}], func() -> void:
		var ok := int(pick["v"]) == int(q["right_index"])
		hub.objects.mark_used(key)
		if ok:
			ws.d["questions"][q["id"]] = true
		enter_question_room(ok), func(i: int) -> void: pick["v"] = i)


func enter_question_room(ok: bool) -> void:
	var p := ROOMS.POS
	if ok:
		rooms.enter({"title": "宝箱の部屋", "size": Vector2(1000, 600), "floor": "ground_parlor_day", "wall": "#8a5a4a",
			"props": [{"tex": "indoor_lamp", "pos": p + Vector2(-330, -120), "size": 150.0}, {"tex": "indoor_lamp", "pos": p + Vector2(330, -120), "size": 150.0}, {"tex": "sofa", "pos": p + Vector2(-300, 120), "size": 150.0}],
			"items": [{"key": "c1", "kind": "room_chest", "pos": p + Vector2(0, -70), "tex": "treasure_chest", "label": "宝箱を開ける", "size": 150.0, "rarity": "希少"}, {"key": "c2", "kind": "room_chest", "pos": p + Vector2(190, 40), "tex": "treasure_chest", "label": "宝箱を開ける", "size": 100.0, "rarity": "普通"}]})
	else:
		var nm: Array = COL.cfg("odd_rooms", ["部屋"])
		rooms.enter({"title": String(nm[randi() % nm.size()]), "size": Vector2(860, 560), "floor": "ground_ceiling_1", "wall": "#6f7f6a", "tint": Color(0.92, 0.95, 1.0),
			"props": [{"tex": "sofa", "pos": p + Vector2(-240, -120), "size": 150.0, "flip": true}, {"tex": "clock", "pos": p + Vector2(250, 10), "size": 160.0, "rot": 0.5}, {"tex": "falling_chair", "pos": p + Vector2(120, -110), "size": 90.0, "flip": true}, {"tex": "indoor_lamp", "pos": p + Vector2(-120, 130), "size": 150.0, "rot": 1.4}],
			"items": [{"key": "c1", "kind": "room_chest", "pos": p + Vector2(0, -30), "tex": "treasure_chest", "label": "小さな宝箱を開ける", "size": 72.0, "rarity": "普通"}]})


func enter_hidden_room(key: String) -> void:
	var names: Array = COL.cfg("hidden_rooms", ["部屋"])
	var left := names.filter(func(n: String) -> bool: return not ws.d["rooms_seen"].has(n))
	var nm := String((left if left.size() > 0 else names)[absi(hash(key + str(hub.part_serial()))) % (left.size() if left.size() > 0 else names.size())])
	ws.d["rooms_seen"][nm] = true
	var i := names.find(nm)
	var p := ROOMS.POS
	var deco: Array = [["bedside", "blanket_hill"], ["drawer_wall", "drawer_wall"], ["sofa", "clock"], ["train_seat", "falling_chair"], ["lost_item", "drop_bag"], ["indoor_lamp", "ceiling_lamp"], ["clothes_rack", "ironing_board"], ["ticket_gate", "station_sign"], ["sofa", "upside_table"], ["alarm_clock", "laundry"]][i % 10]
	var props := []
	for k in range(6):
		props.append({"tex": deco[k % 2], "pos": p + Vector2(-330 + 220 * (k % 4), -130 if k < 4 else 130), "size": 140.0, "flip": i in [2, 7] and k % 2 == 0})
	rooms.enter({"title": nm, "size": Vector2(980, 600), "floor": ["ground_parlor_day", "ground_inside_1", "ground_valley_1", "ground_desert_1", "ground_mail_1"][i % 5], "wall": ["#7a8fa0", "#8a5a4a", "#6f7f6a", "#7d6a8f", "#9a7a4a"][i % 5], "props": props,
		"items": [{"key": "c1", "kind": "room_chest", "pos": p + Vector2(0, 10), "tex": "treasure_chest", "label": "宝箱を開ける", "size": 120.0, "rarity": "上質"}]})
	main.hud.show_banner("%s(隠し部屋 %d/%d)" % [nm, ws.d["rooms_seen"].size(), names.size()], 4.0)


func open_box(rarity: String, p: Vector2) -> void:
	AudioManager.play_sfx("door_open", 0.0)
	hub.drop_gear(rarity, hub.to_global(p + Vector2(0, 50)))
	ps.dust += 5
	ps.state_changed.emit()
	maybe_head("chest")


## 宝箱、出来事、主から、まだ持っていない頭が出る。続けて出ないほど、出やすくなる
func maybe_head(src: String) -> void:
	var miss := int(ws.d["pity"].get("head", 0))
	var pct := 100.0
	if src == "chest":
		pct = COL.num("head/chest_pct", 10) + COL.num("head/chest_pity_pct", 5) * float(miss)
	elif src == "event":
		pct = COL.num("head/event_pct", 60)
	if randf() * 100.0 >= pct:
		ws.d["pity"]["head"] = miss + 1
		return
	ws.d["pity"]["head"] = 0
	var h: Dictionary = col.new_head()
	if not h.is_empty():
		say_later("頭「%s」を手に入れました\n街の鏡か「ワープ」の「着せ替え」で替えられます" % h["name"])


func whisper(key: String) -> void:
	if hub.objects.used(key):
		main.hud.show_toast("この耳は、もう話し終えました。時間帯が変わると、また話します", Color("#d8ccb4"), 2.8)
		return
	hub.objects.mark_used(key)
	var t: Dictionary = col.new_title()
	if t.is_empty():
		hub.dialogue.open("大きな耳", "ear_sapling", ["(肩書きは、もう全部お渡ししました)"])
		return
	hub.dialogue.open("大きな耳", "ear_sapling", ["(耳のほうから、耳打ちしてくる)", "本日より、「%s」でお願いします。" % t["name"]], func() -> void:
		main.hud.whisper("肩書き %d/%d" % [ws.d["titles"].size(), C.array("titles.json").size()], Color("#e7d2a8"), 2.4)
		if String(ws.d["title"]) == "":
			ws.d["title"] = String(t["id"])
		hub.save("title"))


func title_name() -> String:
	if String(ws.d["title"]).begins_with("title_group"):
		return String(hub.days.REP.info(String(ws.d["title"]).trim_prefix("title_"))["title"])
	if String(ws.d["title"]) == "title_sights":
		return "名所の係"
	return "柱の先" if String(ws.d["title"]) == "title_pillar" else String(C.by_id("titles.json", String(ws.d["title"])).get("name", ""))


func _other_home(from: Dictionary) -> void:
	var p: Vector2 = from["pos"]
	var cc := Vector2i(int(floorf(p.x / 1024.0)), int(floorf(p.y / 1024.0)))
	var list := []
	for y in range(-6, 7):
		for x in range(-6, 7):
			var mid := Vector2(float(cc.x + x) + 0.5, float(cc.y + y) + 0.5) * 1024.0
			if hub.objects.field_at(mid) != "inside_out":
				continue
			for o in objects_in_chunk(cc.x + x, cc.y + y, "inside_out", mid):
				if String(o["kind"]) == "front_door" and String(o["key"]) != String(from["key"]) and main.layout.in_hidden(o["pos"]):
					list.append(o)
	if list.is_empty():
		main.hud.show_toast("ご不在のようです", Color("#d8ccb4"), 2.0)
		return
	hub.warp(Vector2(list[randi() % list.size()]["pos"]) + Vector2(0, 60))
	main.hud.show_toast("別の家の玄関から、外へ出ました", Color("#e7d2a8"), 2.4)


# ---------------- 頭の明かりと、地図の穴
func _input(ev: InputEvent) -> void:
	if get_tree().paused or _hp_area == null:
		return
	var pressed := 0
	if ev is InputEventScreenTouch or (ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.device != InputEvent.DEVICE_ID_EMULATION):
		pressed = 1 if ev.pressed else -1
	if pressed == 1 and _hp_area.get_global_rect().grow(8.0).has_point(ev.position):
		_hold_t = 0.0
	elif pressed == -1:
		_hold_t = -1.0


func toggle_light() -> void:
	light_off = not light_off
	hub.apply_light()
	AudioManager.play_sfx("ui_tap", 0.0)


func _tick_light(delta: float, wp: Vector2) -> void:
	if _hold_t >= 0.0:
		_hold_t += delta
		if _hold_t >= COL.num("hidden/hold_sec", 0.8):
			_hold_t = -1.0
			toggle_light()
	if main.layout.hidden_open or C.stage() < 7:
		return
	var ok: bool = light_off and main.layout.in_hidden(wp) and hub.part_name() == "夜" and main.player.velocity.length() < 8.0 and _walked_all()
	_stand_t = _stand_t + delta if ok else 0.0
	if _stand_t >= COL.num("hidden/stand_sec", 5):
		open_hidden()


func _walked_all() -> bool:
	for i in range(1, 11):
		if not ws.d["spheres"].has("s%d" % i):
			return false
	return true


func open_hidden() -> void:
	ws.d["hidden_open"] = true
	main.layout.hidden_open = true
	var c: Vector2 = main.layout.hidden_center
	var r: float = main.layout.hidden_radius + 1500.0
	main.chunk_manager.rebuild_where(func(q: Vector2i) -> bool: return (Vector2(q) + Vector2(0.5, 0.5)).distance_to(c / 1024.0) * 1024.0 < r)
	for k in ws.d["cells"].keys():
		if String(ws.d["cells"][k]) == "hole":
			ws.d["cells"][k] = "inside_out"
	ws.d["doors"]["door_s0"] = {"name": "裏返しの街の外れ", "pos": [c.x, c.y - main.layout.hidden_radius * 0.8]}
	AudioManager.play_sfx("landmark_found", 0.0)
	main._update_field_and_compass(true)
	hub.objects.rebuild()
	hub.save("hidden")


# ---------------- 場所ごとの出来事
func _every(path: String) -> float:
	var a: Array = COL.cfg(path, [120, 160])
	return randf_range(float(a[0]), float(a[1]))


func _tick_field(delta: float, wp: Vector2, blocked: bool) -> void:
	var fid: String = hub.field_id
	var sm: Dictionary = main.player.speed_mults
	if hub.hazards.on_slide:
		sm["slide"] = COL.num("iron/slide_speed", 1.55)
	else:
		sm.erase("slide")
	if fid == "iron" and not blocked:
		hub.rules._tell("iron", "アイロンが通った跡は、速く滑れる道になります")
		_storm_t -= delta
		if _storm_t <= 0.0 and storm_left <= 0.0:
			_storm_t = _every("iron/storm_every_sec")
			storm_left = COL.num("iron/storm_sec", 12)
			main.hud.whisper("袖口の吹雪です。巨大なポケットの中は、風が来ません", Color("#e7d2a8"), 4.0)
		_iron_t -= delta
		if iron_run.is_empty() and _iron_t <= 0.0:
			_iron_t = randf_range(14.0, 22.0)
			var side := -1.0 if randf() < 0.5 else 1.0
			iron_run = {"p": wp + Vector2(side * 760.0, randf_range(-150, 150)), "v": Vector2(-side * 330.0, randf_range(-40, 40)), "life": 4.8, "t": 0.0}
	if not iron_run.is_empty():
		iron_run["life"] = float(iron_run["life"]) - delta
		iron_run["t"] = float(iron_run["t"]) - delta
		var was: Vector2 = iron_run["p"]
		iron_run["p"] = was + Vector2(iron_run["v"]) * delta
		if float(iron_run["t"]) <= 0.0:
			iron_run["t"] = 0.4
			hub.hazards.add_slide(was - Vector2(iron_run["v"]) * 0.1, Vector2(iron_run["p"]) + Vector2(iron_run["v"]) * 0.42, 14.0)
		if float(iron_run["life"]) <= 0.0:
			iron_run = {}
	if storm_left > 0.0:
		storm_left -= delta
		var safe := fid != "iron" or blocked
		for o in hub.objects.items:
			safe = safe or (String(o["kind"]) == "pocket" and wp.distance_to(o["pos"]) < COL.num("iron/pocket_px", 170))
		if safe or storm_left <= 0.0:
			sm.erase("storm")
		else:
			sm["storm"] = COL.num("iron/storm_speed", 0.72)
	elif sm.has("storm"):
		sm.erase("storm")
	if fid == "inside_out" and not blocked:
		hub.rules._tell("inside_out", "玄関を入ると、別の家の玄関から外へ出ます")
		_turn_t -= delta
		if _turn_t <= 0.0:
			_turn_t = _every("inside/turn_every_sec")
			turned_left = COL.num("inside/turn_sec", 10)
			main.hud.whisper("街が、表に返りました", Color("#e7d2a8"), 3.0)
	if turned_left > 0.0:
		turned_left -= delta
		for e in main.spawner.get_active_enemies():
			e.hold_attack = maxf(e.hold_attack, 0.3)
		main.chunk_manager.modulate = main.chunk_manager.modulate.lerp(Color(0.86, 0.92, 1.0) if turned_left > 0.4 else Color.WHITE, minf(1.0, delta * 5.0))
		if turned_left <= 0.0:
			main.chunk_manager.modulate = Color.WHITE
			main.hud.whisper("元どおり、裏返りました", Color("#d8ccb4"), 2.4)
	if fid == "sleep" and not blocked:
		_hill_t -= delta
		if _hill_t <= 0.0:
			_hill_t = _every("sleep/turn_every_sec")
			mark("hill")
			hub.objects.add_chest(wp + Vector2.from_angle(randf() * TAU) * 420.0, 90.0)
			main.hud.whisper("丘が寝返りを打ちました。隠れていた所が見えています", Color("#e7d2a8"), 4.0)


# ---------------- 背を向けた人
func sign_item(fid: String) -> Dictionary:
	for x in C.array("lost_items.json"):
		if bool(x.get("sign", false)) and String(x["field"]) == fid and int(x["stage"]) <= C.stage():
			var id := String(x["id"])
			return {} if ws.d["lost_carry"].has(id) or ws.d["lost_done"].has(id) else x
	return {}


func signs_found() -> int:
	var n := 0
	for x in C.array("lost_items.json"):
		if bool(x.get("sign", false)) and (ws.d["lost_carry"].has(x["id"]) or ws.d["lost_done"].has(x["id"])):
			n += 1
	return n


func _tick_back(delta: float, wp: Vector2, blocked: bool) -> void:
	if back.is_empty():
		if blocked or C.stage() < 7 or rooms.active():
			return
		_back_t -= delta
		if _back_t > 0.0:
			return
		_back_t = 6.0
		var fid: String = hub.objects.field_at(wp)
		var it := sign_item(fid)
		if it.is_empty() or int(ws.d["back_wait"].get(fid, 0)) > hub.part_serial():
			return
		var a: Array = COL.cfg("back/dist_px", [620, 900])
		for i in range(12):
			var p := wp + Vector2.from_angle(randf() * TAU) * randf_range(float(a[0]), float(a[1]))
			if hub.objects.field_at(p) == fid and not hub.is_reserved_world(p, 200.0) and hub.objects.nearest(p).is_empty():
				back = {"pos": p, "fid": fid, "item": it, "t": 0.0, "fade": 0.0, "gone": false}
				return
		return
	var p2: Vector2 = back["pos"]
	var d := wp.distance_to(p2)
	if bool(back["gone"]):
		back["fade"] = float(back["fade"]) - delta * 0.8
		if float(back["fade"]) <= 0.0:
			var x: Dictionary = back["item"]
			hub.objects.add_temporary({"key": "sign_" + String(x["id"]), "kind": "lost", "pos": p2, "tex": "lost_item", "label": "拾う", "size": 84.0, "item": x}, 900.0)
			ws.d["back_wait"][back["fid"]] = hub.part_serial() + 1
			back = {}
			_back_t = COL.num("back/wait_sec", 25)
		return
	back["fade"] = minf(1.0, float(back["fade"]) + delta * 0.5)
	back["t"] = float(back["t"]) + delta if d <= COL.num("back/near_px", 130) else 0.0
	if float(back["t"]) >= COL.num("back/stand_sec", 3):
		back["gone"] = true
	elif d > 2400.0:
		# 通り過ぎても、また別の日に立っている
		ws.d["back_wait"][back["fid"]] = hub.part_serial() + int(COL.num("back/again_parts", 2))
		back = {}
		_back_t = COL.num("back/wait_sec", 25)


# ---------------- 途切れた放送
func radio_left() -> Array:
	return C.array("radio_stories.json").filter(func(x: Dictionary) -> bool: return int(ws.d["radio"].get(x["id"], 0)) < x["parts"].size())


func _tick_radio(delta: float, wp: Vector2, blocked: bool) -> void:
	if radio.is_empty():
		if blocked or C.stage() < 7 or rooms.active():
			return
		_radio_t -= delta
		if _radio_t > 0.0:
			return
		var left := radio_left()
		if left.is_empty():
			_radio_t = 1e9
			return
		# 始めた放送の続きを優先する
		left.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(ws.d["radio"].get(a["id"], 0)) > int(ws.d["radio"].get(b["id"], 0)))
		var a: Array = COL.cfg("radio/dist_px", [1500, 2700])
		var p := wp + Vector2.from_angle(randf() * TAU) * randf_range(float(a[0]), float(a[1]))
		if hub.is_reserved_world(p, 200.0):
			return
		radio = {"id": String(left[0]["id"]), "pos": p}
		main.hud.whisper("どこかで、放送が聞こえます。輪の向いているほうです", Color("#cfe6f2"), 3.4)
		return
	var d := wp.distance_to(radio["pos"])
	if d > COL.num("radio/lost_px", 5200):
		radio = {}
		_radio_t = COL.num("radio/every_sec", 70)
		return
	_radio_ping -= delta
	if _radio_ping <= 0.0 and not blocked:
		_radio_ping = 3.2
		AudioManager.play_sfx("broadcast", 0.0, lerpf(-8.0, -26.0, clampf(d / 2700.0, 0.0, 1.0)))
	# 戦っている間は、会話の画面で止めない。敵がいなくなってから聞ける
	if d < 110.0 and not _foes_near() and not hub.dialogue.is_open() and not hub.panel.visible:
		hear_radio()


func _foes_near() -> bool:
	var at: Vector2 = main.player.global_position
	return main.get_active_enemies().any(func(e: Node2D) -> bool: return e.global_position.distance_to(at) < 620.0)


func hear_radio() -> void:
	var id := String(radio["id"])
	radio = {}
	_radio_t = COL.num("radio/every_sec", 70)
	var x := C.by_id("radio_stories.json", id)
	var i := int(ws.d["radio"].get(id, 0))
	ws.d["radio"][id] = i + 1
	var whole: bool = i + 1 >= x["parts"].size()
	hub.dialogue.open("途切れた放送「%s」 %d/%d" % [x["name"], i + 1, x["parts"].size()], "radio_piece", ["……" + String(x["parts"][i]) + "……"], func() -> void:
		if whole:
			main.hud.show_banner("放送「%s」がつながりました\n「集めた物」から、街で流す曲に選べます" % x["name"], 5.0)
		hub.save("radio"))


## 街で、選んだ放送の曲が静かに流れる
func _tick_tune(delta: float) -> void:
	if String(ws.d["tune"]) == "" or not hub.in_town or hub.playing_record() or hub.is_performing():
		return
	_tune_t -= delta
	if _tune_t > 0.0:
		return
	_tune_t = 0.42
	var i := maxi(0, int(String(ws.d["tune"]).trim_prefix("radio_")) - 1)
	var ns: Array = COL.cfg("tunes", [[0]])[i % 10]
	var n := int(ns[_tune_i % ns.size()])
	_tune_i += 1
	if _tune_i % (ns.size() * 2) == 0:
		_tune_t = 2.4
	if n >= 0:
		hub.emote.play_note(n, i % 4, false)


# ---------------- 役目の交換
func set_swap(id: String) -> void:
	ws.d["swap"] = id
	apply_swap()
	hub.save("swap")


func apply_swap() -> void:
	var on := String(ws.d["swap"]) == "swap_03"
	hub.set_mod("swap", {"pickup_range_pct": 400} if on else {})
	if on:
		main.player.speed_mults["swap"] = 0.85
	else:
		main.player.speed_mults.erase("swap")


func _tick_swap(delta: float, wp: Vector2, blocked: bool) -> void:
	if String(ws.d["swap"]) != "swap_01":
		return
	for e in main.spawner.get_active_enemies():
		if not e.trk.has("sw"):
			e.trk["sw"] = true
			if randf() * 100.0 < COL.num("swap_chest/lock_pct", 25) and String(e.enemy_data.get("class", "")) in ["main", "normal"]:
				e.trk["locked"] = true
	for o in hub.objects.temporary:
		if String(o["kind"]) == "swap_chest":
			var away: Vector2 = Vector2(o["pos"]) - wp
			if away.length() < 520.0:
				o["pos"] = Vector2(o["pos"]) + away.normalized().rotated(sin(clock * 1.7) * 0.7) * COL.num("swap_chest/speed", 150) * delta
	if blocked:
		return
	_swap_t -= delta
	if _swap_t <= 0.0:
		_swap_t = _every("swap_chest/every_sec")
		hub.objects.add_temporary({"key": "runner_%d" % randi(), "kind": "swap_chest", "pos": wp + Vector2.from_angle(randf() * TAU) * 430.0, "tex": "treasure_chest", "label": "宝箱をつかまえる", "size": 96.0}, COL.num("swap_chest/life", 22))
		main.hud.whisper("宝箱が、走っています", Color("#ffe7a8"), 2.4)


func on_unlocked(e: Node2D) -> void:
	var n := int(COL.num("swap_chest/lock_dust", 3))
	ps.dust += n
	ps.state_changed.emit()
	AudioManager.play_sfx("door_open", 0.05)
	main.hud.show_toast("鍵が開きました。銀貨+%d" % n, Color("#ffe7a8"), 1.8)


# ---------------- 効き目
func _apply_mods(id: String) -> void:
	hub.set_mod("item_" + id, COL.cfg("effects/%s/mods" % id, {}))


func flag(f: String) -> bool:
	for id in ws.d["buffs"].keys():
		if String(COL.cfg("effects/%s/flag" % id, "")) == f:
			return true
	return false


func _tick_buffs(delta: float) -> void:
	for id in ws.d["buffs"].keys():
		ws.d["buffs"][id] = float(ws.d["buffs"][id]) - delta
		if float(ws.d["buffs"][id]) <= 0.0:
			end_buff(id)
	main.player.steady = flag("steady")
	if flag("call") and not hub.in_town and not hub.is_busy() and not rooms.active():
		_call_t -= delta
		if _call_t <= 0.0:
			_call_t = 22.0
			hub.summon_groups(1)


func end_buff(id: String) -> void:
	ws.d["buffs"].erase(id)
	hub.set_mod("item_" + id, {})
	main.hud.whisper("「%s」の効き目が切れました" % BENCH.by_id(id).get("name", ""), Color("#d8ccb4"), 2.4)


## 使う。使えなければ理由を返す。使えたら空の文字を返し、1個減る
func use_item(id: String) -> String:
	if bench.count(id) <= 0:
		return "持っていません"
	var ef: Dictionary = COL.cfg("effects/" + id, {})
	var pl: CharacterBody2D = main.player
	if pl.is_dead:
		return "今は使えません"
	if ef.has("sec"):
		ws.d["buffs"][id] = float(ef["sec"])
		if ef.has("mods"):
			_apply_mods(id)
	match String(ef.get("do", "")):
		"heal":
			if pl.current_hp >= pl.max_hp and pl._slow_timer <= 0.0:
				return "体力は、減っていません"
			pl.apply_external_heal(int(float(pl.max_hp) * float(ef["pct"]) / 100.0))
			if bool(ef.get("clear_slow", false)):
				pl._slow_timer = 0.0
		"guard_drop":
			ws.d["told"]["guard_drop"] = true
		"bait":
			if String(ws.d["bait"]) != "":
				return "もう、餌を付けてあります"
			ws.d["bait"] = String(ef["bait"])
		"to_door":
			if hub.court.running:
				return "今は使えません"
			var best := Vector2(0, 60)
			var wp: Vector2 = main.get_player_world_pos()
			var bd := wp.length()
			for k in ws.d["doors"].keys():
				var a: Array = ws.d["doors"][k]["pos"]
				var p := Vector2(float(a[0]), float(a[1]))
				if p.distance_to(wp) < bd:
					bd = p.distance_to(wp)
					best = p + Vector2(0, 60)
			hub.panel.close()
			hub.warp(best)
		"again":
			if last_foe == "" or hub.in_town or hub.is_busy() or rooms.active():
				return "街の外で、敵を倒した後に使えます"
			var e: Dictionary = GameData.enemies_by_id[last_foe]
			main.spawner.queue_group(e, int(e.get("group", [3])[0]), Callable(), 460.0)
		"marks":
			if find_marks(2) == 0:
				return "近くに、知らない目印はありません"
		"stun":
			for e2 in main.spawner.get_active_enemies():
				if String(e2.enemy_data.get("class", "")) != "boss" and e2.global_position.distance_to(pl.global_position) < 700.0:
					e2.apply_stun(5.0)
		"half":
			if bool(ws.d["half"]):
				return "もう、割引になっています"
			ws.d["half"] = true
		"to_fight":
			if hub.court.running:
				return "今は使えません"
			hub.panel.close()
			hub.warp(ws.vec("fight_pos"))
		"part_back":
			hub.advance_part(-1)
		"crit5":
			pl.sure_crits += 5
		"cushion":
			hub.panel.close()
			hub.do_gesture("sit")
			hub.cushion = true
		"mat":
			hub.hazards.add_patch(main.get_player_world_pos(), 150.0, 30.0, "mat", false, false)
		"to_any":
			return "行き先を選んでください"
	ws.d["tools"][id] = bench.count(id) - 1
	if int(ws.d["tools"][id]) <= 0:
		ws.d["tools"].erase(id)
	AudioManager.play_sfx("drink", 0.03)
	ps.state_changed.emit()
	return ""


## まだ訪れていない目印を、近い順に地図へ載せる
func find_marks(n: int) -> int:
	var wp: Vector2 = main.get_player_world_pos()
	var cc := Vector2i(int(floorf(wp.x / 1024.0)), int(floorf(wp.y / 1024.0)))
	var list := []
	for y in range(-26, 27):
		for x in range(-26, 27):
			var lm: Dictionary = main.layout.get_landmark_for_chunk(cc.x + x, cc.y + y)
			if not lm.is_empty() and not main.chunk_manager.visited_landmarks.has(lm["key"]) and not ws.d["marks"].has(lm["key"]):
				list.append(lm)
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return wp.distance_to(a["world_pos"]) < wp.distance_to(b["world_pos"]))
	for lm in list.slice(0, n):
		ws.d["marks"][lm["key"]] = {"name": String(lm["name"]), "pos": [lm["world_pos"].x, lm["world_pos"].y]}
	return mini(n, list.size())


## 落ちてくる攻撃を防ぐか(さかさ団子は1回だけ)
func guard_drop() -> bool:
	if flag("no_drop"):
		return true
	if ws.d["told"].has("guard_drop"):
		ws.d["told"].erase("guard_drop")
		main.hud.show_toast("さかさ団子が、代わりに落ちました", Color("#c7f5d9"), 2.0)
		return true
	return false


func hurt_mult() -> float:
	var pl: Node2D = main.player
	if flag("front_guard") and pl.last_foe_pos != Vector2.INF and (pl.last_foe_pos - pl.global_position).normalized().dot(pl.facing) > 0.2:
		return 0.8
	return 1.0


func try_revive() -> bool:
	if not flag("revive"):
		return false
	for id in ws.d["buffs"].keys():
		if String(COL.cfg("effects/%s/flag" % id, "")) == "revive":
			end_buff(id)
	main.hud.show_banner("枕の冷たい側で、起き上がりました", 3.0)
	return true


# ---------------- 倒した時
func on_enemy_defeated(enemy: Node2D, eid: String) -> void:
	last_foe = eid
	ws.set_vec("fight_pos", main.get_player_world_pos())
	var f: Dictionary = ws.d["foes"].get(eid, {"t": 0.0, "hit": 0, "lost": 0})
	var sec := float(Engine.get_physics_frames() - int(enemy.trk.get("from_f", Engine.get_physics_frames()))) / 60.0
	if float(f["t"]) <= 0.0 or sec < float(f["t"]):
		f["t"] = maxf(0.1, snappedf(sec, 0.1))
	f["hit"] = maxi(int(f["hit"]), int(enemy.trk.get("big", 0)))
	ws.d["foes"][eid] = f
	if int(ws.d["kills"].get(eid, 0)) == 20:
		_check_recipes()
	if eid == "special_01":
		maybe_head("boss")


func on_player_died() -> void:
	ws.set_vec("fight_pos", rooms.back_pos if rooms.active() else main.get_player_world_pos())
	if rooms.active():
		rooms.drop()
	var f := String(main.player.last_foe)
	if GameData.enemies_by_id.has(f):
		var r: Dictionary = ws.d["foes"].get(f, {"t": 0.0, "hit": 0, "lost": 0})
		r["lost"] = int(r["lost"]) + 1
		ws.d["foes"][f] = r


# ---------------- 見た目
func look() -> Dictionary:
	var l: Dictionary = ws.d["appearance"].duplicate()
	if String(ws.d["head"]) != "":
		l["頭"] = String(ws.d["head"])
	if not ws.d["outfit"].is_empty():
		l["装い"] = ws.d["outfit"].duplicate()
	return l


func set_head(id: String) -> void:
	ws.d["head"] = "" if id == "head_01" else id
	main.player.visual.set_look(look())
	hub.save("head")


func set_outfit(slot: String, item: Dictionary) -> void:
	if item.is_empty():
		ws.d["outfit"].erase(slot)
	else:
		ws.d["outfit"][slot] = item
	main.player.visual.set_look(look())
	hub.save("outfit")


# ---------------- 写真。写るのは、普通の道具と人間だけ
func take_photo() -> void:
	var wp: Vector2 = main.get_player_world_pos()
	var things := []
	for e in main.spawner.get_active_enemies():
		if things.size() < 6 and e.global_position.distance_to(main.player.global_position) < 560.0:
			things.append([e.enemy_id, clampf((e.global_position.x - main.player.global_position.x) / 560.0, -1, 1)])
	var ph := {"field": hub.field_id, "town": hub.town_id, "part": hub.part_name(), "weather": weather_name(), "who": ws.d["party"].duplicate(), "pet": String(ws.d["pet"]), "things": things, "x": int(wp.x), "y": int(wp.y), "back": not back.is_empty() and wp.distance_to(back["pos"]) < 700.0}
	ws.d["photos"].append(ph)
	while ws.d["photos"].size() > 24:
		ws.d["photos"].pop_front()
	AudioManager.play_sfx("ui_tap", 0.0)
	hub.save("photo")


# ---------------- 案内の行
func tracker_lines() -> Array:
	var out := []
	for id in ws.d["buffs"].keys():
		var s := int(ceil(float(ws.d["buffs"][id])))
		out.append("%s のこり%s" % [BENCH.by_id(id).get("name", ""), "%d秒" % s if s < 60 else "%d分" % int(ceil(float(s) / 60.0))])
	if String(ws.d["bait"]) != "":
		out.append("餌を付けています")
	if not radio.is_empty():
		out.append("途切れた放送 %s" % hub.way_to(radio["pos"]))
	if storm_left > 0.0 and hub.field_id == "iron":
		out.append("袖口の吹雪 のこり%d秒" % int(ceil(storm_left)))
	if String(ws.d["swap"]) != "":
		for s in COL.cfg("swaps", []):
			if String(s["id"]) == String(ws.d["swap"]):
				out.append("役目の交換: " + String(s["name"]))
	return out


func _draw() -> void:
	var wp: Vector2 = main.get_player_world_pos()
	if not back.is_empty():
		var tx := C.tex("back_figure")
		var p: Vector2 = back["pos"]
		var a := clampf(float(back["fade"]), 0.0, 1.0)
		if tx != null and p.distance_to(wp) < 1300.0:
			draw_set_transform(p + Vector2(0, 2), 0.0, Vector2(1, 0.4))
			draw_circle(Vector2.ZERO, 30.0, Color(0.1, 0.09, 0.14, 0.26 * a))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			draw_texture_rect(tx, Rect2(p + Vector2(-62, -118), Vector2(124, 124)), false, Color(1, 1, 1, a))
	if not radio.is_empty() and not hub.in_town:
		# 音の来るほうへ、輪が広がる
		var d: Vector2 = Vector2(radio["pos"]) - wp
		if d.length() > 260.0:
			var ang := d.angle()
			for i in range(3):
				var k := fposmod(clock * 0.45 + float(i) / 3.0, 1.0)
				draw_arc(wp + d.normalized() * 40.0, 90.0 + 70.0 * k, ang - 0.32, ang + 0.32, 14, Color(0.81, 0.9, 0.95, (1.0 - k) * 0.7), 5.0)
		else:
			var t2 := C.tex("radio_piece")
			if t2 != null:
				draw_texture_rect(t2, Rect2(Vector2(radio["pos"]) + Vector2(-40, -70), Vector2(80, 80)), false)
			draw_arc(Vector2(radio["pos"]) + Vector2(0, -20), 50.0 + sin(clock * 3.0) * 6.0, 0.0, TAU, 30, Color("#cfe6f2"), 3.0)
	if not iron_run.is_empty():
		var it := C.tex("en_iron_01")
		if it != null:
			var q: Vector2 = iron_run["p"]
			draw_set_transform(q, 0.0, Vector2(1.0 if Vector2(iron_run["v"]).x < 0.0 else -1.0, 1))
			draw_texture_rect(it, Rect2(-60, -96, 120, 120), false)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if storm_left > 0.0 and hub.field_id == "iron":
		for i in range(22):
			var sx := fposmod(float(i) * 137.0 + clock * (420.0 + float(i % 5) * 60.0), 1500.0) - 750.0
			var sy := fposmod(float(i) * 71.0 + sin(clock + float(i)) * 30.0, 860.0) - 430.0
			var c := wp + Vector2(sx, sy)
			draw_line(c, c + Vector2(-54, 9), Color(1, 1, 1, 0.55), 7.0)
			draw_circle(c, 6.0, Color("#fbf7ea", 0.9))
	if turned_left > 0.0 and hub.field_id == "inside_out":
		LABEL.draw_label(self, wp + Vector2(0, 70), "ただいま、普通の街です  %d" % int(ceil(turned_left)), 16, Color("#1d1a26"), Color("#fbf7ea", 0.9), true)
