extends CanvasLayer
## 現代的な空気感を加える環境エフェクト層（光の粒・シャンデリアの斜光・繊細なビネット）。
## 激しい点滅は一切使わず、応接間の野と乾いた海底で色調と粒子の動きを滑らかに切り替える。

const SCENERY := preload("res://scripts/world/scenery.gd")
const SOFT := preload("res://scripts/systems/soft.gd")
var light: float = 1.0          # 設定の「光の強さ」
var _canvas: Control
var _field_id: String = "parlor"
var _is_night: bool = false
var _time: float = 0.0
var _motes: Array[Dictionary] = []
var _blend_seabed: float = 0.0
var _blend_night: float = 0.0
var _air: Dictionary = {}          # 今のエリアの、舞う物と光
var _air_key: String = ""
var _show: float = 1.0             # 入れ替える時、いったん薄くする
var _wash := Color(1, 1, 1, 0)


func _ready() -> void:
	layer = 5
	_canvas = Control.new()
	_canvas.name = "AtmosphereDraw"
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_on_draw)
	add_child(_canvas)

	var rng := RandomNumberGenerator.new()
	rng.seed = 20261230
	for _i in range(64):
		_motes.append({
			"nx": rng.randf(),
			"ny": rng.randf(),
			"vx": rng.randf_range(-0.018, 0.022),
			"vy": rng.randf_range(-0.024, -0.006),
			"r": rng.randf_range(1.6, 4.2),
			"phase": rng.randf() * TAU,
			"speed": rng.randf_range(0.7, 1.8),
		})


func set_environment(field_id: String, is_night: bool) -> void:
	_field_id = field_id
	_is_night = is_night


func _process(delta: float) -> void:
	_time += delta
	var target_sea: float = 1.0 if _field_id == "seabed" else 0.0
	var target_night: float = 1.0 if _is_night else 0.0
	_blend_seabed = lerpf(_blend_seabed, target_sea, clampf(delta * 2.4, 0.0, 1.0))
	_blend_night = lerpf(_blend_night, target_night, clampf(delta * 3.0, 0.0, 1.0))

	var key := "parlor_night" if _field_id == "parlor" and _is_night else _field_id
	if key != _air_key:
		_show = maxf(0.0, _show - delta * 1.6)
		if _show <= 0.0 or _air.is_empty():
			_air_key = key
			_air = SCENERY.field(key).get("air", {})
	else:
		_show = minf(1.0, _show + delta * 1.2)
	var want := Color(String(_air.get("light", "#ffffff")), float(_air.get("light_a", 0.0)))
	_wash = _wash.lerp(want, clampf(delta * 1.5, 0.0, 1.0))
	var ax := float(_air.get("vx", 0.0))
	var ay := float(_air.get("vy", -0.015))

	for m in _motes:
		var wind_x: float = float(m["vx"]) * 0.6 + ax * float(m["speed"])
		var wind_y: float = (float(m["vy"]) + 0.015) * 0.6 + ay * float(m["speed"])
		var nx: float = fposmod(float(m["nx"]) + wind_x * delta, 1.0)
		var ny: float = fposmod(float(m["ny"]) + wind_y * delta, 1.0)
		m["nx"] = nx
		m["ny"] = ny

	if _canvas != null:
		_canvas.queue_redraw()


func _on_draw() -> void:
	var sz: Vector2 = _canvas.size
	if sz.x < 10.0 or sz.y < 10.0:
		return

	# 1. やわらかな斜光（昼の応接間はシャンデリアの暖光、乾いた海底は白い日差し）
	var ray_alpha: float = (1.0 - _blend_night * 0.72) * 0.055 * light
	var ray_col := Color(String(_air.get("ray", "#ffeab8")), ray_alpha * _show)
	_canvas.draw_rect(Rect2(Vector2.ZERO, sz), Color(_wash.r, _wash.g, _wash.b, _wash.a * light))
	# 縁のぼけた斜めの光。真ん中が明るく、下へ行くほど薄い
	for i in range(4):
		var bx: float = sz.x * (0.10 + float(i) * 0.28) + sin(_time * 0.21 + float(i) * 1.7) * 34.0
		var half: float = 46.0 + 34.0 * float((i * 7) % 3)
		var c0 := Color(ray_col, ray_col.a * (1.5 + 0.5 * sin(_time * 0.33 + float(i) * 2.1)))
		var c1 := Color(ray_col, 0.0)
		var top := Vector2(bx, -10.0)
		var bot := Vector2(bx - 260.0, sz.y * 0.95)
		for sx: float in [-1.0, 1.0]:
			_canvas.draw_polygon(PackedVector2Array([top, top + Vector2(half * sx, 0), bot + Vector2(half * 2.1 * sx, 0), bot]), PackedColorArray([c0, c1, c1, Color(ray_col, c0.a * 0.12)]))

	# 2. 舞う光の粒（ホコリ／乾いた砂と糸くず）
	var col := Color(String(_air.get("color", "#ffe9b8")))
	var shape := String(_air.get("shape", "dust"))
	var big := float(_air.get("size", 3.0))
	for i in mini(int(_air.get("count", 38)), _motes.size()):
		var m: Dictionary = _motes[i]
		var at := Vector2(float(m["nx"]) * sz.x, float(m["ny"]) * sz.y)
		var wave := sin(_time * float(m["speed"]) + float(m["phase"]))
		var a: float = (0.30 + 0.24 * (0.5 + 0.5 * wave) * light) * _show
		_draw_mote(shape, at, big * (0.6 + float(m["r"]) * 0.2), wave, Color(col, a), float(m["phase"]))

	# 3. 上下左右の柔らかなビネット（画面に奥行きを出し、HUDの文字も読みやすくする）
	var vig_base := Color(0.07, 0.05, 0.09, 0.26 + _blend_night * 0.16)
	var edge_h: float = sz.y * 0.14
	var edge_w: float = sz.x * 0.07
	# 端から内側へ、だんだん薄くする(帯の境目が見えないように)
	_fade_edge(Vector2(0, 0), Vector2(sz.x, 0), Vector2(0, edge_h), vig_base, 0.55)
	_fade_edge(Vector2(0, sz.y), Vector2(sz.x, sz.y), Vector2(0, -edge_h), vig_base, 0.65)
	_fade_edge(Vector2(0, 0), Vector2(0, sz.y), Vector2(edge_w, 0), vig_base, 0.35)
	_fade_edge(Vector2(sz.x, 0), Vector2(sz.x, sz.y), Vector2(-edge_w, 0), vig_base, 0.35)


func _draw_mote(shape: String, at: Vector2, r: float, wave: float, c: Color, ph: float) -> void:
	match shape:
		"bubble", "ring":
			_canvas.draw_arc(at + Vector2(wave * 9.0, 0), r * 1.4, 0.0, TAU, 14, c, 1.8)
		"streak":
			_canvas.draw_line(at, at + Vector2(-r * 4.5, -r * 0.4), c, 2.0)
		"leaf", "paper", "feather":
			var u := Vector2.from_angle(ph + wave * 0.9)
			var v := u.orthogonal() * (0.35 + 0.35 * absf(wave))
			var w := 1.5 if shape == "feather" else 1.0
			if shape == "paper":
				_canvas.draw_colored_polygon(PackedVector2Array([at - u * r - v * r, at + u * r - v * r, at + u * r + v * r, at - u * r + v * r]), c)
			else:
				_canvas.draw_colored_polygon(PackedVector2Array([at - u * r * w, at - v * r * 0.8, at + u * r * w, at + v * r * 0.8]), c)
		"thread":
			_canvas.draw_polyline(PackedVector2Array([at, at + Vector2(r * 0.8, wave * 5.0), at + Vector2(r * 1.7, -wave * 4.0), at + Vector2(r * 2.6, wave * 3.0)]), c, 2.0)
		_:
			SOFT.blob(_canvas, at, r * 3.4, Color(c, minf(1.0, c.a * 1.25)))


func _fade_edge(a: Vector2, b: Vector2, inward: Vector2, col: Color, k: float) -> void:
	var c0 := Color(col.r, col.g, col.b, minf(1.0, col.a * k * 1.6))
	var c1 := Color(col.r, col.g, col.b, 0.0)
	_canvas.draw_polygon(PackedVector2Array([a, b, b + inward * 1.5, a + inward * 1.5]), PackedColorArray([c0, c0, c1, c1]))
