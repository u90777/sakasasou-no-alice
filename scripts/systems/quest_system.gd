extends RefCounted
## 受付の依頼10件と、本日のご用件(日替わり)の決まり。画面には触れない。

const C := preload("res://scripts/systems/content.gd")
const LOOT := preload("res://scripts/systems/loot_roller.gd")

var ws: RefCounted
var ps: RefCounted
var listener: Callable                # 物語の本にも、同じ出来事を伝える


func _init(p_ws: RefCounted, p_ps: RefCounted) -> void:
	ws = p_ws
	ps = p_ps


# ---------------- 受付の依頼
func need(q: Dictionary) -> int:
	return int(q.get("count", 1))


func is_active(id: String) -> bool:
	return ws.d["quests"].has(id)


func active_count() -> int:
	return ws.d["quests"].size()


func accept(id: String) -> bool:
	if is_active(id) or C.by_id("quests.json", id).is_empty() or active_count() >= int(C.cfg("quest_active_limit", 3)):
		return false
	ws.d["quests"][id] = 0
	return true


func abandon(id: String) -> void:
	ws.d["quests"].erase(id)


func progress(q: Dictionary) -> int:
	if String(q.get("type", "")) == "素材":
		return mini(need(q), ps.get_material_count(String(C.material_by_name(String(q["target"])).get("id", ""))))
	return mini(need(q), int(ws.d["quests"].get(String(q["id"]), 0)))


func can_report(q: Dictionary) -> bool:
	return is_active(String(q["id"])) and progress(q) >= need(q)


func report(id: String) -> int:
	var q := C.by_id("quests.json", id)
	if q.is_empty() or not can_report(q):
		return 0
	if String(q["type"]) == "素材" and not ps.consume_material(String(C.material_by_name(String(q["target"])).get("id", "")), need(q)):
		return 0
	ws.d["quests"].erase(id)
	ws.bump("quests_done", id)
	var dust := int(q.get("reward_dust", 0))
	ps.dust += dust
	ps.state_changed.emit()
	return dust


# ---------------- 本日のご用件
## 端末の日付(1970年からの日数)。端末の地域の日付で数える。
static func today() -> int:
	var t := Time.get_date_dict_from_system()
	t["hour"] = 0
	t["minute"] = 0
	t["second"] = 0
	return int(Time.get_unix_time_from_datetime_dict(t) / 86400)


## 増えた札の数を返す。日付が戻っていれば何もしない(札も減らさない)。
func tick_date(day: int) -> int:
	var dl: Dictionary = ws.d["daily"]
	var last := int(dl["last_day"])
	var gained := 0
	if last <= 0:
		gained = per_day()
	elif day > last:
		gained = (day - last) * per_day()
	if gained > 0:
		dl["cards"] = int(dl["cards"]) + gained
		dl["last_day"] = day
	return gained


func per_day() -> int:
	return int(C.dict("daily_requests.json").get("per_day", 3))


func daily_limit() -> int:
	return int(C.dict("daily_requests.json").get("active_limit", 3))


## できているフィールドのうち、今のレベルで行ける所
func reachable_fields() -> Array[String]:
	var out: Array[String] = []
	for fid in GameData.get_active_field_ids():
		var lv: Array = C.field_of(fid).get("level", [1, 4])
		if int(lv[0]) <= int(ps.level) + int(C.num("daily/level_margin", 2)):
			out.append(fid)
	return out


func offers(serial: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("daily_%d" % serial)
	var pool: Array = []
	for t in C.dict("daily_requests.json").get("templates", []):
		if int(t.get("stage", 99)) <= C.stage():
			pool.append(t)
	var out: Array = []
	while out.size() < 3 and pool.size() > 0:
		var t: Dictionary = pool.pop_at(rng.randi() % pool.size())
		out.append(_fill(t, serial, rng))
	return out


func _fill(t: Dictionary, serial: int, rng: RandomNumberGenerator) -> Dictionary:
	var fields := reachable_fields()
	var fid: String = fields[rng.randi() % fields.size()]
	var mains := C.main_enemies().filter(func(e: Dictionary) -> bool: return fields.has(String(e["field"])))
	var en: Dictionary = mains[rng.randi() % mains.size()]
	var people := C.array("residents.json")
	var who: Dictionary = people[rng.randi() % people.size()]
	var gs: Array = C.dict("emotes.json").get("gestures", [])
	var ge: Dictionary = gs[rng.randi() % gs.size()]
	var n := int(t.get("count", 1))
	var o := {"id": String(t["id"]), "type": String(t["type"]), "count": n, "got": 0, "serial": serial, "target": "", "extra": ""}
	match String(t["type"]):
		"討伐":
			o["target"] = String(en["id"])
		"素材":
			o["target"] = String(en.get("material_id", ""))
		"会話":
			o["target"] = String(who["id"])
		"身ぶり":
			o["target"] = String(who["id"])
			o["extra"] = String(ge["id"])
		"採集":
			o["target"] = fid
		"遠出":
			o["target"] = fid
			o["count"] = int(C.num("daily/stay_seconds", 180))
	o["text"] = String(t["text"]).replace("{敵}", String(en["name"])).replace("{数}", str(n)).replace("{素材}", String(en.get("material", ""))).replace("{住人}", String(who["name"])).replace("{身ぶり}", String(ge["name"])).replace("{フィールド}", GameData.get_field_name(fid))
	return o


func accept_daily(option_index: int) -> bool:
	var dl: Dictionary = ws.d["daily"]
	if int(dl["cards"]) <= 0 or dl["active"].size() >= daily_limit():
		return false
	var os := offers(int(dl["serial"]))
	if option_index < 0 or option_index >= os.size():
		return false
	dl["active"].append(os[option_index])
	dl["cards"] = int(dl["cards"]) - 1
	dl["serial"] = int(dl["serial"]) + 1
	return true


func swap_daily(index: int, option_index: int) -> bool:
	var act: Array = ws.d["daily"]["active"]
	if index < 0 or index >= act.size():
		return false
	var os := offers(int(act[index]["serial"]))
	if option_index < 0 or option_index >= os.size():
		return false
	act[index] = os[option_index]
	return true


func daily_progress(o: Dictionary) -> int:
	if String(o["type"]) == "素材":
		return mini(int(o["count"]), ps.get_material_count(String(o["target"])))
	return mini(int(o["count"]), int(o["got"]))


## 報酬の装備を返す。持ち物が満杯なら受け取れないので、終わらせずに空の辞書を返す。
func report_daily(index: int, field_id: String = "parlor") -> Dictionary:
	var dl: Dictionary = ws.d["daily"]
	var act: Array = dl["active"]
	if index < 0 or index >= act.size() or ps.is_inventory_full():
		return {}
	var o: Dictionary = act[index]
	if daily_progress(o) < int(o["count"]):
		return {}
	if String(o["type"]) == "素材" and not ps.consume_material(String(o["target"]), int(o["count"])):
		return {}
	act.remove_at(index)
	dl["done"] = int(dl["done"]) + 1
	ps.dust += int(C.num("daily/dust", 20))
	var item := make_gear("上質", ps, field_id)
	ps.add_gear(item)
	return item


## min_rarity 以上の装備を1個作る。上の珍しさは、通常の割合のまま出る。
static func make_gear(min_rarity: String, p_ps: RefCounted, field_id: String, level: int = 0) -> Dictionary:
	var pct: Dictionary = GameData.get_loot_setting("rarity_pct", {})
	var order := ["普通", "上質", "希少", "伝説"]
	var total := 0.0
	for i in range(order.find(min_rarity), 4):
		total += float(pct.get(order[i], 0.0))
	var r := randf() * total
	var chosen := min_rarity
	for i in range(order.find(min_rarity), 4):
		r -= float(pct.get(order[i], 0.0))
		if r <= 0.0:
			chosen = order[i]
			break
	return LOOT.create_gear_item(level if level > 0 else int(p_ps.level), field_id, p_ps, GameData, null, chosen)


# ---------------- 出来事を受け取る
func on_event(kind: String, key: String = "", n: int = 1) -> void:
	if listener.is_valid():
		listener.call(kind, key, n)
	if kind == "kill":
		var nm := String(GameData.enemies_by_id.get(key, {}).get("name", ""))
		for q in C.array("quests.json"):
			if String(q["type"]) == "討伐" and String(q["target"]) == nm and is_active(String(q["id"])):
				ws.d["quests"][String(q["id"])] = mini(need(q), int(ws.d["quests"][String(q["id"])]) + n)
	var want: String = {"kill": "討伐", "landmark": "散歩", "multi": "まとめて", "weak": "弱点", "gear": "珍しさ", "talk": "会話", "gesture": "身ぶり", "stay": "遠出", "fish": "釣り", "gather": "採集"}.get(kind, "")
	if want == "":
		return
	for o in ws.d["daily"]["active"]:
		if String(o["type"]) != want:
			continue
		var hit := false
		match kind:
			"kill", "talk", "stay", "gather":
				hit = String(o["target"]) == key
			"gesture":
				hit = "%s:%s" % [o["target"], o["extra"]] == key
			_:
				hit = true
		if hit:
			o["got"] = mini(int(o["count"]), int(o["got"]) + n)


func tracker_lines() -> Array[String]:
	var out: Array[String] = []
	for q in C.array("quests.json"):
		if is_active(String(q["id"])):
			var p := progress(q)
			out.append("%s %s" % [q["name"], "報告できます" if p >= need(q) else "%d/%d" % [p, need(q)]])
	for o in ws.d["daily"]["active"]:
		var p2 := daily_progress(o)
		var lab := _short(o)
		out.append("%s %s" % [lab, "報告できます" if p2 >= int(o["count"]) else "%d/%d%s" % [p2, int(o["count"]), "秒" if String(o["type"]) == "遠出" else ""]])
	return out


func _short(o: Dictionary) -> String:
	match String(o["type"]):
		"討伐":
			return String(GameData.enemies_by_id.get(o["target"], {}).get("name", "討伐"))
		"素材":
			return String(GameData.materials_by_id.get(o["target"], {}).get("name", "素材"))
		"会話", "身ぶり":
			return "%s:%s" % [C.by_id("residents.json", o["target"]).get("name", ""), o["type"]]
		"遠出":
			return GameData.get_field_name(o["target"])
	return String(o["type"])
