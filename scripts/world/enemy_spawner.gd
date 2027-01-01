extends Node2D
## 敵の群れ出現・再利用プール・同時攻撃枠を管理する(数は balance.json の spawn)。
## 群れは画面外に現れる。戦っている間は、近くの敵が減ると、次の群れが走って集まってくる。

signal enemy_defeated(enemy_id: String, world_pos: Vector2)
signal enemy_defeated_detail(enemy: Node, enemy_id: String, world_pos: Vector2)

const ENEMY_SCENE := preload("res://scenes/enemy/enemy.tscn")
const DEPTH := preload("res://scripts/systems/depth.gd")
const POOL_SIZE := 88
const ACT := preload("res://scripts/systems/action.gd")
const MOVES := preload("res://scripts/systems/content.gd")
const SPAWN_MIN_DIST := 760.0   # 画面外から出現
const SPAWN_MAX_DIST := 1080.0
const DESPAWN_DIST := 1650.0    # 主人公から大きく離れた敵を回収

var player_ref: Node2D = null
var combat_provider: Node = null
var world_query_provider: Node = null  # main.gd（フィールド・境界・昼夜・レベル帯判定）

var _pool: Array[Node] = []
var _attack_slots: Array[Node] = []
var _spawn_check_timer: float = 0.0
var _max_enemies: int = 20
var _max_attackers: int = 3
var paused: bool = false                 # 法廷の中では、群れを出さない
var extra_groups: Array = []             # 呼び戻しなどで、順番に出す群れ [{data, dist, setup: Callable}]
var _active_field_override: String = ""  # 前半の小さな応接間テスト用


var _fight_t: float = 0.0             # 戦いが続いている残り秒。0になると、集まってこなくなる
var _after_t: float = 0.0             # 戦いをやめた直後の残り秒
var _hunted: bool = false
var _near: Array = []
var _near_at: int = -1
var _slow_t: float = 0.0
var thin: float = 1.0                 # 端末が重い時に、敵の数を減らす割合
var auto_thin: bool = true
var natural: bool = true              # いつもの湧き。false なら、呼ばれた群れだけを出す(確認用)


func _ready() -> void:
	_reload_spawn_settings()
	GameData.data_reloaded.connect(_reload_spawn_settings)
	for i in range(POOL_SIZE):
		var e := ENEMY_SCENE.instantiate()
		e.name = "Enemy_%02d" % i
		add_child(e)
		e.defeated.connect(_on_enemy_defeated)
		_pool.append(e)


func _reload_spawn_settings() -> void:
	_max_enemies = int(GameData.get_spawn_setting("max_enemies", 20))
	_max_attackers = int(GameData.get_spawn_setting("max_attackers", 3))


func setup(p_player: Node2D, p_combat: Node, p_world_query: Node) -> void:
	player_ref = p_player
	combat_provider = p_combat
	world_query_provider = p_world_query


func set_field_override(field_id: String) -> void:
	_active_field_override = field_id


func clear_all() -> void:
	_attack_slots.clear()
	for e in _pool:
		e.deactivate()


func shift_origin(offset: Vector2) -> void:
	for e in _pool:
		if e.state != e.State.POOLED:
			e.shift_origin(offset)


func get_active_enemies() -> Array:
	var out: Array = []
	for e in _pool:
		if e.is_active():
			out.append(e)
	return out


## 敵どうしの間合いを取るための一覧。1コマに1回だけ作る
func near_list() -> Array:
	var f := Engine.get_physics_frames()
	if f != _near_at:
		_near_at = f
		_near = get_active_enemies()
	return _near


## 主人公に戦う気があるか
func fighting() -> bool:
	return _fight_t > 0.0


## 戦いをやめた直後か。離れる間に、別の敵に見つかりにくくする
func leaving() -> bool:
	return _fight_t <= 0.0 and _after_t > 0.0


## 主人公が攻撃や技を使った時、当てた時に呼ぶ。呼ばれなくなって少したつと、戦いは終わり、敵は追ってこなくなる
func note_fight() -> void:
	_fight_t = float(GameData.get_spawn_setting("fight_keep_sec", 2.0))


func get_active_count() -> int:
	var c := 0
	for e in _pool:
		if e.is_active():
			c += 1
	return c


func try_claim_attack_slot(enemy: Node) -> bool:
	_prune_attack_slots()
	if _attack_slots.has(enemy):
		return true
	if _attack_slots.size() >= _max_attackers:
		return false
	_attack_slots.append(enemy)
	return true


func release_attack_slot(enemy: Node) -> void:
	_attack_slots.erase(enemy)


func _prune_attack_slots() -> void:
	for i in range(_attack_slots.size() - 1, -1, -1):
		var e := _attack_slots[i]
		if e == null or not is_instance_valid(e) or not e.is_active():
			_attack_slots.remove_at(i)


func _physics_process(delta: float) -> void:
	if player_ref == null or not is_instance_valid(player_ref):
		return

	_fight_t = maxf(0.0, _fight_t - delta)
	_after_t = ACT.num("notice/after_sec", 8.0) if _fight_t > 0.0 else maxf(0.0, _after_t - delta)
	_spawn_check_timer -= delta
	if _spawn_check_timer <= 0.0:
		_spawn_check_timer = 0.5
		if not paused:
			if natural:
				_watch_speed()
				_maintain_population()
				_call_more()
			_process_extra_groups()

	if world_query_provider != null and world_query_provider.has_method("town_rects_near"):
		var towns: Array = world_query_provider.town_rects_near()
		if not towns.is_empty():
			for e in _pool:
				if e.is_active() and not e.trk.has("leap"):
					e.keep_out(towns, world_query_provider.world_origin)

	var player_lv: int = 1
	if player_ref.get("player_state") != null:
		player_lv = int(player_ref.player_state.level)

	# 敵ごとの昼夜地面状態と危険レベル表示（主人公より3以上高い）を更新
	var has_night_fn: bool = world_query_provider != null and world_query_provider.has_method("is_local_pos_night")
	for e in _pool:
		if e.is_active():
			if has_night_fn:
				e.is_on_night_ground = world_query_provider.is_local_pos_night(e.global_position) or world_query_provider.is_world_dark()
			if e.visual != null and e.visual.has_method("set_level_danger"):
				e.visual.set_level_danger(int(e.enemy_level), int(e.enemy_level) >= player_lv + 3)


## 道の上では、敵が1.5倍になる
func _limit() -> int:
	var k := float(world_query_provider.spawn_mult()) if world_query_provider != null and world_query_provider.has_method("spawn_mult") else 1.0
	return mini(POOL_SIZE - 14, int(round(float(_max_enemies) * k * thin)))


func _maintain_population() -> void:
	var ppos := player_ref.global_position
	var active_count := 0
	for e in _pool:
		if e.is_active():
			if e.global_position.distance_to(ppos) > DESPAWN_DIST:
				e.deactivate()
			else:
				active_count += 1

	var target_low := maxi(6, _limit() - 6)
	var safety := 0
	while active_count < target_low and safety < 3:
		safety += 1
		var spawned := spawn_group_around_player()
		if spawned <= 0:
			break
		active_count += spawned


## 端末が重い時は、敵の数を自動で減らし、軽くなったら戻す
func _watch_speed() -> void:
	if not auto_thin or Engine.get_frames_drawn() < 300:
		return
	var fps := Engine.get_frames_per_second()
	_slow_t = clampf(_slow_t + (0.5 if fps < 40.0 else (-0.25 if fps > 54.0 else 0.0)), -8.0, 3.0)
	if _slow_t >= 3.0:
		thin = maxf(0.5, thin - 0.15)
		_slow_t = 0.0
	elif _slow_t <= -8.0:
		thin = minf(1.0, thin + 0.1)
		_slow_t = 0.0


## 戦っている間、近くの敵が減ったら、次の群れが集まってくる。戦うのをやめると、集まらない
func _call_more() -> void:
	if _fight_t <= 0.0 or bool(player_ref.get("in_safe_zone")) or bool(player_ref.get("is_dead")):
		if _hunted:
			_hunted = false
			for e in _pool:
				if e.is_active() and e.hunting:
					e.hunting = false
					e.home_pos = e.global_position
		return
	var lv := int(player_ref.player_state.level) if player_ref.get("player_state") != null else 1
	var want: Array = GameData.get_spawn_setting("near_enemies", [9, 15])
	var need := int(round(lerpf(float(want[0]), float(want[1]), clampf(float(lv - 1) / 7.0, 0.0, 1.0)) * thin))
	var near := 0
	var far: Array = []
	for e in _pool:
		if not e.is_active() or e.is_big():
			continue
		var d: float = e.global_position.distance_to(player_ref.global_position)
		if e.hunting or (d < 520.0 and not (e.state in [e.State.WANDER, e.State.RETURN])):
			near += 1
		elif e.state in [e.State.WANDER, e.State.RETURN] and e.event_tag == "" and e.move_speed > 0.0 and String(e.mv.get("style", "")) != "flee":
			far.append([d, e])
	if near >= need:
		return
	far.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in mini(far.size(), mini(need - near, int(GameData.get_spawn_setting("call_step", 5)))):
		_hunted = true
		far[i][1].hunting = true
		far[i][1].state = far[i][1].State.CHASE


func spawn_group_around_player(custom_angle: float = -999.0) -> int:
	if player_ref == null:
		return 0
	var remaining := _limit() - get_active_count()
	if remaining <= 0:
		return 0

	var angle := custom_angle if custom_angle > -100.0 else randf() * TAU
	var dist := randf_range(SPAWN_MIN_DIST, SPAWN_MAX_DIST)
	var center := player_ref.global_position + Vector2.from_angle(angle) * dist

	# 街の中には出現させない
	if world_query_provider != null and world_query_provider.has_method("is_spawn_blocked") and world_query_provider.is_spawn_blocked(center, 170.0):
		return 0
	# 世界の円の外側には出現させない
	if world_query_provider != null and world_query_provider.has_method("clamp_local_pos_inside_world"):
		center = world_query_provider.clamp_local_pos_inside_world(center, 180.0)

	var enemy_data := _pick_enemy_for_local_pos(center)
	if enemy_data.is_empty():
		return 0

	var grp: Array = enemy_data.get("group", [5, 6])
	var g_min := int(grp[0]) if grp.size() >= 1 else 5
	var g_max := int(grp[1]) if grp.size() >= 2 else g_min
	var desired := mini(randi_range(g_min, g_max), remaining)

	var group_lv: int = 1
	var group_field: String = String(enemy_data.get("field", "parlor"))
	if world_query_provider != null and world_query_provider.has_method("get_enemy_level_at_local_pos"):
		group_lv = int(world_query_provider.get_enemy_level_at_local_pos(center))
	if world_query_provider != null and world_query_provider.has_method("sample_field_at_local_pos"):
		var s: Dictionary = world_query_provider.sample_field_at_local_pos(center)
		group_field = String(s.get("primary", group_field))
	if bool(enemy_data.get("outline", false)):
		group_field = String(enemy_data["field"])

	var made := spawn_specific_group(enemy_data, center, desired, group_lv, group_field)
	if made >= int(ACT.num("chief/min_group", 4.0)) and randf() * 100.0 < ACT.num("chief/pct", 0.0) and _pool.filter(func(e: Node) -> bool: return e.is_active() and e.is_chief()).size() < int(ACT.num("chief/max", 3.0)):
		_add_chief(center, group_field)
	return made


## 今出した群れの1体を、班長にする
func _add_chief(center: Vector2, _fid: String) -> void:
	var best: Node = null
	for e in _pool:
		if e.is_active() and not e.trk.has("chief") and e.move_speed > 0.0 and String(e.mv.get("style", "")) != "flee" and (best == null or e.global_position.distance_squared_to(center) < best.global_position.distance_squared_to(center)):
			best = e
	if best != null:
		best.make_chief()


func spawn_specific_group(
	enemy_data: Dictionary,
	center: Vector2,
	count: int,
	enemy_level: int = 1,
	field_id: String = ""
) -> int:
	var eid := String(enemy_data.get("id", ""))
	var fid := field_id if field_id != "" else String(enemy_data.get("field", "parlor"))
	var spawned := 0
	var mates: Array = []
	var mv: Dictionary = MOVES.move(eid)
	var deep := int(world_query_provider.player_state.depth) if world_query_provider != null and world_query_provider.get("player_state") != null else 0
	var hp_k := 1.0
	if world_query_provider != null and world_query_provider.has_method("get_enemy_hp_mult"):
		hp_k = float(world_query_provider.get_enemy_hp_mult())
	for i in range(count):
		var slot := _acquire_pooled()
		if slot == null:
			break
		var offset := Vector2.ZERO
		if eid == "parlor_01":
			# 通勤浴槽は列を作って出勤している
			offset = Vector2(float(i - count / 2) * 42.0, randf_range(-14.0, 14.0))
		elif bool(mv.get("line_formation", false)):
			offset = Vector2(float(i - count / 2) * 62.0, 0.0)
		else:
			var a := float(i) * (TAU / float(max(count, 1))) + randf_range(-0.25, 0.25)
			offset = Vector2.from_angle(a) * randf_range(28.0, 88.0)
		slot.activate(enemy_data, center + offset, player_ref, self, combat_provider, enemy_level, fid)
		if String(enemy_data.get("class", "")) in ["rare", "boss"] and eid != "special_01":
			# 珍しい敵と主の体力と攻撃力は、図鑑の数のまま(レベルで増やさない)
			slot.max_hp = int(enemy_data["hp"])
			slot.current_hp = slot.max_hp
			slot.attack_power = int(enemy_data["attack"])
		if hp_k != 1.0:
			slot.scale_hp(hp_k)
		if deep > 0:
			DEPTH.deepen_enemy(slot, deep)
		mates.append(slot)
		spawned += 1
	for m in mates:
		m.group = mates
		m.trk["no"] = mates.find(m) + 1
	if mates.size() > 0:
		mates[0].is_leader = true
	return spawned


func _pick_enemy_for_local_pos(local_pos: Vector2) -> Dictionary:
	var field_id := _active_field_override
	var secondary_field := ""
	var border_blend := 0.0

	if field_id == "" and world_query_provider != null and world_query_provider.has_method("sample_field_at_local_pos"):
		var sample: Dictionary = world_query_provider.sample_field_at_local_pos(local_pos)
		field_id = String(sample.get("primary", "parlor"))
		secondary_field = String(sample.get("secondary", ""))
		border_blend = float(sample.get("blend", 0.0))
		if String(sample.get("foes", "")) != "":   # 樹の外では、景色と違うフィールドの敵が出る
			field_id = String(sample["foes"])
			secondary_field = ""
	if field_id == "":
		field_id = "parlor"

	# 境目では両方のフィールドの敵が混ざって出る
	var chosen_field := field_id
	if secondary_field != "" and secondary_field != field_id and border_blend > 0.05:
		if randf() < border_blend * 0.5:
			chosen_field = secondary_field

	if chosen_field == "hole":
		return {}
	if chosen_field == "blank":
		return outline_of(String(world_query_provider.get_day_part_at(local_pos, "blank")))
	var normal := _pick_normal(local_pos, chosen_field)
	if not normal.is_empty():
		return normal
	var candidates := GameData.get_stage1_enemies_for_field(chosen_field)
	if candidates.is_empty():
		candidates = GameData.get_stage1_enemies_for_field("parlor")
	if candidates.is_empty():
		return {}

	# 時間帯で、2種類の割合を7対3に変える(段階4)。朝は、段階1〜3と同じ割合になる。
	if world_query_provider != null and world_query_provider.has_method("get_day_part_at"):
		var part := String(world_query_provider.get_day_part_at(local_pos, chosen_field))
		var ratios: Array = GameData.get_spawn_setting("main_enemy_ratio", [0.7, 0.3])
		for c in candidates:
			var more: Array = c["data"].get("more_in", [])
			if more.size() > 0 and part != "":
				c["weight"] = float(ratios[0]) if more.has(part) else float(ratios[1])

	var total_w := 0.0
	for c in candidates:
		total_w += float(c.get("weight", 1.0))
	var r := randf() * total_w
	var acc := 0.0
	for c in candidates:
		acc += float(c.get("weight", 1.0))
		if r <= acc:
			return c["data"]
	return candidates[0]["data"]


## 余白の「輪郭」。主な敵24種類の、線だけの姿。時間帯は、元の敵と同じ
static func outline_of(part: String) -> Dictionary:
	var may: Array = GameData.enemies.filter(func(e: Dictionary) -> bool: return String(e["class"]) == "main" and e["times"].has(part if part != "" else "朝"))
	var d: Dictionary = may[randi() % may.size()].duplicate()
	d["outline"] = true
	d["group"] = MOVES.dict("config/stage9.json").get("blank", {}).get("group", [5, 6])
	return d


## ほかの敵(段階7)。今の時間帯と天気で出られる種類から選ぶ。いなければ主な敵になる
func _pick_normal(local_pos: Vector2, fid: String) -> Dictionary:
	if MOVES.stage() < 7 or world_query_provider == null or not world_query_provider.has_method("get_day_part_at"):
		return {}
	var share: Dictionary = GameData.get_spawn_setting("class_share_pct", {"main": 60, "normal": 40})
	if randf() * 100.0 >= float(share.get("normal", 40)):
		return {}
	var list := normals_for(fid, String(world_query_provider.get_day_part_at(local_pos, fid)), String(world_query_provider.get_weather_name()))
	return list[randi() % list.size()] if list.size() > 0 else {}


## 朝は part が空なので「朝」とみなす
static func normals_for(fid: String, part: String, weather: String) -> Array:
	var p := part if part != "" else "朝"
	return GameData.enemies_by_field.get(fid, []).filter(func(e: Dictionary) -> bool:
		return String(e["class"]) == "normal" and e["times"].has(p) and e["weathers"].has(weather))


func _acquire_pooled() -> Node:
	for e in _pool:
		if e.state == e.State.POOLED:
			return e
	return null


func _on_enemy_defeated(enemy: Node, enemy_id: String, world_pos: Vector2) -> void:
	enemy_defeated.emit(enemy_id, world_pos)
	enemy_defeated_detail.emit(enemy, enemy_id, world_pos)


## 呼び戻しや出来事の群れを、いつもの上限と別に、少しずつ出す。
func queue_group(enemy_data: Dictionary, count: int, setup_fn: Callable = Callable(), dist: float = 620.0) -> void:
	extra_groups.append({"data": enemy_data, "count": count, "setup": setup_fn, "dist": dist})


func _process_extra_groups() -> void:
	if extra_groups.is_empty() or player_ref == null or bool(player_ref.get("in_safe_zone")):
		return
	var g: Dictionary = extra_groups[0]
	var free := 0
	for e in _pool:
		if e.state == e.State.POOLED:
			free += 1
	if free < int(g["count"]):
		return
	var c := Vector2.ZERO
	var ok := false
	for i in range(12):
		c = player_ref.global_position + Vector2.from_angle(randf() * TAU) * float(g["dist"])
		if world_query_provider == null or not world_query_provider.has_method("is_spawn_blocked") or not world_query_provider.is_spawn_blocked(c, 170.0):
			ok = true
			break
	if not ok:
		return
	extra_groups.pop_front()
	var lv := 1
	var fid := String(g["data"].get("field", ""))
	if world_query_provider != null:
		lv = int(world_query_provider.get_enemy_level_at_local_pos(c))
		if fid == "":
			fid = String(world_query_provider.sample_field_at_local_pos(c).get("primary", "parlor"))
	var before := {}
	for e in _pool:
		before[e] = e.state != e.State.POOLED
	spawn_specific_group(g["data"], c, int(g["count"]), lv, fid)
	if g["setup"].is_valid():
		for e in _pool:
			if e.state != e.State.POOLED and not before[e]:
				g["setup"].call(e)
