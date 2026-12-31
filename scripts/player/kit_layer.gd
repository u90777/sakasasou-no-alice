extends Node2D
## 入れ替えた技の動きと絵。敵の弾の層(hazard_layer)の子に置くので、座標は世界の座標。数値は data/config/kit.json。

const C := preload("res://scripts/systems/content.gd")
const KIT := preload("res://scripts/systems/kit.gd")
const SOFT := preload("res://scripts/systems/soft.gd")
const DECOY := preload("res://scripts/player/decoy.gd")
const INK := Color("#1d1a26")
const CREAM := Color("#fff6e0")

var pl: Node2D
var things: Array[Dictionary] = []       # 置いた物、飛ぶ物、落ちてくる物
var marks: Array[Dictionary] = []        # 消えていく絵 { k, p, r, t, sec, … }
var guard: Dictionary = {}               # 傘
var light_t: float = 0.0
var shield: int = 0
var shield_t: float = 0.0
var shield_max: int = 1
var blocks: int = 0                      # 傘で受けた回数(テスト用)


func clear() -> void:
	for t in things:
		_drop_node(t)
	things.clear()
	marks.clear()
	guard = {}
	light_t = 0.0
	shield = 0
	shield_t = 0.0
	queue_redraw()


func power() -> float:
	return float(KIT.by_id("light").get("power", 1.0)) if light_t > 0.0 else 1.0


func hurt() -> float:
	return float(KIT.by_id("light").get("hurt", 1.0)) if light_t > 0.0 else 1.0


func me() -> Vector2:
	return to_local(pl.global_position)


func foes(p: Vector2, r: float) -> Array:
	return pl._get_active_enemies().filter(func(e: Node2D) -> bool: return to_local(e.global_position).distance_to(p) <= r)


func _mark(k: String, p: Vector2, r: float, sec: float, more: Dictionary = {}) -> void:
	var m := {"k": k, "p": p, "r": r, "t": 0.0, "sec": sec}
	m.merge(more)
	marks.append(m)


func _hit(e: Node2D, m: float, heavy: bool, wide: bool, kb: float) -> void:
	if is_instance_valid(e) and e.is_active():
		pl._apply_damage_to_enemy(e, m, true, heavy, wide, false, kb)


func _hit_all(p: Vector2, r: float, m: float, stun: float, kb: float, heavy: bool = true) -> int:
	var list := foes(p, r)
	pl.multi_hit.emit(list.size())
	for e in list:
		_hit(e, m, heavy, list.size() >= 3, kb)
		if stun > 0.0 and is_instance_valid(e) and e.is_active():
			e.apply_stun(stun)
	if not list.is_empty():
		pl._on_finisher(list[0])
	return list.size()


func _shake(a: float) -> void:
	if pl.combat_provider != null and pl.combat_provider.has_method("trigger_camera_shake"):
		pl.combat_provider.trigger_camera_shake(a, 0.15)


## いちばん多く巻き込める敵の所。いなければ、前
func _crowd(reach: float, r: float) -> Vector2:
	var best: Vector2 = me() + pl.facing * minf(reach, 190.0)
	var bn := 0
	for e in foes(me(), reach):
		var n := foes(to_local(e.global_position), r).size()
		if n > bn:
			bn = n
			best = to_local(e.global_position)
	return best


func _aim(reach: float) -> Node2D:
	var e: Node2D = pl._pick_target(pl._get_active_enemies(), reach)
	if e != null:
		var d: Vector2 = e.global_position - pl.global_position
		if d.length() > 1.0:
			pl.facing = d.normalized()
	return e


func use(s: Dictionary, sid: String) -> void:
	var m := float(s.get("mult", 1.0)) * float(pl.tree_mods.get(sid + "_mult", 1.0))
	var r: float = float(s.get("r", 0.0)) * pl.body_scale
	var reach := float(s.get("range", 0.0))
	match String(s["id"]):
		"chair":
			var e := _aim(reach)
			var to: Vector2 = to_local(e.global_position) if e != null else me() + pl.facing * 260.0
			things.append({"k": "chair", "p": me(), "to": to, "t": 0.0, "sec": 0.26, "r": r, "m": m})
			AudioManager.play_sfx("skill_dash", 0.1)
		"opener":
			var e := _aim(reach)
			AudioManager.play_sfx("pierce", 0.05)
			_mark("opener", me(), reach if e == null else me().distance_to(to_local(e.global_position)), 0.22, {"d": pl.facing})
			if e != null:
				var open: bool = e.winding_up()
				if open:
					e.trk.erase("firm_until")
				_hit(e, m * (float(s.get("wind_k", 2.0)) if open else 1.0), true, false, 220.0)
				pl._on_finisher(e)
				if open:
					_mark("pop", to_local(e.global_position) + Vector2(0, -40), 70.0, 0.4)
					AudioManager.play_sfx("clash", 0.05, 1.0)
		"stamp":
			var e := _aim(reach)
			var at: Vector2 = to_local(e.global_position) if e != null else me() + pl.facing * 150.0
			things.append({"k": "stamp", "p": at, "e": e, "t": 0.0, "sec": float(s["delay"]), "r": r, "m": m})
			AudioManager.play_sfx("sig_mail_02", 0.05, -4.0)
		"rapid":
			var e := _aim(reach)
			things.append({"k": "rapid", "p": me(), "e": e, "t": 0.0, "sec": 9.0, "n": int(s["n"]), "all": int(s["n"]), "every": float(s["every"]), "m": m, "reach": reach + 40.0})
		"vacuum":
			var at := _crowd(reach, r)
			things.append({"k": "vacuum", "p": at, "t": 0.0, "sec": float(s["sec"]), "r": r, "hr": float(s["hit_r"]) * pl.body_scale, "m": m})
			AudioManager.play_sfx("bathtub_drain", 0.05)
		"clap":
			_clap(m, reach, float(s["hop"]), int(s["n"]))
		"trap":
			var mine := things.filter(func(t: Dictionary) -> bool: return t["k"] == "trap")
			if mine.size() >= int(s["max"]):
				things.erase(mine[0])
			things.append({"k": "trap", "p": me(), "t": 0.0, "sec": float(s["sec"]), "r": r, "touch": float(s["touch"]), "m": m, "stun": float(s["stun"])})
			AudioManager.play_sfx("skill_milk", 0.1, -4.0)
		"umbrella":
			guard = {"t": float(s["sec"]), "sec": float(s["sec"]), "r": r, "m": m, "k": float(s["hit_k"])}
			AudioManager.play_sfx("umbrella_signal", 0.02)
		"pendulum":
			var e := _aim(reach)
			var from := me()
			var go: Vector2 = pl.facing * 240.0
			if e != null:
				var d: Vector2 = e.global_position - pl.global_position
				go = d.normalized() * maxf(0.0, d.length() - 52.0)
			var sec := 0.13
			pl._shove = go / sec
			pl._shove_t = sec
			pl._invuln_timer = maxf(pl._invuln_timer, 0.3)
			pl.visual.play_roll(go.normalized() if go.length() > 1.0 else pl.facing, sec)
			things.append({"k": "pendulum", "p": from, "t": 0.0, "sec": sec + 0.02, "r": r, "m": m})
			AudioManager.play_sfx("skill_dash", 0.05)
		"slide":
			var a := me()
			get_parent().add_slide(a, a + pl.facing * float(s["len"]), float(s["sec"]), true)
			pl.shove(pl.facing * 620.0, 0.16)
			AudioManager.play_sfx("skill_dash", 0.1)
		"decoy":
			var nd: Node2D = DECOY.new()
			add_child(nd)
			nd.position = me()
			things.append({"k": "decoy", "p": me(), "node": nd, "t": 0.0, "sec": float(s["sec"]), "r": r, "m": m})
			for e in foes(me(), float(s["call"])):
				if not e.is_big():
					e.taunt(nd, float(s["sec"]))
			pl.shove(-pl.facing * 800.0, 0.18)
			pl._invuln_timer = maxf(pl._invuln_timer, 0.35)
			AudioManager.play_sfx("bell_call", 0.05)
		"swap":
			_swap(m, reach, r, float(s["stun"]))
		"light":
			light_t = float(s["sec"])
			AudioManager.play_sfx("level_up", 0.0, -5.0)
			_mark("glow", me(), 150.0, 0.5)
		"stool":
			things.append({"k": "stool", "p": me(), "t": 0.0, "sec": float(s["sec"]), "r": r, "pct": float(s["heal_pct"]), "beat": 0.0})
			AudioManager.play_sfx("skill_milk", 0.03)
		"warm":
			pl.cut_cooldowns(float(s["cut"]), sid)
			pl.gauge += float(s["gauge"])
			_mark("glow", me(), 120.0, 0.5)
			AudioManager.play_sfx("skill_milk", 0.03, 2.0)
		"abacus":
			shield_max = maxi(1, int(float(pl.max_hp) * float(s["pct"]) / 100.0))
			shield = shield_max
			shield_t = float(s["sec"])
			AudioManager.play_sfx("clash", 0.02, -3.0)
	queue_redraw()


func _clap(m: float, reach: float, hop: float, n: int) -> void:
	AudioManager.play_sfx("skill_strong", 0.1)
	var pts := PackedVector2Array([me() + Vector2(0, -30)])
	var done: Array = []
	var at := me()
	var far := reach
	for i in range(n):
		var best: Node2D = null
		var bd := far
		for e in pl._get_active_enemies():
			var d := to_local(e.global_position).distance_to(at)
			if not done.has(e) and d <= bd:
				bd = d
				best = e
		if best == null:
			break
		done.append(best)
		at = to_local(best.global_position)
		pts.append(at + Vector2(0, -26))
		far = hop
	pl.multi_hit.emit(done.size())
	for e in done:
		_hit(e, m, false, true, 60.0)
		if is_instance_valid(e) and e.is_active():
			e.apply_stun(0.25)
	if pts.size() < 2:
		pts.append(me() + pl.facing * 180.0)
	_mark("bolt", at, 0.0, 0.3, {"pts": pts})


## 敵と場所を入れ替わる。主は動かせないので、向こう側へ出るだけ
func _swap(m: float, reach: float, r: float, stun: float) -> void:
	var best: Node2D = null
	var far := 60.0
	for e in pl._get_active_enemies():
		var d: float = e.global_position.distance_to(pl.global_position)
		if d <= reach and d > far and (pl.touch_move_vec.length() < 0.25 or (e.global_position - pl.global_position).normalized().dot(pl.touch_move_vec.normalized()) > 0.3):
			far = d
			best = e
	var a: Vector2 = pl.global_position
	pl._invuln_timer = maxf(pl._invuln_timer, 0.45)
	AudioManager.play_sfx("bell_call", 0.1)
	if best == null:
		pl.global_position = pl._free_spot(a, pl.facing, 200.0)
	else:
		var b: Vector2 = best.global_position
		if best.is_big() or best.move_speed <= 0.0:
			pl.global_position = pl._free_spot(b, (b - a).normalized(), 90.0)
		else:
			pl.global_position = b
			best.global_position = a
			best.home_pos = a
		pl.facing = (a - pl.global_position).normalized()
	_mark("ring", to_local(a), r, 0.4)
	_mark("ring", me(), 60.0, 0.4)
	_mark("bolt", me(), 0.0, 0.25, {"pts": PackedVector2Array([to_local(a), me()])})
	_hit_all(to_local(a), r, m, stun, 0.0)


## 主人公に攻撃が当たる直前。true なら、傘で受けた
func blocked() -> bool:
	if guard.is_empty():
		return false
	var g := guard
	guard = {}
	blocks += 1
	pl._invuln_timer = maxf(pl._invuln_timer, 0.4)
	AudioManager.play_sfx("clash", 0.02, 3.0)
	_mark("burst", me(), float(g["r"]), 0.4)
	_hit_all(me(), float(g["r"]), float(g["m"]) * float(g["k"]), 0.4, 300.0)
	_shake(6.0)
	return true


## そろばんの珠が受けた分を引く
func soak(dmg: int) -> int:
	if shield <= 0:
		return dmg
	var n := mini(shield, dmg)
	shield -= n
	if shield <= 0:
		shield_t = 0.0
		_mark("ring", me(), 70.0, 0.3)
	return dmg - n


func _drop_node(t: Dictionary) -> void:
	if t.has("node") and is_instance_valid(t["node"]):
		for e in pl._get_active_enemies() if pl != null else []:
			if e.player_ref == t["node"]:
				e.player_ref = e._main_player
				e._taunt_timer = 0.0
		t["node"].is_dead = true
		t["node"].queue_free()


func _physics_process(delta: float) -> void:
	if pl == null or not is_instance_valid(pl):
		return
	if pl.is_dead and (not guard.is_empty() or light_t > 0.0 or shield > 0):
		guard = {}
		light_t = 0.0
		shield = 0
	light_t = maxf(0.0, light_t - delta)
	if shield_t > 0.0:
		shield_t -= delta
		if shield_t <= 0.0:
			shield = 0
	if not guard.is_empty():
		guard["t"] = float(guard["t"]) - delta
		if float(guard["t"]) <= 0.0:
			var g := guard
			guard = {}
			_mark("burst", me(), float(g["r"]) * 0.7, 0.3)
			_hit_all(me(), float(g["r"]) * 0.7, float(g["m"]), 0.0, 160.0, false)
	for i in range(things.size() - 1, -1, -1):
		var t := things[i]
		t["t"] = float(t["t"]) + delta
		if _tick(t, delta):
			_drop_node(t)
			things.remove_at(i)
	for i in range(marks.size() - 1, -1, -1):
		marks[i]["t"] = float(marks[i]["t"]) + delta
		if float(marks[i]["t"]) >= float(marks[i]["sec"]):
			marks.remove_at(i)
	queue_redraw()


## true で終わり
func _tick(t: Dictionary, delta: float) -> bool:
	var over: bool = float(t["t"]) >= float(t["sec"])
	match String(t["k"]):
		"chair":
			if over:
				_mark("ring", t["to"], float(t["r"]), 0.35)
				_hit_all(t["to"], float(t["r"]), float(t["m"]), 0.5, 150.0)
				AudioManager.play_sfx("hit_critical", 0.1)
				_shake(4.0)
		"stamp":
			if is_instance_valid(t["e"]) and t["e"].is_active():
				t["p"] = to_local(t["e"].global_position)
			if over:
				_mark("stamp", t["p"], float(t["r"]), 0.6)
				_hit_all(t["p"], float(t["r"]), float(t["m"]), 0.3, 60.0)
				AudioManager.play_sfx("skill_strong", 0.02, 2.0)
				_shake(6.0)
		"rapid":
			if pl.is_dead:
				return true
			while int(t["n"]) > 0 and float(t["t"]) >= float(t["every"]):
				t["t"] = float(t["t"]) - float(t["every"])
				t["n"] = int(t["n"]) - 1
				var e: Variant = t["e"]
				if not is_instance_valid(e) or not e.is_active() or e.global_position.distance_to(pl.global_position) > float(t["reach"]):
					e = pl._find_nearest_enemy(pl._get_active_enemies(), float(t["reach"]) - 40.0)
					t["e"] = e
				if e != null:
					pl.facing = (e.global_position - pl.global_position).normalized()
					_hit(e, float(t["m"]), int(t["n"]) == 0, false, 20.0 if int(t["n"]) > 0 else 260.0)
				var side: Vector2 = pl.facing.orthogonal() * randf_range(-24.0, 24.0)
				_mark("jab", me() + Vector2(0, -26) + side, 95.0 if e == null else minf(190.0, e.global_position.distance_to(pl.global_position)), 0.13, {"d": pl.facing})
			return int(t["n"]) <= 0
		"vacuum":
			for e in foes(t["p"], float(t["r"])):
				var d: Vector2 = to_global(t["p"]) - e.global_position
				if not e.is_big() and e.move_speed > 0.0 and d.length() > 26.0:
					e._knockback_vel = d.normalized() * minf(430.0, d.length() * 6.0)
			if over:
				_mark("burst", t["p"], float(t["hr"]), 0.35)
				_hit_all(t["p"], float(t["hr"]), float(t["m"]), 0.35, 0.0)
				AudioManager.play_sfx("skill_spin", 0.05)
		"trap":
			if float(t["t"]) > 0.3 and foes(t["p"], float(t["touch"])).size() > 0:
				_mark("hole", t["p"], float(t["r"]), 0.5)
				_hit_all(t["p"], float(t["r"]), float(t["m"]), float(t["stun"]), 0.0)
				AudioManager.play_sfx("skill_strong", 0.1)
				_shake(5.0)
				return true
		"pendulum":
			if over:
				_mark("arc", t["p"], 0.0, 0.3, {"to": me()})
				_mark("ring", me(), float(t["r"]), 0.3)
				_hit_all(me(), float(t["r"]), float(t["m"]), 0.0, 170.0)
		"decoy":
			if over:
				_mark("burst", t["p"], float(t["r"]), 0.4)
				_hit_all(t["p"], float(t["r"]), float(t["m"]), 0.4, 240.0)
				AudioManager.play_sfx("skill_spin", 0.1)
		"stool":
			t["beat"] = float(t["beat"]) - delta
			if float(t["beat"]) <= 0.0:
				t["beat"] = 0.5
				if not pl.is_dead and me().distance_to(t["p"]) <= float(t["r"]) and pl.current_hp < pl.max_hp:
					var n := mini(pl.max_hp - pl.current_hp, maxi(1, int(float(pl.max_hp) * float(t["pct"]) * 0.005)))
					pl.current_hp += n
					pl.hp_changed.emit(pl.current_hp, pl.max_hp)
	return over


# ---------------- 絵
func _pic(id: String, at: Vector2, sz: float, rot: float = 0.0, col: Color = Color.WHITE, flat: float = 1.0) -> void:
	var tx := C.tex(id)
	if tx == null:
		return
	draw_set_transform(at, rot, Vector2(1.0, flat))
	draw_texture_rect(tx, Rect2(-sz * 0.5, -sz * 0.5, sz, sz), false, col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw() -> void:
	if pl == null or not is_instance_valid(pl):
		return
	var now := Time.get_ticks_msec() / 1000.0
	for t in things:
		var p: Vector2 = t["p"]
		var k := clampf(float(t["t"]) / float(t["sec"]), 0.0, 1.0)
		var a := minf(1.0, (float(t["sec"]) - float(t["t"])) * 2.0)
		match String(t["k"]):
			"chair":
				var q := p.lerp(t["to"], k)
				SOFT.blob(self, q, 34.0, Color(0.05, 0.04, 0.12, 0.6), 0.45)
				_pic("falling_chair", q + Vector2(0, -34.0 - 90.0 * sin(PI * k)), 84.0, k * 9.0)
			"stamp":
				draw_arc(p, float(t["r"]), 0.0, TAU, 40, Color("#d9626a", 0.5 + 0.4 * k), 4.0)
				draw_line(p - Vector2(float(t["r"]) * 0.85, 0), p + Vector2(float(t["r"]) * 0.85, 0), Color("#d9626a", 0.6), 3.0)
				draw_arc(p, float(t["r"]) * (1.0 - k) + 6.0, 0.0, TAU, 30, Color("#ffd98c", 0.9), 3.0)
				if k > 0.6:
					_pic("postmark_stamp", p + Vector2(0, -50.0 - 520.0 * (1.0 - smoothstep(0.6, 1.0, k))), 150.0)
			"vacuum":
				for i in range(4):
					var u := fposmod(1.0 - now * 1.6 + float(i) * 0.25, 1.0)
					draw_arc(p, float(t["r"]) * u + 14.0, now * 5.0 + i, now * 5.0 + i + 4.4, 34, Color(0.75, 0.88, 1.0, 0.65 * (1.0 - u)), 5.0)
				SOFT.blob(self, p, 80.0, Color(0.1, 0.08, 0.2, 0.7), 0.6)
			"trap":
				var on := minf(1.0, float(t["t"]) / 0.3)
				draw_set_transform(p, 0.0, Vector2(1.0, 0.55))
				draw_circle(Vector2.ZERO, float(t["touch"]) * 0.8 * on, Color(INK, 0.85 * a))
				draw_arc(Vector2.ZERO, float(t["touch"]) * 0.8 * on, 0.0, TAU, 34, Color("#e8c373", a), 5.0)
				draw_arc(Vector2.ZERO, float(t["r"]), 0.0, TAU, 44, Color("#e8c373", 0.22 * a), 3.0)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			"decoy":
				SOFT.blob(self, p, 40.0, Color(0.05, 0.04, 0.12, 0.6), 0.45)
				SOFT.blob(self, p + Vector2(0, -34), 90.0, Color(1.0, 0.85, 0.5, 0.4))
				_pic("kit_decoy_body", p + Vector2(0, -34), 92.0, sin(now * 7.0) * 0.08, Color(1, 1, 1, minf(1.0, a + 0.3)))
				draw_arc(p, float(t["r"]), -PI * 0.5, -PI * 0.5 + TAU * k, 44, Color("#ffd98c", 0.5), 3.0)
			"stool":
				SOFT.blob(self, p, float(t["r"]) * 1.25, Color(0.65, 0.95, 0.65, 0.34 * a), 0.7)
				draw_set_transform(p, 0.0, Vector2(1.0, 0.7))
				draw_arc(Vector2.ZERO, float(t["r"]), 0.0, TAU, 44, Color("#bfe8b0", 0.75 * a), 3.0)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				_pic("kit_stool_body", p + Vector2(0, -24), 78.0, 0.0, Color(1, 1, 1, a))
	var at := me()
	if light_t > 0.0:
		SOFT.blob(self, at + Vector2(0, -40), 135.0, Color(1.0, 0.78, 0.35, 0.42 * minf(1.0, light_t)))
	if not guard.is_empty():
		SOFT.blob(self, at + Vector2(0, -30), 90.0, Color(0.6, 0.8, 1.0, 0.45))
		_pic("umbrella", at + Vector2(0, -58), 150.0, now * 5.0)
		draw_arc(at + Vector2(0, -26), 62.0, -PI * 0.5, -PI * 0.5 + TAU * float(guard["t"]) / float(guard["sec"]), 40, Color("#bfe6ff"), 5.0)
	if shield > 0:
		var n := int(ceil(10.0 * float(shield) / float(shield_max)))
		for i in range(10):
			var q := at + Vector2(0, -24) + Vector2.from_angle(now * 1.4 + TAU * float(i) / 10.0) * Vector2(54, 40)
			draw_circle(q, 8.0, Color(INK, 0.9 if i < n else 0.25))
			if i < n:
				draw_circle(q, 6.0, Color("#d9a05a"))
				draw_circle(q + Vector2(-2, -2), 2.2, Color("#ffe9c0"))
	for m in marks:
		var u := float(m["t"]) / float(m["sec"])
		var f := 1.0 - u
		var p: Vector2 = m["p"]
		var r := float(m["r"])
		match String(m["k"]):
			"ring", "hole":
				if m["k"] == "hole":
					SOFT.blob(self, p, r * 1.1, Color(0.05, 0.04, 0.12, 0.8 * f), 0.6)
				draw_arc(p, r * smoothstep(0.0, 0.5, u), 0.0, TAU, 44, Color(CREAM, f), 7.0 * f + 1.0)
			"burst":
				SOFT.blob(self, p, r * (0.7 + 0.5 * u), Color(1.0, 0.86, 0.55, 0.6 * f))
				for i in range(12):
					var d := Vector2.from_angle(TAU * float(i) / 12.0 + 0.2)
					draw_line(p + d * r * u * 0.8, p + d * r * (0.35 + 0.65 * u), Color(CREAM, f), 5.0 * f + 1.0, true)
			"stamp":
				draw_circle(p, r, Color(0.75, 0.25, 0.3, 0.3 * f))
				draw_arc(p, r, 0.0, TAU, 44, Color("#d9626a", f), 8.0)
				draw_arc(p, r * 0.72, 0.0, TAU, 40, Color("#d9626a", f), 4.0)
				draw_line(p - Vector2(r, 0), p + Vector2(r, 0), Color("#d9626a", f), 5.0)
				_pic("postmark_stamp", p + Vector2(0, -50.0 - 130.0 * u), 150.0, 0.0, Color(1, 1, 1, f))
			"glow":
				SOFT.blob(self, p + Vector2(0, -34), r * (0.6 + 0.6 * u), Color(1.0, 0.85, 0.5, 0.8 * f))
			"pop":
				draw_arc(p, r * u, 0.0, TAU, 30, Color("#ffd34d", f), 8.0 * f + 1.0)
				_pic("kit_cap_body", p + Vector2(60.0 * u, -120.0 * u), 34.0, u * 12.0, Color(1, 1, 1, f))
			"opener", "jab":
				var d: Vector2 = m["d"]
				var a0 := p + Vector2(0, -26.0 if m["k"] == "opener" else 0.0)
				var n := d.orthogonal() * (13.0 if m["k"] == "opener" else 7.0) * f
				var tip := a0 + d * r * minf(1.0, 0.5 + u * 1.5)
				draw_colored_polygon(PackedVector2Array([a0 + d * 20.0, a0.lerp(tip, 0.75) + n * 1.5, tip + d * 14.0, a0.lerp(tip, 0.75) - n * 1.5]), Color(INK, 0.7 * f))
				draw_colored_polygon(PackedVector2Array([a0 + d * 24.0, a0.lerp(tip, 0.75) + n, tip + d * 8.0, a0.lerp(tip, 0.75) - n]), Color("#ffe08a" if m["k"] == "opener" else "#fffaf0", f))
			"arc":
				var b: Vector2 = m["to"]
				var c := (p + b) * 0.5 + Vector2(0, -150)
				var pts := PackedVector2Array()
				for i in range(15):
					var v := float(i) / 14.0
					pts.append(p.lerp(c, v).lerp(c.lerp(b, v), v) + Vector2(0, -26))
				draw_polyline(pts, Color("#e8c373", f), 5.0 * f + 1.0, true)
			"bolt":
				var src: PackedVector2Array = m["pts"]
				var pts := PackedVector2Array([src[0]])
				for i in range(src.size() - 1):
					var n := (src[i + 1] - src[i]).orthogonal().normalized()
					for j in range(1, 6):
						var side := (float((i * 7 + j * 5) % 5) - 2.0) * 8.0
						pts.append(src[i].lerp(src[i + 1], float(j) / 6.0) + n * side)
					pts.append(src[i + 1])
				draw_polyline(pts, Color(0.5, 0.7, 1.0, 0.45 * f), 13.0, true)
				draw_polyline(pts, Color(1.0, 0.98, 0.85, f), 4.0, true)
