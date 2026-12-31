extends RefCounted
## 遊びやすさの設定。記録とは別のファイルに置くので、記録を消しても残る。

static var path: String = "user://settings.json"
const DEFAULTS := {
	"difficulty": 1, "font": 0, "left_handed": false, "button_size": 1.0, "button_raise": 0.0,
	"shake": 1.0, "light": 1.0, "music": 0.65, "sfx": 0.85, "phone": 0.35, "notes": 0, "finish": true, "idle": true,
}

static var values: Dictionary = {}


static func load_all() -> void:
	values = DEFAULTS.duplicate()
	if FileAccess.file_exists(path):
		var j := JSON.new()
		if j.parse(FileAccess.get_file_as_string(path)) == OK and j.data is Dictionary:
			for k in DEFAULTS.keys():
				if j.data.has(k):
					values[k] = j.data[k]
	apply_audio()


static func fetch(key: String) -> Variant:
	if values.is_empty():
		values = DEFAULTS.duplicate()
	return values.get(key, DEFAULTS.get(key))


static func store(key: String, v: Variant) -> void:
	fetch(key)
	values[key] = v
	if key in ["music", "sfx", "phone"]:
		apply_audio()
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(values))
		f.close()
		DirAccess.rename_absolute(ProjectSettings.globalize_path(path + ".tmp"), ProjectSettings.globalize_path(path))


static var _bold: FontVariation = null


## 文字を、小さくても読める太さにする。元の文字の形は、いちばん細い太さで表示されてしまうため
static func apply_weight() -> void:
	if _bold == null:
		var base: Variant = load("res://assets/fonts/NotoSansJP-Variable.ttf")
		if not base is Font:
			return
		_bold = FontVariation.new()
		_bold.base_font = base
		_bold.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 600}
	ThemeDB.fallback_font = _bold
	ThemeDB.get_default_theme().default_font = _bold


static func apply_audio() -> void:
	AudioManager.music_volume = float(fetch("music"))
	AudioManager.sfx_volume = float(fetch("sfx"))
	AudioManager.phone_volume = float(fetch("phone"))


static func difficulty() -> Dictionary:
	var list: Array = preload("res://scripts/systems/content.gd").cfg("difficulty", [])
	return list[clampi(int(fetch("difficulty")), 0, list.size() - 1)] if list.size() > 0 else {}


static func font_scale() -> float:
	var list: Array = preload("res://scripts/systems/content.gd").cfg("font_scales", [1.0])
	return float(list[clampi(int(fetch("font")), 0, list.size() - 1)])


## 画面の文字を、設定の倍率で大きくする。元の大きさを覚えておくので、何度呼んでもよい。
static func apply_font(root: Node) -> void:
	var k := font_scale()
	var keys := ["normal_font_size", "bold_font_size"] if root is RichTextLabel else ["font_size"]
	if root is Label or root is BaseButton or root is RichTextLabel or root is LineEdit:
		for key in keys:
			var tag: String = "base_" + String(key)
			if not root.has_meta(tag):
				root.set_meta(tag, root.get_theme_font_size(key))
			root.add_theme_font_size_override(key, int(round(float(root.get_meta(tag)) * k)))
	for c in root.get_children():
		apply_font(c)
