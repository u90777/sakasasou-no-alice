extends CanvasLayer
## 天気の見た目。空は光らせず、敵の合図より薄く描く。強さには関係しない。

const SOFT := preload("res://scripts/systems/soft.gd")
const C := preload("res://scripts/systems/content.gd")

var weather: int = 0
var wind: bool = false          # 寝息の丘の追い風
var _c: Control
var _t: float = 0.0
var _mix: float = 0.0


func _ready() -> void:
	layer = 4
	_c = Control.new()
	_c.set_anchors_preset(Control.PRESET_FULL_RECT)
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.draw.connect(_on_draw)
	add_child(_c)


func set_weather(i: int) -> void:
	if i != weather:
		weather = i
		_mix = 0.0


func _process(delta: float) -> void:
	_t += delta
	_mix = minf(1.0, _mix + delta * 0.5)
	_c.queue_redraw()


func _n(i: int, k: float) -> float:
	return fposmod(sin(float(i) * 127.1 + k) * 43758.5, 1.0)


func _cloud(p: Vector2, s: float, a: float) -> void:
	for o in [Vector2(-34, 6), Vector2(0, -8), Vector2(34, 6), Vector2(0, 12)]:
		SOFT.blob(_c, p + o * s, 58.0 * s, Color(1, 1, 1, a * 1.3))


func _on_draw() -> void:
	var sz := _c.size
	match weather:
		0:   # 雲が裏返して干してある
			for i in range(3):
				var x := fposmod(sz.x * (0.2 + 0.33 * float(i)) + _t * 5.0, sz.x + 200.0) - 100.0
				_c.draw_line(Vector2(x - 70, 0), Vector2(x - 40, 30), Color(1, 1, 1, 0.18 * _mix), 2.0)
				_c.draw_line(Vector2(x + 70, 0), Vector2(x + 40, 30), Color(1, 1, 1, 0.18 * _mix), 2.0)
				_cloud(Vector2(x, 44), 1.0, 0.09 * _mix)
		1:   # 地面から空へ昇る雨粒
			for i in range(54):
				var x := _n(i, 0.0) * sz.x
				var y := sz.y - fposmod(_n(i, 3.0) * sz.y + _t * (150.0 + 90.0 * _n(i, 5.0)), sz.y + 30.0)
				_c.draw_line(Vector2(x, y), Vector2(x, y + 15), Color(0.75, 0.88, 1.0, 0.36 * _mix), 2.0)
		2:   # 小さな椅子や机が降って、すぐ消える
			var tx := C.tex("falling_chair")
			for i in range(9):
				var life := fposmod(_n(i, 1.0) + _t * 0.32, 1.0)
				var cyc := floorf(_n(i, 1.0) + _t * 0.32)
				var p := Vector2(_n(i, cyc) * sz.x, _n(i, cyc + 7.0) * sz.y * 0.8 + life * 90.0)
				if tx != null:
					_c.draw_texture_rect(tx, Rect2(p, Vector2(26, 26)), false, Color(1, 1, 1, 0.42 * sin(life * PI) * _mix))
		3:   # 雲の形が手になり、拍手する
			var clap := absf(sin(_t * 2.4)) * 34.0
			for s in [-1.0, 1.0]:
				var c := Vector2(sz.x * 0.5 + s * (48.0 + clap), 40)
				_cloud(c, 0.8, 0.1 * _mix)
				for f in range(4):
					_c.draw_line(c + Vector2(-18 + f * 12, -8), c + Vector2(-22 + f * 15, -38), Color(1, 1, 1, 0.12 * _mix), 9.0)
		4:   # 白い布が何枚も下がったような霧
			for i in range(6):
				var x := sz.x * (float(i) + 0.5) / 6.0 + sin(_t * 0.4 + float(i)) * 40.0
				_c.draw_rect(Rect2(x - 70, 0, 120, sz.y), Color(1, 1, 1, 0.045 * _mix))
	if wind:
		for i in range(14):
			var x := fposmod(_n(i, 2.0) * sz.x + _t * 420.0, sz.x + 200.0) - 100.0
			var y := _n(i, 9.0) * sz.y
			_c.draw_line(Vector2(x, y), Vector2(x + 90, y + sin(_t + float(i)) * 6.0), Color(1, 1, 1, 0.28), 2.5)
