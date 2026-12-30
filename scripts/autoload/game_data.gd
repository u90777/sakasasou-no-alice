extends Node
## ゲーム内の数値・定義JSONを一元管理する共通データローダー。
## OTA更新で取得した user://ota/data/ があれば優先して読み込み、なければ res://data/ を使う。

signal data_reloaded

var balance: Dictionary = {}
var world_tree: Dictionary = {}
var fields: Array = []
var fields_by_id: Dictionary = {}
var field_defs: Dictionary = {}
var field_def_order: Array[String] = []
var enemies: Array = []
var enemies_by_id: Dictionary = {}
var enemies_by_field: Dictionary = {}
var enemy_types: Dictionary = {}
var skills: Array = []
var skills_by_id: Dictionary = {}
var system_text: Dictionary = {}
var character_data: Dictionary = {}

# 段階2：装備・追加効果・伝説・素材データ
var affixes: Array = []
var affixes_by_id: Dictionary = {}
var affixes_by_slot: Dictionary = {}
var legendaries: Array = []
var legendaries_by_id: Dictionary = {}
var legendaries_by_slot: Dictionary = {}
var materials: Array = []
var materials_by_id: Dictionary = {}
var materials_by_enemy: Dictionary = {}

# 段階3：分解強化・仕立て・余り素材・技の樹・手ごたえ設定
var upgrade_data: Dictionary = {}
var tailoring_data: Dictionary = {}
var tailoring_by_id: Dictionary = {}
var material_sinks: Dictionary = {}
var skill_tree_data: Dictionary = {}
var skill_tree_nodes_by_id: Dictionary = {}
var combat_feel: Dictionary = {}

var app_title: String = ""
var app_package: String = ""
var debug_speed_multiplier: float = 1.0


func _ready() -> void:
	reload_all()


func reload_all() -> void:
	balance = _load_json_dict("balance.json")
	world_tree = _load_json_dict("world_tree.json")
	fields = _load_json_array("fields.json")
	enemies = _load_json_array("enemies.json")
	enemy_types = _load_json_dict("enemy_types.json")
	system_text = _load_json_dict("system_text.json")
	character_data = _load_json_dict("character.json")
	affixes = _load_json_array("affixes.json")
	legendaries = _load_json_array("legendaries.json")
	materials = _load_json_array("materials.json")
	upgrade_data = _load_json_dict("upgrade.json")
	tailoring_data = _load_json_dict("tailoring.json")
	material_sinks = _load_json_dict("material_sinks.json")
	skill_tree_data = _load_json_dict("skill_tree.json")
	combat_feel = _load_json_dict("config/combat_feel.json")

	var skills_doc: Dictionary = _load_json_dict("skills.json")
	skills = skills_doc.get("skills", [])
	skills_by_id.clear()
	for s in skills:
		if s is Dictionary and s.has("id"):
			skills_by_id[String(s["id"])] = s

	var app_cfg: Dictionary = balance.get("app", {})
	app_title = String(app_cfg.get("title", "逆さ葬のアリス"))
	app_package = String(app_cfg.get("package", "jp.sakasasou.alice"))
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_title(app_title)

	fields_by_id.clear()
	for f in fields:
		if f is Dictionary and f.has("id"):
			fields_by_id[String(f["id"])] = f

	enemies_by_id.clear()
	enemies_by_field.clear()
	for e in enemies:
		if e is Dictionary and e.has("id"):
			var eid := String(e["id"])
			enemies_by_id[eid] = e
			var fid := String(e.get("field", ""))
			if not enemies_by_field.has(fid):
				enemies_by_field[fid] = []
			enemies_by_field[fid].append(e)

	affixes_by_id.clear()
	affixes_by_slot = {"武器": [], "防具": [], "飾り": []}
	for a in affixes:
		if a is Dictionary and a.has("id"):
			var aid := String(a["id"])
			affixes_by_id[aid] = a
			var slot_str := String(a.get("slot", ""))
			for slot_key in ["武器", "防具", "飾り"]:
				if slot_str.find(slot_key) != -1:
					affixes_by_slot[slot_key].append(a)

	legendaries_by_id.clear()
	legendaries_by_slot = {"武器": [], "防具": [], "飾り": []}
	for leg in legendaries:
		if leg is Dictionary and leg.has("id"):
			var lid := String(leg["id"])
			legendaries_by_id[lid] = leg
			var lslot := String(leg.get("slot", "武器"))
			if legendaries_by_slot.has(lslot):
				legendaries_by_slot[lslot].append(leg)

	materials_by_id.clear()
	materials_by_enemy.clear()
	for m in materials:
		if m is Dictionary and m.has("id"):
			var mid := String(m["id"])
			materials_by_id[mid] = m
			var enemy_key := String(m.get("enemy", ""))
			if enemy_key != "":
				materials_by_enemy[enemy_key] = m

	tailoring_by_id.clear()
	var t_gear: Array = tailoring_data.get("gear", [])
	for tg in t_gear:
		if tg is Dictionary and tg.has("id"):
			tailoring_by_id[String(tg["id"])] = tg

	skill_tree_nodes_by_id.clear()
	var st_nodes: Array = skill_tree_data.get("nodes", [])
	for sn in st_nodes:
		if sn is Dictionary and sn.has("id"):
			skill_tree_nodes_by_id[int(sn["id"])] = sn

	load_field_defs()
	data_reloaded.emit()


func load_field_defs() -> void:
	field_defs.clear()
	field_def_order.clear()
	var seen: Dictionary = {}

	# res://data/field_defs（および開発環境の実ディレクトリ）と user://ota/data/field_defs を走査（OTA優先）
	var scan_dirs: Array[String] = ["res://data/field_defs"]
	if not OS.has_feature("standalone"):
		var abs_defs := ProjectSettings.globalize_path("res://data/field_defs")
		if abs_defs != "" and DirAccess.dir_exists_absolute(abs_defs):
			scan_dirs.append(abs_defs)
	scan_dirs.append("user://ota/data/field_defs")

	for dir_path in scan_dirs:
		var dir := DirAccess.open(dir_path)
		if dir == null:
			continue
		dir.list_dir_begin()
		var fname := dir.get_next()
		while fname != "":
			if not dir.current_is_dir() and fname.ends_with(".json"):
				var full_path := "%s/%s" % [dir_path, fname]
				var parsed: Variant = _parse_json_file(full_path)
				if parsed is Dictionary and parsed.has("id"):
					var fid := String(parsed["id"])
					field_defs[fid] = parsed
					seen[fid] = true
			fname = dir.get_next()
		dir.list_dir_end()

	# 段階順・ID順で安定した並びに整える（球への割り当てが固定になる）
	var keys: Array[String] = []
	for k in seen.keys():
		keys.append(String(k))
	keys.sort_custom(func(a: String, b: String) -> bool:
		var sa: int = int(field_defs[a].get("order", 100))
		var sb: int = int(field_defs[b].get("order", 100))
		if sa != sb:
			return sa < sb
		return a < b
	)
	field_def_order = keys


func get_active_field_ids() -> Array[String]:
	return field_def_order.duplicate()


func get_field_def(field_id: String) -> Dictionary:
	if field_defs.has(field_id):
		return field_defs[field_id]
	if field_def_order.size() > 0:
		return field_defs[field_def_order[0]]
	return {}


func get_field_name(field_id: String) -> String:
	if field_defs.has(field_id) and field_defs[field_id].has("name"):
		return String(field_defs[field_id]["name"])
	if fields_by_id.has(field_id):
		return String(fields_by_id[field_id].get("name", field_id))
	return field_id


func get_player_stat(key: String, default_val: Variant = 0) -> Variant:
	var p: Dictionary = balance.get("player", {})
	return p.get(key, default_val)


func get_world_setting(key: String, default_val: Variant = 0) -> Variant:
	var w: Dictionary = balance.get("world", {})
	return w.get(key, default_val)


func get_spawn_setting(key: String, default_val: Variant = 0) -> Variant:
	var s: Dictionary = balance.get("spawn", {})
	return s.get(key, default_val)


func get_loot_setting(key: String, default_val: Variant = 0) -> Variant:
	var l: Dictionary = balance.get("loot", {})
	return l.get(key, default_val)


func get_exp_setting(key: String, default_val: Variant = 0) -> Variant:
	var e: Dictionary = balance.get("exp", {})
	return e.get(key, default_val)


func get_enemy_growth_setting(key: String, default_val: Variant = 0) -> Variant:
	var g: Dictionary = balance.get("enemy_growth", {})
	return g.get(key, default_val)


func get_weakness_multiplier() -> float:
	var w: Dictionary = balance.get("weakness", {})
	var pct: float = float(w.get("damage_bonus_pct", 50.0))
	return 1.0 + pct / 100.0


func get_text(key: String, fallback: String = "") -> String:
	var v: Variant = system_text.get(key, fallback)
	if v is Array and v.size() > 0:
		return String(v[0])
	return String(v)


func get_stage1_enemies_for_field(field_id: String) -> Array:
	var def := get_field_def(field_id)
	var def_enemies: Array = def.get("enemies", [])
	var out: Array = []
	for item in def_enemies:
		if item is Dictionary and item.has("id"):
			var eid := String(item["id"])
			if enemies_by_id.has(eid):
				out.append({
					"data": enemies_by_id[eid],
					"weight": float(item.get("weight", 1.0))
				})
	if out.size() > 0:
		return out
	# フォールバック：enemies.json から該当フィールドの main 敵を読む
	var list: Array = enemies_by_field.get(field_id, [])
	var ratios: Array = get_spawn_setting("main_enemy_ratio", [0.7, 0.3])
	var idx := 0
	for e in list:
		if String(e.get("class", "")) == "main":
			var w: float = float(ratios[idx]) if idx < ratios.size() else 0.5
			out.append({"data": e, "weight": w})
			idx += 1
	return out


func resolve_asset_path(res_path: String) -> String:
	if res_path.begins_with("res://"):
		var rel := res_path.substr(6)
		var ota_path := "user://ota/" + rel
		if FileAccess.file_exists(ota_path):
			return ota_path
	return res_path


func load_texture(res_path: String) -> Texture2D:
	var resolved := resolve_asset_path(res_path)
	if resolved.begins_with("user://"):
		var img := Image.load_from_file(resolved)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	if ResourceLoader.exists(res_path):
		var tex := load(res_path)
		if tex is Texture2D:
			return tex
	return null


func _resolve_data_path(rel_name: String) -> String:
	var ota_path := "user://ota/data/" + rel_name
	if FileAccess.file_exists(ota_path):
		return ota_path
	return "res://data/" + rel_name


func _load_json_dict(rel_name: String) -> Dictionary:
	var parsed: Variant = _parse_json_file(_resolve_data_path(rel_name))
	if parsed is Dictionary:
		return parsed
	return {}


func _load_json_array(rel_name: String) -> Array:
	var parsed: Variant = _parse_json_file(_resolve_data_path(rel_name))
	if parsed is Array:
		return parsed
	return []


func _parse_json_file(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var txt := f.get_as_text()
	f.close()
	var json := JSON.new()
	var err := json.parse(txt)
	if err != OK:
		push_warning("JSON parse error in %s: %s" % [path, json.get_error_message()])
		return null
	return json.data
