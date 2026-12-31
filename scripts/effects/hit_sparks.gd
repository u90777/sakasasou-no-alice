extends Node2D
## 攻撃命中時の火花・衝撃波リング・足元の砂煙を軽量な2D描画で演出するエフェクト管理ノード。
## パーティクルは固定配列で再利用し、GCや負荷スパイクを起こさない。

const MAX_PARTICLES := 96
const MAX_RINGS := 16

var _particles: Array[Dictionary] = []
var _rings: Array[Dictionary] = []
var _cuts: Array[Dictionary] = []          # 斬った筋(出ては消える)


func _ready() -> void:
	z_index = 8
	for _i in range(MAX_PARTICLES):
		_particles.append({
			"active": false,
			"pos": Vector2.ZERO,
			"vel": Vector2.ZERO,
			"life": 0.0,
			"max_life": 0.3,
			"size": 4.0,
			"color": Color.WHITE,
		})
	for _i in range(MAX_RINGS):
		_rings.append({
			"active": false,
			"pos": Vector2.ZERO,
			"life": 0.0,
			"max_life": 0.25,
			"r0": 10.0,
			"r1": 52.0,
			"color": Color.WHITE,
		})


func spawn_hit_sparks(pos: Vector2, is_heavy: bool) -> void:
	var count: int = 10 if is_heavy else 6
	var base_col: Color = Color("#ffe596") if is_heavy else Color("#fff4db")
	for _i in range(count):
		var p := _acquire_particle()
		if p.is_empty():
			break
		var ang: float = randf() * TAU
		var spd: float = randf_range(110.0, 260.0 if is_heavy else 190.0)
		p["active"] = true
		p["pos"] = pos + Vector2(0, -24) + Vector2.from_angle(ang) * randf_range(2.0, 10.0)
		p["vel"] = Vector2.from_angle(ang) * spd
		p["life"] = 0.0
		p["max_life"] = randf_range(0.18, 0.34 if is_heavy else 0.26)
		p["size"] = randf_range(3.0, 6.2 if is_heavy else 4.5)
		p["color"] = base_col
	_spawn_ring(pos + Vector2(0, -24), 10.0, 62.0 if is_heavy else 40.0, 0.22, base_col)


## 敵を斬った筋と、斬った向きへ飛ぶ破片
func spawn_cut(pos: Vector2, dir: Vector2, heavy: bool) -> void:
	if _cuts.size() < 24:
		_cuts.append({"pos": pos, "dir": dir.rotated(randf_range(-0.55, 0.55)), "t": 0.0, "len": 105.0 if heavy else 66.0, "w": 9.0 if heavy else 5.5})
	for _i in range(5 if heavy else 3):
		var p := _acquire_particle()
		if p.is_empty():
			return
		p["active"] = true
		p["pos"] = pos
		p["vel"] = dir.rotated(randf_range(-0.6, 0.6)) * randf_range(260.0, 620.0 if heavy else 460.0)
		p["life"] = 0.0
		p["max_life"] = randf_range(0.2, 0.36)
		p["size"] = randf_range(3.0, 6.5)
		p["color"] = Color("#f8f4e8")


## 剣と攻撃がぶつかった
func spawn_clash(pos: Vector2) -> void:
	_spawn_ring(pos, 12.0, 130.0, 0.28, Color("#ffffff"))
	for i in range(4):
		_cuts.append({"pos": pos, "dir": Vector2.from_angle(PI * 0.25 * float(i) + 0.2), "t": 0.0, "len": 120.0, "w": 7.0})
	spawn_hit_sparks(pos + Vector2(0, 24), true)


func spawn_step_dust(pos: Vector2, is_seabed: bool) -> void:
	var p := _acquire_particle()
	if p.is_empty():
		return
	p["active"] = true
	p["pos"] = pos + Vector2(randf_range(-8.0, 8.0), randf_range(0.0, 6.0))
	p["vel"] = Vector2(randf_range(-24.0, 24.0), randf_range(-26.0, -8.0))
	p["life"] = 0.0
	p["max_life"] = randf_range(0.28, 0.44)
	p["size"] = randf_range(4.0, 7.0)
	p["color"] = Color("#e8dcc4", 0.52) if is_seabed else Color("#c9d4be", 0.42)


func spawn_levelup_burst(pos: Vector2) -> void:
	_spawn_ring(pos + Vector2(0, -16), 18.0, 130.0, 0.55, Color("#ffd870"))
	_spawn_ring(pos + Vector2(0, -16), 10.0, 92.0, 0.42, Color("#fff7dc"))
	for i in range(18):
		var p := _acquire_particle()
		if p.is_empty():
			break
		var ang: float = float(i) * (TAU / 18.0)
		p["active"] = true
		p["pos"] = pos + Vector2(0, -20)
		p["vel"] = Vector2(cos(ang) * 140.0, sin(ang) * 90.0 - 70.0)
		p["life"] = 0.0
		p["max_life"] = randf_range(0.42, 0.68)
		p["size"] = randf_range(3.5, 6.0)
		p["color"] = Color("#ffe596")


func shift_origin(offset: Vector2) -> void:
	for p in _particles:
		if bool(p["active"]):
			p["pos"] = Vector2(p["pos"]) + offset
	for c in _cuts:
		c["pos"] = Vector2(c["pos"]) + offset
	for r in _rings:
		if bool(r["active"]):
			r["pos"] = Vector2(r["pos"]) + offset


func _acquire_particle() -> Dictionary:
	for p in _particles:
		if not bool(p["active"]):
			return p
	return {}


func _spawn_ring(pos: Vector2, r0: float, r1: float, dur: float, col: Color) -> void:
	for r in _rings:
		if not bool(r["active"]):
			r["active"] = true
			r["pos"] = pos
			r["life"] = 0.0
			r["max_life"] = dur
			r["r0"] = r0
			r["r1"] = r1
			r["color"] = col
			return


func _process(delta: float) -> void:
	var any_active: bool = false
	for p in _particles:
		if not bool(p["active"]):
			continue
		var life: float = float(p["life"]) + delta
		if life >= float(p["max_life"]):
			p["active"] = false
			continue
		p["life"] = life
		var vel: Vector2 = Vector2(p["vel"]) * (1.0 - minf(delta * 5.0, 0.85))
		p["vel"] = vel
		p["pos"] = Vector2(p["pos"]) + vel * delta
		any_active = true

	for r in _rings:
		if not bool(r["active"]):
			continue
		var life: float = float(r["life"]) + delta
		if life >= float(r["max_life"]):
			r["active"] = false
			continue
		r["life"] = life
		any_active = true

	for i in range(_cuts.size() - 1, -1, -1):
		_cuts[i]["t"] = float(_cuts[i]["t"]) + delta * 7.0
		if float(_cuts[i]["t"]) >= 1.0:
			_cuts.remove_at(i)

	if any_active or visible:
		queue_redraw()


func _draw() -> void:
	for c in _cuts:
		var k: float = c["t"]
		var d: Vector2 = c["dir"]
		var mid: Vector2 = Vector2(c["pos"]) + d * 26.0 * k
		var half: Vector2 = d * float(c["len"]) * (0.45 + 0.55 * sqrt(k))
		var side: Vector2 = d.orthogonal() * float(c["w"]) * (1.0 - k)
		if side.length() > 0.4:
			draw_colored_polygon(PackedVector2Array([mid - half, mid + side * 1.5, mid + half, mid - side * 1.5]), Color(0.11, 0.1, 0.15, 0.55))
			draw_colored_polygon(PackedVector2Array([mid - half, mid + side, mid + half, mid - side]), Color("#fffdf4"))
	for r in _rings:
		if not bool(r["active"]):
			continue
		var t: float = clampf(float(r["life"]) / maxf(float(r["max_life"]), 0.01), 0.0, 1.0)
		var rad: float = lerpf(float(r["r0"]), float(r["r1"]), 1.0 - (1.0 - t) * (1.0 - t))
		var col: Color = r["color"]
		draw_arc(Vector2(r["pos"]), rad, 0.0, TAU, 26, Color(col.r, col.g, col.b, (1.0 - t) * 0.72), lerpf(3.5, 1.0, t))

	for p in _particles:
		if not bool(p["active"]):
			continue
		var t: float = clampf(float(p["life"]) / maxf(float(p["max_life"]), 0.01), 0.0, 1.0)
		var col: Color = p["color"]
		var sz: float = float(p["size"]) * (1.0 - t * 0.65)
		draw_circle(Vector2(p["pos"]), sz, Color(col.r, col.g, col.b, col.a * (1.0 - t)))
