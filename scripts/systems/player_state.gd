extends RefCounted
## 段階2〜3で扱う「将来保存される主人公データ」を一箇所にまとめる状態オブジェクト。
## レベル・経験値・装備中3部位・持ち物(最大60)・素材(上限なし)・ほこり・お気に入り・自動分解設定・技の樹・天井カウンタを保持する。
## （段階2の記録辞書からも欠損なく復元できる後方互換設計）

signal state_changed
signal leveled_up(new_level: int, levels_gained: int)
signal equipment_changed(slot: String)
signal inventory_changed
signal materials_changed(material_id: String, new_count: int)

const KIT := preload("res://scripts/systems/kit.gd")
const GEAR_FX := preload("res://scripts/systems/gear_fx.gd")
const JOB := preload("res://scripts/systems/job.gd")
const C_STAGE := preload("res://scripts/systems/content.gd")
const BUTTONS := preload("res://scripts/systems/buttons.gd")
const REBIRTH := preload("res://scripts/systems/rebirth.gd")
const DEPTH := preload("res://scripts/systems/depth.gd")
const SKILL_TREE_SYS := preload("res://scripts/systems/skill_tree_system.gd")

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
const GROWN := 20                         # 一人前。難易度、上級職、転生が使え、ここからは敵もいっしょに強くなる
static var late_k: float = 1.6               # レベル20からの、必要な経験値の倍率(balance.json の exp)
static var again_k: int = 3                  # 転生の後、前のレベルに着くまでの経験値の倍率
var max_level: int = 100
var best_level: int = 1                    # いちばん高く上がったレベル(転生しても残る)

var equipment: Dictionary = {
	"武器": null,
	"防具": null,
	"飾り": null,
}
var inventory: Array[Dictionary] = []
var materials: Dictionary = {}  # material_id -> int (上限なし)

# 段階3追加状態
var dust: int = 0
var auto_dismantle_max_rarity: String = ""  # "" | "普通" | "上質" | "希少"
var favorite_materials: Dictionary = {}     # material_id -> true
var skill_ranks: Dictionary = {}            # int(1..10) -> int(0..2)
var respecs: int = 0                         # 技を振り直した回数
var skill_branches: Dictionary = {}         # int(6..9) -> int(0|1)

# 段階4追加状態：倉庫(引き出しの間借り)と、天気の飲み物などの一時的な補正
var storage: Array[Dictionary] = []
var storage_slots: int = 100
var bonus_points: int = 0                    # 技の樹の、レベル以外でもらった点
var temp_mods: Dictionary = {}              # 出どころ -> { 性能名: 値 } (保存しない)

# 段階10: ボタン、番号札の取り直し、上級職
var buttons: Dictionary = {}                # 「id:等級」 -> 数
var button_best: int = 0                    # 持ったことのあるいちばん高い等級
var rebirths: int = 0
var cores: Dictionary = {}                  # 強化の id -> 入れた点
var tree_order: Array = []                  # 技の点を入れた順(節の番号)
var plans: Dictionary = {}                  # 職業 -> これから入れ直す [節, 枝] の並び
var advanced: String = ""                   # 今の上級職
var adv: Dictionary = {"count": {}, "got": {}, "tried": {}}   # 職業 -> 倒した数 / 提出した / 試した上級職

var pity_counter: int = 0
var total_gear_drops: int = 0
var total_legendary_drops: int = 0
var _next_uid: int = 1


func reset(game_data: Node = null) -> void:
	bonus_points = 0
	level = 1
	exp = 0
	max_level = int(game_data.get_exp_setting("max_level", 100)) if game_data != null else 100
	best_level = 1
	if game_data != null:
		late_k = float(game_data.get_exp_setting("late_k", late_k))
		again_k = int(game_data.get_exp_setting("again_k", again_k))
	equipment = {"武器": null, "防具": null, "飾り": null}
	inventory.clear()
	materials.clear()
	dust = 0
	auto_dismantle_max_rarity = ""
	favorite_materials.clear()
	skill_ranks.clear()
	skill_branches.clear()
	storage.clear()
	storage_slots = 100
	temp_mods.clear()
	buttons.clear()
	button_best = 0
	rebirths = 0
	cores.clear()
	tree_order.clear()
	plans.clear()
	advanced = ""
	adv = {"count": {}, "got": {}, "tried": {}}
	skill_swaps.clear()
	kits.clear()
	kit_got.clear()
	job = "swordsman"
	job_trees.clear()
	pity_counter = 0
	total_gear_drops = 0
	total_legendary_drops = 0
	_next_uid = 1
	state_changed.emit()


func allocate_uid() -> int:
	var uid := _next_uid
	_next_uid += 1
	return uid


static func calc_exp_to_next(lv: int, max_lv: int = 100) -> int:
	if lv >= max_lv:
		return 0
	var need := 10 * lv * (25 + 10 * (lv - 1))
	return need if lv < GROWN else int(round(float(need) * late_k))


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
	exp += amount * (again_k if level < best_level else 1)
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
		best_level = maxi(best_level, level)
		REBIRTH.refill(self)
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
	if not copy.has("upgrade_level"):
		copy["upgrade_level"] = 0
	if not copy.has("is_favorite"):
		copy["is_favorite"] = false
	copy["storage_location"] = "bag"
	inventory.append(copy)
	inventory_changed.emit()
	state_changed.emit()
	return true


func toggle_gear_favorite(uid: int) -> bool:
	for s in SLOTS:
		var eq: Variant = equipment.get(s, null)
		if eq is Dictionary and int(eq.get("uid", -1)) == uid:
			eq["is_favorite"] = not bool(eq.get("is_favorite", false))
			state_changed.emit()
			return bool(eq["is_favorite"])
	for item in inventory:
		if int(item.get("uid", -1)) == uid:
			item["is_favorite"] = not bool(item.get("is_favorite", false))
			inventory_changed.emit()
			state_changed.emit()
			return bool(item["is_favorite"])
	return false


func is_material_favorite(material_id: String) -> bool:
	return bool(favorite_materials.get(material_id, false))


func toggle_material_favorite(material_id: String) -> bool:
	var next_v: bool = not is_material_favorite(material_id)
	if next_v:
		favorite_materials[material_id] = true
	else:
		favorite_materials.erase(material_id)
	state_changed.emit()
	return next_v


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


func consume_material(material_id: String, count: int) -> bool:
	if count <= 0:
		return true
	var cur: int = int(materials.get(material_id, 0))
	if cur < count:
		return false
	var next_v: int = cur - count
	materials[material_id] = next_v
	materials_changed.emit(material_id, next_v)
	state_changed.emit()
	return true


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
				var la: int = int(a.get("level", 1)) + int(a.get("depth", 0))
				var lb: int = int(b.get("level", 1)) + int(b.get("depth", 0))
				if la != lb:
					return la > lb
				return int(a.get("uid", 0)) > int(b.get("uid", 0))
			)
		"level":
			arr.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var la: int = int(a.get("level", 1)) + int(a.get("depth", 0))
				var lb: int = int(b.get("level", 1)) + int(b.get("depth", 0))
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
	var upg_pct_per_lv: float = float(game_data.upgrade_data.get("bonus_per_level_pct", 8.0)) / 100.0 if game_data != null else 0.08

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
		"dust_pct": 0.0,
		"exp_pct": 0.0,
		"button_drop_pct": 0.0,
	}
	# 強さの計算はここだけで行う。何がいくつ足されたかを、出どころごとに残す(画面の「強さの内訳」)
	var sources: Array = []

	# 技の樹からの基本補正（節1: 最大HP+5%/+10%、節10: 全技待機時間-10%/-20%）
	var tree_mods: Dictionary = SKILL_TREE_SYS.evaluate_modifiers(self)
	mods["max_hp_pct"] = float(mods["max_hp_pct"]) + float(tree_mods["max_hp_pct"])
	mods["cooldown_pct"] = float(mods["cooldown_pct"]) + float(tree_mods["all_cooldown_pct"])

	sources.append(["技の樹", {"max_hp_pct": float(tree_mods["max_hp_pct"]), "cooldown_pct": float(tree_mods["all_cooldown_pct"])}])

	var extra := {}
	for src in temp_mods.values():
		for st in src.keys():
			if mods.has(st):
				extra[st] = float(extra.get(st, 0.0)) + float(src[st])
	_put(mods, sources, "会の印、天気の飲み物など", extra)
	_put(mods, sources, "そろいの効果", GEAR_FX.mods(eq))
	_put(mods, sources, "転生の強化", REBIRTH.mods(self))

	for slot_key in SLOTS:
		var item: Variant = eq.get(slot_key, null)
		if item == null or not (item is Dictionary) or item.is_empty():
			continue
		var base_stat: String = String(item.get("base_stat", ""))
		var upg_lv: int = int(item.get("upgrade_level", 0))
		var base_val: float = float(item.get("base_value", 0.0)) * (1.0 + upg_pct_per_lv * float(upg_lv))
		match base_stat:
			"attack":
				flat_atk += base_val
			"max_hp":
				flat_hp += base_val
			"crit_damage_pct":
				equip_crit_dmg_pct += base_val
		var af_sum := {}
		for af in item.get("affixes", []):
			if af is Dictionary:
				var st: String = String(af.get("stat", ""))
				if mods.has(st):
					af_sum[st] = float(af_sum.get(st, 0.0)) + float(af.get("value", 0.0))
		_put(mods, sources, "%sの追加性能" % slot_key, af_sum)
		_put(mods, sources, "%sの飾りボタン" % slot_key, BUTTONS.mods(item))

	var final_atk: float = flat_atk * (1.0 + float(mods["attack_pct"]) / 100.0)
	var final_hp: int = maxi(1, DEPTH.big_int(flat_hp * maxf(0.1, 1.0 + float(mods["max_hp_pct"]) / 100.0)))
	var crit_chance_pct: float = clampf(base_crit_pct + float(mods["crit_chance_pct"]), 0.0, 95.0)
	var total_crit_dmg_pct: float = (base_crit_mult - 1.0) * 100.0 + equip_crit_dmg_pct + float(mods["crit_damage_pct"])
	var final_crit_mult: float = 1.0 + total_crit_dmg_pct / 100.0
	var final_atk_interval: float = maxf(0.15, base_interval / (1.0 + float(mods["attack_speed_pct"]) / 100.0))
	var final_skill_mult: float = 1.0 + float(mods["skill_damage_pct"]) / 100.0
	var final_cd_mult: float = clampf(1.0 - float(mods["cooldown_pct"]) / 100.0, 0.30, 1.6)
	var final_dmg_reduce_pct: float = clampf(float(mods["damage_reduce_pct"]), 0.0, 65.0)
	var final_move_speed: float = base_speed * (1.0 + float(mods["move_speed_pct"]) / 100.0)
	var final_heal_on_kill: int = int(round(float(mods["heal_on_kill"])))
	var final_pickup_mult: float = 1.0 + float(mods["pickup_range_pct"]) / 100.0
	var final_heal_skill: int = int(round(float(base_heal) * float(tree_mods["skill_04_heal_mult"])))
	if job == "swordsman" and C_STAGE.stage() >= 8:
		# 体力が増えても回復の技が役に立つよう、最大HPの割合を下回らないようにする
		final_heal_skill = maxi(final_heal_skill, int(round(float(final_hp) * 0.2 * float(tree_mods["skill_04_heal_mult"]))))
	if job != "swordsman":
		# 魔法使いは最大HPの25%、弓使いは20%
		final_heal_skill = int(round(float(final_hp) * (0.25 if job == "mage" else 0.2) * float(tree_mods["skill_04_heal_mult"])))

	return {
		"level": level,
		"attack": final_atk,
		"max_hp": final_hp,
		"move_speed": final_move_speed,
		"attack_interval": final_atk_interval,
		"attack_range": JOB.attack_range(self, base_range),
		"heal_skill_hp": final_heal_skill,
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
		"dust_pct": float(mods["dust_pct"]),
		"exp_pct": float(mods["exp_pct"]),
		"button_drop_pct": float(mods["button_drop_pct"]),
		"flat_attack": flat_atk, "flat_hp": flat_hp,
		"mods": mods, "sources": sources,
		"respawn_seconds": respawn_sec,
		"tree": tree_mods,
	}


static func _put(mods: Dictionary, sources: Array, from: String, add: Dictionary) -> void:
	if add.is_empty():
		return
	for st in add.keys():
		mods[st] = float(mods.get(st, 0.0)) + float(add[st])
	sources.append([from, add])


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


# ---------------- 倉庫(引き出しの間借り)
func deposit_gear(uid: int) -> bool:
	if storage.size() >= storage_slots:
		return false
	for i in range(inventory.size()):
		if int(inventory[i].get("uid", -1)) == uid:
			var item: Dictionary = inventory[i]
			inventory.remove_at(i)
			item["storage_location"] = "storage"
			storage.append(item)
			inventory_changed.emit()
			state_changed.emit()
			return true
	return false


func withdraw_gear(uid: int) -> bool:
	if is_inventory_full():
		return false
	for i in range(storage.size()):
		if int(storage[i].get("uid", -1)) == uid:
			var item: Dictionary = storage[i]
			storage.remove_at(i)
			item["storage_location"] = "bag"
			inventory.append(item)
			inventory_changed.emit()
			state_changed.emit()
			return true
	return false


## 伝説とお気に入りをまとめて預ける。預けた数を返す。
func deposit_precious() -> int:
	var uids: Array[int] = []
	for it in inventory:
		if String(it.get("rarity", "")) == "伝説" or bool(it.get("is_favorite", false)):
			uids.append(int(it["uid"]))
	var n := 0
	for u in uids:
		if deposit_gear(u):
			n += 1
	return n


## 今の深さ(段階8)。落ちる装備の強さに使う。保存は世界の記録のほうにある
var depth: int = 0
# 職業(段階8)。技の点は職業ごとに持つ
var job: String = "swordsman"
var job_trees: Dictionary = {}
var kits: Dictionary = {}          # 技の入れ替え(systems/kit.gd)
var kit_news: int = 0                # 読み込んだ時に、まとめて覚えた技の数(まだ知らせていない)
var kit_got: Dictionary = {}       # 覚えた技
var skill_swaps: Dictionary = {}   # 段階10の上級職が、枠の技を置き換える所


func to_dict() -> Dictionary:
	return {
		"schema_version": 4,
		"storage": storage.duplicate(true),
		"storage_slots": storage_slots,
		"bonus_points": bonus_points, "respecs": respecs,
		"level": level,
		"exp": exp,
		"equipment": equipment.duplicate(true),
		"inventory": inventory.duplicate(true),
		"materials": materials.duplicate(true),
		"dust": dust,
		"auto_dismantle_max_rarity": auto_dismantle_max_rarity,
		"favorite_materials": favorite_materials.duplicate(true),
		"skill_ranks": skill_ranks.duplicate(true),
		"skill_branches": skill_branches.duplicate(true),
		"pity_counter": pity_counter,
		"total_gear_drops": total_gear_drops,
		"total_legendary_drops": total_legendary_drops,
		"next_uid": _next_uid,
		"job": job, "job_trees": job_trees.duplicate(true),
		"buttons": buttons.duplicate(), "button_best": button_best,
		"best_level": maxi(best_level, level), "rebirths": rebirths, "cores": cores.duplicate(), "tree_order": tree_order.duplicate(), "plans": plans.duplicate(true),
		"advanced": advanced, "adv": adv.duplicate(true),
		"kits": kits.duplicate(true), "kit_got": kit_got.keys(),
	}


func from_dict(d: Dictionary) -> void:
	# 段階2形式の記録辞書も欠損なく読み込める後方互換ロード
	level = int(d.get("level", 1))
	exp = int(d.get("exp", 0))
	var eq_in: Variant = d.get("equipment", {})
	if eq_in is Dictionary:
		for s in SLOTS:
			var it: Variant = eq_in.get(s, null)
			if it is Dictionary:
				var cp: Dictionary = it.duplicate(true)
				if not cp.has("upgrade_level"):
					cp["upgrade_level"] = 0
				if not cp.has("is_favorite"):
					cp["is_favorite"] = false
				equipment[s] = cp
			else:
				equipment[s] = null
	inventory.clear()
	var inv_in: Variant = d.get("inventory", [])
	if inv_in is Array:
		for item in inv_in:
			if item is Dictionary:
				var cp: Dictionary = item.duplicate(true)
				if not cp.has("upgrade_level"):
					cp["upgrade_level"] = 0
				if not cp.has("is_favorite"):
					cp["is_favorite"] = false
				inventory.append(cp)
	storage.clear()
	var sto_in: Variant = d.get("storage", [])
	if sto_in is Array:
		for item in sto_in:
			if item is Dictionary:
				storage.append(item.duplicate(true))
	storage_slots = maxi(100, int(d.get("storage_slots", 100)))
	bonus_points = int(d.get("bonus_points", 0))
	respecs = int(d.get("respecs", 0))
	materials = d.get("materials", {}).duplicate(true)
	dust = int(d.get("dust", 0))
	auto_dismantle_max_rarity = String(d.get("auto_dismantle_max_rarity", ""))
	favorite_materials = d.get("favorite_materials", {}).duplicate(true)
	skill_ranks.clear()
	var sr_in: Variant = d.get("skill_ranks", {})
	if sr_in is Dictionary:
		for k in sr_in.keys():
			skill_ranks[int(k)] = int(sr_in[k])
	skill_branches.clear()
	var sb_in: Variant = d.get("skill_branches", {})
	if sb_in is Dictionary:
		for k in sb_in.keys():
			skill_branches[int(k)] = int(sb_in[k])
	pity_counter = int(d.get("pity_counter", 0))
	total_gear_drops = int(d.get("total_gear_drops", 0))
	total_legendary_drops = int(d.get("total_legendary_drops", 0))
	_next_uid = maxi(1, int(d.get("next_uid", 1)))
	job = String(d.get("job", "swordsman"))
	job_trees = d.get("job_trees", {}).duplicate(true)
	kits = KIT.clean(d.get("kits", {}))
	kit_got = {}
	for k in d.get("kit_got", []):
		kit_got[String(k)] = true
	kit_news = KIT.learn(self).size()
	buttons = {}
	for k in d.get("buttons", {}).keys():
		buttons[String(k)] = int(d["buttons"][k])
	button_best = int(d.get("button_best", 0))
	rebirths = int(d.get("rebirths", 0))
	best_level = maxi(int(d.get("best_level", 20 if rebirths > 0 else 1)), level)
	cores = {}
	for k in d.get("cores", {}).keys():
		cores[String(k)] = int(d["cores"][k])
	tree_order = d.get("tree_order", []).map(func(x: Variant) -> int: return int(x))
	plans = d.get("plans", {}).duplicate(true)
	advanced = String(d.get("advanced", ""))
	adv = {"count": {}, "got": {}, "tried": {}}
	for k in adv.keys():
		adv[k] = d.get("adv", {}).get(k, {}).duplicate()
	JOB.apply_advanced(self)
	state_changed.emit()
