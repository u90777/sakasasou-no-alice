extends Node2D
## 地面の予告、飛ぶ物、落ちてくる物をまとめて扱う層。座標はすべて世界の座標(親が原点のずれを直す)。
## 当たる範囲は、必ず先に形で見せてから当てる。

const C := preload("res://scripts/systems/content.gd")

var main: Node
var shots: Array[Dictionary] = []
var drops: Array[Dictionary] = []
var lines: Array[Dictionary] = []
var dates: Array[Dictionary] = []
var _date_timer: float = 0.0


func clear() -> void:
	shots.clear()
	drops.clear()
	lines.clear()
	dates.clear()
	queue_redraw()


## 敵の弾。pos は画面側の座標。
func add_shot(pos: Vector2, vel: Vector2, dmg: int, radius: float, life: float, kind: String) -> void:
	shots.append({"p": to_local(pos), "v": vel, "dmg": dmg, "r": radius, "life": life, "kind": kind, "warn": 0.0, "bounces": 0, "rect": Rect2(), "path": PackedVector2Array()})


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
	if main == null or (shots.is_empty() and drops.is_empty() and lines.is_empty() and dates.is_empty()):
		return
	var pl: Node2D = main.player
	var pp: Vector2 = main.get_player_world_pos()
	var body: float = 14.0 * float(pl.body_scale)
	var i := shots.size() - 1
	while i >= 0:
		var s := shots[i]
		if float(s["warn"]) > 0.0:
			s["warn"] = float(s["warn"]) - delta
		else:
			var rect: Rect2 = s["rect"]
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
			if np.distance_to(pp) <= float(s["r"]) + body and not pl.is_dead:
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
	queue_redraw()


func _land(d: Dictionary, pp: Vector2, body: float) -> void:
	var p: Vector2 = d["p"]
	AudioManager.play_sfx("plate_break" if String(d["tex"]) == "event_plate" else "hit", 0.1, -4.0)
	if p.distance_to(pp) < 700.0:
		main.trigger_camera_shake(3.0, 0.1)
	if int(d["pd"]) > 0 and p.distance_to(pp) <= float(d["r"]) + body and not main.player.is_dead:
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
		else:
			draw_circle(p, float(s["r"]), Color("#fff4d8"))
			draw_arc(p, float(s["r"]), 0.0, TAU, 20, Color("#a8434b"), 4.0)
			draw_line(p + Vector2(4, 0), p + Vector2(4, -14), ink, 3.0)
