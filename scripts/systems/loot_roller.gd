extends RefCounted
## 段階2の装備ドロップ・珍しさ・天井(120個)・追加効果・素材ドロップの抽選クラス。
## すべての確率と係数は GameData (balance.json / affixes.json / legendaries.json / materials.json) から読む。

const DEPTH := preload("res://scripts/systems/depth.gd")
const SLOTS: Array[String] = ["武器", "防具", "飾り"]
const RARITY_ORDER: Array[String] = ["普通", "上質", "希少", "伝説"]

# 「場所の物＋役目」の装備名テーブル
const FIELD_ITEM_NAMES: Dictionary = {
	"parlor": {
		"武器": ["応接用の剣", "柱時計の針剣", "真鍮燭台の細剣"],
		"防具": ["詰め物の上着", "絨毯織りの外套", "緞帳の胸当て"],
		"飾り": ["客用の茶托", "受話器コードの耳飾り", "シャンデリアの留め具"],
	},
	"seabed": {
		"武器": ["物干しの剣", "沈没船の舵剣", "サンゴ枝の細剣"],
		"防具": ["生乾きの外套", "白旗シーツの羽織り", "乾いた帆の胸当て"],
		"飾り": ["洗濯ばさみの耳飾り", "乾いた水滴の首飾り", "潮の引いた留め具"],
	},
	"ceiling": {
		"武器": ["吊り下げの長剣", "天井扇の羽根剣"], "防具": ["逆さの食卓布", "屋根裏の上着"], "飾り": ["吊り輪の耳飾り", "電球の首飾り"],
	},
	"valley": {
		"武器": ["裁ち切りの剣", "背表紙の大剣"], "防具": ["厚表紙の胸当て", "帯紙の外套"], "飾り": ["読みかけのしおり", "句点の留め具"],
	},
	"receiver": {
		"武器": ["通話用の剣", "交換台の細剣"], "防具": ["保留中の外套", "電話帳の胸当て"], "飾り": ["文字盤の指輪", "らせんコードの首飾り"],
	},
	"ear": {
		"武器": ["耳打ちの剣", "綿棒の槍剣"], "防具": ["耳当ての頭巾布", "うぶ毛の外套"], "飾り": ["借りた耳飾り", "こだまの留め具"],
	},
	"sleep": {
		"武器": ["寝返りの剣", "目覚ましの針剣"], "防具": ["毛布の外套", "寝間着の胸当て"], "飾り": ["あくびの指輪", "羽毛の耳飾り"],
	},
	"mail": {
		"武器": ["封切りの剣", "配達用の細剣"], "防具": ["封筒の外套", "小包の胸当て"], "飾り": ["切手の留め具", "消印の指輪"],
	},
	"sewn": {
		"武器": ["待ち針の剣", "裁ちばさみの片刃"], "防具": ["波縫いの外套", "帆布の胸当て"], "飾り": ["指ぬきの指輪", "ボタンの首飾り"],
	},
	"desert": {
		"武器": ["改札の剣", "つり革の鞭剣"], "防具": ["座席張りの上着", "乗務の外套"], "飾り": ["切符の留め具", "定期券の首飾り"],
	},
	"default": {
		"武器": ["旅の真鍮剣", "名もなき廊下の剣"],
		"防具": ["仕立てかけの外套", "裏地のない上着"],
		"飾り": ["古い案内札の飾り", "小さな懐中留め具"],
	},
}


static func get_rarity_color(rarity: String) -> Color:
	match rarity:
		"普通":
			return Color("#e6dfd3")
		"上質":
			return Color("#6ad692")
		"希少":
			return Color("#6eb4ff")
		"伝説":
			return Color("#f5c25b")
		_:
			return Color("#e6dfd3")


static func get_rarity_sound(rarity: String) -> String:
	match rarity:
		"普通":
			return "drop_common"
		"上質":
			return "drop_uncommon"
		"希少":
			return "drop_rare"
		"伝説":
			return "drop_legendary"
		_:
			return "drop_common"


static func roll_gear_drop(
	enemy_level: int,
	field_id: String,
	player_state: RefCounted,
	game_data: Node,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	var drop_pct: float = float(game_data.get_loot_setting("drop_pct", 12.0))
	var r_drop: float = (rng.randf() if rng != null else randf()) * 100.0
	if r_drop >= drop_pct:
		return {}
	return create_gear_item(enemy_level, field_id, player_state, game_data, rng, "")


static func create_gear_item(
	enemy_level: int,
	field_id: String,
	player_state: RefCounted,
	game_data: Node,
	rng: RandomNumberGenerator = null,
	forced_rarity: String = "",
	forced_slot: String = ""
) -> Dictionary:
	var lv: int = clampi(enemy_level, 1, int(game_data.get_exp_setting("max_level", 20)))
	var pity_limit: int = int(game_data.get_loot_setting("pity_legendary_after", 120))

	var rarity: String = forced_rarity
	var was_pity: bool = false
	if rarity == "":
		if player_state != null and int(player_state.pity_counter) >= pity_limit:
			rarity = "伝説"
			was_pity = true
		else:
			rarity = _roll_rarity(game_data, rng)

	if player_state != null:
		player_state.total_gear_drops += 1
		if rarity == "伝説":
			player_state.pity_counter = 0
			player_state.total_legendary_drops += 1
		else:
			player_state.pity_counter += 1

	var slot: String = forced_slot
	if slot == "" or not SLOTS.has(slot):
		var s_idx: int = rng.randi_range(0, SLOTS.size() - 1) if rng != null else randi_range(0, SLOTS.size() - 1)
		slot = SLOTS[s_idx]

	var base_stat: String = "attack"
	var base_label: String = "攻撃力"
	var base_value: float = 0.0
	match slot:
		"武器":
			base_stat = "attack"
			base_label = "攻撃力"
			var per_lv: float = float(game_data.get_loot_setting("weapon_attack_per_level", 0.7))
			base_value = snappedf(float(lv) * per_lv, 0.1)
		"防具":
			base_stat = "max_hp"
			base_label = "最大HP"
			var per_lv: float = float(game_data.get_loot_setting("armor_hp_per_level", 4.0))
			base_value = snappedf(float(lv) * per_lv, 1.0)
		"飾り":
			base_stat = "crit_damage_pct"
			base_label = "会心の強さ"
			var per_lv: float = float(game_data.get_loot_setting("accessory_crit_damage_pct_per_level", 1.0))
			base_value = snappedf(float(lv) * per_lv, 0.5)

	var item_name: String = ""
	var legendary_id: String = ""
	var legendary_murmur: String = ""
	var legendary_effect_note: String = ""
	if rarity == "伝説":
		var leg_pool: Array = game_data.legendaries_by_slot.get(slot, [])
		if leg_pool.is_empty():
			leg_pool = game_data.legendaries
		if not leg_pool.is_empty():
			var li: int = rng.randi_range(0, leg_pool.size() - 1) if rng != null else randi_range(0, leg_pool.size() - 1)
			var leg: Dictionary = leg_pool[li]
			item_name = String(leg.get("name", "伝説の品"))
			legendary_id = String(leg.get("id", ""))
			legendary_murmur = String(leg.get("murmur", ""))
			legendary_effect_note = String(leg.get("effect", ""))
		else:
			item_name = _pick_field_item_name(field_id, slot, rng)
	else:
		item_name = _pick_field_item_name(field_id, slot, rng)

	var rolled_affixes: Array[Dictionary] = _roll_affixes(slot, rarity, game_data, rng)
	var uid: int = player_state.allocate_uid() if player_state != null else 0

	var out := {
		"uid": uid,
		"name": item_name,
		"slot": slot,
		"rarity": rarity,
		"level": lv,
		"field_id": field_id,
		"base_stat": base_stat,
		"base_label": base_label,
		"base_value": base_value,
		"affixes": rolled_affixes,
		"legendary_id": legendary_id,
		"legendary_murmur": legendary_murmur,
		"legendary_effect_note": legendary_effect_note,
		"was_pity": was_pity,
		"sockets": [],
		"storage_location": "ground",
	}
	if player_state != null and lv >= int(player_state.max_level):
		DEPTH.deepen_item(out, int(player_state.depth))
	return out


static func roll_material_drop(
	enemy_id: String,
	material_bonus_pct: float,
	game_data: Node,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	if not game_data.materials_by_enemy.has(enemy_id):
		return {}
	var mat: Dictionary = game_data.materials_by_enemy[enemy_id]
	var drop_pct: float = float(mat.get("drop_pct", 35.0))
	var r: float = (rng.randf() if rng != null else randf()) * 100.0
	if r >= drop_pct:
		return {}
	var count: int = int(mat.get("drop_count", 1))
	if material_bonus_pct > 0.0:
		var bonus_roll: float = (rng.randf() if rng != null else randf()) * 100.0
		if bonus_roll < material_bonus_pct:
			count += 1
	return {
		"id": String(mat.get("id", "")),
		"name": String(mat.get("name", "素材")),
		"count": count,
	}


static func _roll_rarity(game_data: Node, rng: RandomNumberGenerator) -> String:
	var rarity_map: Dictionary = game_data.get_loot_setting("rarity_pct", {
		"普通": 60.0,
		"上質": 30.0,
		"希少": 9.5,
		"伝説": 0.5,
	})
	var total: float = 0.0
	for k in RARITY_ORDER:
		total += float(rarity_map.get(k, 0.0))
	var roll: float = (rng.randf() if rng != null else randf()) * total
	var acc: float = 0.0
	for k in RARITY_ORDER:
		acc += float(rarity_map.get(k, 0.0))
		if roll < acc:
			return k
	return "普通"


static func _roll_affixes(slot: String, rarity: String, game_data: Node, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var count_cfg: Dictionary = game_data.get_loot_setting("affix_count", {
		"普通": [0, 0],
		"上質": [1, 1],
		"希少": [2, 3],
		"伝説": [3, 3],
	})
	var pair: Array = count_cfg.get(rarity, [0, 0])
	var c_min: int = int(pair[0]) if pair.size() >= 1 else 0
	var c_max: int = int(pair[1]) if pair.size() >= 2 else c_min
	var desired: int = rng.randi_range(c_min, c_max) if rng != null else randi_range(c_min, c_max)
	if desired <= 0:
		return []

	var pool_src: Array = game_data.affixes_by_slot.get(slot, [])
	var candidates: Array = pool_src.duplicate()
	var result: Array[Dictionary] = []
	var take: int = mini(desired, candidates.size())
	for _i in range(take):
		var pick: int = rng.randi_range(0, candidates.size() - 1) if rng != null else randi_range(0, candidates.size() - 1)
		var af: Dictionary = candidates[pick]
		candidates.remove_at(pick)
		var lo: float = float(af.get("min", 1.0))
		var hi: float = float(af.get("max", lo))
		var raw: float = rng.randf_range(lo, hi) if rng != null else randf_range(lo, hi)
		var val: float = snappedf(raw, 0.5) if String(af.get("stat", "")) != "heal_on_kill" else float(int(round(raw)))
		result.append({
			"id": String(af.get("id", "")),
			"name": String(af.get("name", "")),
			"stat": String(af.get("stat", "")),
			"value": val,
		})
	return result


static func _pick_field_item_name(field_id: String, slot: String, rng: RandomNumberGenerator) -> String:
	var f_tbl: Dictionary = FIELD_ITEM_NAMES.get(field_id, FIELD_ITEM_NAMES["default"])
	var names: Array = f_tbl.get(slot, FIELD_ITEM_NAMES["default"][slot])
	if names.is_empty():
		return "名もなき%s" % slot
	var idx: int = rng.randi_range(0, names.size() - 1) if rng != null else randi_range(0, names.size() - 1)
	return String(names[idx])
