extends RefCounted
## 遊びやすさの設定と、記録の書き出し・読み込み。題名の画面と一時停止の両方で使う。文章は正直に書く。

const S := preload("res://scripts/systems/settings_store.gd")
const SAVE := preload("res://scripts/systems/save_system.gd")
const C := preload("res://scripts/systems/content.gd")


static func pct(v: float) -> String:
	return "%d%%" % int(round(v * 100.0))


static func build(p: CanvasLayer, changed: Callable = Callable(), extra: Callable = Callable()) -> void:
	var ch := func() -> void:
		if changed.is_valid():
			changed.call()
	p.text("難しさ", 20, Color("#ffe7a8"))
	var list: Array = C.cfg("difficulty", [])
	var cur := int(S.fetch("difficulty"))
	var bs := []
	for i in range(list.size()):
		bs.append([String(list[i]["name"]), func() -> void: S.store("difficulty", i); ch.call(); p.refresh(), true, "#ffd34d" if i == cur else "#6d6478"])
	p.buttons(bs)
	if cur < list.size():
		p.text("敵の体力 %s、受けるダメージ %s。手に入る物は、どれを選んでも同じです。体力の変更は、次に出る敵から効きます。" % [pct(float(list[cur]["enemy_hp"])), pct(float(list[cur]["damage_taken"]))], 15, Color("#cfc7bb"))
	p.text("文字の大きさ", 20, Color("#ffe7a8"))
	var fs := []
	var names := ["ふつう", "大きめ", "もっと大きく"]
	for i in range(C.cfg("font_scales", [1.0]).size()):
		fs.append([names[mini(i, 2)], func() -> void: S.store("font", i); ch.call(); p.refresh(), true, "#ffd34d" if i == int(S.fetch("font")) else "#6d6478"])
	p.buttons(fs)
	p.text("ボタンの位置", 20, Color("#ffe7a8"))
	var lh := bool(S.fetch("left_handed"))
	p.buttons([
		["攻撃を右に", func() -> void: S.store("left_handed", false); ch.call(); p.refresh(), true, "#6d6478" if lh else "#ffd34d"],
		["攻撃を左に", func() -> void: S.store("left_handed", true); ch.call(); p.refresh(), true, "#ffd34d" if lh else "#6d6478"],
	])
	p.slider("攻撃と技のボタンの大きさ", float(S.fetch("button_size")), 0.8, 1.4, 0.05, pct, func(v: float) -> void: S.store("button_size", v); ch.call())
	p.slider("スティックとボタンの高さ", float(S.fetch("button_raise")), 0.0, 1.0, 0.1, pct, func(v: float) -> void: S.store("button_raise", v); ch.call())
	p.text("画面", 20, Color("#ffe7a8"))
	p.slider("画面の揺れ", float(S.fetch("shake")), 0.0, 1.0, 0.1, pct, func(v: float) -> void: S.store("shake", v); ch.call())
	p.slider("光の強さ", float(S.fetch("light")), 0.3, 1.0, 0.1, pct, func(v: float) -> void: S.store("light", v); ch.call())
	p.text("絵の仕上げ(光のにじみと色合い。動きが重い時は切ってください)", 20, Color("#ffe7a8"))
	var fin := bool(S.fetch("finish"))
	p.buttons([
		["入", func() -> void: S.store("finish", true); ch.call(); p.refresh(), true, "#ffd34d" if fin else "#6d6478"],
		["切", func() -> void: S.store("finish", false); ch.call(); p.refresh(), true, "#6d6478" if fin else "#ffd34d"],
	])
	p.text("画面に出るお知らせ", 20, Color("#ffe7a8"))
	var nt := int(S.fetch("notes"))
	p.buttons([
		["大事なものだけ", func() -> void: S.store("notes", 0); ch.call(); p.refresh(), true, "#ffd34d" if nt == 0 else "#6d6478"],
		["全部出す", func() -> void: S.store("notes", 1); ch.call(); p.refresh(), true, "#ffd34d" if nt == 1 else "#6d6478"],
	])
	if C.stage() >= 11:
		var idl := bool(S.fetch("idle"))
		p.text("寝台の留守番(閉じている間、経験値とほこりが少しだけ入ります)", 20, Color("#ffe7a8"))
		p.buttons([
			["入", func() -> void: S.store("idle", true); p.refresh(), true, "#ffd34d" if idl else "#6d6478"],
			["切", func() -> void: S.store("idle", false); p.refresh(), true, "#6d6478" if idl else "#ffd34d"],
		])
	p.text("音量", 20, Color("#ffe7a8"))
	p.slider("環境音と音楽", float(S.fetch("music")), 0.0, 1.0, 0.05, pct, func(v: float) -> void: S.store("music", v))
	p.slider("効果音", float(S.fetch("sfx")), 0.0, 1.0, 0.05, pct, func(v: float) -> void: S.store("sfx", v))
	p.slider("遠くの電話", float(S.fetch("phone")), 0.0, 1.0, 0.05, pct, func(v: float) -> void: S.store("phone", v); ch.call())
	if extra.is_valid():
		extra.call(p)


# ---------------- 記録の書き出しと読み込み
static func build_records(p: CanvasLayer, loaded: Callable = Callable()) -> void:
	p.text("記録は、この端末の中だけに保存しています。アプリを消すと、記録も消えます。別の端末へ移す時や、アプリを入れ直す前に、書き出してください。", 17)
	var has := SAVE.exists()
	p.row("ファイルに書き出す", "保存する場所を選びます", [["書き出す", func() -> void: _export_file(p), has]])
	p.row("文字にして書き出す", "記録を文字にして写します。メモなどに貼り付けて残せます", [["写す", func() -> void:
		var t := SAVE.export_text()
		if t == "":
			p.note("書き出せる記録がありません", false)
		else:
			DisplayServer.clipboard_set(t)
			p.note("記録を文字にして写しました(%d文字)" % t.length()), has]])
	p.row("ファイルから読み込む", "今の記録は、読み込んだ記録に置き換わります", [["読み込む", func() -> void: _import_file(p, loaded)]])
	p.row("写した文字から読み込む", "今の記録は、読み込んだ記録に置き換わります", [["読み込む", func() -> void: _import_text(p, DisplayServer.clipboard_get(), loaded)]])


static func _export_file(p: CanvasLayer) -> void:
	var text := SAVE.export_text()
	if text == "":
		p.note("書き出せる記録がありません", false)
		return
	var t := Time.get_datetime_dict_from_system()
	var fname := "alice_record_%04d%02d%02d.txt" % [t["year"], t["month"], t["day"]]
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		DisplayServer.file_dialog_show("記録の書き出し", "", fname, false, DisplayServer.FILE_DIALOG_MODE_SAVE_FILE, PackedStringArray(["*.txt;記録;text/plain"]), func(ok: bool, paths: PackedStringArray, _i: int) -> void:
			if not ok or paths.is_empty():
				return
			var f := FileAccess.open(paths[0], FileAccess.WRITE)
			if f == null:
				p.note("書き出せませんでした。「文字にして書き出す」をお使いください", false)
				return
			f.store_string(text)
			f.close()
			p.note("書き出しました"))
	else:
		p.note("この端末では、場所を選べません。「文字にして書き出す」をお使いください", false)


static func _import_file(p: CanvasLayer, loaded: Callable) -> void:
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		DisplayServer.file_dialog_show("記録の読み込み", "", "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, PackedStringArray(["*.txt;記録;text/plain"]), func(ok: bool, paths: PackedStringArray, _i: int) -> void:
			if ok and paths.size() > 0:
				_import_text(p, FileAccess.get_file_as_string(paths[0]), loaded))
	else:
		p.note("この端末では、場所を選べません。「写した文字から読み込む」をお使いください", false)


static func _import_text(p: CanvasLayer, text: String, loaded: Callable) -> void:
	var d := SAVE.decode(text)
	if d.is_empty():
		p.note("この記録は読み込めませんでした。今の記録は、そのままです", false)
		return
	var pl: Dictionary = d["player"]
	p.confirm("Lv.%d の記録を読み込みます。今の記録は、この記録に置き換わります。" % int(pl.get("level", 1)), "読み込む", func() -> void:
		if SAVE.import_text(text):
			p.note("読み込みました")
			if loaded.is_valid():
				loaded.call()
		else:
			p.note("保存できませんでした。今の記録は、そのままです", false))
