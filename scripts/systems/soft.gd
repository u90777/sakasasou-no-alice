extends RefCounted
## やわらかい光と影の部品。輪の見えない明かり、にじんだ丸い影、物の形どおりに伸びる影。

static var _glow: Texture2D
static var _ui: Dictionary = {}


static func ui(name: String) -> Texture2D:
	if not _ui.has(name):
		_ui[name] = GameData.load_texture("res://assets/placeholder/uf_%s.png" % name)
	return _ui[name]


static var _boxes: Dictionary = {}


## 毎コマ描く所で使う枠。同じ物を使い回す
static func shared(name: String) -> StyleBoxTexture:
	if not _boxes.has(name):
		_boxes[name] = box(name, 0)
	return _boxes[name]


## 枠やボタンの絵を、角を残して伸ばす。name: panel(大きな枠)、card(小さい枠)、btn、btn_on、btn_down、slot、fill
static func box(name: String, margin: float, tint: Color = Color.WHITE) -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = ui(name)
	var bar := name in ["slot", "fill"]
	var m := 9.0 if bar else (24.0 if name in ["panel", "rug"] else 20.0)
	s.set_texture_margin_all(m)
	s.set_content_margin_all(margin)
	s.modulate_color = tint
	if not bar and name != "rug":
		s.set_expand_margin_all(4.0)       # 絵のふちの影の分だけ、外へはみ出させる
	return s


## 名札。金の縁の、小さい板
static func plate(ci: CanvasItem, at: Vector2, text: String, size: int, col: Color = Color("#fff1cf")) -> void:
	var f := ThemeDB.fallback_font
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	ci.draw_style_box(shared("card"), Rect2(at + Vector2(-w * 0.5 - 11.0, -float(size) * 0.5 - 6.0), Vector2(w + 22.0, float(size) + 12.0)))
	ci.draw_string(f, at + Vector2(-w * 0.5, float(size) * 0.37), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


## 丸く切り抜いた絵
static func medal(ci: CanvasItem, tex: Texture2D, c: Vector2, r: float, col: Color, zoom: float = 0.80) -> void:
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in 36:
		var d := Vector2.from_angle(TAU * float(i) / 36.0)
		pts.append(c + d * r)
		uvs.append(Vector2(0.5, 0.5) + d * 0.5 * zoom)
	ci.draw_colored_polygon(pts, col, uvs, tex)


## 立体の丸いボタンの面と、金の輪
static func disc(ci: CanvasItem, c: Vector2, r: float, col: Color, ring: Color = Color.WHITE) -> void:
	var q := r * 80.0 / 73.0
	var rect := Rect2(c - Vector2(q, q), Vector2(q, q) * 2.0)
	ci.draw_texture_rect(ui("disc"), rect, false, Color(col.r * 1.45, col.g * 1.45, col.b * 1.45, col.a))
	if ring.a > 0.0:
		ci.draw_texture_rect(ui("ring"), rect, false, ring)


static func glow() -> Texture2D:
	if _glow == null:
		var g := Gradient.new()
		g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
		g.offsets = PackedFloat32Array([0.0, 0.18, 0.45, 0.75, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.72), Color(1, 1, 1, 0.28), Color(1, 1, 1, 0.06), Color(1, 1, 1, 0)])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.width = 128
		t.height = 128
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		_glow = t
	return _glow


## 明かり、または、にじんだ影。squash で上下につぶす
static func blob(ci: CanvasItem, at: Vector2, r: float, col: Color, squash: float = 1.0) -> void:
	ci.draw_texture_rect(glow(), Rect2(at - Vector2(r, r * squash), Vector2(r, r * squash) * 2.0), false, col)


## 物の形の影を、右奥へ伸ばす。foot は足元、rect は絵を置く所(足元から見た位置)
static func cast(ci: CanvasItem, tex: Texture2D, foot: Vector2, rect: Rect2, a: float, flip: bool = false) -> void:
	ci.draw_set_transform_matrix(Transform2D(Vector2(-1 if flip else 1, 0), Vector2(-0.62, 0.34), foot))
	ci.draw_texture_rect(tex, rect, false, Color(0.07, 0.06, 0.16, a))
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)
