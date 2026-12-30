extends RefCounted
## 段階3の伝説装備6個の固有効果と寝言を、1つずつ独立した小さな部品として管理するクラス。
## 各伝説は legendary_id (leg_01..leg_06) 単位で足し引き・個別テストできる。

const CROWD_RADIUS_PX: float = 320.0

var _next_hit_double_ready: bool = false
var _heal_invuln_remaining: float = 0.0
var _murmur_cooldown: float = 0.0


func reset_combat_state() -> void:
	_next_hit_double_ready = false
	_heal_invuln_remaining = 0.0
	_murmur_cooldown = 0.0


func tick(delta: float) -> void:
	if _heal_invuln_remaining > 0.0:
		_heal_invuln_remaining = maxf(0.0, _heal_invuln_remaining - delta)
	if _murmur_cooldown > 0.0:
		_murmur_cooldown = maxf(0.0, _murmur_cooldown - delta)


func has_legendary(player_state: RefCounted, leg_id: String) -> bool:
	if player_state == null:
		return false
	for slot_key in ["武器", "防具", "飾り"]:
		var item: Variant = player_state.equipment.get(slot_key, null)
		if item is Dictionary and String(item.get("legendary_id", "")) == leg_id:
			return true
	return false


func get_equipped_legendaries(player_state: RefCounted) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if player_state == null:
		return out
	for slot_key in ["武器", "防具", "飾り"]:
		var item: Variant = player_state.equipment.get(slot_key, null)
		if item is Dictionary and String(item.get("legendary_id", "")) != "":
			out.append(item)
	return out


# leg_01「火曜日」: 回転斬りで飛び散る皿が、近くの敵を3秒間追いかける
func should_spawn_homing_plates(player_state: RefCounted) -> bool:
	return has_legendary(player_state, "leg_01")


# leg_02「通話中の受話器」: 敵を倒すと、突進の待ち時間がなくなる
func on_enemy_killed(player_state: RefCounted, player: Node) -> bool:
	if has_legendary(player_state, "leg_02") and player != null:
		if player.skill_cooldowns.has("skill_03"):
			player.skill_cooldowns["skill_03"] = 0.0
			player.skill_cooldown_changed.emit("skill_03", 0.0, float(player.skill_totals.get("skill_03", 5.0)))
			return true
	return false


# leg_03「二階の鍵」: 回復すると3秒間、攻撃を受けない
func on_player_healed(player_state: RefCounted) -> bool:
	if has_legendary(player_state, "leg_03"):
		_heal_invuln_remaining = 3.0
		return true
	return false


func is_heal_invulnerable() -> bool:
	return _heal_invuln_remaining > 0.0


# leg_04「裏返しの外套」: 攻撃を受けると、次の一撃の威力が2倍になる
func on_player_damaged(player_state: RefCounted) -> bool:
	if has_legendary(player_state, "leg_04"):
		_next_hit_double_ready = true
		return true
	return false


func is_next_hit_doubled() -> bool:
	return _next_hit_double_ready


func consume_next_hit_multiplier(player_state: RefCounted) -> float:
	if _next_hit_double_ready and has_legendary(player_state, "leg_04"):
		_next_hit_double_ready = false
		return 2.0
	return 1.0


# leg_05「最後の一口」: HPが半分以下の間、強斬りの待ち時間が半分になる
func get_skill_cooldown_modifier(player_state: RefCounted, skill_id: String, current_hp: int, max_hp: int) -> float:
	if skill_id == "skill_01" and has_legendary(player_state, "leg_05"):
		if float(current_hp) <= float(max(max_hp, 1)) * 0.5:
			return 0.5
	return 1.0


# leg_06「満員電車の釦」: 周りの敵が1体増えるごとに攻撃力+4%(最大+40%)
func get_crowd_attack_multiplier(player_state: RefCounted, player_pos: Vector2, active_enemies: Array) -> float:
	if not has_legendary(player_state, "leg_06"):
		return 1.0
	var nearby := 0
	var r2 := CROWD_RADIUS_PX * CROWD_RADIUS_PX
	for e in active_enemies:
		if e != null and is_instance_valid(e) and player_pos.distance_squared_to(e.global_position) <= r2:
			nearby += 1
	return 1.0 + minf(float(nearby) * 0.04, 0.40)


# 戦いの合間に、まれに一言だけ寝言を言う（段階8で道案内になる）
func try_roll_murmur(player_state: RefCounted, game_data: Node, force: bool = false) -> String:
	if not force and _murmur_cooldown > 0.0:
		return ""
	var legs := get_equipped_legendaries(player_state)
	if legs.is_empty():
		return ""
	var chance: float = float(game_data.combat_feel.get("legendary_murmur_chance_pct", 14.0))
	if not force and randf() * 100.0 >= chance:
		return ""
	var chosen: Dictionary = legs[randi_range(0, legs.size() - 1)]
	var m_text: String = String(chosen.get("legendary_murmur", ""))
	if m_text == "":
		var lid: String = String(chosen.get("legendary_id", ""))
		if game_data.legendaries_by_id.has(lid):
			m_text = String(game_data.legendaries_by_id[lid].get("murmur", ""))
	if m_text == "":
		return ""
	_murmur_cooldown = float(game_data.combat_feel.get("legendary_murmur_cooldown_sec", 22.0))
	return "%s「%s」" % [String(chosen.get("name", "")), m_text]
