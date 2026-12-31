extends RefCounted
## 半径524,288画素の円形世界のレイアウト計算を担当する純粋計算クラス。
## data/world_tree.json・data/fields.json・data/field_defs/*.json をもとに、
## どの座標にも決定論的に同じフィールド・境目・昼夜・目印・敵レベル帯を割り当てる。

var world_seed: int = 600600
var radius_px: float = 524288.0
var chunk_px: int = 1024
var landmark_every_chunks: int = 6
var border_mix_px: float = 2700.0
var start_field: String = "parlor"
var start_field_radius_px: float = 3600.0

var sphere_core_radius_px: float = 14040.0
var outside_from_nearest_px: float = 32400.0
var outside_level_per_minute: int = 2
var max_enemy_level: int = 100
var level_add: int = 0                  # 主人公がレベル20を超えた分。どこの敵も、この分だけ強くなる
const BASE_MAX := 20

# 野原の照明(段階6): スイッチで昼夜を入れ替えた一帯。 "x_y" -> true (3072画素四方)
const FLIP_ZONE_PX := 3072.0
var night_flips: Dictionary = {}
# 読みかけの谷(段階4): 今めくられているページ(0〜2)。部品の並びが3通りに変わる
var valley_page: int = 0
# 地図の穴(段階7)。開くまでは何もない円。開くと裏返しの街になる
const CONTENT := preload("res://scripts/systems/content.gd")
var hidden_open: bool = false
var hidden_center: Vector2 = Vector2(0, 120960)
var blank_from: float = INF             # ここより遠くは、余白
var hidden_radius: float = 0.0
var hidden_level: Vector2i = Vector2i(16, 20)

# 樹の外(段階8)。球ごとに、景色と敵を別々のフィールドから選ぶ。 "tx_ty_sphere" -> [景色, 敵]
var _mixed: Dictionary = {}
var _paths: Array = []                 # 球と球をつなぐ22本の道
var _path_half: float = 1620.0

var _spheres: Array[Dictionary] = []  # { "sphere": int, "center": Vector2, "canonical_field": String, "lv_min": int, "lv_max": int }
var _active_fields: Array[String] = []
var _copy_spacing: Vector2 = Vector2(194400.0, 237600.0)
var _game_data: Node = null


func refresh_from_data(game_data: Node = null) -> void:
	if game_data != null:
		_game_data = game_data
	if _game_data == null:
		return
	world_seed = int(_game_data.get_world_setting("seed", 600600))
	radius_px = float(_game_data.get_world_setting("radius_px", 524288.0))
	chunk_px = int(_game_data.get_world_setting("chunk_px", 1024))
	landmark_every_chunks = int(_game_data.get_world_setting("landmark_every_chunks", 6))
	border_mix_px = float(_game_data.get_world_setting("border_mix_px", 2700.0))
	start_field = String(_game_data.get_world_setting("start_field", "parlor"))
	start_field_radius_px = float(_game_data.get_world_setting("start_field_radius_px", 3600.0))
	max_enemy_level = int(_game_data.get_exp_setting("max_level", 100))

	sphere_core_radius_px = float(_game_data.world_tree.get("sphere_core_radius_px", 14040.0))
	var outside: Dictionary = _game_data.world_tree.get("outside", {})
	outside_from_nearest_px = float(outside.get("from_nearest_sphere_px", 32400.0))
	outside_level_per_minute = int(outside.get("level_per_minute", 2))
	var spacing: Array = outside.get("copy_spacing_px", [194400.0, 237600.0])
	if spacing.size() >= 2:
		_copy_spacing = Vector2(float(spacing[0]), float(spacing[1]))

	for f in _game_data._load_json_dict("hidden_fields.json").get("fields", []):
		_game_data.field_defs[String(f["id"])] = f
	var hs: Dictionary = _game_data.world_tree.get("hidden_sphere", {})
	if CONTENT.stage() >= 7 and not hs.is_empty():
		hidden_radius = float(hs.get("radius_px", 14040))
		hidden_center = Vector2(float(hs["center_px"][0]), float(hs["center_px"][1]))
		var hl: Array = _game_data.fields_by_id.get("inside_out", {}).get("level", [16, 20])
		hidden_level = Vector2i(int(hl[0]), int(hl[1]))
	_active_fields = _game_data.get_active_field_ids()
	if _active_fields.is_empty():
		_active_fields = ["parlor"]

	# 10個の球を fields.json から構築（sphere 1..10）
	_spheres.clear()
	var seen_sphere: Dictionary = {}
	for f in _game_data.fields:
		if not (f is Dictionary):
			continue
		var sp := int(f.get("sphere", 0))
		if sp <= 0 or seen_sphere.has(sp):
			continue
		seen_sphere[sp] = true
		var c: Array = f.get("center_px", [0, 0])
		var lv_arr: Array = f.get("level", [1, 4])
		var lv_min: int = int(lv_arr[0]) if lv_arr.size() >= 1 else 1
		var lv_max: int = int(lv_arr[1]) if lv_arr.size() >= 2 else lv_min
		_spheres.append({
			"sphere": sp,
			"center": Vector2(float(c[0]), float(c[1])),
			"canonical_field": String(f.get("id", "parlor")),
			"lv_min": lv_min,
			"lv_max": lv_max,
		})
	_spheres.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["sphere"]) < int(b["sphere"])
	)
	blank_from = float(outside.get("blank_from_px", 432000)) if CONTENT.stage() >= 9 else INF
	_mixed.clear()
	_paths.clear()
	if CONTENT.stage() >= 8:
		_build_mixed(float(outside.get("blank_from_px", 432000)))
		_path_half = float(_game_data.world_tree.get("path_width_px", 3240)) * 0.5
		_paths = _game_data.world_tree.get("paths", [])


func _center_of(sphere_num: int) -> Vector2:
	for s in _spheres:
		if int(s["sphere"]) == sphere_num:
			return Vector2(s["center"])
	return Vector2.ZERO


## 樹の外の組み合わせを、種から決める。景色12種類と、それとは違う敵11種類の132通りが、全部入るように並べるので、
## 余白より手前の樹に、全部の組み合わせが必ず1か所以上ある。
func _build_mixed(limit: float) -> void:
	var ids: Array = []
	for f in _game_data.fields:
		ids.append(String(f["id"]))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash_coords(8, 132, 8008)
	_shuffle(ids, rng)
	var foes := {}
	for a in ids:
		var l: Array = ids.filter(func(b: String) -> bool: return b != a)
		_shuffle(l, rng)
		foes[a] = l
	var near: Array = []
	var far: Array = []
	for ty in range(-3, 4):
		for tx in range(-4, 5):
			if tx == 0 and ty == 0:
				continue
			for s in _spheres:
				var c: Vector2 = Vector2(s["center"]) + Vector2(float(tx), float(ty)) * _copy_spacing
				(near if c.length() < limit - 16000.0 else far).append("%d_%d_%d" % [tx, ty, int(s["sphere"])])
	var n := 0
	for k in near + far:
		var a := String(ids[n % ids.size()])
		var i := (n / ids.size()) * 2
		_mixed[k] = [a, foes[a][i % 11], foes[a][(i + 1) % 11]]
		n += 1


static func _shuffle(l: Array, rng: RandomNumberGenerator) -> void:
	for i in range(l.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: Variant = l[i]
		l[i] = l[j]
		l[j] = t


## 樹の外の、その場所の [景色, 敵]。元の樹の中なら空
func mixed_at(world_pos: Vector2) -> Array:
	var k := _nearest_key(world_pos)
	return [_mixed[k][0], _foes_of(k, world_pos)] if _mixed.has(k) else []


## 1つの場所の左半分と右半分で、違う敵が出る
func _foes_of(k: String, world_pos: Vector2) -> String:
	var q := k.split("_")
	var c := _center_of(int(q[2])) + Vector2(float(int(q[0])), float(int(q[1]))) * _copy_spacing
	return String(_mixed[k][1 if world_pos.x < c.x else 2])


func _nearest_key(world_pos: Vector2) -> String:
	var bd := 1e18
	var out := ""
	var bx := int(round(world_pos.x / _copy_spacing.x))
	var by := int(round(world_pos.y / _copy_spacing.y))
	for ty in range(by - 1, by + 2):
		for tx in range(bx - 1, bx + 2):
			for s in _spheres:
				var dd := world_pos.distance_squared_to(Vector2(s["center"]) + Vector2(float(tx), float(ty)) * _copy_spacing)
				if dd < bd:
					bd = dd
					out = "" if tx == 0 and ty == 0 else "%d_%d_%d" % [tx, ty, int(s["sphere"])]
	return out


## 球と球をつなぐ道。道の上なら { id, a, b(両端), t(0〜1), side(道の真ん中からのずれ), dir, from, to }
func path_at(p: Vector2) -> Dictionary:
	var best := {}
	if _paths.is_empty() or in_hidden(p) or p.length() >= blank_from:
		return best
	var bd := _path_half
	var bx := int(round(p.x / _copy_spacing.x))
	var by := int(round(p.y / _copy_spacing.y))
	for ty in range(by - 1, by + 2):
		for tx in range(bx - 1, bx + 2):
			var off := Vector2(float(tx), float(ty)) * _copy_spacing
			for q in _paths:
				var a := _center_of(int(q["spheres"][0])) + off
				var b := _center_of(int(q["spheres"][1])) + off
				if p.distance_squared_to((a + b) * 0.5) > a.distance_squared_to(b):
					continue
				var d := (b - a).normalized()
				# 球の中心の近くは、球の景色のまま。道は、その外側から始まる
				var cut := minf(sphere_core_radius_px * 0.72, a.distance_to(b) * 0.3)
				var ln := a.distance_to(b) - cut * 2.0
				var u := (p - a).dot(d) - cut
				var side := (p - a).cross(d)
				if u >= 0.0 and u <= ln and absf(side) < bd:
					bd = absf(side)
					best = {"id": String(q["id"]), "a": a + d * cut, "b": b - d * cut, "t": u / ln, "side": side, "dir": d, "from": int(q["spheres"][0]), "to": int(q["spheres"][1])}
	return best


func in_blank(p: Vector2) -> bool:
	return p.length() >= blank_from


func in_hidden(p: Vector2) -> bool:
	return hidden_radius > 0.0 and p.distance_squared_to(hidden_center) < hidden_radius * hidden_radius


func get_enemy_level_range_at(world_pos: Vector2) -> Vector2i:
	var r := _base_range_at(world_pos)
	return Vector2i(mini(max_enemy_level, r.x + level_add), mini(max_enemy_level, r.y + level_add))


func _base_range_at(world_pos: Vector2) -> Vector2i:
	if in_hidden(world_pos):
		return hidden_level
	if _spheres.is_empty():
		refresh_from_data()
	if _spheres.is_empty():
		return Vector2i(1, 4)

	# 元の樹（sphere 1..10）から最も近い球を探す
	var best_dist: float = 1e18
	var best_min: int = 1
	var best_max: int = 4
	for s in _spheres:
		var center: Vector2 = Vector2(s["center"])
		var d: float = world_pos.distance_to(center)
		if d < best_dist:
			best_dist = d
			best_min = int(s["lv_min"])
			best_max = int(s["lv_max"])

	if best_dist > outside_from_nearest_px:
		# 樹の外（world_tree.json outside.rule）：一番近い元の樹の球の最高レベル + 1分(10,800px)ごとに+2（最高20）
		var extra_px: float = best_dist - outside_from_nearest_px
		var extra_min: int = int(floorf(extra_px / 10800.0)) + 1
		var lv: int = mini(BASE_MAX, best_max + extra_min * outside_level_per_minute)
		return Vector2i(lv, lv)

	return Vector2i(best_min, best_max)


func get_enemy_level_at(world_pos: Vector2, rng: RandomNumberGenerator = null) -> int:
	return mini(max_enemy_level, _base_level_at(world_pos, rng) + level_add)


func _base_level_at(world_pos: Vector2, rng: RandomNumberGenerator = null) -> int:
	if in_hidden(world_pos):
		var hk := 1.0 - world_pos.distance_to(hidden_center) / hidden_radius   # 奥ほど強い
		return clampi(int(round(lerpf(float(hidden_level.x), float(hidden_level.y), hk))), hidden_level.x, hidden_level.y)
	if _spheres.is_empty():
		refresh_from_data()
	if _spheres.is_empty():
		return 1

	var best_dist: float = 1e18
	var best_min: int = 1
	var best_max: int = 4
	for s in _spheres:
		var center: Vector2 = Vector2(s["center"])
		var d: float = world_pos.distance_to(center)
		if d < best_dist:
			best_dist = d
			best_min = int(s["lv_min"])
			best_max = int(s["lv_max"])

	if best_dist > outside_from_nearest_px:
		var extra_px: float = best_dist - outside_from_nearest_px
		var extra_min: int = int(floorf(extra_px / 10800.0)) + 1
		return mini(BASE_MAX, best_max + extra_min * outside_level_per_minute)

	# 球の中心ほど低く、外側へ離れるほどその球の上限レベルに近づく
	var t: float = clampf(best_dist / maxf(sphere_core_radius_px, 1.0), 0.0, 1.0)
	var base_lv: float = lerpf(float(best_min), float(best_max), t)
	var jitter: float = (rng.randf_range(-0.6, 0.6) if rng != null else randf_range(-0.6, 0.6))
	return clampi(int(round(base_lv + jitter)), best_min, mini(best_max, BASE_MAX))


func sample_field(world_pos: Vector2) -> Dictionary:
	if _spheres.is_empty():
		refresh_from_data()

	# 1. 出発点から20秒歩く範囲（半径3,600画素以内）は必ず応接間の野
	var dist_origin := world_pos.length()
	if dist_origin <= start_field_radius_px - 300.0:
		return {
			"primary": start_field,
			"secondary": "",
			"blend": 0.0,
			"is_border": false,
			"is_night": is_parlor_night(world_pos),
		}

	if dist_origin >= blank_from:
		return {"primary": "blank", "secondary": "", "blend": 0.0, "is_border": false, "is_night": false}

	if in_hidden(world_pos):
		return {"primary": "inside_out" if hidden_open else "hole", "secondary": "", "blend": 0.0, "is_border": false, "is_night": false}

	# 2. 元の樹または格子状に繰り返す樹のなかで最も近い2つの球を探す
	var best1_dist := 1e18
	var best2_dist := 1e18
	var best1_field := start_field
	var best2_field := start_field
	var best1_sphere := 1
	var best1_center := Vector2.ZERO
	var best1_key := ""

	var base_tx := int(round(world_pos.x / _copy_spacing.x))
	var base_ty := int(round(world_pos.y / _copy_spacing.y))
	for ty in range(base_ty - 1, base_ty + 2):
		for tx in range(base_tx - 1, base_tx + 2):
			var tree_offset := Vector2(float(tx) * _copy_spacing.x, float(ty) * _copy_spacing.y)
			for s in _spheres:
				var sp_num: int = int(s["sphere"])
				var center: Vector2 = Vector2(s["center"]) + tree_offset
				var d := world_pos.distance_to(center)
				if d < best1_dist:
					best2_dist = best1_dist
					best2_field = best1_field
					best1_dist = d
					best1_sphere = sp_num
					best1_center = center
					best1_key = "%d_%d_%d" % [tx, ty, sp_num]
					best1_field = _resolve_sphere_field(sp_num, String(s["canonical_field"]), tx, ty)
				elif d < best2_dist:
					best2_dist = d
					best2_field = _resolve_sphere_field(sp_num, String(s["canonical_field"]), tx, ty)

	# 3. 球1（出発点の球）は左(x<0)が応接間の野、右(x>=0)が乾いた海底（出発点半径3,600以内は必ず応接間）
	if best1_sphere == 1 and best1_center.length() < 10.0 and _active_fields.size() >= 2:
		var parlor_id := start_field
		var seabed_id := "seabed" if (_game_data != null and _game_data.field_defs.has("seabed")) else _active_fields[1]
		# 境目の線はまっすぐにせず、ゆるやかに曲げる
		var curve := sin(world_pos.y * 0.00055) * 620.0 + cos(world_pos.y * 0.00125) * 260.0
		var signed_x := world_pos.x - (start_field_radius_px + 650.0 + curve)
		var radial_margin := dist_origin - start_field_radius_px
		# 出発点円の外へ出て3時側へ進むと境目（幅2,700画素）を経て乾いた海底へ入る
		var seam := minf(signed_x, radial_margin - 450.0)
		var half_mix := border_mix_px * 0.5
		if seam <= -half_mix:
			return {
				"primary": parlor_id,
				"secondary": "",
				"blend": 0.0,
				"is_border": false,
				"is_night": is_parlor_night(world_pos),
			}
		elif seam >= half_mix:
			return {
				"primary": seabed_id,
				"secondary": "",
				"blend": 0.0,
				"is_border": false,
				"is_night": false,
			}
		else:
			var t := (seam + half_mix) / border_mix_px  # 0=parlor .. 1=seabed
			var primary := parlor_id if t < 0.5 else seabed_id
			var secondary := seabed_id if t < 0.5 else parlor_id
			var blend := (t * 2.0) if t < 0.5 else ((1.0 - t) * 2.0)
			return {
				"primary": primary,
				"secondary": secondary,
				"blend": clampf(blend, 0.0, 1.0),
				"is_border": true,
				"is_night": is_parlor_night(world_pos) if primary == parlor_id else false,
			}

	# 4. 異なる球どうしの境目も幅2,700画素・ゆるやかな曲線で混ぜる
	var edge_wave := sin(world_pos.x * 0.0007 + world_pos.y * 0.0005) * 480.0
	var diff := (best2_dist - best1_dist) + edge_wave
	var is_border := best1_field != best2_field and absf(diff) < border_mix_px
	var blend_v := 0.0
	if is_border:
		blend_v = clampf(1.0 - absf(diff) / border_mix_px, 0.0, 1.0)

	return {
		"primary": best1_field,
		"secondary": best2_field if is_border else "",
		"blend": blend_v,
		"is_border": is_border,
		"is_night": is_parlor_night(world_pos) if best1_field == "parlor" else false,
		"foes": _foes_of(best1_key, world_pos) if _mixed.has(best1_key) else "",
	}


func _resolve_sphere_field(sphere_num: int, canonical_field: String, tx: int, ty: int) -> String:
	if tx == 0 and ty == 0:
		if _game_data != null and _game_data.field_defs.has(canonical_field):
			return canonical_field
		# まだ作っていない球には、できているフィールドを球の番号順に順番に入れる
		return _active_fields[(sphere_num - 1) % _active_fields.size()]
	var mk := "%d_%d_%d" % [tx, ty, sphere_num]
	if _mixed.has(mk):
		return String(_mixed[mk][0])
	var h := hash_coords(tx * 31 + sphere_num, ty * 17 + sphere_num)
	return _active_fields[posmod(h, _active_fields.size())]


func is_parlor_night(world_pos: Vector2) -> bool:
	# 応接間の野の昼・夜は境目でくっきり分かれる（出発点(0,0)付近は昼で始まり、少し歩くと夜の区画が見える）
	var wave := sin(world_pos.x * 0.00095) * 420.0 + cos(world_pos.y * 0.00085) * 340.0
	var band: float = floorf((world_pos.y + wave + 760.0) / 2200.0)
	return (posmod(int(band), 2) == 1) != night_flips.has(flip_zone_key(world_pos))


static func flip_zone_key(world_pos: Vector2) -> String:
	return "%d_%d" % [int(floorf(world_pos.x / FLIP_ZONE_PX)), int(floorf(world_pos.y / FLIP_ZONE_PX))]


func get_spheres() -> Array[Dictionary]:
	return _spheres


## 元の樹で一番近い球 { sphere, center, canonical_field, dist }
func nearest_sphere(world_pos: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var bd := 1e18
	for s in _spheres:
		var dd := world_pos.distance_to(Vector2(s["center"]))
		if dd < bd:
			bd = dd
			best = s
	if best.is_empty():
		return {}
	var out := best.duplicate()
	out["dist"] = bd
	return out


func hash_coords(a: int, b: int, salt: int = 0) -> int:
	var h: int = world_seed ^ (a * 374761393) ^ (b * 668265263) ^ (salt * 1442695041)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return absi(h)


func make_chunk_rng(cx: int, cy: int, salt: int = 0) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash_coords(cx, cy, salt)
	return rng


func get_landmark_in_supercell(sx: int, sy: int) -> Dictionary:
	var h := hash_coords(sx, sy, 9091)
	var lx := sx * landmark_every_chunks + posmod(h, landmark_every_chunks)
	var ly := sy * landmark_every_chunks + posmod(h / 11, landmark_every_chunks)
	# 出発点の真上(0, 0)には置かず、少し離れた区画へ寄せる
	if lx == 0 and ly == 0:
		lx = 1
		ly = 1
	var world_pos := Vector2((float(lx) + 0.5) * float(chunk_px), (float(ly) + 0.5) * float(chunk_px))
	if world_pos.length() > radius_px - 2400.0:
		return {}
	if world_pos.length() >= blank_from:
		return _right_thing(h, Vector2i(lx, ly), world_pos)
	var kind_idx := posmod(h / 73, 3)
	var kinds := [
		{"id": "crossing", "name": "線路のない踏切", "texture": "res://assets/placeholder/landmark_crossing.png"},
		{"id": "kettle", "name": "家より大きいやかん", "texture": "res://assets/placeholder/landmark_kettle.png"},
		{"id": "stairs", "name": "野原に1つだけある階段", "texture": "res://assets/placeholder/landmark_stairs.png"},
	]
	var chosen: Dictionary = kinds[kind_idx]
	return {
		"key": "%d_%d" % [lx, ly],
		"chunk": Vector2i(lx, ly),
		"world_pos": world_pos,
		"kind": chosen["id"],
		"name": chosen["name"],
		"texture": chosen["texture"],
	}


## 余白には、何も間違っていない物が、離れて1つずつ置いてある
func _right_thing(h: int, at: Vector2i, world_pos: Vector2) -> Dictionary:
	var l: Array = CONTENT.dict("config/stage9.json").get("blank", {}).get("things", [])
	var all := 0
	for x in l:
		all += int(x["w"])
	var r := posmod(h / 73, maxi(1, all))
	for x in l:
		r -= int(x["w"])
		if r < 0:
			return {"key": "%d_%d" % [at.x, at.y], "chunk": at, "world_pos": world_pos, "kind": x["id"], "name": x["name"], "texture": "res://assets/placeholder/%s.png" % x["id"], "right": x}
	return {}


func get_landmark_for_chunk(cx: int, cy: int) -> Dictionary:
	var sx := int(floor(float(cx) / float(landmark_every_chunks)))
	var sy := int(floor(float(cy) / float(landmark_every_chunks)))
	var lm := get_landmark_in_supercell(sx, sy)
	if not lm.is_empty() and Vector2i(lm["chunk"]) == Vector2i(cx, cy):
		return lm
	return {}


func find_nearest_unvisited_landmark(world_pos: Vector2, visited: Dictionary) -> Dictionary:
	var cx := int(floor(world_pos.x / float(chunk_px)))
	var cy := int(floor(world_pos.y / float(chunk_px)))
	var sx := int(floor(float(cx) / float(landmark_every_chunks)))
	var sy := int(floor(float(cy) / float(landmark_every_chunks)))

	var best: Dictionary = {}
	var best_d2 := 1e24
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var lm := get_landmark_in_supercell(sx + dx, sy + dy)
			if lm.is_empty():
				continue
			if visited.has(lm["key"]):
				continue
			var d2 := world_pos.distance_squared_to(Vector2(lm["world_pos"]))
			if d2 < best_d2:
				best_d2 = d2
				best = lm
	return best


func get_vignette_index_for_chunk(cx: int, cy: int, vignette_count: int) -> int:
	if vignette_count <= 1:
		return 0
	# 周囲の区画と同じ小場面が近くに2度並ばないよう、座標の彩色パターン＋ハッシュでずらす
	var base := posmod(hash_coords(cx, cy, 4242), vignette_count)
	var slot := posmod(cx * 2 + cy * 3, vignette_count)
	return posmod(base + slot, vignette_count)


static func vector_to_clock_hour(vec: Vector2) -> int:
	# 上(0,-1)が12時、右(1,0)が3時、下(0,1)が6時、左(-1,0)が9時
	var deg := rad_to_deg(atan2(vec.x, -vec.y))
	if deg < 0.0:
		deg += 360.0
	var hour := int(round(deg / 30.0)) % 12
	return 12 if hour == 0 else hour
