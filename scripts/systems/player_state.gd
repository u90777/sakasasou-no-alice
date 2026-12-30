extends RefCounted
## 段階2で扱う「将来保存される主人公データ」を一箇所にまとめる状態オブジェクト。
## レベル・経験値・装備中3部位・持ち物(最大60)・素材(上限なし)・天井カウンタを保持する。
## （保存機能自体は段階4で追加するため、このクラスは保存・復元しやすい純粋データ構造に保つ）

signal state_changed
signal leveled_up(new_level: int, levels_gained: int)
signal equipment_changed(slot: String)
signal inventory_changed
signal materials_changed(material_id: String, new_count: int)

const INVENTORY_CAPACITY: int = 60
const SLOTS: Array[String] = ["武器", "防具", "飾り"]
const RARITY_RANK: Dictionary = {
	"普通": 0,
	"上質": 1,
	"希少": 2,
	"伝説": 3,
}

var level: int = 1
var exp: int = 0
var max_level: int = 20

var equipment: Dictionary = {
	"武器": null,
	"防具": null,
	"飾り": null,
}
var inventory: Array[Dictionary] = []
var materials: Dictionary = {}  # material_id -> int (上限なし)

var pity_counter: int = 0
var total_gear_drops: int = 0
var total_legendary_drops: int = 0
var _next_uid: int = 1


func reset(game_data: Node = null) -> void:
	level = 1
	exp = 0
	max_level = int(game_data.get_exp_setting("max_level", 20)) if game_data != null else 20
	equipment = {"武器": null, "防具": null, "飾り": null}
	inventory.clear()
	materials.clear()
	pity_counter = 0
	total_gear_drops = 0
	total_legendary_drops = 0
	_next_uid = 1
	state_changed.emit()


func allocate_uid() -> int:
	var uid := _next_uid
	_next_uid += 1
	return uid


static func calc_exp_to_next(lv: int, max_lv: int = 20) -> int:
	if lv >= max_lv:
		return 0
	return 10 * lv * (25 + 10 * (lv - 1))


static func calc_kill_exp(enemy_level: int) -> int:
	return 10 * maxi(1, enemy_level)


func get_exp_to_next() -> int:
	return calc_exp_to_next(level, max_level)


func get_exp_ratio() -> float:
	if level >= max_level:
		return 1.0
	var need: int = get_exp_to_next()
	if need <= 0:
		return 1.0
	return clampf(float(exp) / float(need), 0.0, 1.0)


func add_exp(amount: int) -> int:
	if amount <= 0 or level >= max_level:
		return 0
	exp += amount
	var gained: int = 0
	while level < max_level:
		var need: int = get_exp_to_next()
		if exp >= need:
			exp -= need
			level += 1
			gained += 1
		else:
			break
	if level >= max_level:
		exp = 0
	if gained > 0:
		leveled_up.emit(level, gained)
	state_changed.emit()
	return gained


func is_inventory_full() -> bool:
	return inventory.size() >= INVENTORY_CAPACITY


func add_gear(item: Dictionary) -> bool:
	if is_inventory_full():
		return false
	var copy: Dictionary = item.duplicate(true)
	if not copy.has("uid") or int(copy["uid"]) <= 0:
		copy["uid"] = allocate_uid()
	if not copy.has("sockets"):
		copy["sockets"] = []
	copy["storage_location"] = "bag"
	inventory.append(copy)
	inventory_changed.emit()
	state_changed.emit()
	return true


func equip_gear(uid: int) -> bool:
	var idx: int = -1
	for i in range(inventory.size()):
		if int(inventory[i].get("uid", -1)) == uid:
			idx = i
			break
	if idx == -1:
		return false
	var item: Dictionary = inventory[idx]
	var slot: String = String(item.get("slot", "武器"))
	if not equipment.has(slot):
		return false

	var prev: Variant = equipment[slot]
	inventory.remove_at(idx)
	item["storage_location"] = "equipped"
	equipment[slot] = item

	if prev is Dictionary and not prev.is_empty():
		prev["storage_location"] = "bag"
		inventory.insert(idx, prev)

	equipment_changed.emit(slot)
	inventory_changed.emit()
	state_changed.emit()
	return true


func unequip_slot(slot: String) -> bool:
	if not equipment.has(slot) or equipment[slot] == null:
		return false
	if is_inventory_full():
		return false
	var prev: Dictionary = equipment[slot]
	prev["storage_location"] = "bag"
	equipment[slot] = null
	inventory.append(prev)
	equipment_changed.emit(slot)
	inventory_changed.emit()
	state_changed.emit()
	return true


func add_material(material_id: String, count: int = 1) -> int:
	if material_id == "" or count <= 0:
		return 0
	var cur: int = int(materials.get(material_id, 0))
	var next_v: int = cur + count
	materials[material_id] = next_v
	materials_changed.emit(material_id, next_v)
	state_changed.emit()
	return next_v


func get_material_count(material_id: String) -> int:
	return int(materials.get(material_id, 0))


func get_sorted_inventory(sort_mode: String = "newest") -> Array[Dictionary]:
	var arr: Array[Dictionary] = inventory.duplicate()
	match sort_mode:
		"rarity":
			arr.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var ra: int = int(RARITY_RANK.get(String(a.get("rarity", "普通")), 0))
				var rb: int = int(RARITY_RANK.get(String(b.get("rarity", "普通")), 0))
				if ra != rb:
					return ra > rb
				var la: int = int(a.get("level", 1))
				var lb: int = int(b.get("level", 1))
				if la != lb:
					return la > lb
				return int(a.get("uid", 0)) > int(b.get("uid", 0))
			)
		"level":
			arr.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var la: int = int(a.get("level", 1))
				var lb: int = int(b.get("level", 1))
				if la != lb:
					return la > lb
				var ra: int = int(RARITY_RANK.get(String(a.get("rarity", "普通")), 0))
				var rb: int = int(RARITY_RANK.get(String(b.get("rarity", "普通")), 0))
				if ra != rb:
					return ra > rb
				return int(a.get("uid", 0)) > int(b.get("uid", 0))
			)
		"slot":
			arr.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var sa: int = SLOTS.find(String(a.get("slot", "武器")))
				var sb: int = SLOTS.find(String(b.get("slot", "武器")))
				if sa != sb:
					return sa < sb
				var ra: int = int(RARITY_RANK.get(String(a.get("rarity", "普通")), 0))
				var rb: int = int(RARITY_RANK.get(String(b.get("rarity", "普通")), 0))
				if ra != rb:
					return ra > rb
				return int(a.get("uid", 0)) > int(b.get("uid", 0))
			)
		_:
			# newest
			arr.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return int(a.get("uid", 0)) > int(b.get("uid", 0))
			)
	return arr


func compute_stats(game_data: Node, override_equipment: Dictionary = {}) -> Dictionary:
	var eq: Dictionary = override_equipment if not override_equipment.is_empty() else equipment
	var base_hp_0: float = float(game_data.get_player_stat("hp", 100)) if game_data != null else 100.0
	var hp_per_lv: float = float(game_data.get_player_stat("hp_per_level", 8)) if game_data != null else 8.0
	var base_atk_0: float = float(game_data.get_player_stat("attack", 10)) if game_data != null else 10.0
	var atk_per_lv: float = float(game_data.get_player_stat("attack_per_level", 1)) if game_data != null else 1.0
	var base_speed: float = float(game_data.get_player_stat("speed", 180)) if game_data != null else 180.0
	var base_interval: float = float(game_data.get_player_stat("attack_interval", 0.4)) if game_data != null else 0.4
	var base_range: float = float(game_data.get_player_stat("attack_range", 90)) if game_data != null else 90.0
	var base_heal: int = int(game_data.get_player_stat("heal_skill_hp", 30)) if game_data != null else 30
	var base_crit_pct: float = float(game_data.get_player_stat("crit_chance_pct", 5)) if game_data != null else 5.0
	var base_crit_mult: float = float(game_data.get_player_stat("crit_multiplier", 1.5)) if game_data != null else 1.5
	var respawn_sec: float = float(game_data.get_player_stat("respawn_seconds", 2.0)) if game_data != null else 2.0

	var flat_hp: float = base_hp_0 + hp_per_lv * float(level - 1)
	var flat_atk: float = base_atk_0 + atk_per_lv * float(level - 1)
	var equip_crit_dmg_pct: float = 0.0

	var mods: Dictionary = {
		"attack_pct": 0.0,
		"crit_chance_pct": 0.0,
		"crit_damage_pct": 0.0,
		"attack_speed_pct": 0.0,
		"skill_damage_pct": 0.0,
		"cooldown_pct": 0.0,
		"max_hp_pct": 0.0,
		"damage_reduce_pct": 0.0,
		"move_speed_pct": 0.0,
		"heal_on_kill": 0.0,
		"pickup_range_pct": 0.0,
		"material_pct": 0.0,
	}

	for slot_key in SLOTS:
		var item: Variant = eq.get(slot_key, null)
		if item == null or not (item is Dictionary) or item.is_empty():
			continue
		var base_stat: String = String(item.get("base_stat", ""))
		var base_val: float = float(item.get("base_value", 0.0))
		match base_stat:
			"attack":
				flat_atk += base_val
			"max_hp":
				flat_hp += base_val
			"crit_damage_pct":
				equip_crit_dmg_pct += base_val
		var item_affixes: Array = item.get("affixes", [])
		for af in item_affixes:
			if af is Dictionary:
				var st: String = String(af.get("stat", ""))
				if mods.has(st):
					mods[st] = float(mods[st]) + float(af.get("value", 0.0))

	var final_atk: float = flat_atk * (1.0 + float(mods["attack_pct"]) / 100.0)
	var final_hp: int = maxi(1, int(round(flat_hp * (1.0 + float(mods["max_hp_pct"]) / 100.0))))
	var crit_chance_pct: float = clampf(base_crit_pct + float(mods["crit_chance_pct"]), 0.0, 95.0)
	var total_crit_dmg_pct: float = (base_crit_mult - 1.0) * 100.0 + equip_crit_dmg_pct + float(mods["crit_damage_pct"])
	var final_crit_mult: float = 1.0 + total_crit_dmg_pct / 100.0
	var final_atk_interval: float = maxf(0.15, base_interval / (1.0 + float(mods["attack_speed_pct"]) / 100.0))
	var final_skill_mult: float = 1.0 + float(mods["skill_damage_pct"]) / 100.0
	var final_cd_mult: float = clampf(1.0 - float(mods["cooldown_pct"]) / 100.0, 0.35, 1.0)
	var final_dmg_reduce_pct: float = clampf(float(mods["damage_reduce_pct"]), 0.0, 65.0)
	var final_move_speed: float = base_speed * (1.0 + float(mods["move_speed_pct"]) / 100.0)
	var final_heal_on_kill: int = int(round(float(mods["heal_on_kill"])))
	var final_pickup_mult: float = 1.0 + float(mods["pickup_range_pct"]) / 100.0

	return {
		"level": level,
		"attack": final_atk,
		"max_hp": final_hp,
		"move_speed": final_move_speed,
		"attack_interval": final_atk_interval,
		"attack_range": base_range,
		"heal_skill_hp": base_heal,
		"crit_chance": crit_chance_pct / 100.0,
		"crit_chance_pct": crit_chance_pct,
		"crit_multiplier": final_crit_mult,
		"crit_damage_pct": total_crit_dmg_pct,
		"attack_speed_pct": float(mods["attack_speed_pct"]),
		"skill_damage_mult": final_skill_mult,
		"skill_damage_pct": float(mods["skill_damage_pct"]),
		"cooldown_mult": final_cd_mult,
		"cooldown_pct": float(mods["cooldown_pct"]),
		"damage_reduce": final_dmg_reduce_pct / 100.0,
		"damage_reduce_pct": final_dmg_reduce_pct,
		"heal_on_kill": final_heal_on_kill,
		"pickup_range_mult": final_pickup_mult,
		"pickup_range_pct": float(mods["pickup_range_pct"]),
		"material_pct": float(mods["material_pct"]),
		"respawn_seconds": respawn_sec,
	}


func preview_equip_diff(candidate: Dictionary, game_data: Node) -> Dictionary:
	var current_stats := compute_stats(game_data)
	var sim_eq := equipment.duplicate(false)
	var slot: String = String(candidate.get("slot", "武器"))
	sim_eq[slot] = candidate
	var next_stats := compute_stats(game_data, sim_eq)
	return {
		"current": current_stats,
		"next": next_stats,
		"diff": {
			"attack": float(next_stats["attack"]) - float(current_stats["attack"]),
			"max_hp": int(next_stats["max_hp"]) - int(current_stats["max_hp"]),
			"crit_chance_pct": float(next_stats["crit_chance_pct"]) - float(current_stats["crit_chance_pct"]),
			"crit_damage_pct": float(next_stats["crit_damage_pct"]) - float(current_stats["crit_damage_pct"]),
			"attack_speed_pct": float(next_stats["attack_speed_pct"]) - float(current_stats["attack_speed_pct"]),
			"skill_damage_pct": float(next_stats["skill_damage_pct"]) - float(current_stats["skill_damage_pct"]),
			"cooldown_pct": float(next_stats["cooldown_pct"]) - float(current_stats["cooldown_pct"]),
			"damage_reduce_pct": float(next_stats["damage_reduce_pct"]) - float(current_stats["damage_reduce_pct"]),
			"move_speed": float(next_stats["move_speed"]) - float(current_stats["move_speed"]),
			"heal_on_kill": int(next_stats["heal_on_kill"]) - int(current_stats["heal_on_kill"]),
			"pickup_range_pct": float(next_stats["pickup_range_pct"]) - float(current_stats["pickup_range_pct"]),
			"material_pct": float(next_stats["material_pct"]) - float(current_stats["material_pct"]),
		}
	}


func to_dict() -> Dictionary:
	return {
		"level": level,
		"exp": exp,
		"equipment": equipment.duplicate(true),
		"inventory": inventory.duplicate(true),
		"materials": materials.duplicate(true),
		"pity_counter": pity_counter,
		"total_gear_drops": total_gear_drops,
		"total_legendary_drops": total_legendary_drops,
		"next_uid": _next_uid,
	}


func from_dict(d: Dictionary) -> void:
	level = int(d.get("level", 1))
	exp = int(d.get("exp", 0))
	var eq_in: Variant = d.get("equipment", {})
	if eq_in is Dictionary:
		for s in SLOTS:
			equipment[s] = eq_in.get(s, null)
	inventory.clear()
	var inv_in: Variant = d.get("inventory", [])
	if inv_in is Array:
		for item in inv_in:
			if item is Dictionary:
				inventory.append(item.duplicate(true))
	materials = d.get("materials", {}).duplicate(true)
	pity_counter = int(d.get("pity_counter", 0))
	total_gear_drops = int(d.get("total_gear_drops", 0))
	total_legendary_drops = int(d.get("total_legendary_drops", 0))
	_next_uid = maxi(1, int(d.get("next_uid", 1)))
	state_changed.emit()
