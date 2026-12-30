extends Node
## APKを入れ直さずにスクリプト・画面・データ・素材を更新する自動更新（OTA）マネージャ。
## 通信できない環境でも完全にオフラインで遊べるよう、失敗時は安全にスキップする。
## 書き込みは一時ファイルへ保存 → SHA-256検証 → 控え(.bak)を残して置換、の手順を守る。

signal status_changed(message: String)
signal progress_changed(done: int, total: int)
signal check_finished(updated: bool, message: String)

const OTA_DIR := "user://ota"
const LOCAL_MANIFEST_PATH := "user://ota/local_manifest.json"
const PCK_PATH := "user://ota/code_patch.pck"
const PCK_BAK_PATH := "user://ota/code_patch.pck.bak"
const DEFAULT_BASE_URL := "https://u90777.github.io/sakasasou-no-alice/ota/"
const FALLBACK_BASE_URL := "https://raw.githubusercontent.com/u90777/sakasasou-no-alice/main/"
const REQUEST_TIMEOUT_SEC := 25.0

var base_url: String = DEFAULT_BASE_URL
var last_status: String = "未確認"
var applied_version: String = ""
var is_checking: bool = false
var _pck_loaded: bool = false


func _ready() -> void:
	_ensure_ota_dir()
	_load_custom_config()
	_prune_stale_ota_if_apk_is_newer()
	mount_cached_patch()


func _ensure_ota_dir() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OTA_DIR))


func _prune_stale_ota_if_apk_is_newer() -> void:
	var apk_m := _read_json("res://data_manifest.json")
	var local_m := _read_json(LOCAL_MANIFEST_PATH)
	if apk_m.is_empty() or local_m.is_empty():
		return
	var apk_at := String(apk_m.get("updated_at", ""))
	var loc_at := String(local_m.get("updated_at", ""))
	if apk_at != "" and loc_at != "" and apk_at > loc_at:
		# 新しいAPKが上書きインストールされた場合は、古いOTAキャッシュを外してAPK同梱版を優先する
		for stale in [PCK_PATH, PCK_BAK_PATH, LOCAL_MANIFEST_PATH]:
			var abs_p := ProjectSettings.globalize_path(stale)
			if FileAccess.file_exists(abs_p):
				DirAccess.remove_absolute(abs_p)


func _load_custom_config() -> void:
	# 将来カスタムURLや公開ミラーへ切り替えたい場合の設定ファイル
	for cfg_path in ["user://ota_config.json", "res://data/ota_config.json"]:
		if FileAccess.file_exists(cfg_path):
			var f := FileAccess.open(cfg_path, FileAccess.READ)
			if f != null:
				var json := JSON.new()
				if json.parse(f.get_as_text()) == OK and json.data is Dictionary:
					var u := String(json.data.get("base_url", ""))
					if u != "":
						base_url = u if u.ends_with("/") else (u + "/")
				f.close()
				return


func mount_cached_patch() -> bool:
	if _pck_loaded:
		return true
	if not FileAccess.file_exists(PCK_PATH):
		return false
	var ok := ProjectSettings.load_resource_pack(PCK_PATH, true)
	if ok:
		_pck_loaded = true
		var lm := _read_json(LOCAL_MANIFEST_PATH)
		applied_version = String(lm.get("version", "cached"))
		return true
	# 壊れていた場合は1つ前の控え(.bak)から復旧を試みる
	push_warning("OTA: code_patch.pck の読み込みに失敗しました。控えからの復旧を試みます。")
	if FileAccess.file_exists(PCK_BAK_PATH):
		var bak_ok := ProjectSettings.load_resource_pack(PCK_BAK_PATH, true)
		if bak_ok:
			_pck_loaded = true
			return true
	return false


func upgrade_autoloads_if_needed() -> void:
	var gd: Node = get_tree().root.get_node_or_null("GameData")
	if gd != null and (not gd.has_method("get_loot_setting") or not ("combat_feel" in gd)):
		var gd_sc: Variant = ResourceLoader.load("res://scripts/autoload/game_data.gd", "", ResourceLoader.CACHE_MODE_IGNORE)
		if gd_sc is Script:
			gd.set_script(gd_sc)
			gd.reload_all()
	var am: Node = get_tree().root.get_node_or_null("AudioManager")
	if am != null and not am.has_method("play_bgm"):
		var am_sc: Variant = ResourceLoader.load("res://scripts/autoload/audio_manager.gd", "", ResourceLoader.CACHE_MODE_IGNORE)
		if am_sc is Script:
			am.set_script(am_sc)
			am._ready()


func check_and_update() -> void:
	if is_checking:
		return
	# ヘッドレス自動テスト環境では通信をスキップして即終了する
	if DisplayServer.get_name() == "headless" or OS.has_feature("headless"):
		last_status = "オフライン環境のため更新確認を省略しました"
		check_finished.emit(false, last_status)
		return

	is_checking = true
	status_changed.emit("更新を確認しております…")

	var active_base := base_url
	var manifest_bytes := await _http_get(active_base + "data_manifest.json")
	if manifest_bytes.is_empty() and active_base != FALLBACK_BASE_URL:
		active_base = FALLBACK_BASE_URL
		manifest_bytes = await _http_get(active_base + "data_manifest.json")
	if manifest_bytes.is_empty():
		is_checking = false
		last_status = "オフラインのため、端末内の最新版で開始します"
		status_changed.emit(last_status)
		check_finished.emit(false, last_status)
		return

	var json := JSON.new()
	if json.parse(manifest_bytes.get_string_from_utf8()) != OK or not (json.data is Dictionary):
		is_checking = false
		last_status = "更新一覧の形式を確認できませんでした（端末内の版で続行します）"
		status_changed.emit(last_status)
		check_finished.emit(false, last_status)
		return

	var remote_manifest: Dictionary = json.data
	var remote_files: Dictionary = remote_manifest.get("files", {})
	var local_manifest := _get_effective_local_manifest()
	var local_files: Dictionary = local_manifest.get("files", {})

	var to_download: Array[String] = []
	for rel_path in remote_files.keys():
		var r_info: Dictionary = remote_files[rel_path]
		var r_hash := String(r_info.get("sha256", ""))
		var l_hash := ""
		if local_files.has(rel_path) and local_files[rel_path] is Dictionary:
			l_hash = String(local_files[rel_path].get("sha256", ""))
		if r_hash == "" or r_hash != l_hash:
			to_download.append(String(rel_path))

	if to_download.is_empty():
		is_checking = false
		applied_version = String(remote_manifest.get("version", applied_version))
		last_status = "最新の状態です（版: %s）" % applied_version
		status_changed.emit(last_status)
		check_finished.emit(false, last_status)
		return

	to_download.sort()
	var total := to_download.size()
	var done := 0
	var any_failed := false
	var pck_updated := false

	for rel_path in to_download:
		done += 1
		progress_changed.emit(done, total)
		status_changed.emit("更新を取得しております (%d / %d)…" % [done, total])
		var expected_hash := String(remote_files[rel_path].get("sha256", ""))
		var data := await _http_get(active_base + rel_path)
		if data.is_empty():
			any_failed = true
			break
		if expected_hash != "" and _sha256_bytes(data) != expected_hash:
			push_warning("OTA: SHA-256 mismatch for %s" % rel_path)
			any_failed = true
			break
		if not _atomic_write_ota_file(rel_path, data):
			any_failed = true
			break
		if rel_path == "code_patch.pck":
			pck_updated = true

	if any_failed:
		is_checking = false
		last_status = "一部の更新を取得できませんでした（端末内の版で続行します）"
		status_changed.emit(last_status)
		check_finished.emit(false, last_status)
		return

	# すべて検証済みで保存できたらローカルマニフェストを更新
	_atomic_write_raw(LOCAL_MANIFEST_PATH, manifest_bytes)
	applied_version = String(remote_manifest.get("version", ""))

	if pck_updated:
		_pck_loaded = false
		mount_cached_patch()
		upgrade_autoloads_if_needed()
	GameData.reload_all()

	is_checking = false
	last_status = "最新データへ更新しました（版: %s）" % applied_version
	status_changed.emit(last_status)
	check_finished.emit(true, last_status)


func _get_effective_local_manifest() -> Dictionary:
	var local_m := _read_json(LOCAL_MANIFEST_PATH)
	if not local_m.is_empty():
		return local_m
	return _read_json("res://data_manifest.json")


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var txt := f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(txt) == OK and json.data is Dictionary:
		return json.data
	return {}


func _http_get(url: String) -> PackedByteArray:
	var req := HTTPRequest.new()
	req.timeout = REQUEST_TIMEOUT_SEC
	add_child(req)
	var err := req.request(url)
	if err != OK:
		req.queue_free()
		return PackedByteArray()
	var res: Array = await req.request_completed
	req.queue_free()
	var result_code: int = int(res[0])
	var http_code: int = int(res[1])
	var body: PackedByteArray = res[3]
	if result_code != HTTPRequest.RESULT_SUCCESS or http_code < 200 or http_code >= 300:
		return PackedByteArray()
	return body


func _sha256_bytes(bytes: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return ctx.finish().hex_encode()


func _atomic_write_ota_file(rel_path: String, data: PackedByteArray) -> bool:
	# ディレクトリトラバーサル防止
	if rel_path.contains("..") or rel_path.begins_with("/"):
		return false
	var target := "%s/%s" % [OTA_DIR, rel_path]
	return _atomic_write_raw(target, data)


func _atomic_write_raw(target_user_path: String, data: PackedByteArray) -> bool:
	var abs_target := ProjectSettings.globalize_path(target_user_path)
	var parent_dir := abs_target.get_base_dir()
	DirAccess.make_dir_recursive_absolute(parent_dir)

	var abs_tmp := abs_target + ".tmp"
	var abs_bak := abs_target + ".bak"

	var f := FileAccess.open(abs_tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(data)
	f.flush()
	f.close()

	if FileAccess.file_exists(abs_target):
		if FileAccess.file_exists(abs_bak):
			DirAccess.remove_absolute(abs_bak)
		DirAccess.rename_absolute(abs_target, abs_bak)

	var rename_err := DirAccess.rename_absolute(abs_tmp, abs_target)
	if rename_err != OK:
		# 失敗時は控えを戻す
		if FileAccess.file_exists(abs_bak) and not FileAccess.file_exists(abs_target):
			DirAccess.rename_absolute(abs_bak, abs_target)
		return false
	return true
