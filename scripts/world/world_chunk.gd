extends Node2D
## 1024x1024画素の1区画を描画・衝突管理する再利用ノード（プールで使い回す）。
## 小場面の近接重複防止、境目の混ざり（濡れたシャツを着たソファ等）、目印（300px以上）、
## 世界端の濃い霧をすべてデータ定義(field_defs)から決定論的に構築する。

const SOFT := preload("res://scripts/systems/soft.gd")
const TEX := preload("res://scripts/systems/content.gd")
const SCENERY := preload("res://scripts/world/scenery.gd")
const MAX_COLLIDERS := 16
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
var _ground: Node2D                       # 地面だけを描く、いちばん下の層
var _old_ground: Node2D                   # 入れ替わる前の地面
var _mats: Array[ShaderMaterial] = []
var _keys: Array[String] = []             # この区画の地面に出るエリア(1つか2つ)
var _movers: Array[Dictionary] = []       # 動く部品と、空を行く物
var _tufts: Array[Dictionary] = []        # 地面の草、小石、小物
var _decor_name: String = ""
var _pieces: Array[Dictionary] = []       # 大きな名所
var _decor: Node2D
var _zone: int = 1                        # 0=広場 1=ふつう 2=茂み
var _river_half: float = 0.0
var _colliders: Array[StaticBody2D] = []
var _collider_shapes: Array[CircleShape2D] = []


func _ready() -> void:
	z_index = -10
	for i in 2:
		var g := Node2D.new()
		g.name = "Ground%d" % i
		g.z_index = -1                    # となりの区画の物の上に、地面がかぶらないように
		g.material = SCENERY.material()
		g.visible = false
		g.draw.connect(_draw_ground.bind(g))
		add_child(g)
		_mats.append(g.material)
	_ground = get_child(0)
	_old_ground = get_child(1)
	_old_ground.z_index = -1
	_decor = Node2D.new()
	_decor.name = "Decor"
	add_child(_decor)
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
	if _ground.visible:
		# 今の地面を上に残し、下で新しい地面に入れ替える
		var g := _ground
		_ground = _old_ground
		_old_ground = g
		move_child(_old_ground, 1)
		_old_tiles.clear()
	_fade = 1.0
	set_process(true)


func _process(delta: float) -> void:
	_fade = maxf(0.0, _fade - delta / 2.5)
	if _fade <= 0.0:
		_old_tiles.clear()
		_old_ground.visible = false
		set_process(false)
	_old_ground.modulate.a = _fade
	if not _old_tiles.is_empty():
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
	_ground.visible = false
	_old_ground.visible = false
	_clear_decor()
	for i in _colliders.size():
		var sb := _colliders[i]
		(sb.get_child(0) as CollisionShape2D).shape = _collider_shapes[i]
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
	_clear_decor()
	for i in _colliders.size():
		var sb := _colliders[i]
		(sb.get_child(0) as CollisionShape2D).shape = _collider_shapes[i]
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
				if ginfo.has("texture") and SCENERY.field(tfid).is_empty():
					tex = TEX.tex_path(String(ginfo["texture"]))
				if g_idx == 1 and tdef.get("colors", {}).has("ground_alt"):
					fallback_col = Color(String(tdef["colors"]["ground_alt"]))
			_tiles.append({
				"rect": Rect2(float(tx) * tile_sz, float(ty) * tile_sz, tile_sz, tile_sz),
				"tex": tex,
				"color": fallback_col,
				"night": bool(ts.get("is_night", false)) and tfid == "parlor",
			})

	_setup_ground(layout)
	var zn := SCENERY.noise_at(Vector2(cx, cy) + Vector2(0.5, 0.5))
	var sc := SCENERY.cfg()
	var look := SCENERY.field(_keys[0] if not _keys.is_empty() else primary_field_id)
	_zone = 1
	_river_half = 0.0
	if not look.is_empty():
		_zone = 2 if zn.r >= float(sc["dense_from"]) else (0 if zn.r <= float(sc["open_to"]) else 1)
		_river_half = float(look["river"]["half"])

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

	# 大きな名所(3つの形)と、空を行く物
	if not look.is_empty() and not is_start_chunk:
		if landmark_info.is_empty() and layout.hash_coords(cx, cy, 9101) % 100 < int(sc["piece_pct"]):
			col_idx = _add_piece(look, layout.hash_coords(cx, cy, 9102), col_idx)
		_add_fly(look, layout.hash_coords(cx, cy, 9103))

	# 4. 小場面（6つの決まった並び。近接重複しないインデックス計算）
	var vignettes: Array = primary_def.get("vignettes", [])
	if vignettes.size() > 0 and landmark_info.is_empty() and not is_start_chunk and _pieces.is_empty():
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
	var size_range: Array = [1.0, 1.0]
	if not look.is_empty() and not is_start_chunk:
		# 茂みは込み合い、広場は空く。大きさもそろえない
		var cr: Array = sc[["open_count", "mid_count", "dense_count"][_zone]]
		large_count = rng.randi_range(int(cr[0]), int(cr[1]))
		size_range = sc["dense_scale"] if _zone == 2 else sc["scale"]
	for _i in range(large_count):
		if large_list.is_empty():
			break
		var pos := Vector2(rng.randf_range(130.0, _chunk_size - 130.0), rng.randf_range(130.0, _chunk_size - 130.0))
		if is_start_chunk and pos.distance_to(Vector2.ZERO) < 280.0:
			continue
		var k := rng.randf_range(float(size_range[0]), float(size_range[1]))
		var picked := _pick_weighted(large_list, rng)
		for _try in 3:
			if _is_free(pos, 130.0 * k):
				break
			pos = Vector2(rng.randf_range(110.0, _chunk_size - 110.0), rng.randf_range(110.0, _chunk_size - 110.0))
		if not landmark_info.is_empty() and pos.distance_to(Vector2(_chunk_size * 0.5, _chunk_size * 0.5)) < 240.0:
			continue
		if not is_start_chunk and not look.is_empty() and not _is_free(pos, 100.0 * k):
			continue
		col_idx = _add_large_prop(picked, pos, col_idx, k)

	var small_list: Array = primary_def.get("small_props", [])
	var small_count := rng.randi_range(5, 8)
	if not look.is_empty():
		small_count += [2, 4, 8][_zone]
	for _i in range(small_count):
		if small_list.is_empty():
			break
		var spos := Vector2(rng.randf_range(64.0, _chunk_size - 64.0), rng.randf_range(64.0, _chunk_size - 64.0))
		var spdef: Dictionary = small_list[rng.randi() % small_list.size()]
		_add_small_prop(spdef, spos)

	_add_tufts(look, rng)
	is_configured = true
	visible = true
	queue_redraw()


## 草や小石を、かたまりで散らす。茂みでは多く、広場では少なく
func _add_tufts(look: Dictionary, rng: RandomNumberGenerator) -> void:
	_tufts.clear()
	_decor_name = String(look.get("decor", ""))
	if _decor_name == "":
		return
	for _i in [6, 9, 13][_zone]:
		var c := Vector2(rng.randf_range(40.0, _chunk_size - 40.0), rng.randf_range(40.0, _chunk_size - 40.0))
		var kind := rng.randi_range(0, 3)
		for _j in rng.randi_range(2, 5):
			_try_tuft(c + Vector2(rng.randf_range(-95.0, 95.0), rng.randf_range(-60.0, 60.0)), kind if rng.randf() < 0.7 else rng.randi_range(0, 3), rng.randf_range(46.0, 78.0))
	for _i in rng.randi_range(2, 4):
		_try_tuft(Vector2(rng.randf_range(40.0, _chunk_size - 40.0), rng.randf_range(40.0, _chunk_size - 40.0)), rng.randi_range(4, 5), rng.randf_range(50.0, 64.0))
	_tufts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["pos"].y < b["pos"].y)


func _try_tuft(at: Vector2, cell: int, size: float) -> void:
	if at.x < 20.0 or at.y < 40.0 or at.x > _chunk_size - 20.0 or at.y > _chunk_size - 10.0:
		return
	if _is_reserved(at, 10.0) or (_river_half > 0.0 and SCENERY.on_way(Vector2(chunk_coord) + at / _chunk_size, _river_half - 14.0)):
		return
	_tufts.append({"pos": at, "cell": cell, "size": size})


## 地面の色と、となりのエリアとの境目を決める
func _setup_ground(layout: RefCounted) -> void:
	_keys.clear()
	var got: Array[String] = []
	var count: Dictionary = {}
	for y in 3:
		for x in 3:
			var k := SCENERY.key_of(layout.sample_field(_chunk_world_origin + Vector2(x, y) * _chunk_size * 0.5))
			got.append(k)
			count[k] = int(count.get(k, 0)) + 1
	var main_key := got[4]
	_ground.visible = not SCENERY.field(main_key).is_empty()
	if not _ground.visible:
		return
	_keys.append(main_key)
	var others: Array = count.keys().filter(func(k: String) -> bool: return k != main_key and not SCENERY.field(k).is_empty())
	others.sort_custom(func(p: String, q: String) -> bool: return int(count[p]) > int(count[q]) or (int(count[p]) == int(count[q]) and p < q))
	for k in others.slice(0, 2):
		_keys.append(k)
	var mat: ShaderMaterial = _ground.material
	for i in 3:
		SCENERY.apply(mat, "abc"[i], _keys[mini(i, _keys.size() - 1)])
	mat.set_shader_parameter("kinds", float(_keys.size()))
	mat.set_shader_parameter("org", Vector2(posmod(chunk_coord.x, 48), posmod(chunk_coord.y, 48)))
	for y in 3:
		var v := Vector3.ZERO
		for x in 3:
			v[x] = float(maxi(0, _keys.find(got[y * 3 + x])))
		mat.set_shader_parameter("w%d" % y, v)
	mat.set_meta("keys", _keys.duplicate())
	mat.set_meta("base", SCENERY.look_of(main_key)["base"])


func _draw_ground(g: Node2D) -> void:
	if not g.visible:
		return
	var mat: ShaderMaterial = g.material
	var ks: Array = mat.get_meta("keys", [])
	for i in ks.size():
		mat.set_shader_parameter("tint_" + "abc"[i], Color.WHITE if String(ks[i]) == "parlor_night" else day_tint)
	mat.set_shader_parameter("grey", 1.0 if no_red else 0.0)
	# 描画の決まりが動かない端末でも、そのエリアの色が見えるように、下地に色を塗っておく。
	# (ここで地面の絵を使うと、旧式の描画では「くり返し」の設定が打ち消し合い、模様が消える)
	g.draw_rect(Rect2(0, 0, _chunk_size, _chunk_size), mat.get_meta("base", Color.GRAY), true)


func _clear_decor() -> void:
	_movers.clear()
	_pieces.clear()
	# 走り続けても溜まらないように、その場で片付ける
	for c in _decor.get_children():
		c.free()


func _sprite(tex_name: String, size: float, parent: Node) -> Sprite2D:
	var sp := Sprite2D.new()
	sp.texture = SCENERY.art(_keys[0], tex_name)
	if sp.texture != null:
		sp.scale = Vector2.ONE * size / float(sp.texture.get_width())
	parent.add_child(sp)
	return sp


## 大きな名所を1つ置く。当たり判定は、足元の円だけ
func _add_piece(look: Dictionary, h: int, col_idx: int) -> int:
	var list: Array = look["pieces"]
	var pd: Dictionary = list[h % list.size()]
	var pos := Vector2(300 + (h / 7) % 424, 430 + (h / 3011) % 300)
	if _is_reserved(pos - Vector2(0, 200), 330.0):
		return col_idx
	var size := float(pd["h"])
	var k := size / 512.0
	var flat := bool(pd["flat"])
	var sp := _sprite(String(pd["tex"]), size, _decor)
	var top := pos - Vector2(256, 456) * k        # 絵の左上
	sp.position = top + Vector2(256, 256) * k
	var half := 0.0
	for c in pd["col"]:
		half = maxf(half, absf(float(c[0]) - 256.0) + float(c[3] if c.size() > 3 else c[2]))
	_pieces.append({"node": sp, "pos": pos, "h": size, "flat": flat, "tex": String(pd["tex"]), "half": half * k})
	# 部品の位置と大きさは、512画素の下絵の目盛りで書いてある
	var q := float(sp.texture.get_width()) / 512.0 if sp.texture != null else 1.0
	for part in pd["parts"]:
		var ps := _sprite(String(part["tex"]), float(part["size"]) * q, sp)
		ps.position = Vector2(float(part["at"][0]), float(part["at"][1])) * q - Vector2(256, 256) * q
		if String(part["pivot"]) == "t":
			ps.offset = Vector2(0, 0.5 * float(ps.texture.get_height()) if ps.texture != null else 0.0)
		_movers.append({"node": ps, "kind": String(part["move"]), "at": ps.position, "q": q, "speed": float(part["speed"]), "amp": float(part["amp"]), "phase": float(h % 628) / 100.0})
	for c in pd["col"]:
		if col_idx < MAX_COLLIDERS:
			var sb := _colliders[col_idx]
			sb.position = top + Vector2(float(c[0]), float(c[1])) * k
			if c.size() > 3:
				# 横に広い物は、くぼみの無い1つの形にする(円を並べると、くぼみに敵がはまる)
				var bar := CapsuleShape2D.new()
				bar.radius = float(c[2]) * k
				bar.height = float(c[3]) * 2.0 * k
				var cs: CollisionShape2D = sb.get_child(0)
				cs.shape = bar
				cs.rotation = PI * 0.5
			else:
				_collider_shapes[col_idx].radius = float(c[2]) * k
			sb.collision_layer = 4
			sb.process_mode = Node.PROCESS_MODE_INHERIT
			col_idx += 1
	return col_idx


## 空を行く物。触れないし、じゃまもしない
func _add_fly(look: Dictionary, h: int) -> void:
	var fd: Dictionary = look["fly"]
	if h % 3 == 0:
		return
	for i in int(fd["count"]):
		var hh := h / (i * 5 + 3)
		if _is_reserved(Vector2(hh % 900 + 60, (hh / 13) % 760 + 60), 160.0):
			continue
		var sp := _sprite(String(fd["tex"]), float(fd["size"]) * (0.8 + float(hh % 40) / 100.0), _decor)
		_movers.append({"node": sp, "kind": "fly", "at": Vector2(hh % 900 + 60, (hh / 13) % 760 + 60), "speed": 0.16 + float(hh % 9) * 0.012, "amp": 150.0 + float(hh % 90), "phase": float(hh % 628) / 100.0, "base": sp.scale})


## 主人公の近くの区画だけ、毎コマ呼ばれる
func animate(t: float, player_local: Vector2) -> void:
	for m in _movers:
		var n: Sprite2D = m["node"]
		var a := t * float(m["speed"]) + float(m["phase"])
		var amp: float = m["amp"]
		match String(m["kind"]):
			"swing": n.rotation = sin(a) * amp
			"spin": n.rotation = fposmod(a, TAU)
			"dial": n.rotation = -maxf(0.0, sin(a)) * 2.2      # 回して、戻る
			"disc": n.rotation = sin(a) * 0.35
			"needle": n.position.y = float(m["at"].y) + absf(sin(a)) * amp * float(m["q"])
			"puff":
				var p := fposmod(a * 0.25, 1.0)
				n.position = Vector2(m["at"]) + Vector2(-p * 40.0, -p * amp * 4.0) * float(m["q"])
				n.modulate.a = sin(p * PI) * 0.9
			"fly":
				var v := Vector2(sin(a), sin(a * 1.7) * 0.42) * amp
				n.position = Vector2(m["at"]) + v + Vector2(0, sin(a * 7.0) * 7.0)
				n.rotation = cos(a * 1.7) * 0.16
	for pc in _pieces:
		if bool(pc["flat"]):
			continue
		# 主人公が後ろへ回ったら、手前に出して、透かす
		var d := player_local - Vector2(pc["pos"])
		var h: float = pc["h"]
		var behind := d.y < -12.0 and d.y > -h * 0.86 and absf(d.x) < h * 0.44
		var n: Sprite2D = pc["node"]
		n.z_index = 22 if behind else 0
		n.modulate.a = move_toward(n.modulate.a, 0.5 if behind else 1.0, 0.06)


## 川と小道、ほかの大きな物から離れているか
func _is_free(pos: Vector2, gap: float) -> bool:
	for l in _large_items:
		if pos.distance_to(Vector2(l["pos"])) < gap:
			return false
	for pc in _pieces:
		var d := pos - (Vector2(pc["pos"]) - Vector2(0, float(pc["h"]) * 0.36))
		if absf(d.x) < float(pc["h"]) * 0.5 + 40.0 and absf(d.y) < float(pc["h"]) * 0.5 + 40.0:
			return false
	return _river_half <= 0.0 or not SCENERY.on_way(Vector2(chunk_coord) + pos / _chunk_size, _river_half)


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


func _add_large_prop(pdef: Dictionary, pos: Vector2, col_idx: int, k: float = 1.0) -> int:
	if _is_reserved(pos, 40.0):
		return col_idx
	var tex: Texture2D = null
	if pdef.has("texture"):
		tex = TEX.tex_path(String(pdef["texture"]))
	_large_items.append({
		"pos": pos,
		"tex": tex,
		"shape": String(pdef.get("shape", "")),
		"height": float(pdef.get("display_height", 118.0)) * k,
		"color": Color(String(pdef.get("color", "#a8434b"))),
	})
	var rad := float(pdef.get("collider_radius", 0.0)) * k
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

	for g in [_ground, _old_ground]:
		if g.visible:
			g.queue_redraw()
	for pc in _pieces:
		pc["node"].visible = not no_furniture
		pc["node"].self_modulate = day_tint.lerp(Color.WHITE, 0.35)
		if no_furniture:
			draw_set_transform(Vector2(pc["pos"]), 0.0, Vector2(1.0, 0.42))
			draw_circle(Vector2.ZERO, float(pc["h"]) * 0.32, Color(1, 1, 1, 0.16))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 1. 地面タイル(景色の決まりが無い所だけ。ほかは _draw_ground)
	for t in ([] as Array[Dictionary]) if _ground.visible else _tiles:
		var rect: Rect2 = t["rect"]
		var tex: Texture2D = t["tex"]
		var tint := Color.WHITE if bool(t.get("night", false)) else day_tint
		if primary_field_id == "blank":
			tint = day_tint.lerp(Color.WHITE, 0.6)   # 余白の床は、夜でも白い
		if tex != null:
			draw_texture_rect(tex, rect, false, tint)
		else:
			draw_rect(rect, Color(t["color"]) * tint, true)
	if _fade > 0.0 and not _old_tiles.is_empty():
		for t in _old_tiles:
			var tint2 := Color.WHITE if bool(t.get("night", false)) else day_tint
			tint2.a = _fade
			if t["tex"] != null:
				draw_texture_rect(t["tex"], t["rect"], false, tint2)

	# 2. 地面の草や小石、小物。1枚の絵から切り出すので、まとめて描ける
	var dt := day_tint.lerp(Color.WHITE, 0.35)
	var decor_tex: Texture2D = TEX.tex(_decor_name) if _decor_name != "" else null
	if decor_tex != null and not no_furniture:
		var cs := float(decor_tex.get_height())
		for d in _tufts:
			var sz := float(d["size"])
			var at: Vector2 = d["pos"]
			draw_texture_rect_region(decor_tex, Rect2(at - Vector2(sz * 0.5, sz * 0.88), Vector2(sz, sz)), Rect2(float(d["cell"]) * cs, 0, cs, cs), dt)
	# 景色の決まりが無い所だけ、前からの小さな形
	if decor_tex == null:
		for s in _small_items:
			_draw_small_prop(Vector2(s["pos"]), String(s["shape"]), Color(s["color"]), float(s["size"]))
	# 大きな物の影は、物より先に、まとめて地面へ落とす
	if not no_shadow and not no_furniture:
		for pc in _pieces:
			var n: Sprite2D = pc["node"]
			if not bool(pc["flat"]) and n.texture != null:
				var ph: float = pc["h"]
				SOFT.cast(self, n.texture, Vector2(pc["pos"]), Rect2(Vector2(-ph * 0.5, -ph * 0.89), Vector2(ph, ph)), 0.30)
		for l in _large_items:
			if l["tex"] != null:
				var lh: float = float(l["height"])
				SOFT.cast(self, l["tex"], Vector2(l["pos"]) + Vector2(0, lh * 0.28), Rect2(Vector2(-lh * 0.5, -lh * 0.93), Vector2(lh, lh)), 0.30)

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
			if not no_shadow:
				SOFT.blob(self, pos + Vector2(h * 0.05, h * 0.27), h * 0.60, Color(0.07, 0.06, 0.16, 0.55), 0.36)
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
