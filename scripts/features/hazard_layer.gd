extends Node2D
## 地面の予告、飛ぶ物、落ちてくる物をまとめて扱う層。座標はすべて世界の座標(親が原点のずれを直す)。
## 当たる範囲は、必ず先に形で見せてから当てる。

const C := preload("res://scripts/systems/content.gd")

var main: Node
var shots: Array[Dictionary] = []
var drops: Array[Dictionary] = []
var lines: Array[Dictionary] = []
var dates: Array[Dictionary] = []
var waves: Array[Dictionary] = []        # 広がる輪。輪の線の上だけ当たる
var patches: Array[Dictionary] = []      # 地面に残る物 { p, r, life, kind, sp, se, b }
var sweeps: Array[Dictionary] = []       # 回る腕 { p, a, w, len, warn, sec, dmg }
var pulls: Array[Dictionary] = []        # 引き寄せる渦
var marks: Array[Dictionary] = []        # 当たらない合図。縮む輪、鏡の構え
var owner_now: int = 0                   # 今、予告を出している敵。倒すと、まだ出ていない分が消える
var on_slide: bool = false
var kit: Node2D                          # 主人公の入れ替えた技(kit_layer.gd)
var _patch_t: float = 0.0
var _date_timer: float = 0.0


func clear() -> void:
	shots.clear()
	drops.clear()
	lines.clear()
	dates.clear()
	waves.clear()
	patches.clear()
	sweeps.clear()
	pulls.clear()
	marks.clear()
	if kit != null:
		kit.clear()
	queue_redraw()


## その敵が出した予告のうち、まだ当たり始めていない物と、本人が動かしている物を消す
func drop_owner(id: int) -> void:
	if id == 0:
		return
	for i in range(shots.size() - 1, -1, -1):
		if int(shots[i].get("own", 0)) == id and (float(shots[i]["warn"]) > 0.0 or float(shots[i].get("wait", 0.0)) > 0.0):
			shots.remove_at(i)
	for i in range(drops.size() - 1, -1, -1):
		if int(drops[i].get("own", 0)) == id and float(drops[i]["after"]) < 0.0:
			drops.remove_at(i)
	for i in range(waves.size() - 1, -1, -1):
		if int(waves[i].get("own", 0)) == id and float(waves[i].get("wait", 0.0)) > 0.0:
			waves.remove_at(i)
	for list in [lines, sweeps, pulls, marks]:
		for i in range(list.size() - 1, -1, -1):
			if int(list[i].get("own", 0)) == id:
				list.remove_at(i)


## 回る腕。warn 秒は動かず、回る向きを見せる
func add_sweep(p: Vector2, ang: float, spin: float, length: float, warn: float, sec: float, dmg: int) -> void:
	sweeps.append({"p": p, "a": ang, "w": spin, "len": length, "warn": warn, "all": warn, "sec": sec, "dmg": dmg, "rest": 0.0, "own": owner_now})


## 少し待ってから広がる輪
func add_wave_wait(p: Vector2, max_r: float, speed: float, wait: float, dmg: int) -> void:
	waves.append({"p": p, "r": 20.0, "max": max_r, "v": speed, "dmg": dmg, "hit": false, "wait": wait, "all": wait, "own": owner_now})


## 外から縮んでくる輪
func add_wave_in(p: Vector2, from_r: float, speed: float, wait: float, dmg: int) -> void:
	waves.append({"p": p, "r": from_r, "max": from_r, "v": -speed, "dmg": dmg, "hit": false, "wait": wait, "all": wait, "own": owner_now})


func add_pull(p: Vector2, r: float, wait: float, sec: float, speed: float) -> void:
	pulls.append({"p": p, "r": r, "wait": wait, "life": sec, "v": speed, "own": owner_now})


func add_mark(p: Vector2, r: float, sec: float, kind: String = "") -> void:
	marks.append({"p": p, "r": r, "t": 0.0, "sec": sec, "kind": kind, "own": owner_now})


## 熱い床。上にいる間、少しずつ痛い
func add_hot(p: Vector2, r: float, sec: float, dmg: int) -> void:
	add_patch(p, r, sec, "hot", false, false)
	patches[-1]["dmg"] = dmg


## 敵の弾。pos は画面側の座標。
func add_shot(pos: Vector2, vel: Vector2, dmg: int, radius: float, life: float, kind: String) -> void:
	shots.append({"p": to_local(pos), "v": vel, "dmg": dmg, "r": radius, "life": life, "kind": kind, "warn": 0.0, "bounces": 0, "rect": Rect2(), "path": PackedVector2Array()})


## 細かく決められる弾。text / tex / low(低い弾は突進で越えられる)/ homing / wait
func add_shot2(o: Dictionary) -> void:
	var s := {"own": owner_now, "p": Vector2.ZERO, "v": Vector2.ZERO, "dmg": 1, "r": 13.0, "life": 1.5, "kind": "plain", "warn": 0.0, "bounces": 0, "rect": Rect2(), "path": PackedVector2Array(), "wait": 0.0, "low": false, "homing": 0.0, "text": "", "tex": ""}
	s.merge(o, true)
	shots.append(s)


func add_wave(p: Vector2, max_r: float, speed: float, dmg: int) -> void:
	waves.append({"p": p, "r": 20.0, "max": max_r, "v": speed, "dmg": dmg, "hit": false})


## 地面に残る物。sp: 主人公が遅くなる / se: 敵が遅くなる
func add_patch(p: Vector2, r: float, sec: float, kind: String, sp: bool, se: bool) -> void:
	if patches.size() > 40:
		patches.pop_front()
	patches.append({"p": p, "b": p, "r": r, "life": sec, "kind": kind, "sp": sp, "se": se})


## アイロンが通った跡。主人公が速く滑れる
func add_slide(a: Vector2, b: Vector2, sec: float, foes: bool = false) -> void:
	patches.append({"p": a, "b": b, "r": 34.0, "life": sec, "kind": "slide", "sp": false, "se": foes})


## 回転斬りでこすると、しみや水たまりが小さくなる
func scrub(p: Vector2, r: float) -> void:
	for q in patches:
		if String(q["kind"]) in ["stain", "water", "glue", "grass"] and p.distance_to(q["p"]) <= r + float(q["r"]):
			q["r"] = float(q["r"]) * 0.4
			q["life"] = minf(float(q["life"]), 0.8)


## 残った荷物を強く打つと、近くの敵へ飛ぶ
func kick_bags(p: Vector2, dmg: int) -> int:
	var n := 0
	for i in range(patches.size() - 1, -1, -1):
		if String(patches[i]["kind"]) != "bag" or p.distance_to(patches[i]["p"]) > 190.0:
			continue
		var from: Vector2 = patches[i]["p"]
		patches.remove_at(i)
		var best: Node2D = null
		for e in main.spawner.get_active_enemies():
			if best == null or to_local(e.global_position).distance_to(from) < to_local(best.global_position).distance_to(from):
				best = e
		if best != null and to_local(best.global_position).distance_to(from) < 420.0:
			best.take_damage(dmg, (best.global_position - to_global(from)).normalized() * 200.0, false, false)
			n += 1
	return n


## 壁で跳ねる弾。跳ねる線を warn 秒のあいだ先に見せる。
func add_bounce(world_pos: Vector2, vel: Vector2, dmg: int, radius: float, bounces: int, rect: Rect2, warn: float, kind: String) -> void:
	var path := PackedVector2Array([world_pos])
	var p := world_pos
	var v := vel
	var total := 0.0
	for i in range(bounces + 1):
		var t := _time_to_wall(p, v, rect)
		p += v * t
		total += t
		path.append(p)
		v = _reflect(p, v, rect)
	shots.append({"p": world_pos, "v": vel, "dmg": dmg, "r": radius, "life": total, "kind": kind, "warn": warn, "bounces": bounces, "rect": rect, "path": path})


static func _time_to_wall(p: Vector2, v: Vector2, r: Rect2) -> float:
	var t := 9.0
	if absf(v.x) > 0.01:
		t = minf(t, maxf(0.0, ((r.end.x if v.x > 0.0 else r.position.x) - p.x) / v.x))
	if absf(v.y) > 0.01:
		t = minf(t, maxf(0.0, ((r.end.y if v.y > 0.0 else r.position.y) - p.y) / v.y))
	return t


static func _reflect(p: Vector2, v: Vector2, r: Rect2) -> Vector2:
	var o := v
	if (p.x >= r.end.x - 0.6 and v.x > 0.0) or (p.x <= r.position.x + 0.6 and v.x < 0.0):
		o.x = -o.x
	if (p.y >= r.end.y - 0.6 and v.y > 0.0) or (p.y <= r.position.y + 0.6 and v.y < 0.0):
		o.y = -o.y
	return o


## 影の後に落ちてくる物。player_dmg / enemy_dmg が0なら当たらない。
func add_drop(world_pos: Vector2, radius: float, warn: float, player_dmg: int, enemy_dmg: int, tex: String, landed: Callable = Callable()) -> void:
	drops.append({"p": world_pos, "r": radius, "t": 0.0, "warn": warn, "pd": player_dmg, "ed": enemy_dmg, "tex": tex, "cb": landed, "after": -1.0, "own": owner_now})


## 床の縫い目。warn 秒後に、その線の上だけ当たる。
func add_line(a: Vector2, b: Vector2, width: float, warn: float, dmg: int) -> void:
	lines.append({"a": a, "b": b, "w": width, "t": 0.0, "warn": warn, "dmg": dmg, "own": owner_now})


## 消印の日付。上に乗った敵が遅くなる。
func add_date(pos: Vector2, radius: float, sec: float) -> void:
	dates.append({"p": to_local(pos), "r": radius, "life": sec})


func _physics_process(delta: float) -> void:
	if main == null or (shots.is_empty() and drops.is_empty() and lines.is_empty() and dates.is_empty() and waves.is_empty() and patches.is_empty() and sweeps.is_empty() and pulls.is_empty() and marks.is_empty()):
		on_slide = false
		return
	delta *= float(main.foe_time())
	var pl: Node2D = main.player
	var pp: Vector2 = main.get_player_world_pos()
	var body: float = 14.0 * float(pl.body_scale)
	var i := shots.size() - 1
	while i >= 0:
		var s := shots[i]
		if float(s["warn"]) > 0.0:
			s["warn"] = float(s["warn"]) - delta
		elif float(s.get("wait", 0.0)) > 0.0:
			s["wait"] = float(s["wait"]) - delta
			s["life"] = float(s["life"]) - delta
		else:
			var rect: Rect2 = s["rect"]
			if float(s.get("homing", 0.0)) > 0.0:
				var want: Vector2 = (pp - Vector2(s["p"])).normalized() * Vector2(s["v"]).length()
				s["v"] = Vector2(s["v"]).move_toward(want, float(s["homing"]) * delta)
			if s.has("acc"):
				s["v"] = Vector2(s["v"]) + Vector2(s["acc"]) * delta
			var v: Vector2 = s["v"]
			var np: Vector2 = Vector2(s["p"]) + v * delta
			if rect.has_area() and not rect.has_point(np):
				if int(s["bounces"]) <= 0:
					s["life"] = 0.0
				else:
					s["bounces"] = int(s["bounces"]) - 1
					np = np.clamp(rect.position, rect.end)
					s["v"] = _reflect(np, v, rect)
					AudioManager.play_sfx("umbrella_signal", 0.1, -10.0)
			s["p"] = np
			s["life"] = float(s["life"]) - delta
			if np.distance_to(pp) <= float(s["r"]) + body and not pl.is_dead and not (bool(s.get("low", false)) and pl._dash_timer > 0.0):
				pl.take_damage(int(s["dmg"]))
				s["life"] = 0.0
			if float(s["life"]) <= 0.0:
				shots.remove_at(i)
		i -= 1
	i = drops.size() - 1
	while i >= 0:
		var d := drops[i]
		d["t"] = float(d["t"]) + delta
		if float(d["after"]) < 0.0 and float(d["t"]) >= float(d["warn"]):
			d["after"] = 0.35
			_land(d, pp, body)
		elif float(d["after"]) >= 0.0:
			d["after"] = float(d["after"]) - delta
			if float(d["after"]) <= 0.0:
				drops.remove_at(i)
		i -= 1
	i = lines.size() - 1
	while i >= 0:
		var l := lines[i]
		l["t"] = float(l["t"]) + delta
		if float(l["t"]) >= float(l["warn"]):
			var q := Geometry2D.get_closest_point_to_segment(pp, l["a"], l["b"])
			if q.distance_to(pp) <= float(l["w"]) * 0.5 + body and not pl.is_dead:
				pl.take_damage(int(l["dmg"]))
			if int(l.get("ed", 0)) > 0:
				for e in main.spawner.get_active_enemies():
					var ep := to_local(e.global_position)
					if Geometry2D.get_closest_point_to_segment(ep, l["a"], l["b"]).distance_to(ep) <= float(l["w"]) * 0.5 + 12.0:
						e.take_damage(int(l["ed"]), Vector2.ZERO, false, false)
			lines.remove_at(i)
		i -= 1
	_date_timer -= delta
	i = dates.size() - 1
	while i >= 0:
		dates[i]["life"] = float(dates[i]["life"]) - delta
		if float(dates[i]["life"]) <= 0.0:
			dates.remove_at(i)
		i -= 1
	if _date_timer <= 0.0 and not dates.is_empty():
		_date_timer = 0.25
		for e in main.spawner.get_active_enemies():
			for d2 in dates:
				if to_local(e.global_position).distance_to(d2["p"]) <= float(d2["r"]):
					e.slow_timer = 0.4
	i = waves.size() - 1
	while i >= 0:
		var w := waves[i]
		if float(w.get("wait", 0.0)) > 0.0:
			w["wait"] = float(w["wait"]) - delta
			i -= 1
			continue
		w["r"] = float(w["r"]) + float(w["v"]) * delta
		if not bool(w["hit"]) and absf(pp.distance_to(w["p"]) - float(w["r"])) <= 12.0 + body * 0.5 and not pl.is_dead and pl._dash_timer <= 0.0:
			w["hit"] = true
			pl.take_damage(int(w["dmg"]))
		if float(w["r"]) >= float(w["max"]) or float(w["r"]) < 16.0:
			waves.remove_at(i)
		i -= 1
	i = sweeps.size() - 1
	while i >= 0:
		var w := sweeps[i]
		if float(w["warn"]) > 0.0:
			w["warn"] = float(w["warn"]) - delta
		else:
			w["a"] = float(w["a"]) + float(w["w"]) * delta
			w["sec"] = float(w["sec"]) - delta
			w["rest"] = float(w["rest"]) - delta
			var tip: Vector2 = Vector2(w["p"]) + Vector2.from_angle(float(w["a"])) * float(w["len"])
			if float(w["rest"]) <= 0.0 and Geometry2D.get_closest_point_to_segment(pp, w["p"], tip).distance_to(pp) <= 13.0 + body * 0.7 and not pl.is_dead:
				w["rest"] = 0.8
				pl.take_damage(int(w["dmg"]))
			if float(w["sec"]) <= 0.0:
				sweeps.remove_at(i)
		i -= 1
	i = pulls.size() - 1
	while i >= 0:
		var u := pulls[i]
		if float(u["wait"]) > 0.0:
			u["wait"] = float(u["wait"]) - delta
		else:
			u["life"] = float(u["life"]) - delta
			var to: Vector2 = Vector2(u["p"]) - pp
			if to.length() < float(u["r"]) and to.length() > 20.0 and not pl.is_dead and pl._dash_timer <= 0.0:
				pl.move_and_collide(to.normalized() * float(u["v"]) * delta)
			if float(u["life"]) <= 0.0:
				pulls.remove_at(i)
		i -= 1
	i = marks.size() - 1
	while i >= 0:
		marks[i]["t"] = float(marks[i]["t"]) + delta
		if float(marks[i]["t"]) >= float(marks[i]["sec"]):
			marks.remove_at(i)
		i -= 1
	on_slide = false
	_patch_t -= delta
	var beat := _patch_t <= 0.0
	if beat:
		_patch_t = 0.2
	i = patches.size() - 1
	while i >= 0:
		var q := patches[i]
		q["life"] = float(q["life"]) - delta
		if float(q["life"]) <= 0.0:
			patches.remove_at(i)
			i -= 1
			continue
		if q["kind"] == "slide":
			on_slide = on_slide or Geometry2D.get_closest_point_to_segment(pp, q["p"], q["b"]).distance_to(pp) <= float(q["r"]) + 8.0
			if beat and bool(q["se"]):
				for e in main.spawner.get_active_enemies():
					var sp := to_local(e.global_position)
					if Geometry2D.get_closest_point_to_segment(sp, q["p"], q["b"]).distance_to(sp) <= float(q["r"]) + 6.0:
						e.apply_stun(0.35)   # 滑って、立てない
		elif q["kind"] == "shirt":
			if pp.distance_to(q["p"]) <= float(q["r"]) and pl.velocity.length() > 30.0:
				pl.shove(pl.facing * 420.0, 0.16)
				q["life"] = 0.0
		elif q["kind"] == "hot":
			if beat and pp.distance_to(q["p"]) <= float(q["r"]) and not pl.is_dead and pl._dash_timer <= 0.0:
				pl.take_damage(int(q["dmg"]))
		elif beat:
			if bool(q["sp"]) and pp.distance_to(q["p"]) <= float(q["r"]):
				pl.apply_slow(0.3)
			if bool(q["se"]) or q["kind"] == "mat":
				for e in main.spawner.get_active_enemies():
					var ep := to_local(e.global_position)
					if ep.distance_to(q["p"]) <= float(q["r"]):
						if q["kind"] == "mat":
							e.push_away(to_global(q["p"]), 420.0)
						else:
							e.slow_timer = 0.4
		i -= 1
	queue_redraw()


func _land(d: Dictionary, pp: Vector2, body: float) -> void:
	var p: Vector2 = d["p"]
	AudioManager.play_sfx("plate_break" if String(d["tex"]) == "event_plate" else "hit", 0.1, -4.0)
	if p.distance_to(pp) < 700.0:
		main.trigger_camera_shake(3.0, 0.1)
	if int(d["pd"]) > 0 and p.distance_to(pp) <= float(d["r"]) + body and not main.player.is_dead and not main.features.life.guard_drop():
		main.player.take_damage(int(d["pd"]))
	if int(d["ed"]) > 0:
		for e in main.spawner.get_active_enemies():
			if to_local(e.global_position).distance_to(p) <= float(d["r"]) + 10.0:
				e.take_damage(int(d["ed"]), Vector2.ZERO, false, false)
	if d["cb"].is_valid():
		d["cb"].call(p)


func _draw() -> void:
	var ink := Color("#1d1a26")
	for d2 in dates:
		var a := clampf(float(d2["life"]), 0.0, 1.0)
		draw_arc(d2["p"], float(d2["r"]), 0.0, TAU, 32, Color("#a8434b", 0.8 * a), 4.0)
		draw_line(Vector2(d2["p"]) - Vector2(float(d2["r"]) * 0.9, 0), Vector2(d2["p"]) + Vector2(float(d2["r"]) * 0.9, 0), Color("#a8434b", 0.6 * a), 3.0)
	for q in patches:
		var a := clampf(float(q["life"]), 0.0, 1.0)
		var c := Color(String({"water": "#6fa6c4", "stain": "#8a5a6a", "glue": "#e6e2c8", "grass": "#7f9b6a", "slide": "#a9c4dc", "mat": "#7a9a62", "shirt": "#fbf7ea", "bag": "#a06a3e", "carpet": "#a8434b", "cards": "#fbf7ea", "dark": "#2a2340", "cut": "#1d1a26", "mist": "#fbf7ea", "coin": "#e8c373", "doorway": "#e8c373", "hot": "#e8743a"}.get(q["kind"], "#fbf7ea")))
		if q["kind"] == "slide":
			draw_line(q["p"], q["b"], Color(c, 0.75 * a), float(q["r"]) * 2.0)
			draw_dashed_line(q["p"], q["b"], Color(1, 1, 1, 0.9 * a), 4.0, 26.0)
		elif q["kind"] in ["shirt", "bag"]:
			var tx := C.tex("en_iron_02" if q["kind"] == "shirt" else "en_desert_04")
			if tx != null:
				draw_texture_rect(tx, Rect2(Vector2(q["p"]) + Vector2(-32, -30 if q["kind"] == "shirt" else -54), Vector2(64, 34 if q["kind"] == "shirt" else 64)), false, Color(1, 1, 1, a))
		else:
			draw_set_transform(q["p"], 0.0, Vector2.ONE)
			draw_circle(Vector2.ZERO, float(q["r"]), Color(c, 0.42 * a))
			draw_arc(Vector2.ZERO, float(q["r"]), 0.0, TAU, 30, Color(c.darkened(0.35), 0.8 * a), 3.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for u in pulls:
		var now := Time.get_ticks_msec() / 1000.0
		for j in range(5):
			var k := fposmod(1.0 - now * 1.1 + 0.2 * j, 1.0)
			draw_arc(u["p"], float(u["r"]) * k + 10.0, now * 3.0 + j, now * 3.0 + j + 4.6, 40, Color("#b9a4e8", 0.7 * (1.0 - k)), 5.0)
	for m in marks:
		var k := clampf(float(m["t"]) / float(m["sec"]), 0.0, 1.0)
		if m["kind"] == "mirror":
			draw_circle(m["p"], float(m["r"]), Color(0.55, 0.8, 1.0, 0.22))
			draw_arc(m["p"], float(m["r"]), 0.0, TAU, 40, Color("#e8f6ff"), 8.0)
			draw_arc(m["p"], float(m["r"]), -PI * 0.5, -PI * 0.5 + TAU * (1.0 - k), 40, Color("#4f9fe0"), 5.0)
		else:
			draw_circle(m["p"], float(m["r"]), Color(0.65, 0.2, 0.25, 0.12 + 0.2 * k))
			draw_arc(m["p"], float(m["r"]) * (1.6 - 0.6 * k), 0.0, TAU, 32, Color("#fff4d8"), 3.0)
			draw_arc(m["p"], float(m["r"]), 0.0, TAU, 32, Color("#a8434b"), 4.0)
	for w in sweeps:
		var c: Vector2 = w["p"]
		var ang := float(w["a"])
		var tip := c + Vector2.from_angle(ang) * float(w["len"])
		if float(w["warn"]) > 0.0:
			var k := 1.0 - float(w["warn"]) / float(w["all"])
			var span := clampf(float(w["w"]) * float(w["sec"]), -TAU, TAU)
			var fan := PackedVector2Array([c])
			for j in range(25):
				fan.append(c + Vector2.from_angle(ang + span * 0.98 * j / 24.0) * float(w["len"]))
			draw_colored_polygon(fan, Color(0.65, 0.2, 0.25, 0.12 + 0.12 * k))
			draw_line(c, tip, Color("#fff4d8", 0.85), 12.0)
			draw_line(c, c.lerp(tip, k), Color("#a8434b"), 6.0)
			for j in range(3):   # 回る向きの矢印
				var b := ang + signf(float(w["w"])) * (0.25 + 0.3 * j + 0.2 * k)
				var q := c + Vector2.from_angle(b) * float(w["len"]) * 0.72
				var f := Vector2.from_angle(b + signf(float(w["w"])) * PI * 0.5)
				draw_colored_polygon(PackedVector2Array([q + f * 15.0, q - f * 7.0 + f.orthogonal() * 12.0, q - f * 7.0 - f.orthogonal() * 12.0]), Color("#fff4d8"))
		else:
			for j in range(4):
				var b := ang - signf(float(w["w"])) * 0.09 * (j + 1)
				draw_line(c, c + Vector2.from_angle(b) * float(w["len"]), Color("#a8434b", 0.3 - 0.06 * j), 16.0)
			draw_line(c, tip, ink, 24.0)
			draw_line(c, tip, Color("#fff4d8"), 16.0)
			draw_line(c, tip, Color("#a8434b"), 6.0)
			draw_circle(tip, 13.0, Color("#a8434b"))
	for w in waves:
		if float(w.get("wait", 0.0)) > 0.0:
			var k := 1.0 - float(w["wait"]) / float(w["all"])
			if float(w["v"]) < 0.0:
				draw_arc(w["p"], float(w["r"]), 0.0, TAU, 48, Color("#fff4d8", 0.6), 9.0)
				draw_arc(w["p"], float(w["r"]), -PI * 0.5, -PI * 0.5 + TAU * k, 48, Color("#a8434b"), 6.0)
				for j in range(8):
					var f := Vector2.from_angle(TAU * j / 8.0)
					var q := Vector2(w["p"]) + f * (float(w["r"]) - 24.0 - 10.0 * k)
					draw_colored_polygon(PackedVector2Array([q - f * 13.0, q + f * 6.0 + f.orthogonal() * 10.0, q + f * 6.0 - f.orthogonal() * 10.0]), Color("#fff4d8", 0.9))
			else:
				draw_arc(w["p"], float(w["max"]), 0.0, TAU, 48, Color("#fff4d8", 0.35), 3.0)
				draw_circle(w["p"], 46.0 * k, Color(0.65, 0.2, 0.25, 0.4))
				draw_arc(w["p"], 46.0, 0.0, TAU, 30, Color("#fff4d8"), 4.0)
			continue
		draw_arc(w["p"], float(w["r"]), 0.0, TAU, 48, Color("#fff4d8"), 12.0)
		draw_arc(w["p"], float(w["r"]), 0.0, TAU, 48, Color("#a8434b"), 6.0)
	for l in lines:
		var k := clampf(float(l["t"]) / float(l["warn"]), 0.0, 1.0)
		var a: Vector2 = l["a"]
		var b: Vector2 = l["b"]
		draw_line(a, b, Color(0.65, 0.2, 0.25, 0.16 + 0.3 * k), float(l["w"]))
		draw_dashed_line(a, b, Color("#fff4d8"), 5.0, 22.0)
		draw_line(a, a.lerp(b, k), Color("#a8434b"), 4.0)
	for d in drops:
		var k := clampf(float(d["t"]) / float(d["warn"]), 0.0, 1.0)
		var p: Vector2 = d["p"]
		if float(d["after"]) < 0.0:
			draw_circle(p, float(d["r"]), Color(0.08, 0.07, 0.12, 0.15 + 0.4 * k))
			draw_arc(p, float(d["r"]), 0.0, TAU, 32, Color("#fff4d8") if int(d["pd"]) > 0 else ink, 3.0)
			draw_arc(p, float(d["r"]) * (1.0 - k) + 4.0, 0.0, TAU, 24, Color("#a8434b"), 3.0)
		elif String(d["tex"]) == "":
			var f := clampf(float(d["after"]) / 0.35, 0.0, 1.0)
			draw_circle(p, float(d["r"]), Color(1.0, 0.93, 0.78, 0.55 * f))
			draw_arc(p, float(d["r"]) * (1.25 - 0.3 * f), 0.0, TAU, 32, Color("#a8434b", f), 9.0 * f + 1.0)
		var tx := C.tex(String(d["tex"]))
		if tx != null and k > 0.55:
			var h := 520.0 * (1.0 - smoothstep(0.55, 1.0, k))
			var sz := float(d["r"]) * 2.1
			draw_texture_rect(tx, Rect2(p + Vector2(-sz * 0.5, -sz * 0.72 - h), Vector2(sz, sz)), false, Color(1, 1, 1, smoothstep(0.55, 0.7, k)))
	for s in shots:
		var p: Vector2 = s["p"]
		if float(s["warn"]) > 0.0:
			var path: PackedVector2Array = s["path"]
			for j in range(path.size() - 1):
				draw_dashed_line(path[j], path[j + 1], Color("#fff4d8", 0.9), 4.0, 16.0)
			continue
		if String(s["kind"]) == "ghost":
			var bk := -Vector2(s["v"]).normalized()
			for j in range(4):
				draw_circle(p + bk * 11.0 * (j + 1), float(s["r"]) * (0.85 - 0.16 * j), Color("#8f78c8", 0.5 - 0.1 * j))
			draw_circle(p, float(s["r"]), Color("#efe6ff"))
			draw_arc(p, float(s["r"]), 0.0, TAU, 20, Color("#6d4fb0"), 4.0)
		elif String(s["kind"]) == "egg":
			var t := C.tex("boiled_egg")
			if t != null:
				draw_texture_rect(t, Rect2(p - Vector2(30, 30), Vector2(60, 60)), false)
		elif float(s.get("wait", 0.0)) > 0.0:
			draw_arc(p, float(s["r"]) * 0.7, 0.0, TAU, 16, Color("#a8434b", 0.7), 3.0)
		elif String(s.get("text", "")) != "":
			var fw := ThemeDB.fallback_font.get_string_size(String(s["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
			draw_circle(p, float(s["r"]), Color("#fff4d8"))
			draw_arc(p, float(s["r"]), 0.0, TAU, 20, Color("#a8434b"), 3.0)
			draw_string_outline(ThemeDB.fallback_font, p + Vector2(-fw * 0.5, 9), String(s["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 8, Color("#fff4d8"))
			draw_string(ThemeDB.fallback_font, p + Vector2(-fw * 0.5, 9), String(s["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, ink)
		else:
			draw_circle(p, float(s["r"]), Color("#fff4d8"))
			draw_arc(p, float(s["r"]), 0.0, TAU, 20, Color("#a8434b"), 4.0)
			draw_line(p + Vector2(4, 0), p + Vector2(4, -14), ink, 3.0)
