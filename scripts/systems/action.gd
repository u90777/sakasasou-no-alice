extends RefCounted
## 戦いの動きの数値(data/config/action.json)を読む窓口。毎コマ読むので、答えを覚えておく。

const C := preload("res://scripts/systems/content.gd")

static var _memo: Dictionary = {}
static var _src: Dictionary = {}


static func fetch(path: String, def: Variant = null) -> Variant:
	var d: Dictionary = C.dict("config/action.json")
	if not is_same(d, _src):      # データが読み直された
		_src = d
		_memo.clear()
	if not _memo.has(path):
		var cur: Variant = d
		for k in path.split("/"):
			cur = cur[k] if cur is Dictionary and cur.has(k) else null
		_memo[path] = cur
	return _memo[path] if _memo[path] != null else def


static func num(path: String, def: float = 0.0) -> float:
	return float(fetch(path, def))


static func at(path: String, i: int, def: float) -> float:
	var a: Variant = fetch(path)
	return float(a[clampi(i, 0, a.size() - 1)]) if a is Array and a.size() > 0 else def
