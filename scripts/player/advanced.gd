extends RefCounted
## 上級職(段階10)。置き換えた技2つと、特性1つ。数値は classes.json と config/stage10.json の advanced。
## 技の樹の威力の節と枝(縦長/止める、広い/おかわり)は、置き換えた技にもそのまま効く。

const C := preload("res://scripts/systems/content.gd")

var pl: CharacterBody2D
var rains: Array = []            # { at(画面の座標), r, t, n, m, follow }
var needles: Array = []          # 六十本の、これから放つ針
var pace_v: float = 0.0          # 当て続けた分(0〜1)
var _since: float = 9.0
var _foe: int = 0
var _burst: float = 0.0


static func cfg(k: String, def: float = 0.0) -> float:
	return float(C.dict("config/stage10.json").get("advanced", {}).get(k, def))


func id() -> String:
	return String(pl.player_state.advanced) if pl != null and pl.player_state != null else ""


func clear() -> void:
	rains.clear()
	needles.clear()
	pace_v = 0.0


func shift(off: Vector2) -> void:
	for r in rains:
		r["at"] = Vector2(r["at"]) + off


func tick(delta: float) -> void:
	_since += delta
	if _since > cfg("plate_hold_sec", 3.0):
		pace_v = 0.0
	elif id() == "adv_02" and pace_v > 0.0:
		pace_v = minf(1.0, pace_v + delta / cfg("plate_sec", 5.0))
	for i in range(rains.size() - 1, -1, -1):
		var r: Dictionary = rains[i]
		r["t"] = float(r["t"]) - delta
		if bool(r["follow"]):
			r["at"] = pl.global_position
		if float(r["t"]) > 0.0:
			continue
		r["t"] = float(r["every"])
		r["n"] = int(r["n"]) - 1
		_area(Vector2(r["at"]), float(r["r"]), float(r["m"]), 30.0 if bool(r["follow"]) else 0.0)
		if int(r["n"]) <= 0:
			rains.remove_at(i)
	if not needles.is_empty():
		_burst -= delta
		while _burst <= 0.0 and not needles.is_empty():
			_burst += 0.03
			var m: float = needles.pop_back()
			var dir: Vector2 = pl.facing.rotated(randf_range(-0.09, 0.09))
			_line(dir, cfg("sixty_len", 420.0), 34.0, 4, m, 20.0)
			pl.visual.play_shot("archer", dir * cfg("sixty_len", 420.0))
	if pl.visual != null:
		pl.visual.adv_rains = rains


## 普通の攻撃の間隔に掛ける倍率
func pace() -> float:
	match id():
		"adv_02":
			return 1.0 / (1.0 + cfg("plate_pct", 30.0) / 100.0 * pace_v)
		"adv_05":
			return 1.0 / (1.0 + cfg("second_pct", 24.0) / 100.0 * pace_v)
	return 1.0


func mult_for(e: Node) -> float:
	match id():
		"adv_01":
			if e.has_method("winding_up") and e.winding_up():
				return 1.0 + cfg("windup_pct", 40.0) / 100.0
		"adv_03":
			if e.has_method("is_stunned") and e.is_stunned():
				return 1.0 + cfg("stopped_pct", 50.0) / 100.0
		"adv_04":
			if in_rain(e.global_position):
				return 1.0 + cfg("rain_pct", 15.0) / 100.0
		"adv_06":
			if e.global_position.distance_to(pl.global_position) >= cfg("far_px", 250.0):
				return 1.0 + cfg("far_pct", 20.0) / 100.0
	return 1.0


func in_rain(at: Vector2) -> bool:
	for r in rains:
		if not bool(r["follow"]) and at.distance_to(r["at"]) <= float(r["r"]) + 10.0:
			return true
	var f: Variant = pl.combat_provider.get("features") if pl.combat_provider != null else null
	return f != null and f.ws != null and int(f.ws.d["weather"]) == 1


func on_hit(e: Node) -> void:
	_since = 0.0
	if id() == "adv_02":
		pace_v = maxf(pace_v, 0.01)
	elif id() == "adv_05":
		var k := e.get_instance_id()
		pace_v = minf(1.0, pace_v + 1.0 / cfg("second_hits", 8.0)) if k == _foe else 1.0 / cfg("second_hits", 8.0)
		_foe = k


# ---------------- 技
func use(sid: String, s: Dictionary, enemies: Array) -> bool:
	if id() == "":
		return false
	var tm: Dictionary = pl.tree_mods
	var power := float(tm.get(sid + "_mult", 1.0)) * float(s.get("k", 1.0))
	var wide := float(tm.get("spin_radius_mult", 1.0)) * float(pl.body_scale)
	var reach := (1.0 + (float(tm.get("strong_reach_mult", 1.0)) - 1.0) * 0.5) * float(pl.body_scale)
	var stop := float(tm.get("strong_stun_sec", 0.0))
	var near: Node2D = pl._find_nearest_enemy(enemies, 560.0)
	if near != null:
		pl.facing = (near.global_position - pl.global_position).normalized()
	pl._start_skill_cooldown(sid)
	var hits: Array = []
	match String(s["name"]):
		"遮断":
			AudioManager.play_sfx("skill_strong", 0.05)
			pl._invuln_timer = maxf(pl._invuln_timer, 1.0)
			hits = _line(pl.facing, 200.0 * reach, 80.0, 3, 4.0 * power, 260.0, true, stop)
			pl.visual.play_job_fx("gate", pl.facing * 200.0 * reach, 80.0)
		"皿の塔":
			AudioManager.play_sfx("plate_break", 0.05)
			hits = _line(pl.facing, 260.0 * reach, 66.0, 5, 2.4 * power, 200.0, true, stop)
			pl.visual.play_job_fx("tower", pl.facing * 260.0 * reach, 66.0)
		"早い針", "正午":
			AudioManager.play_sfx("skill_strong", 0.05)
			var noon := String(s["name"]) == "正午"
			var ln := cfg("noon_len" if noon else "fast_len", 480.0) * float(tm.get("strong_reach_mult", 1.0)) * float(pl.body_scale)
			if near != null:
				pl.facing = pl._best_line(enemies, ln)
			hits = _line(pl.facing, ln, 58.0 if noon else 42.0, 3 if noon else 99, (6.0 if noon else 3.4) * power, 120.0, true, stop)
			pl.visual.play_job_fx("needle", pl.facing * ln, 40.0)
		"非常灯":
			AudioManager.play_sfx("skill_strong", 0.05)
			var l := enemies.filter(func(e: Node2D) -> bool: return e.global_position.distance_to(pl.global_position) <= 420.0 * reach)
			l.sort_custom(func(a: Node2D, b: Node2D) -> bool: return _worth(a) > _worth(b))
			hits = l.slice(0, 3)
			_strike(hits, 3.0 * power, 40.0, true, stop)
			pl.visual.play_job_fx("lamps", Vector2.ZERO, 40.0)
			pl.visual.adv_points = hits.map(func(e: Node2D) -> Vector2: return e.global_position)
		"長雨":
			AudioManager.play_sfx("skill_strong", 0.05)
			var r := cfg("rain_r", 190.0) * reach
			var at: Vector2 = pl._best_center(enemies, r) if near != null else pl.global_position + pl.facing * 180.0
			rains.append({"at": at, "r": r, "t": 0.05, "every": 1.0, "n": 6, "m": 0.6 * power, "follow": false})
			if stop > 0.0:
				_stop(at, r, stop)
		"全線停止", "計画停電", "鐘", "逆さ洪水":
			AudioManager.play_sfx("skill_spin", 0.05)
			_wave(String(s["name"]), power, wide)
			_encore(sid, String(s["name"]), power, wide)
			return true
		"回り続ける皿":
			AudioManager.play_sfx("skill_spin", 0.05)
			var enc := float(tm.get("spin_encore_mult", 0.0))
			rains.append({"at": pl.global_position, "r": cfg("plate_r", 165.0) * wide, "t": 0.05, "every": 0.5, "n": 6 + int(round(6.0 * enc)), "m": 0.5 * power, "follow": true})
			return true
		"六十本":
			AudioManager.play_sfx("skill_spin", 0.05)
			needles.clear()
			for i in range(20 + int(round(20.0 * float(tm.get("spin_encore_mult", 0.0))))):
				needles.append(0.15 * power * (1.0 + (float(tm.get("spin_radius_mult", 1.0)) - 1.0) * 0.5))
			_burst = 0.0
			return true
		_:
			return false
	pl.multi_hit.emit(hits.size())
	if hits.size() > 0:
		pl._on_finisher(hits[0])
	return true


func _worth(e: Node2D) -> float:
	return (1000.0 if e.has_method("is_stunned") and e.is_stunned() else 0.0) - e.global_position.distance_to(pl.global_position)


## 周りを打つ技
func _wave(nm: String, power: float, wide: float) -> void:
	match nm:
		"全線停止":
			_area(pl.global_position, cfg("stop_r", 175.0) * wide, 3.0 * power, 60.0, 1.5)
			pl.visual.play_job_fx("blackout", Vector2.ZERO, cfg("stop_r", 175.0) * wide)
		"計画停電":
			_area(pl.global_position, cfg("blackout_r", 230.0) * wide, 2.5 * power, 0.0, 3.0)
			pl.visual.play_job_fx("blackout", Vector2.ZERO, cfg("blackout_r", 230.0) * wide)
		"鐘":
			_area(pl.global_position, cfg("bell_r", 300.0) * wide, 1.8 * power, 620.0)
			pl.visual.play_job_fx("twelve", Vector2.ZERO, cfg("bell_r", 300.0) * wide)
		"逆さ洪水":
			_area(pl.global_position, cfg("flood_r", 250.0) * wide, 3.0 * power, 480.0)
			pl.visual.play_job_fx("rain", Vector2.ZERO, cfg("flood_r", 250.0) * wide)


func _encore(_sid: String, nm: String, power: float, wide: float) -> void:
	var k := float(pl.tree_mods.get("spin_encore_mult", 0.0))
	if k > 0.0:
		pl.get_tree().create_timer(1.0, false).timeout.connect(func() -> void:
			if is_instance_valid(pl) and not pl.is_dead and id() != "":
				_wave(nm, power * k, wide))


func _line(dir: Vector2, ln: float, half: float, most: int, m: float, kb: float, heavy: bool = false, stop: float = 0.0) -> Array:
	var hits: Array = pl._in_line(pl._get_active_enemies(), dir, ln, half).slice(0, most)
	_strike(hits, m, kb, heavy, stop)
	return hits


func _strike(hits: Array, m: float, kb: float, heavy: bool, stop: float = 0.0) -> void:
	for e in hits:
		if is_instance_valid(e):
			pl._apply_damage_to_enemy(e, m, true, heavy, hits.size() >= 3, pl._post_dash_bonus_timer > 0.0, kb)
			if stop > 0.0 and e.has_method("apply_stun"):
				e.apply_stun(stop)


func _area(at: Vector2, r: float, m: float, kb: float, stop: float = 0.0) -> void:
	var hits: Array = pl._get_active_enemies().filter(func(e: Node2D) -> bool: return e.global_position.distance_to(at) <= r)
	pl.multi_hit.emit(hits.size())
	_strike(hits, m, kb, false, stop)


func _stop(at: Vector2, r: float, sec: float) -> void:
	for e in pl._get_active_enemies():
		if e.global_position.distance_to(at) <= r and e.has_method("apply_stun"):
			e.apply_stun(sec)
