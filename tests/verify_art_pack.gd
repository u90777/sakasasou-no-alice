extends SceneTree
## 自動更新で届く「絵のまとめ」を広げる所の検証。user://ota の中身は、終わったら元に戻す。

const SHA := "sha256"
var ART: GDScript
var ng := 0
var kept: Dictionary = {}


func check(ok: bool, msg: String) -> void:
	print("  [%s] %s" % ["OK" if ok else "NG", msg])
	if not ok:
		ng += 1


func _initialize() -> void:
	await process_frame
	ART = load("res://scripts/systems/art_pack.gd")
	for p in ["local_manifest.json", "art_done.json"]:
		if FileAccess.file_exists(ART.DIR + p):
			kept[p] = FileAccess.get_file_as_bytes(ART.DIR + p)
	await _go()
	for p in ["local_manifest.json", "art_done.json"]:
		_rm(ART.DIR + p)
		if kept.has(p):
			_write(ART.DIR + p, kept[p])
	for p in ["art/art_00of01.zip", "assets/placeholder/zz_a.png", "assets/placeholder/zz_b.png"]:
		_rm(ART.DIR + p)
	print("=== 自動検証完了: %d FAIL ===" % ng)
	quit(1 if ng > 0 else 0)


func _go() -> void:
	var gd: Node = root.get_node("GameData")
	_pack({"zz_a.png": Color.RED, "zz_b.png": Color.BLUE})
	check(ART.waiting().size() == 1, "届いたまとめに気づく")
	var steps: Array = []
	check(await ART.unpack(self, func(k: float) -> void: steps.append(k)), "広げ終わる")
	var t: Texture2D = gd.load_texture("res://assets/placeholder/zz_a.png")
	check(t != null and t.get_image().get_pixel(1, 1).is_equal_approx(Color.RED), "広げた絵が、ゲームで使われる")
	check(ART.waiting().is_empty(), "2度目は広げない")

	_pack({"zz_a.png": Color.GREEN, "zz_b.png": Color.BLUE})
	await ART.unpack(self, func(_k: float) -> void: pass)
	t = gd.load_texture("res://assets/placeholder/zz_a.png")
	check(t.get_image().get_pixel(1, 1).is_equal_approx(Color.GREEN), "次の更新で、新しい絵に替わる")

	# 壊れたまとめ: 止まらず、次の起動でやり直す
	_write(ART.DIR + "art/art_00of01.zip", "broken".to_utf8_buffer())
	_manifest()
	check(not await ART.unpack(self, func(_k: float) -> void: pass) and ART.waiting().size() == 1, "壊れていたら、印を付けずにやり直す")
	check(gd.load_texture("res://assets/placeholder/zz_a.png") != null, "その間は、前の絵のまま")

	# アプリの入れ直し: まとめは無く、一覧だけが新しい。前に広げた絵を外して、アプリの中の絵を使う
	_rm(ART.DIR + "art/art_00of01.zip")
	await ART.unpack(self, func(_k: float) -> void: pass)
	check(not FileAccess.file_exists(ART.ART + "zz_a.png") and ART.waiting().is_empty(), "アプリを入れ直した後は、中の絵を使う")

	# 作る側と受け取る側で、組分けが同じ
	var out: Array = []
	OS.execute("python3", ["-c", "import hashlib;print(int(hashlib.md5(b'sofa.png').hexdigest()[:6],16)%10)"], out)
	check(int(String(out[0]).strip_edges()) == ART.bucket("sofa.png", 10), "組分けの計算が、作る側と同じ")


func _pack(items: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ART.DIR + "art"))
	var z := ZIPPacker.new()
	z.open(ART.DIR + "art/art_00of01.zip")
	for n in items.keys():
		var im := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		im.fill(items[n])
		z.start_file(n)
		z.write_file(im.save_png_to_buffer())
		z.close_file()
	z.close()
	_manifest()


func _manifest() -> void:
	_write(ART.DIR + "local_manifest.json", JSON.stringify({"files": {"art/art_00of01.zip": {SHA: FileAccess.get_sha256(ART.DIR + "art/art_00of01.zip")}}}).to_utf8_buffer())


func _write(p: String, b: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(p.get_base_dir()))
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_buffer(b)
	f.close()


func _rm(p: String) -> void:
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
