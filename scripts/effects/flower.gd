extends RefCounted
## 逆さに咲く白い花。題名の画面と同じ形で、茎の根元が上、花が下を向く。


## p: 茎の根元。s: 大きさ(1で高さ約60)。open: 0(つぼみ)〜1(満開)
static func draw(ci: CanvasItem, p: Vector2, s: float = 1.0, a: float = 1.0, open: float = 1.0) -> void:
	var ink := Color("#1d1a26", a)
	var q := p + Vector2(2.0, 30.0) * s
	ci.draw_line(p, q, ink, 6.0 * s)
	ci.draw_line(p, q, Color("#7f9d6c", a), 3.2 * s)
	var w := 17.0 * s * (0.35 + 0.65 * open)
	var h := 27.0 * s
	var body := PackedVector2Array([q, q + Vector2(w * 0.75, h * 0.35), q + Vector2(w, h * 0.85), q + Vector2(w * 0.42, h * 0.62), q + Vector2(0, h), q + Vector2(-w * 0.42, h * 0.62), q + Vector2(-w, h * 0.85), q + Vector2(-w * 0.75, h * 0.35)])
	ci.draw_colored_polygon(body, Color("#f8f4e8", a))
	body.append(body[0])
	ci.draw_polyline(body, ink, maxf(1.0, 2.6 * s))
	if open > 0.5:
		ci.draw_circle(q + Vector2(0, h * 0.5), 3.6 * s, Color("#e0b64e", a))
