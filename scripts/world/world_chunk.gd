extends Node2D
## 1024x1024画素の1区画を描画・衝突管理する再利用ノード（プールで使い回す）。
## 小場面の近接重複防止、境目の混ざり（濡れたシャツを着たソファ等）、目印（300px以上）、
## 世界端の濃い霧をすべてデータ定義(field_defs)から決定論的に構築する。

const TEX := preload("res://scripts/systems/content.gd")
const MAX_COLLIDERS := 10
const OUTLINE_COL := Color("#1d1a26")

# 時間帯の色(段階4)。夜の側の地面には掛けず、二重に暗くしない。
static var day_tint: Color = Color.WHITE
# 街の範囲(世界の座標)。この中には部品も目印も置かない。
# 役所に売った言葉(段階8)。景色だけが変わり、当たり判定は変わらない
static var no_red: bool = false
static var no_furniture: bool = false
static var no_shadow: bool = false
static var no_slope: bool = false      # 階段が坂になる
static var no_slant: bool = false      # 斜めの物が、まっすぐ立つ
## 描画の決まり。自動更新では .gdshader のファイルが届かないことがあるので、文字で持つ
const GREY_CODE := """shader_type canvas_item;
// 「赤」を売った時、景色の赤だけを灰色にする
void fragment() {
	vec4 c = COLOR;
	float other = max(c.g, c.b);
	float red = clamp((c.r - other * 1.12) * 5.0, 0.0, 1.0);
	float g = dot(c.rgb, vec3(0.35, 0.45, 0.2));
	COLOR = vec4(mix(c.rgb, vec3(g), red), c.a);
}
"""
static var _grey: ShaderMaterial
static var town_rects: Array[Rect2] = []
static var clear_rects: Array = []        # 部屋を置く所
# これより近くには部品を置かない(景色が入れ替わる時に、挟まれないため)
static var keep_clear_world: Vector2 = Vector2(1e12, 1e12)

var chunk_coord: Vector2i = Vector2i.ZERO
var is_configured: bool = false
var primary_field_id: String = "parlor"
var landmark_info: Dictionary = {}
var landmark_visited: bool = false

# 描画用キャッシュ（_draw で高速に描画、ノードを増やさない）
var _tiles: Array[Dictionary] = []       # { rect, tex, fallback_color }
var _large_items: Array[Dictionary] = [] # { pos, tex, shape, height, color }
var _small_items: Array[Dictionary] = [] # { pos, shape, color, size }
var _edge_fog_alpha: float = 0.0
var _chunk_world_origin: Vector2 = Vector2.ZERO
var _world_radius: float = 524288.0
var _chunk_size: float = 1024.0
var _old_tiles: Array[Dictionary] = []   # 照明の切り替えで、ゆっくり消える前の地面
var _fade: float = 0.0
var _colliders: Array[StaticBody2D] = []
var _collider_shapes: Array[CircleShape2D] = []


func _ready() -> void:
	z_index = -10
	# 障害物コライダーを固定数プール（溺れ傘が岩に当たって開く挙動にも使う）
	for i in range(MAX_COLLIDERS):
		var sb := StaticBody2D.new()
		sb.name = "PropCol_%d" % i
		sb.collision_layer = 4
		sb.collision_mask = 0
		var cs := CollisionShape2D.new()
		var shape := CircleShape2D.new()
		shape.radius = 24.0
		cs.shape = shape
		sb.add_child(cs)
		sb.process_mode = Node.PROCESS_MODE_DISABLED
		add_child(sb)
		_colliders.append(sb)
		_collider_shapes.append(shape)
	visible = false
	set_process(false)


## 地面をゆっくり入れ替える(点滅させない)
func fade_from_current() -> void:
	_old_tiles = _tiles.duplicate(true)
	_fade = 1.0
	set_process(true)


func _process(delta: float) -> void:
	_fade = maxf(0.0, _fade - delta / 2.5)
	if _fade <= 0.0:
		_old_tiles.clear()
		set_process(false)
	queue_redraw()


func deactivate() -> void:
	is_configured = false
	visible = false
	_old_tiles.clear()
	_fade = 0.0
	set_process(false)
	landmark_info = {}
	_tiles.clear()
	_large_items.clear()
	_small_items.clear()
	for sb in _colliders:
		sb.process_mode = Node.PROCESS_MODE_DISABLED
		sb.collision_layer = 0


func configure(cx: int, cy: int, layout: RefCounted, world_origin: Vector2, visited_landmarks: Dictionary) -> void:
	chunk_coord = Vector2i(cx, cy)
	_chunk_size = float(layout.chunk_px)
	_world_radius = layout.radius_px
	_chunk_world_origin = Vector2(float(cx) * _chunk_size, float(cy) * _chunk_size)
	position = _chunk_world_origin - world_origin

	_tiles.clear()
	_large_items.clear()
	_small_items.clear()
	for sb in _colliders:
		sb.process_mode = Node.PROCESS_MODE_DISABLED
		sb.collision_layer = 0

	var rng: RandomNumberGenerator = layout.make_chunk_rng(cx, cy, 101 + _page_salt(layout, cx, cy))
	var center_world := _chunk_world_origin + Vector2(_chunk_size * 0.5, _chunk_size * 0.5)
	var center_sample: Dictionary = layout.sample_field(center_world)
	primary_field_id = String(center_sample["primary"])
	var primary_def: Dictionary = GameData.get_field_def(primary_field_id)
	var secondary_id := String(center_sample.get("secondary", ""))
	var secondary_def: Dictionary = GameData.get_field_def(secondary_id) if secondary_id != "" else {}
	var is_border := bool(center_sample.get("is_border", false))
	var blend := float(center_sample.get("blend", 0.0))

	# 1. 2x2の512px地面タイルを決定論的に構築（昼夜境目・フィールド境目もくっきり／自然に反映）
	var tile_sz := _chunk_size * 0.5
	for ty in range(2):
		for tx in range(2):
			var tile_center := _chunk_world_origin + Vector2((float(tx) + 0.5) * tile_sz, (float(ty) + 0.5) * tile_sz)
			var ts: Dictionary = layout.sample_field(tile_center)
			var tfid := String(ts["primary"])
			# 境目ではタイル単位でももう一方の地面が混ざる
			if bool(ts.get("is_border", false)) and String(ts.get("secondary", "")) != "":
				var th := float(layout.hash_coords(cx * 2 + tx, cy * 2 + ty, 777) % 100) / 100.0
				if th < float(ts.get("blend", 0.0)) * 0.45:
					tfid = String(ts["secondary"])
			var tdef: Dictionary = GameData.get_field_def(tfid)
			var grounds: Array = tdef.get("grounds", [])
			var g_idx := 0
			if bool(tdef.get("has_day_night_split", false)):
				g_idx = 1 if bool(ts.get("is_night", false)) else 0
			elif grounds.size() >= 2:
				g_idx = 1 if (layout.hash_coords(cx * 2 + tx, cy * 2 + ty, 333) % 5 == 0) else 0
			var tex: Texture2D = null
			var fallback_col := Color(String(tdef.get("colors", {}).get("ground", "#8fae72")))
			if g_idx < grounds.size():
				var ginfo: Dictionary = grounds[g_idx]
				if ginfo.has("texture"):
					tex = TEX.tex_path(String(ginfo["texture"]))
				if g_idx == 1 and tdef.get("colors", {}).has("ground_alt"):
					fallback_col = Color(String(tdef["colors"]["ground_alt"]))
			_tiles.append({
				"rect": Rect2(float(tx) * tile_sz, float(ty) * tile_sz, tile_sz, tile_sz),
				"tex": tex,
				"color": fallback_col,
				"night": bool(ts.get("is_night", false)) and tfid == "parlor",
			})

	# 2. 世界の端（半径524,288画素付近）の濃い霧
	var edge_dist := _world_radius - center_world.length()
	_edge_fog_alpha = clampf((1200.0 - edge_dist) / 1200.0, 0.0, 0.94) if edge_dist < 1200.0 else 0.0

	# 3. 6x6区画に1つの目立つ目印（300px以上）
	landmark_info = layout.get_landmark_for_chunk(cx, cy)
	if not landmark_info.is_empty() and _is_reserved(Vector2(_chunk_size, _chunk_size) * 0.5, 170.0):
		landmark_info = {}
	landmark_visited = (not landmark_info.is_empty()) and visited_landmarks.has(landmark_info["key"])

	var col_idx := 0
	var is_start_chunk := (cx == 0 and cy == 0)

	# 4. 小場面（6つの決まった並び。近接重複しないインデックス計算）
	var vignettes: Array = primary_def.get("vignettes", [])
	if vignettes.size() > 0 and landmark_info.is_empty() and not is_start_chunk:
		var vig_idx: int = layout.get_vignette_index_for_chunk(cx, cy, vignettes.size())
		var vig: Dictionary = vignettes[vig_idx]
		var anchor := Vector2(rng.randf_range(260.0, _chunk_size - 260.0), rng.randf_range(260.0, _chunk_size - 260.0))
		for item in vig.get("items", []):
			var off: Array = item.get("offset", [0, 0])
			var pos := anchor + Vector2(float(off[0]), float(off[1]))
			if String(item.get("kind", "")) == "large":
				var pdef := _find_by_id(primary_def.get("large_props", []), String(item.get("ref", "")))
				if not pdef.is_empty():
					col_idx = _add_large_prop(pdef, pos, col_idx)
			else:
				var sdef := _find_by_id(primary_def.get("small_props", []), String(item.get("ref", "")))
				if not sdef.is_empty():
					_add_small_prop(sdef, pos)

	# 5. 境目だけの特別な部品（例：濡れたシャツを着て干されたソファ）と両フィールドの混在
	if is_border and not is_start_chunk:
		var bprops: Array = primary_def.get("border_props", [])
		if bprops.size() > 0:
			var bcount := 2 if blend > 0.35 else 1
			for _i in range(bcount):
				var bp: Dictionary = bprops[rng.randi() % bprops.size()]
				var bpos := Vector2(rng.randf_range(160.0, _chunk_size - 160.0), rng.randf_range(160.0, _chunk_size - 160.0))
				col_idx = _add_large_prop(bp, bpos, col_idx)
		if not secondary_def.is_empty():
			var sec_large: Array = secondary_def.get("large_props", [])
			if sec_large.size() > 0:
				var sp: Dictionary = sec_large[rng.randi() % sec_large.size()]
				var spos := Vector2(rng.randf_range(160.0, _chunk_size - 160.0), rng.randf_range(160.0, _chunk_size - 160.0))
				col_idx = _add_large_prop(sp, spos, col_idx)

	# 6. 通常の大きな物（2〜3個）と小さな物（5〜7個）
	var large_list: Array = primary_def.get("large_props", [])
	var large_count := 2 if is_start_chunk else rng.randi_range(2, 3)
	for _i in range(large_count):
		if large_list.is_empty():
			break
		var pos := Vector2(rng.randf_range(130.0, _chunk_size - 130.0), rng.randf_range(130.0, _chunk_size - 130.0))
		if is_start_chunk and pos.distance_to(Vector2.ZERO) < 280.0:
			continue
		if not landmark_info.is_empty() and pos.distance_to(Vector2(_chunk_size * 0.5, _chunk_size * 0.5)) < 240.0:
			continue
		var picked := _pick_weighted(large_list, rng)
		col_idx = _add_large_prop(picked, pos, col_idx)

	var small_list: Array = primary_def.get("small_props", [])
	var small_count := rng.randi_range(5, 8)
	for _i in range(small_count):
		if small_list.is_empty():
			break
		var spos := Vector2(rng.randf_range(64.0, _chunk_size - 64.0), rng.randf_range(64.0, _chunk_size - 64.0))
		var spdef: Dictionary = small_list[rng.randi() % small_list.size()]
		_add_small_prop(spdef, spos)

	is_configured = true
	visible = true
	queue_redraw()


func _page_salt(layout: RefCounted, cx: int, cy: int) -> int:
	if int(layout.valley_page) == 0:
		return 0
	var c := Vector2((float(cx) + 0.5) * _chunk_size, (float(cy) + 0.5) * _chunk_size)
	return int(layout.valley_page) * 977 if String(layout.sample_field(c)["primary"]) == "valley" else 0


func _is_reserved(pos: Vector2, margin: float) -> bool:
	var w := _chunk_world_origin + pos
	for r in town_rects + clear_rects:
		if r.grow(margin).has_point(w):
			return true
	return w.distance_to(keep_clear_world) < 90.0 + margin


func mark_landmark_visited() -> void:
	landmark_visited = true
	queue_redraw()


func _add_large_prop(pdef: Dictionary, pos: Vector2, col_idx: int) -> int:
	if _is_reserved(pos, 40.0):
		return col_idx
	var tex: Texture2D = null
	if pdef.has("texture"):
		tex = TEX.tex_path(String(pdef["texture"]))
	_large_items.append({
		"pos": pos,
		"tex": tex,
		"shape": String(pdef.get("shape", "")),
		"height": float(pdef.get("display_height", 118.0)),
		"color": Color(String(pdef.get("color", "#a8434b"))),
	})
	var rad := float(pdef.get("collider_radius", 0.0))
	if rad > 1.0 and col_idx < MAX_COLLIDERS:
		var sb := _colliders[col_idx]
		sb.position = pos
		_collider_shapes[col_idx].radius = rad
		sb.collision_layer = 4
		sb.process_mode = Node.PROCESS_MODE_INHERIT
		col_idx += 1
	return col_idx


func _add_small_prop(sdef: Dictionary, pos: Vector2) -> void:
	if _is_reserved(pos, 0.0):
		return
	_small_items.append({
		"pos": pos,
		"shape": String(sdef.get("shape", "dot")),
		"color": Color(String(sdef.get("color", "#d9b77a"))),
		"size": float(sdef.get("size", 22.0)),
	})


func _find_by_id(list: Array, target_id: String) -> Dictionary:
	for item in list:
		if item is Dictionary and String(item.get("id", "")) == target_id:
			return item
	return {}


func _pick_weighted(list: Array, rng: RandomNumberGenerator) -> Dictionary:
	var total := 0.0
	for item in list:
		total += float(item.get("weight", 1.0))
	var r := rng.randf() * total
	var acc := 0.0
	for item in list:
		acc += float(item.get("weight", 1.0))
		if r <= acc:
			return item
	return list[0]


func _draw() -> void:
	if not is_configured:
		return
	if no_red and _grey == null:
		_grey = ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = GREY_CODE
		_grey.shader = sh
	material = _grey if no_red else null

	# 1. 地面タイル
	for t in _tiles:
		var rect: Rect2 = t["rect"]
		var tex: Texture2D = t["tex"]
		var tint := Color.WHITE if bool(t.get("night", false)) else day_tint
		if primary_field_id == "blank":
			tint = day_tint.lerp(Color.WHITE, 0.6)   # 余白の床は、夜でも白い
		if tex != null:
			draw_texture_rect(tex, rect, false, tint)
		else:
			draw_rect(rect, Color(t["color"]) * tint, true)
	if _fade > 0.0:
		for t in _old_tiles:
			var tint2 := Color.WHITE if bool(t.get("night", false)) else day_tint
			tint2.a = _fade
			if t["tex"] != null:
				draw_texture_rect(t["tex"], t["rect"], false, tint2)

	# 2. 小さな物（8種・濃い紺の縁取りで統一）
	for s in _small_items:
		_draw_small_prop(Vector2(s["pos"]), String(s["shape"]), Color(s["color"]), float(s["size"]))

	# 3. 大きな物（4種＋境目の特別部品）
	for l in _large_items:
		var pos: Vector2 = l["pos"]
		var h: float = float(l["height"])
		var tex: Texture2D = l["tex"]
		if no_furniture:
			# 置いてあった跡だけ
			draw_set_transform(pos + Vector2(0, h * 0.28), 0.0, Vector2(1.0, 0.42))
			draw_circle(Vector2.ZERO, h * 0.34, Color(1, 1, 1, 0.16))
			draw_arc(Vector2.ZERO, h * 0.34, 0.0, TAU, 28, Color(0.114, 0.102, 0.149, 0.4), 4.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			continue
		if no_shadow and String(l["shape"]) == "chandelier_shadow":
			continue
		if String(l["shape"]) == "chandelier_shadow":
			# 応接間の野：空から落ちるシャンデリアの影
			draw_circle(pos, h * 0.42, Color(0.114, 0.102, 0.149, 0.18))
			draw_arc(pos, h * 0.42, 0.0, TAU, 24, Color(0.114, 0.102, 0.149, 0.30), 4.0)
			for i in range(6):
				var a := float(i) * (TAU / 6.0)
				draw_line(pos, pos + Vector2.from_angle(a) * (h * 0.48), Color(0.114, 0.102, 0.149, 0.24), 4.0)
				draw_circle(pos + Vector2.from_angle(a) * (h * 0.48), 9.0, Color(0.114, 0.102, 0.149, 0.22))
		elif tex != null:
			# 足元の丸影
			draw_set_transform(pos + Vector2(0, h * 0.28), 0.0, Vector2(1.0, 0.42))
			draw_circle(Vector2.ZERO, h * 0.32, Color(0.114, 0.102, 0.149, 0.0 if no_shadow else 0.22))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			# ときどき、少し傾いて置いてある。「斜め」を売ると、まっすぐ立つ
			var lean := 0.0 if no_slant or absi(int(pos.x) * 7 + int(pos.y)) % 3 != 0 else (0.16 if int(pos.x) % 2 == 0 else -0.16)
			draw_set_transform(pos + Vector2(0, h * 0.3), lean, Vector2.ONE)
			draw_texture_rect(tex, Rect2(Vector2(-h * 0.5, -h * 0.95), Vector2(h, h)), false, day_tint.lerp(Color.WHITE, 0.35))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			# 3つ目のテスト用フィールド等で画像未設定のときも形と色で判別可能に描く
			draw_rect(Rect2(pos - Vector2(h * 0.35, h * 0.5), Vector2(h * 0.7, h * 0.7)), Color(l["color"]), true)
			draw_rect(Rect2(pos - Vector2(h * 0.35, h * 0.5), Vector2(h * 0.7, h * 0.7)), OUTLINE_COL, false, 4.0)

	# 4. 目印（6x6区画に1つ、高さ340pxで遠くからも目立つ）
	if not landmark_info.is_empty() and not landmark_info.has("right"):
		var lm_pos := Vector2(_chunk_size * 0.5, _chunk_size * 0.5)
		var lm_h := 340.0
		var ring_col := Color("#8be28b", 0.55) if landmark_visited else Color("#ffd34d", 0.65)
		draw_arc(lm_pos + Vector2(0, 36), 118.0, 0.0, TAU, 36, ring_col, 5.0)
		var lm_tex := TEX.tex("landmark_slope") if no_slope and String(landmark_info["kind"]) == "stairs" else TEX.tex_path(String(landmark_info["texture"]))
		if lm_tex != null:
			draw_texture_rect(lm_tex, Rect2(lm_pos - Vector2(lm_h * 0.5, lm_h * 0.62), Vector2(lm_h, lm_h)), false)

	# 5. 円の端の濃い霧
	if _edge_fog_alpha > 0.01:
		draw_rect(Rect2(Vector2.ZERO, Vector2(_chunk_size, _chunk_size)), Color(0.92, 0.91, 0.88, _edge_fog_alpha), true)


func _draw_small_prop(pos: Vector2, shape: String, col: Color, sz: float) -> void:
	var r := sz * 0.5
	match shape:
		"teacup", "coaster", "shell":
			draw_circle(pos, r, col)
			draw_arc(pos, r, 0.0, TAU, 14, OUTLINE_COL, 2.5)
		"cushion", "soap", "care_tag":
			draw_rect(Rect2(pos - Vector2(r, r * 0.75), Vector2(sz, sz * 0.75)), col, true)
			draw_rect(Rect2(pos - Vector2(r, r * 0.75), Vector2(sz, sz * 0.75)), OUTLINE_COL, false, 2.5)
		"letter", "book":
			var b := Rect2(pos - Vector2(r, r * 0.62), Vector2(sz, sz * 0.62))
			draw_rect(b, col, true)
			draw_rect(b, OUTLINE_COL, false, 2.5)
			draw_polyline(PackedVector2Array([b.position, pos + Vector2(0, r * 0.2), b.position + Vector2(sz, 0)]) if shape == "letter" else PackedVector2Array([pos - Vector2(0, r * 0.62), pos + Vector2(0, r * 0.62)]), OUTLINE_COL, 2.0)
		"button", "ring":
			if shape == "button":
				draw_circle(pos, r * 0.8, col)
				draw_circle(pos - Vector2(3, 0), 1.8, OUTLINE_COL)
				draw_circle(pos + Vector2(3, 0), 1.8, OUTLINE_COL)
				draw_arc(pos, r * 0.8, 0.0, TAU, 14, OUTLINE_COL, 2.5)
			else:
				draw_arc(pos, r * 0.8, 0.0, TAU, 18, OUTLINE_COL, 6.5)
				draw_arc(pos, r * 0.8, 0.0, TAU, 18, col, 3.0)
		"ear":
			draw_circle(pos - Vector2(0, r * 0.2), r * 0.8, OUTLINE_COL)
			draw_circle(pos + Vector2(-r * 0.15, r * 0.5), r * 0.55, OUTLINE_COL)
			draw_circle(pos - Vector2(0, r * 0.2), r * 0.62, col)
			draw_circle(pos + Vector2(-r * 0.15, r * 0.5), r * 0.38, col)
			draw_arc(pos - Vector2(0, r * 0.2), r * 0.32, PI, TAU + 0.8, 10, OUTLINE_COL, 2.0)
		"feather", "grass":
			for i in range(3):
				var tip := pos + Vector2(float(i - 1) * r * 0.7, -r)
				draw_line(pos + Vector2(0, r * 0.6), tip, OUTLINE_COL, 5.0)
				draw_line(pos + Vector2(0, r * 0.6), tip, col, 2.6)
		"stitch":
			for i in range(3):
				var sx := pos + Vector2(float(i - 1) * r * 0.9, sin(float(i) * 2.0) * 4.0)
				draw_line(sx - Vector2(4, 0), sx + Vector2(5, 0), col, 3.5)
		"clothespin", "key", "driftwood", "bell_cord":
			draw_line(pos - Vector2(r, 0), pos + Vector2(r, 0), OUTLINE_COL, 6.0)
			draw_line(pos - Vector2(r, 0), pos + Vector2(r, 0), col, 3.0)
		_:
			var poly := PackedVector2Array([
				pos + Vector2(0, -r),
				pos + Vector2(r * 0.85, r * 0.7),
				pos + Vector2(-r * 0.85, r * 0.7),
			])
			draw_colored_polygon(poly, col)
			draw_polyline(PackedVector2Array([poly[0], poly[1], poly[2], poly[0]]), OUTLINE_COL, 2.5, true)
