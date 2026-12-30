extends RefCounted
## 段階4以降のデータ(住人、依頼、物語、設定値など)を読む共通の窓口。
## 自動更新で届いた版も GameData と同じ優先順位で読む。起動済みの共通部品(オートロード)は変更しない。

static var _dicts: Dictionary = {}
static var _arrays: Dictionary = {}


static func reload() -> void:
	_dicts.clear()
	_arrays.clear()


static func dict(rel: String) -> Dictionary:
	if not _dicts.has(rel):
		_dicts[rel] = GameData._load_json_dict(rel)
	return _dicts[rel]


static func array(rel: String) -> Array:
	if not _arrays.has(rel):
		_arrays[rel] = GameData._load_json_array(rel)
	return _arrays[rel]


static func cfg(path: String, default_val: Variant = null) -> Variant:
	var cur: Variant = dict("config/features.json")
	for k in path.split("/"):
		if cur is Dictionary and cur.has(k):
			cur = cur[k]
		else:
			return default_val
	return cur


static func num(path: String, default_val: float = 0.0) -> float:
	return float(cfg(path, default_val))


static func move(enemy_id: String) -> Dictionary:
	var m: Variant = dict("config/enemy_moves.json").get(enemy_id, {})
	return m if m is Dictionary else {}


static func by_id(rel: String, id: String) -> Dictionary:
	for x in array(rel):
		if x is Dictionary and String(x.get("id", "")) == id:
			return x
	return {}


static func stage() -> int:
	return int(cfg("content_stage", 6))


static var _tex_cache: Dictionary = {}


static func tex(name: String) -> Texture2D:
	return tex_path("res://assets/placeholder/%s.png" % name)


## 絵を1度だけ読み、持ち続ける。描いた後に絵を手放すと、白い四角になるため。
static func tex_path(path: String) -> Texture2D:
	if not _tex_cache.has(path):
		_tex_cache[path] = GameData.load_texture(path)
	return _tex_cache[path]


## できているフィールドの主な敵(依頼、呼び戻し、履歴書で使う)
static func main_enemies() -> Array:
	var out: Array = []
	for fid in GameData.get_active_field_ids():
		for e in GameData.enemies_by_field.get(fid, []):
			if String(e.get("class", "")) == "main" and int(e.get("stage", 99)) <= stage():
				out.append(e)
	return out


static func material_by_name(nm: String) -> Dictionary:
	for m in GameData.materials:
		if String(m.get("name", "")) == nm:
			return m
	return {}


static func field_of(id: String) -> Dictionary:
	return GameData.fields_by_id.get(id, {})
