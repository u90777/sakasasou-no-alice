extends RefCounted
## 逆さに咲く白い花。題名の画面と同じ形で、茎の根元が上、花が下を向く。

const C := preload("res://scripts/systems/content.gd")


## p: 茎の根元。s: 大きさ(1で高さ約60)。open: 0(つぼみ)〜1(満開)
static func draw(ci: CanvasItem, p: Vector2, s: float = 1.0, a: float = 1.0, open: float = 1.0) -> void:
	var q := p + Vector2(2.0, 30.0) * s
	ci.draw_line(p, q, Color(0.16, 0.20, 0.20, a), 4.6 * s, true)
	ci.draw_line(p + Vector2(-0.5, 0) * s, q + Vector2(-0.5, 0) * s, Color(0.47, 0.60, 0.40, a), 2.2 * s, true)
	var tex := C.tex("fx_flower")
	if tex == null:
		return
	var w := 38.0 * s * (0.35 + 0.65 * open)
	ci.draw_texture_rect(tex, Rect2(q.x - w * 0.5, q.y - 1.5 * s, w, 31.0 * s), false, Color(1, 1, 1, a))
