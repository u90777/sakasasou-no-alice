extends CanvasLayer
## 現代的な空気感を加える環境エフェクト層（光の粒・シャンデリアの斜光・繊細なビネット）。
## 激しい点滅は一切使わず、応接間の野と乾いた海底で色調と粒子の動きを滑らかに切り替える。

var light: float = 1.0          # 設定の「光の強さ」
var _canvas: Control
var _field_id: String = "parlor"
var _is_night: bool = false
var _time: float = 0.0
var _motes: Array[Dictionary] = []
var _blend_seabed: float = 0.0
var _blend_night: float = 0.0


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
	for _i in range(38):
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

	for m in _motes:
		var wind_x: float = float(m["vx"]) + _blend_seabed * 0.026
		var wind_y: float = float(m["vy"]) * (1.0 - _blend_seabed * 0.45)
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
	var ray_col: Color = Color(1.0, 0.92, 0.72, ray_alpha).lerp(Color(0.86, 0.95, 1.0, ray_alpha * 0.85), _blend_seabed)
	for i in range(3):
		var bx: float = sz.x * (0.18 + float(i) * 0.31) + sin(_time * 0.25 + float(i)) * 28.0
		var poly := PackedVector2Array([
			Vector2(bx - 55.0, 0.0),
			Vector2(bx + 75.0, 0.0),
			Vector2(bx - 125.0, sz.y),
			Vector2(bx - 255.0, sz.y),
		])
		_canvas.draw_colored_polygon(poly, ray_col)

	# 2. 舞う光の粒（ホコリ／乾いた砂と糸くず）
	var mote_day := Color("#ffe9b8").lerp(Color("#f4f6fa"), _blend_seabed)
	var mote_col := mote_day.lerp(Color("#d8e6ff"), _blend_night * 0.65)
	for m in _motes:
		var x: float = float(m["nx"]) * sz.x
		var y: float = float(m["ny"]) * sz.y
		var a: float = 0.22 + 0.24 * (0.5 + 0.5 * sin(_time * float(m["speed"]) + float(m["phase"]))) * light
		var r: float = float(m["r"])
		_canvas.draw_circle(Vector2(x, y), r * 1.9, Color(mote_col.r, mote_col.g, mote_col.b, a * 0.26))
		_canvas.draw_circle(Vector2(x, y), r, Color(mote_col.r, mote_col.g, mote_col.b, a))

	# 3. 上下左右の柔らかなビネット（画面に奥行きを出し、HUDの文字も読みやすくする）
	var vig_base := Color(0.07, 0.05, 0.09, 0.26 + _blend_night * 0.16)
	var edge_h: float = sz.y * 0.14
	var edge_w: float = sz.x * 0.07
	# 端から内側へ、だんだん薄くする(帯の境目が見えないように)
	_fade_edge(Vector2(0, 0), Vector2(sz.x, 0), Vector2(0, edge_h), vig_base, 0.55)
	_fade_edge(Vector2(0, sz.y), Vector2(sz.x, sz.y), Vector2(0, -edge_h), vig_base, 0.65)
	_fade_edge(Vector2(0, 0), Vector2(0, sz.y), Vector2(edge_w, 0), vig_base, 0.35)
	_fade_edge(Vector2(sz.x, 0), Vector2(sz.x, sz.y), Vector2(-edge_w, 0), vig_base, 0.35)


func _fade_edge(a: Vector2, b: Vector2, inward: Vector2, col: Color, k: float) -> void:
	var c0 := Color(col.r, col.g, col.b, minf(1.0, col.a * k * 1.6))
	var c1 := Color(col.r, col.g, col.b, 0.0)
	_canvas.draw_polygon(PackedVector2Array([a, b, b + inward * 1.5, a + inward * 1.5]), PackedColorArray([c0, c0, c1, c1]))
