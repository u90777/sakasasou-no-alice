extends RefCounted
## 敵の「芸」。いつもの攻撃の合間に使う、2つ目と3つ目の攻撃。どの敵がどれを使うか、強さは data/config/enemy_arts.json。
## ・最初の攻撃は、いつもその敵だけの攻撃  ・当たる場所は、全部、先に床へ出す
## ・足止め、くずし、浮かせ、弾きで止めると、まだ出ていない分は消える

const C := preload("res://scripts/systems/content.gd")
const MOV := preload("res://scripts/enemy/enemy_moves.gd")
const TR := preload("res://scripts/enemy/enemy_tricks.gd")
const RUNS := ["zigzag", "pincer", "leapback"]     # 自分が走る芸。動けない敵は使わない
const REACH := 235.0


static func cfg() -> Dictionary:
	return C.dict("config/enemy_arts.json")


## 図鑑に出す、その敵の芸
static func of(id: String) -> Array:
	var out := []
	for k in cfg().get("who", {}).get(id, []):
		var a: Dictionary = cfg()["arts"][k].duplicate()
		a["id"] = String(k)
		out.append(a)
	return out


## 次の攻撃で使う芸。"" なら、いつもの攻撃
static func want(e: Node2D) -> String:
	if e.trk.has("art_next"):
		return String(e.trk["art_next"])
	var pick := ""
	var list: Array = cfg().get("who", {}).get(e.enemy_id, [])
	if not list.is_empty() and not e.is_big() and not e.outlined and int(e.trk.get("hits_out", 0)) > 0:
		var p: Array = cfg()["pct"]
		if randf() * 100.0 < lerpf(float(p[0]), float(p[1]), MOV.ramp(e)):
			var n := int(e.trk.get("art_n", 0))
			e.trk["art_n"] = n + 1
			pick = String(list[n % list.size() if e.enemy_level >= int(cfg()["second_lv"]) else 0])
			if e.move_speed <= 0.0 and RUNS.has(pick):
				pick = ""
	e.trk["art_next"] = pick
	return pick


static func can(e: Node2D, to: Vector2) -> bool:
	return want(e) != "" and to.length() <= REACH and (e.mv.is_empty() or TR.can_attack(e))


## 攻撃の番。芸を始めたら true
static func turn(e: Node2D) -> bool:
	var id := want(e)
	e.trk.erase("art_next")
	e.trk["hits_out"] = int(e.trk.get("hits_out", 0)) + 1
	if id == "" or e.combat_provider == null or e.combat_provider.get("hazards") == null or e.player_ref == null:
		return false
	var busy := 0
	for o in e.spawner_ref.get_active_enemies() if e.spawner_ref != null else []:
		if o.trk.has("art"):
			busy += 1
	if busy >= int(cfg()["max_at_once"]):
		return false
	begin(e, id)
	return true


static func begin(e: Node2D, id: String) -> void:
	var h: Node2D = e.combat_provider.hazards
	var p: Vector2 = h.to_local(e.global_position)
	var t: Vector2 = h.to_local(e.player_ref.global_position)
	var d := (t - p).normalized() if t.distance_to(p) > 1.0 else Vector2.RIGHT
	var w := clampf(e.windup_duration * randf_range(1.0, 1.2), 0.62, 1.0)
	var dmg := maxi(1, int(round(float(e.attack_power) * float(cfg()["arts"][id]["hurt"]))))
	var a := {"id": id, "t": 0.0, "fire": w, "end": w + 0.2, "q": [], "run": {}, "w": w, "dmg": dmg}
	e.trk["taken"] = 0
	e._pounce_t = 0.0
	e.state = e.State.WINDUP
	e._attack_hit_applied = false
	e._speech_text = ""
	e.attack_dir = d
	e.facing = d
	if e.player_ref == e._main_player:
		e.player_ref.last_foe = e.record_id()
		e.player_ref.last_foe_pos = e.global_position
	e.trk["art"] = a
	var own := e.get_instance_id()
	h.owner_now = own
	match id:
		"plus":
			_cross(h, t, 0.0, w, dmg)
			a["q"].append([w * 0.75, func() -> void: _cross(h, t, PI * 0.25, w * 0.75, dmg)])
			a["end"] = w * 1.5
		"sweep":
			var s := 1.0 if randf() < 0.5 else -1.0
			h.add_sweep(p, d.angle() - s * 2.0, s * 4.6, 215.0, w, 1.4, dmg)
			a["end"] = w + 1.4
		"close":
			h.add_wave_in(t, 235.0, 230.0, w, dmg)
			a["end"] = w + 0.5
		"ripple":
			h.add_wave_wait(p, 270.0, 320.0, w, dmg)
			h.add_wave_wait(p, 270.0, 320.0, w + 0.5, dmg)
			a["end"] = w + 0.7
		"spiral":
			h.add_mark(p, 62.0, w)
			var s := 1.0 if randf() < 0.5 else -1.0
			for i in range(13):
				a["q"].append([w + 0.085 * i, func() -> void:
					for k in range(2):
						h.add_shot2({"p": p, "v": Vector2.from_angle(d.angle() + s * 0.48 * i + PI * k) * 215.0, "dmg": dmg, "r": 12.0, "life": 1.5})])
			a["end"] = w + 1.2
		"wall":
			var gap: int = [2, 3, 5, 6].pick_random()
			for i in range(9):
				if i != gap:
					h.add_shot2({"p": p + d * 24.0 + d.orthogonal() * 48.0 * (i - 4), "v": d * 270.0, "dmg": dmg, "r": 13.0, "life": w + 1.6, "wait": w})
		"boomerang":
			for i in [-1, 0, 1]:
				var v := d.rotated(0.42 * i) * 740.0
				h.add_shot2({"p": p, "v": v, "acc": -v / 0.8, "dmg": dmg, "r": 16.0, "life": 1.9, "warn": w, "path": PackedVector2Array([p, p + v * 0.4])})
			a["end"] = w + 0.9
		"steps":
			for i in range(7):
				h.add_drop(p + d * (58.0 + 58.0 * i) + d.orthogonal() * (17.0 if i % 2 == 0 else -17.0), 42.0, w * 0.85 + 0.17 * i, dmg, 0, "")
			a["end"] = w + 0.9
		"cage":
			for i in range(8):
				h.add_drop(t + Vector2.from_angle(TAU * i / 8.0) * 125.0, 34.0, w, dmg, 0, "")
			h.add_drop(t, 80.0, w + 0.75, dmg, 0, "")
			a["end"] = w + 0.75
		"mines":
			var base := randf() * TAU
			for i in range(7):
				h.add_drop(t + (Vector2.ZERO if i == 0 else Vector2.from_angle(base + 2.4 * i) * randf_range(85.0, 165.0)), 54.0, w + 0.24 * i, dmg, 0, "")
			a["end"] = w + 1.0
		"zigzag":
			a["fire"] = 0.5
			for i in range(3):
				a["q"].append([0.56 * i, func() -> void: _rush(e, 235.0, 0.0, 0.46)])
			a["end"] = 1.9
			a["rest"] = 1.0
		"pull":
			h.add_pull(p, 310.0, w * 0.4, 1.0 + w * 0.4, 135.0)
			h.add_drop(p, 125.0, w + 0.85, dmg, 0, "")
			a["fire"] = w + 0.8
			a["end"] = w + 1.0
			a["rest"] = 0.9
		"mirror":
			h.add_mark(p, 74.0, 1.5, "mirror")
			a["fire"] = 9.0
			a["end"] = 1.5
			a["rest"] = 1.1
		"hot":
			for i in range(3):
				var at := t + (Vector2.ZERO if i == 0 else d.orthogonal() * (118.0 if i == 1 else -118.0))
				h.add_drop(at, 66.0, w + 0.16 * i, dmg, 0, "", func(q: Vector2) -> void: h.add_hot(q, 60.0, 3.2, maxi(1, dmg / 2)))
			a["end"] = w + 0.4
		"scissors":
			for s in [-1.0, 1.0]:
				h.add_sweep(p, d.angle() + s * 1.15, -s * 2.5, 260.0, w, 0.46, dmg)
			a["end"] = w + 0.5
		"homing":
			h.add_mark(p, 50.0, w)
			for s in [-1.0, 1.0]:
				a["q"].append([w, func() -> void: h.add_shot2({"p": p, "v": d.rotated(s * 1.1) * 165.0, "dmg": dmg, "r": 16.0, "life": 3.6, "homing": 230.0, "kind": "ghost"})])
		"pincer":
			var mate := _mate(e)
			_rush(e, 300.0, 0.0, w)
			a["end"] = w + 0.25
			if mate != null:
				begin_mate(mate, w, dmg)
			else:
				a["q"].append([w + 0.2, func() -> void: _rush(e, 300.0, 0.0, 0.5)])
				a["end"] = w + 0.95
		"rain":
			for i in range(13):
				a["q"].append([0.12 * i, func() -> void:
					var c: Vector2 = h.to_local(e.player_ref.global_position)
					h.add_drop(c + (Vector2.ZERO if i % 4 == 0 else Vector2.from_angle(randf() * TAU) * randf_range(60.0, 190.0)), 38.0, 0.72, dmg, 0, "")])
			a["fire"] = 0.72
			a["end"] = 1.8
		"leapback":
			a["run"] = {"v": -d * 560.0, "t0": 0.0, "t1": 0.26}
			a["q"].append([0.3, func() -> void:
				var q: Vector2 = h.to_local(e.global_position)
				var g: Vector2 = (h.to_local(e.player_ref.global_position) - q).normalized()
				e.attack_dir = g
				e.facing = g
				for i in range(5):
					var v := g.rotated(0.24 * (i - 2)) * 360.0
					h.add_shot2({"p": q, "v": v, "dmg": dmg, "r": 13.0, "life": 1.3, "warn": w * 0.8, "path": PackedVector2Array([q, q + v * 0.6])})])
			a["fire"] = 0.3 + w * 0.8
			a["end"] = 0.5 + w * 0.8
	h.owner_now = 0
	var snd: String = {"parlor_01": "bathtub_drain", "parlor_02": "phone_signal", "seabed_01": "umbrella_signal", "seabed_02": "crab_signal"}.get(e.enemy_id, String(e.mv.get("sound", "sig_" + e.enemy_id)))
	AudioManager.play_sfx(snd, 0.03)


static func _cross(h: Node2D, t: Vector2, rot: float, warn: float, dmg: int) -> void:
	for i in range(2):
		var v := Vector2.from_angle(rot + PI * 0.5 * i) * 210.0
		h.add_line(t - v, t + v, 40.0, warn, dmg)


## 床に線を出してから、その線の上を走る
static func _rush(e: Node2D, length: float, turn_by: float, warn: float) -> void:
	var h: Node2D = e.combat_provider.hazards
	var p: Vector2 = h.to_local(e.global_position)
	var d: Vector2 = (e.player_ref.global_position - e.global_position).normalized().rotated(turn_by)
	var a: Dictionary = e.trk["art"]
	h.add_line(p, p + d * length, 46.0, warn, int(a["dmg"]))
	e.attack_dir = d
	e.facing = d
	a["run"] = {"v": d * length / 0.16, "t0": float(a["t"]) + warn - 0.06, "t1": float(a["t"]) + warn + 0.1}


## 挟み撃ちの相手。主人公をはさんで反対側に近い仲間
static func _mate(e: Node2D) -> Node2D:
	var best: Node2D = null
	var bd := 0.35
	var to: Vector2 = (e.global_position - e.player_ref.global_position).normalized()
	for o in e.spawner_ref.get_active_enemies() if e.spawner_ref != null else []:
		var v: Vector2 = o.global_position - e.player_ref.global_position
		if o != e and o.state == o.State.CHASE and not o.is_big() and o.move_speed > 0.0 and not o.is_stunned() and o._air_t <= 0.0 and not o.trk.has("leap") and v.length() < 290.0 and v.normalized().dot(to) < bd:
			bd = v.normalized().dot(to)
			best = o
	return best


static func begin_mate(o: Node2D, w: float, dmg: int) -> void:
	var h: Node2D = o.combat_provider.hazards
	o.trk["art"] = {"id": "pincer", "t": 0.0, "fire": w, "end": w + 0.25, "q": [], "run": {}, "w": w, "dmg": dmg}
	o.state = o.State.WINDUP
	o._attack_hit_applied = false
	o._pounce_t = 0.0
	var was: int = h.owner_now
	h.owner_now = o.get_instance_id()
	_rush(o, 300.0, 0.0, w)
	h.owner_now = was


## 芸の間。true なら、いつもの動きをしない
static func tick(e: Node2D, delta: float) -> bool:
	if not e.trk.has("art"):
		return false
	var a: Dictionary = e.trk["art"]
	var pr: Variant = e.player_ref
	var gone: bool = pr == null or not is_instance_valid(pr) or bool(pr.get("is_dead")) or bool(pr.get("in_safe_zone"))
	if gone or not e.state in [e.State.WINDUP, e.State.ATTACK]:
		cancel(e)
		if gone:
			e._release_slot()
			e.state = e.State.RETURN
		return false
	a["t"] = float(a["t"]) + delta
	var t := float(a["t"])
	var h: Node2D = e.combat_provider.hazards
	h.owner_now = e.get_instance_id()
	while not a["q"].is_empty() and float(a["q"][0][0]) <= t:
		var f: Callable = a["q"].pop_front()[1]
		f.call()
	h.owner_now = 0
	if e.state == e.State.WINDUP and t >= float(a["fire"]):
		e.state = e.State.ATTACK
	var v := Vector2.ZERO
	var r: Dictionary = a["run"]
	if not r.is_empty() and t >= float(r["t0"]) and t <= float(r["t1"]):
		v = r["v"]
	e.velocity = v * float(e._foe_time()) + e._knockback_vel
	e.move_and_slide()
	if e.visual != null:
		e.visual.hush = true
		e.visual.lift = 24.0 * sin(PI * clampf(t / 0.26, 0.0, 1.0)) if a["id"] == "leapback" and t < 0.26 else 0.0
		e.visual.update_visual(delta, v.length() > 5.0, e.facing, float(e.current_hp) / float(maxi(e.max_hp, 1)), e.is_on_night_ground, e.state == e.State.WINDUP, clampf(t / minf(float(a["fire"]), float(a["end"])), 0.0, 1.0), false, e.attack_dir, e._speech_text, false, 0.0)
	if t >= float(a["end"]):
		e.trk.erase("art")
		_quiet(e)
		e._release_slot()
		e.state = e.State.RECOVER
		e._state_timer = float(a.get("rest", cfg()["rest_sec"]))
		e._cooldown_timer = e.attack_interval
	return true


## 鏡の構えに、普通の攻撃が当たった
static func on_guard(e: Node2D) -> void:
	if not e.trk.has("art") or String(e.trk["art"]["id"]) != "mirror" or float(e.trk["art"]["t"]) < 0.25 or e.trk["art"].has("sent"):
		return
	var a: Dictionary = e.trk["art"]
	var h: Node2D = e.combat_provider.hazards
	a["sent"] = true
	a["end"] = float(a["t"]) + 0.5
	h.drop_owner(e.get_instance_id())
	h.add_wave_wait(h.to_local(e.global_position), 250.0, 300.0, 0.22, int(a["dmg"]))
	AudioManager.play_sfx("clash", 0.02, 1.0)


static func cancel(e: Node2D) -> void:
	if not e.trk.has("art"):
		return
	e.trk.erase("art")
	_quiet(e)
	if e.combat_provider != null and e.combat_provider.get("hazards") != null:
		e.combat_provider.hazards.drop_owner(e.get_instance_id())


static func _quiet(e: Node2D) -> void:
	if e.visual != null:
		e.visual.hush = false
		e.visual.lift = 0.0
