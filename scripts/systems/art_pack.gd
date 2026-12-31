extends RefCounted
## 絵のまとめ(art/art_*.zip)を、端末の中へ広げる。
## 自動更新はファイルを1つずつ取りに行くため、絵を800枚以上そのまま並べると、途中で切れて更新が届かない。
## そこで絵は数個のまとめで受け取り、題名の画面の前に、GameData が先に見る場所(user://ota/assets/placeholder)へ広げる。

const DIR := "user://ota/"
const ART := "user://ota/assets/placeholder/"
const MARK := "user://ota/art_done.json"


static func _json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if d is Dictionary else {}


## 今の一覧にあって、まだ広げていないまとめ。[[場所, 合い言葉], …]
static func waiting() -> Array:
	var m := _json(DIR + "local_manifest.json")
	if m.is_empty():
		m = _json("res://data_manifest.json")
	var files: Dictionary = m.get("files", {}) if m.get("files", {}) is Dictionary else {}
	var done := _json(MARK)
	var out: Array = []
	for k in files.keys():
		if String(k).begins_with("art/") and String(files[k].get("sha256", "")) != String(done.get(k, "")):
			out.append([String(k), String(files[k].get("sha256", ""))])
	return out


## まとめを全部広げる。step は、進んだ割合(0〜1)を受け取る。全部できたら true
static func unpack(tree: SceneTree, step: Callable) -> bool:
	var list := waiting()
	if list.is_empty():
		return true
	var done := _json(MARK)
	var ok := true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ART))
	for i in range(list.size()):
		var rel: String = list[i][0]
		var sha: String = list[i][1]
		if not FileAccess.file_exists(DIR + rel) or FileAccess.get_sha256(DIR + rel) != sha:
			# アプリを入れ直した時は、まとめを取りに行かない。アプリの中の絵を使うので、前に広げた同じ組の絵を外す
			_drop(rel)
			done[rel] = sha
			continue
		var z := ZIPReader.new()
		if z.open(DIR + rel) != OK:
			ok = false
			continue
		var names := z.get_files()
		var good := true
		for j in range(names.size()):
			if not _put(names[j], z.read_file(names[j])):
				good = false
				break
			if j % 12 == 11:
				step.call((float(i) + float(j) / float(names.size())) / float(list.size()))
				await tree.process_frame
		z.close()
		if good:
			done[rel] = sha
		else:
			ok = false
	var f := FileAccess.open(MARK, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(done))
		f.close()
	return ok


static func _put(nm: String, data: PackedByteArray) -> bool:
	if data.is_empty() or nm.contains("/") or nm.contains("..") or not nm.ends_with(".png"):
		return false
	var tmp := ART + nm + ".part"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(data)
	var bad := f.get_error() != OK
	f.close()
	if bad:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
		return false
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(ART + nm)) == OK


static func bucket(nm: String, count: int) -> int:
	return nm.md5_text().substr(0, 6).hex_to_int() % maxi(1, count)


## 「art/art_03of10.zip」の組に入る絵だけを外す
static func _drop(rel: String) -> void:
	var p := rel.get_file().trim_prefix("art_").trim_suffix(".zip").split("of")
	if p.size() != 2:
		return
	for f in DirAccess.get_files_at(ART):
		if f.ends_with(".png") and bucket(f, int(p[1])) == int(p[0]):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(ART + f))
