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
var on_slide: bool = false
var _patch_t: float = 0.0
var _date_timer: float = 0.0


func clear() -> void:
	shots.clear()
	drops.clear()
	lines.clear()
	dates.clear()
	waves.clear()
	patches.clear()
	queue_redraw()


## 敵の弾。pos は画面側の座標。
func add_shot(pos: Vector2, vel: Vector2, dmg: int, radius: float, life: float, kind: String) -> void:
	shots.append({"p": to_local(pos), "v": vel, "dmg": dmg, "r": radius, "life": life, "kind": kind, "warn": 0.0, "bounces": 0, "rect": Rect2(), "path": PackedVector2Array()})


## 細かく決められる弾。text / tex / low(低い弾は突進で越えられる)/ homing / wait
func add_shot2(o: Dictionary) -> void:
	var s := {"p": Vector2.ZERO, "v": Vector2.ZERO, "dmg": 1, "r": 13.0, "life": 1.5, "kind": "plain", "warn": 0.0, "bounces": 0, "rect": Rect2(), "path": PackedVector2Array(), "wait": 0.0, "low": false, "homing": 0.0, "text": "", "tex": ""}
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
	drops.append({"p": world_pos, "r": radius, "t": 0.0, "warn": warn, "pd": player_dmg, "ed": enemy_dmg, "tex": tex, "cb": landed, "after": -1.0})


## 床の縫い目。warn 秒後に、その線の上だけ当たる。
func add_line(a: Vector2, b: Vector2, width: float, warn: float, dmg: int) -> void:
	lines.append({"a": a, "b": b, "w": width, "t": 0.0, "warn": warn, "dmg": dmg})


## 消印の日付。上に乗った敵が遅くなる。
func add_date(pos: Vector2, radius: float, sec: float) -> void:
	dates.append({"p": to_local(pos), "r": radius, "life": sec})


func _physics_process(delta: float) -> void:
	if main == null or (shots.is_empty() and drops.is_empty() and lines.is_empty() and dates.is_empty() and waves.is_empty() and patches.is_empty()):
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
		w["r"] = float(w["r"]) + float(w["v"]) * delta
		if not bool(w["hit"]) and absf(pp.distance_to(w["p"]) - float(w["r"])) <= 12.0 + body * 0.5 and not pl.is_dead and pl._dash_timer <= 0.0:
			w["hit"] = true
			pl.take_damage(int(w["dmg"]))
		if float(w["r"]) >= float(w["max"]):
			waves.remove_at(i)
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
		var c := Color(String({"water": "#6fa6c4", "stain": "#8a5a6a", "glue": "#e6e2c8", "grass": "#7f9b6a", "slide": "#a9c4dc", "mat": "#7a9a62", "shirt": "#fbf7ea", "bag": "#a06a3e", "carpet": "#a8434b", "cards": "#fbf7ea", "dark": "#2a2340", "cut": "#1d1a26", "mist": "#fbf7ea", "coin": "#e8c373", "doorway": "#e8c373"}.get(q["kind"], "#fbf7ea")))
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
	for w in waves:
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
		if String(s["kind"]) == "egg":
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
