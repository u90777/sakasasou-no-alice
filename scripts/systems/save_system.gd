extends RefCounted
## 記録の保存と読み込み。
## 別名で書く → 読み直して確かめる → 1つ前を控えに回す → 置き換える、の順なので、どこで止まっても記録が残る。
## 装備の持ち物と倉庫は同じファイルに一度で書くため、移す途中で止まっても増えたり消えたりしない。

const FORMAT := "sakasasou-save"
const VERSION := 6

static var dir: String = "user://save"
static var start_mode: String = ""      # "" = 保存しない(自動テスト) / "new" / "continue"
static var new_appearance: Dictionary = {}
static var new_name: String = ""


static func main_path() -> String:
	return dir + "/slot.json"


static func bak_path() -> String:
	return dir + "/slot.json.bak"


static func tmp_path() -> String:
	return dir + "/slot.json.tmp"


static func encode(payload: Dictionary) -> String:
	var body := JSON.stringify(payload, "", true, true)
	return JSON.stringify({"format": FORMAT, "version": VERSION, "sha256": body.sha256_text(), "payload": body})


## 壊れていれば空の辞書を返す。段階2〜3の主人公だけの記録も読める。
static func decode(text: String) -> Dictionary:
	var outer := JSON.new()
	if outer.parse(text.strip_edges()) != OK or not (outer.data is Dictionary):
		return {}
	var o: Dictionary = outer.data
	if String(o.get("format", "")) == FORMAT:
		var body := String(o.get("payload", ""))
		if body.sha256_text() != String(o.get("sha256", "")):
			return {}
		var inner := JSON.new()
		if inner.parse(body) != OK or not (inner.data is Dictionary):
			return {}
		return inner.data if inner.data.get("player") is Dictionary else {}
	if o.has("level") and o.has("inventory"):
		return {"player": o, "world": {}}
	return {}


static func write(payload: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var text := encode(payload)
	var f := FileAccess.open(tmp_path(), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.flush()
	var err := f.get_error()
	f.close()
	if err != OK or FileAccess.get_file_as_string(tmp_path()) != text:
		return false
	var m := ProjectSettings.globalize_path(main_path())
	var b := ProjectSettings.globalize_path(bak_path())
	# 今の記録が壊れているときは、正しい控えを上書きしない
	if FileAccess.file_exists(main_path()) and not decode(FileAccess.get_file_as_string(main_path())).is_empty():
		if FileAccess.file_exists(bak_path()):
			DirAccess.remove_absolute(b)
		DirAccess.rename_absolute(m, b)
	elif FileAccess.file_exists(main_path()):
		DirAccess.remove_absolute(m)
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp_path()), m) == OK


## { data, source: "main" | "tmp" | "backup" | "none", damaged: bool }
static func read() -> Dictionary:
	var damaged := false
	for pair in [["main", main_path()], ["tmp", tmp_path()], ["backup", bak_path()]]:
		if not FileAccess.file_exists(pair[1]):
			continue
		var data := decode(FileAccess.get_file_as_string(pair[1]))
		if not data.is_empty():
			return {"data": data, "source": pair[0], "damaged": damaged}
		if pair[0] == "main":
			damaged = true
	return {"data": {}, "source": "none", "damaged": damaged}


static func exists() -> bool:
	return FileAccess.file_exists(main_path()) or FileAccess.file_exists(bak_path()) or FileAccess.file_exists(tmp_path())


static func export_text() -> String:
	var r := read()
	return "" if r["data"].is_empty() else encode(r["data"])


static func import_text(text: String) -> bool:
	var data := decode(text)
	return not data.is_empty() and write(data)


## 新しく始める前に、今の記録を別の名前で1つだけ残す(遊ぶ人から頼まれた時に戻せるように)
static func keep_before_new() -> void:
	keep_as("slot_before_new.json")


## 今の記録を、別の名前で1つだけ取っておく
static func keep_as(file: String) -> void:
	var t := export_text()
	if t == "":
		return
	var f := FileAccess.open(dir + "/" + file, FileAccess.WRITE)
	if f != null:
		f.store_string(t)
		f.close()
