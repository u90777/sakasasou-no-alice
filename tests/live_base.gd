extends SceneTree
## 段階4〜6の確認で共通に使う道具。本編と同じ「記録あり」の状態で動かす。
## 記録は、確認専用の場所(user://test_…)に書く。使い方:
## godot --headless --fixed-fps 60 -s tests/verify_stage4.gd

const DT := 1.0 / 60.0

var passed: int = 0
var failed: int = 0
var SAVE: GDScript
var SETTINGS: GDScript
var C: GDScript
var GD: Node
var main: Node
var h: Node2D
var pl: CharacterBody2D
var ps: RefCounted


func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
		print("  [OK] %s" % msg)
	else:
		failed += 1
		print("  [NG] %s" % msg)


func _initialize() -> void:
	call_deferred("_begin")


func _begin() -> void:
	await process_frame
	seed(20261230)
	SAVE = load("res://scripts/systems/save_system.gd")
	SETTINGS = load("res://scripts/systems/settings_store.gd")
	C = load("res://scripts/systems/content.gd")
	GD = root.get_node("GameData")
	SAVE.dir = "user://test_%s" % String(get_script().resource_path).get_file().get_basename() + "_%d" % OS.get_process_id()
	SETTINGS.path = SAVE.dir + "/settings.json"
	wipe()
	print("=== %s 開始 ===" % SAVE.dir)
	var to_end: Variant = await run()
	check(to_end == true, "途中で止まらずに、最後まで確かめた")
	await close_main()
	wipe()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE.dir))
	print("=== 自動検証完了: %d PASS / %d FAIL ===" % [passed, failed])
	quit(0 if failed == 0 else 1)


## 最後まで進んだら true を返す
func run() -> Variant:
	return true


func wipe() -> void:
	var p := ProjectSettings.globalize_path(SAVE.dir)
	DirAccess.make_dir_recursive_absolute(p)
	for f in DirAccess.get_files_at(p):
		DirAccess.remove_absolute(p + "/" + f)


func frames(n: int) -> void:
	for i in range(n):
		await process_frame


func seconds(s: float) -> void:
	await frames(int(ceil(s / DT)))


## 本編を始める。quiet なら、出来事と放送と敵の自動の湧きを止める。
func start(mode: String, quiet: bool = true) -> void:
	await close_main()
	SAVE.start_mode = mode
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(4)
	h = main.features
	pl = main.player
	ps = main.player_state
	if h.panel.visible:
		h.panel.can_close = true
		h.panel.close()
	h.ws.d["story"]["chapter1"] = true
	if h.alice.ui.is_open():
		h.alice.ui.skip()
		h.panel.close()
	if h.dialogue.is_open():
		h.dialogue.close()
	h.events.enabled = not quiet
	h.events._cast_t = 1e9
	h.events._event_t = 1e9
	h.events._gold_t = 1e9
	paused = false
	if quiet:
		main.spawner.natural = false
		main.spawner.clear_all()
	await frames(2)


func close_main() -> void:
	paused = false
	Engine.time_scale = 1.0
	if main != null and is_instance_valid(main):
		main.queue_free()
		main = null
		await frames(3)


## 話の窓を最後まで進める
func skip_talk() -> void:
	for i in range(30):
		if not h.dialogue.is_open():
			return
		h.dialogue.close()
		await process_frame


func sphere_of(fid: String) -> Vector2:
	var n := int(GD.get_field_def(fid).get("sphere", 1))
	for s in main.layout._spheres:
		if int(s["sphere"]) == n:
			return s["center"]
	return Vector2.ZERO


func spawn(eid: String, n: int, dist: float = 200.0) -> Array:
	var e: Dictionary = GD.enemies_by_id[eid]
	main.spawner.spawn_specific_group(e, pl.global_position + Vector2(dist, 0), n, 5, String(e["field"]))
	await frames(2)
	return main.spawner.get_active_enemies()


func gear(rar: String, lv: int = 5) -> Dictionary:
	return h.QUESTS.make_gear(rar, ps, "parlor", lv)


## 記録ファイルを通すと、整数も小数になる。比べる前に、同じ形へそろえる。
func same_form(v: Variant) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(v, "", true, true)), "", true, true)


var _steer_from := Vector2.INF
var _steer_n := 0
var _steer_side := 1.0


## 自動で戦う時の歩き方。人と同じように、置き物に当たって進めなければ横へよける
func steer(dir: Vector2) -> Vector2:
	if dir == Vector2.ZERO:
		_steer_n = 0
		_steer_from = pl.global_position
		return dir
	if _steer_n < 0:
		_steer_n += 1
		return (dir * 0.25 + dir.orthogonal() * _steer_side).normalized()
	_steer_n += 1
	if _steer_n >= 20:
		if pl.global_position.distance_to(_steer_from) < 20.0:
			_steer_side = -_steer_side
			_steer_n = -50
		else:
			_steer_n = 0
		_steer_from = pl.global_position
	return dir
