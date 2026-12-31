extends RefCounted
const BUTTONS := preload("res://scripts/systems/buttons.gd")
## 段階3の「分解・強化(+10)・仮縫い(6種)・上げ直し・ほどく・縫い込み」を担当する純粋システムクラス。
## すべての係数と必要数は GameData (upgrade.json / tailoring.json / material_sinks.json / affixes.json) から読む。

const RARITY_RANK := {
	"普通": 0,
	"上質": 1,
	"希少": 2,
	"伝説": 3,
}

# フィールドごとの印の性能（tailoring.json 準拠）
const FIELD_MARK_AFFIX := {
	"parlor": "max_hp_pct",
	"seabed": "heal_on_kill",
	"ceiling": "crit_damage_pct",
	"valley": "skill_damage_pct",
	"receiver": "cooldown_pct",
	"ear": "pickup_range_pct",
	"sleep": "damage_reduce_pct",
	"mail": "material_pct",
	"sewn": "crit_chance_pct",
	"desert": "move_speed_pct",
}


# ============================================================
# 1. 分解（ほこり化・まとめて分解・自動分解判定）
# ============================================================
static var dust_k: float = 1.0            # 番号札の強化「燃えかす」


static func get_disassemble_dust(item: Dictionary, game_data: Node) -> int:
	var tbl: Dictionary = game_data.upgrade_data.get("disassemble_dust", {
		"普通": 1, "上質": 3, "希少": 10, "伝説": 60,
	})
	var rar: String = String(item.get("rarity", "普通"))
	return int(tbl.get(rar, 1))


static func can_disassemble(item: Dictionary) -> bool:
	if item.is_empty():
		return false
	if String(item.get("storage_location", "bag")) == "equipped":
		return false
	if bool(item.get("is_favorite", false)):
		return false
	return true


static func should_auto_dismantle(item: Dictionary, player_state: RefCounted) -> bool:
	if player_state == null:
		return false
	var limit_rar: String = String(player_state.auto_dismantle_max_rarity)
	if limit_rar == "" or not RARITY_RANK.has(limit_rar):
		return false
	if bool(item.get("is_favorite", false)):
		return false
	var item_rar: String = String(item.get("rarity", "普通"))
	if item_rar == "伝説":
		return false
	return int(RARITY_RANK.get(item_rar, 0)) <= int(RARITY_RANK.get(limit_rar, -1))


static func disassemble_item(uid: int, player_state: RefCounted, game_data: Node) -> int:
	if player_state == null:
		return 0
	for i in range(player_state.inventory.size()):
		var item: Dictionary = player_state.inventory[i]
		if int(item.get("uid", -1)) == uid:
			if not can_disassemble(item):
				return 0
			var dust: int = get_disassemble_dust(item, game_data)
			player_state.inventory.remove_at(i)
			BUTTONS.strip(player_state, item)
			player_state.dust += dust
			player_state.inventory_changed.emit()
			player_state.state_changed.emit()
			return dust
	return 0


static func preview_bulk_disassemble(max_rarity: String, player_state: RefCounted, game_data: Node) -> Dictionary:
	var out_uids: Array[int] = []
	var total_dust: int = 0
	if player_state == null or not RARITY_RANK.has(max_rarity):
		return {"count": 0, "dust": 0, "uids": out_uids}
	var limit_rank: int = int(RARITY_RANK[max_rarity])
	for item in player_state.inventory:
		if not can_disassemble(item):
			continue
		var rar: String = String(item.get("rarity", "普通"))
		if rar == "伝説" and max_rarity != "伝説":
			continue
		if int(RARITY_RANK.get(rar, 0)) <= limit_rank:
			out_uids.append(int(item.get("uid", -1)))
			total_dust += get_disassemble_dust(item, game_data)
	return {"count": out_uids.size(), "dust": total_dust, "uids": out_uids}


static func execute_bulk_disassemble(max_rarity: String, player_state: RefCounted, game_data: Node) -> Dictionary:
	var prev := preview_bulk_disassemble(max_rarity, player_state, game_data)
	var uids: Array = prev["uids"]
	if uids.is_empty():
		return {"count": 0, "dust": 0}
	var uid_set := {}
	for u in uids:
		uid_set[int(u)] = true
	var kept: Array[Dictionary] = []
	var removed := 0
	var gained := 0
	for item in player_state.inventory:
		var u: int = int(item.get("uid", -1))
		if uid_set.has(u) and can_disassemble(item):
			removed += 1
			gained += get_disassemble_dust(item, game_data)
			BUTTONS.strip(player_state, item)
		else:
			kept.append(item)
	player_state.inventory = kept
	player_state.dust += gained
	player_state.inventory_changed.emit()
	player_state.state_changed.emit()
	return {"count": removed, "dust": gained}


# ============================================================
# 2. 強化（+10まで、失敗なし、1段階ごとに基本性能+8%）
# ============================================================
static func get_max_upgrade(game_data: Node) -> int:
	return int(game_data.upgrade_data.get("max", 10))


static func get_upgrade_bonus_pct_per_level(game_data: Node) -> float:
	return float(game_data.upgrade_data.get("bonus_per_level_pct", 8.0))


static func get_upgrade_dust_cost(current_upgrade: int, game_data: Node) -> int:
	var costs: Array = game_data.upgrade_data.get("dust_cost", [5, 8, 12, 18, 26, 36, 50, 70, 95, 130])
	if current_upgrade < 0 or current_upgrade >= costs.size():
		return -1
	return int(costs[current_upgrade])


static func get_effective_base_value(item: Dictionary, game_data: Node) -> float:
	var base_v: float = float(item.get("base_value", 0.0))
	var upg: int = int(item.get("upgrade_level", 0))
	var pct: float = get_upgrade_bonus_pct_per_level(game_data) / 100.0
	return base_v * (1.0 + pct * float(upg))


static func find_item_ref_by_uid(uid: int, player_state: RefCounted) -> Dictionary:
	if player_state == null:
		return {}
	for s in ["武器", "防具", "飾り"]:
		var eq: Variant = player_state.equipment.get(s, null)
		if eq is Dictionary and int(eq.get("uid", -1)) == uid:
			return eq
	for item in player_state.inventory:
		if int(item.get("uid", -1)) == uid:
			return item
	return {}


static func upgrade_item(uid: int, player_state: RefCounted, game_data: Node) -> Dictionary:
	var item: Dictionary = find_item_ref_by_uid(uid, player_state)
	if item.is_empty():
		return {"ok": false, "reason": "not_found"}
	var cur: int = int(item.get("upgrade_level", 0))
	var max_u: int = get_max_upgrade(game_data)
	if cur >= max_u:
		return {"ok": false, "reason": "max_level"}
	var cost: int = get_upgrade_dust_cost(cur, game_data)
	if cost < 0 or player_state.dust < cost:
		return {"ok": false, "reason": "insufficient_dust", "cost": cost}
	player_state.dust -= cost
	item["upgrade_level"] = cur + 1
	if String(item.get("storage_location", "bag")) == "equipped":
		player_state.equipment_changed.emit(String(item.get("slot", "武器")))
	player_state.inventory_changed.emit()
	player_state.state_changed.emit()
	return {"ok": true, "new_level": cur + 1, "cost": cost}


# ============================================================
# 3. 仕立て「仮縫い」（応接間の野・乾いた海底の6個）＆上げ直し
# ============================================================
static func get_stage3_tailoring_recipes(game_data: Node) -> Array[Dictionary]:
	return get_tailoring_recipes(game_data, 3)


## できているフィールドの仮縫いを、指定した段階まで返す(段階4以降はこちらを使う)
static func get_tailoring_recipes(game_data: Node, max_stage: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var active_fields: Array[String] = game_data.get_active_field_ids()
	var gear_list: Array = game_data.tailoring_data.get("gear", [])
	for g in gear_list:
		if not (g is Dictionary):
			continue
		var fid: String = String(g.get("field", ""))
		if not active_fields.has(fid):
			continue
		var steps: Array = g.get("steps", [])
		if steps.is_empty():
			continue
		var step0: Dictionary = steps[0]
		if int(step0.get("stage", 99)) <= max_stage:
			out.append(g)
	return out


static func get_basting_ingredients(recipe: Dictionary) -> Array:
	var steps: Array = recipe.get("steps", [])
	if steps.is_empty():
		return []
	return steps[0].get("ingredients", [])


static func get_retailor_ingredients(recipe: Dictionary, game_data: Node, step: int = 1) -> Array[Dictionary]:
	var ratio: float = float(game_data.tailoring_data.get("retailor_cost_ratio", 0.5))
	var steps: Array = recipe.get("steps", [])
	var base_ings: Array = steps[clampi(step - 1, 0, steps.size() - 1)].get("ingredients", []) if steps.size() > 0 else []
	var out: Array[Dictionary] = []
	for ing in base_ings:
		if ing is Dictionary:
			var need: int = maxi(1, int(ceil(float(ing.get("count", 1)) * ratio)))
			out.append({
				"id": String(ing.get("id", "")),
				"name": String(ing.get("name", "")),
				"count": need,
			})
	return out


static func has_ingredients(ingredients: Array, player_state: RefCounted) -> bool:
	for ing in ingredients:
		if ing is Dictionary:
			var mid: String = String(ing.get("id", ""))
			var need: int = int(ing.get("count", 1))
			if player_state.get_material_count(mid) < need:
				return false
	return true


static func craft_basting(recipe_id: String, player_state: RefCounted, game_data: Node, rng: RandomNumberGenerator = null) -> Dictionary:
	if not game_data.tailoring_by_id.has(recipe_id):
		return {"ok": false, "reason": "unknown_recipe"}
	if player_state.is_inventory_full():
		return {"ok": false, "reason": "inventory_full"}
	var recipe: Dictionary = game_data.tailoring_by_id[recipe_id]
	var ings: Array = get_basting_ingredients(recipe)
	if not has_ingredients(ings, player_state):
		return {"ok": false, "reason": "insufficient_materials"}

	for ing in ings:
		var mid: String = String(ing["id"])
		var cnt: int = int(ing["count"])
		player_state.consume_material(mid, cnt)

	var lv: int = clampi(player_state.level, 1, player_state.max_level)
	var slot: String = String(recipe.get("slot", "武器"))
	var base_info := _calc_slot_base(slot, lv, game_data)
	var mark_stat: String = String(recipe.get("mark_affix", "max_hp_pct"))
	var mark_affix := _roll_specific_affix_by_stat(mark_stat, game_data, rng)

	var item := {
		"uid": player_state.allocate_uid(),
		"name": String(recipe.get("name", "仮縫い装備")),
		"slot": slot,
		"rarity": "上質",
		"level": lv,
		"field_id": String(recipe.get("field", "parlor")),
		"base_stat": base_info["stat"],
		"base_label": base_info["label"],
		"base_value": base_info["value"],
		"affixes": [mark_affix] if not mark_affix.is_empty() else [],
		"legendary_id": "",
		"legendary_murmur": "",
		"legendary_effect_note": "",
		"was_pity": false,
		"upgrade_level": 0,
		"is_favorite": false,
		"tailor_id": recipe_id,
		"tailor_step": 1,
		"sockets": [],
		"storage_location": "bag",
	}
	player_state.add_gear(item)
	return {"ok": true, "item": item}


static func retailor_item(uid: int, player_state: RefCounted, game_data: Node) -> Dictionary:
	var item: Dictionary = find_item_ref_by_uid(uid, player_state)
	if item.is_empty():
		return {"ok": false, "reason": "not_found"}
	var tid: String = String(item.get("tailor_id", ""))
	if tid == "" or not game_data.tailoring_by_id.has(tid):
		return {"ok": false, "reason": "not_tailored"}
	var cur_lv: int = int(item.get("level", 1))
	var target_lv: int = clampi(player_state.level, 1, player_state.max_level)
	if target_lv <= cur_lv:
		return {"ok": false, "reason": "already_at_level"}

	var recipe: Dictionary = game_data.tailoring_by_id[tid]
	var ings := get_retailor_ingredients(recipe, game_data, int(item.get("tailor_step", 1)))
	if not has_ingredients(ings, player_state):
		return {"ok": false, "reason": "insufficient_materials"}

	for ing in ings:
		player_state.consume_material(String(ing["id"]), int(ing["count"]))

	var base_info := _calc_slot_base(String(item.get("slot", "武器")), target_lv, game_data)
	item["level"] = target_lv
	item["base_value"] = base_info["value"]
	if String(item.get("storage_location", "bag")) == "equipped":
		player_state.equipment_changed.emit(String(item.get("slot", "武器")))
	player_state.inventory_changed.emit()
	player_state.state_changed.emit()
	return {"ok": true, "new_level": target_lv, "item": item}


## 次の仕立て(本縫い、仕上げ)。まだ作れない段階や、最後まで終えた物なら空
static func next_step(item: Dictionary, game_data: Node, max_stage: int) -> Dictionary:
	var tid := String(item.get("tailor_id", ""))
	if tid == "" or not game_data.tailoring_by_id.has(tid):
		return {}
	var steps: Array = game_data.tailoring_by_id[tid].get("steps", [])
	var i := int(item.get("tailor_step", 1))
	return steps[i] if i < steps.size() and int(steps[i].get("stage", 99)) <= max_stage else {}


static func sew_next(uid: int, player_state: RefCounted, game_data: Node, max_stage: int, rng: RandomNumberGenerator = null) -> Dictionary:
	var item: Dictionary = find_item_ref_by_uid(uid, player_state)
	var step := next_step(item, game_data, max_stage)
	if step.is_empty():
		return {"ok": false, "reason": "no_step"}
	if not has_ingredients(step["ingredients"], player_state):
		return {"ok": false, "reason": "insufficient_materials"}
	for ing in step["ingredients"]:
		player_state.consume_material(String(ing["id"]), int(ing["count"]))
	var affs: Array = item["affixes"]
	var used := affs.map(func(a: Dictionary) -> String: return String(a.get("stat", "")))
	var mark := String(game_data.tailoring_by_id[String(item["tailor_id"])].get("mark_affix", ""))
	if int(item.get("tailor_step", 1)) + 1 == 3:
		# 仕上げ: 印の性能を、いちばん大きい値にする
		for a in game_data.affixes:
			if String(a["stat"]) != mark:
				continue
			var found := false
			for x in affs:
				if String(x.get("stat", "")) == mark:
					x["value"] = maxf(float(x["value"]), float(a.get("max", x["value"])))
					found = true
					break
			if not found:
				var top := _roll_specific_affix_by_stat(mark, game_data, rng)
				top["value"] = maxf(float(top["value"]), float(a.get("max", top["value"])))
				affs.append(top)
	var slot := String(item.get("slot", "武器"))
	var pool: Array = game_data.affixes.filter(func(a: Dictionary) -> bool: return not used.has(String(a["stat"])) and String(a["stat"]) != mark)
	var fit := pool.filter(func(a: Dictionary) -> bool: return String(a.get("slot", slot)).contains(slot))
	if fit.size() > 0:
		pool = fit
	if pool.size() > 0:
		var pick: Dictionary = pool[rng.randi() % pool.size() if rng != null else randi() % pool.size()]
		affs.append(_roll_specific_affix_by_stat(String(pick["stat"]), game_data, rng))
	item["tailor_step"] = int(item.get("tailor_step", 1)) + 1
	item["rarity"] = String(step.get("rarity", item["rarity"]))
	if String(item.get("storage_location", "bag")) == "equipped":
		player_state.equipment_changed.emit(slot)
	player_state.inventory_changed.emit()
	player_state.state_changed.emit()
	return {"ok": true, "item": item, "step": step}


# ============================================================
# 4. 余った素材の使い道：「ほどく」＆「縫い込み」
# ============================================================
static func get_unravel_rate(mat_data: Dictionary) -> Dictionary:
	# 主な敵・ほかの敵・輪郭: 5個で1ほこり / 珍しい敵: 1個で5ほこり / 主・特別な敵: 1個で10ほこり
	var cls: String = String(mat_data.get("class", "main"))
	match cls:
		"rare":
			return {"need": 1, "dust": 5}
		"boss", "special":
			return {"need": 1, "dust": 10}
		_:
			return {"need": 5, "dust": 1}


static func preview_unravel_material(material_id: String, sets_to_use: int, player_state: RefCounted, game_data: Node, ignore_favorite: bool = false) -> Dictionary:
	if not game_data.materials_by_id.has(material_id):
		return {"ok": false, "consumed": 0, "dust": 0}
	if not ignore_favorite and player_state.is_material_favorite(material_id):
		return {"ok": false, "reason": "favorite", "consumed": 0, "dust": 0}
	var mdata: Dictionary = game_data.materials_by_id[material_id]
	var rate := get_unravel_rate(mdata)
	var need: int = int(rate["need"])
	var dust_per: int = int(rate["dust"])
	var owned: int = player_state.get_material_count(material_id)
	var max_sets: int = owned / need
	var actual_sets: int = mini(maxi(0, sets_to_use), max_sets)
	if actual_sets <= 0:
		return {"ok": false, "reason": "insufficient", "consumed": 0, "dust": 0, "need_per_set": need}
	return {
		"ok": true,
		"material_id": material_id,
		"material_name": String(mdata.get("name", material_id)),
		"consumed": actual_sets * need,
		"dust": actual_sets * dust_per,
		"remaining": owned - actual_sets * need,
	}


static func execute_unravel_material(material_id: String, sets_to_use: int, player_state: RefCounted, game_data: Node, ignore_favorite: bool = false) -> Dictionary:
	var prev := preview_unravel_material(material_id, sets_to_use, player_state, game_data, ignore_favorite)
	if not bool(prev.get("ok", false)):
		return prev
	player_state.consume_material(material_id, int(prev["consumed"]))
	player_state.dust += int(prev["dust"])
	player_state.state_changed.emit()
	return prev


static func preview_bulk_unravel(player_state: RefCounted, game_data: Node) -> Dictionary:
	var total_consumed := 0
	var total_dust := 0
	var plan: Array[Dictionary] = []
	for mid in player_state.materials.keys():
		var m_str := String(mid)
		if player_state.is_material_favorite(m_str):
			continue
		var owned: int = player_state.get_material_count(m_str)
		if owned <= 0 or not game_data.materials_by_id.has(m_str):
			continue
		var rate := get_unravel_rate(game_data.materials_by_id[m_str])
		var sets: int = owned / int(rate["need"])
		if sets > 0:
			var p := preview_unravel_material(m_str, sets, player_state, game_data, false)
			if bool(p.get("ok", false)):
				plan.append(p)
				total_consumed += int(p["consumed"])
				total_dust += int(p["dust"])
	return {"ok": plan.size() > 0, "total_consumed": total_consumed, "total_dust": total_dust, "plan": plan}


static func execute_bulk_unravel(player_state: RefCounted, game_data: Node) -> Dictionary:
	var prev := preview_bulk_unravel(player_state, game_data)
	if not bool(prev.get("ok", false)):
		return prev
	for step in prev["plan"]:
		player_state.consume_material(String(step["material_id"]), int(step["consumed"]))
	player_state.dust += int(prev["total_dust"])
	player_state.state_changed.emit()
	return prev


static func get_field_available_sew_points(field_id: String, player_state: RefCounted, game_data: Node) -> int:
	var pts := 0
	for mid in player_state.materials.keys():
		var m_str := String(mid)
		if player_state.is_material_favorite(m_str):
			continue
		var cnt: int = player_state.get_material_count(m_str)
		if cnt <= 0 or not game_data.materials_by_id.has(m_str):
			continue
		var mdata: Dictionary = game_data.materials_by_id[m_str]
		if String(mdata.get("field", "")) != field_id:
			continue
		pts += cnt * int(mdata.get("points", 1))
	return pts


static func plan_sew_in_consumption(field_id: String, player_state: RefCounted, game_data: Node, needed_points: int = 20) -> Dictionary:
	var rem := needed_points
	var spend: Array[Dictionary] = []
	var mats: Array[Dictionary] = []
	for mid in player_state.materials.keys():
		var m_str := String(mid)
		if player_state.is_material_favorite(m_str):
			continue
		var cnt: int = player_state.get_material_count(m_str)
		if cnt <= 0 or not game_data.materials_by_id.has(m_str):
			continue
		var mdata: Dictionary = game_data.materials_by_id[m_str]
		if String(mdata.get("field", "")) != field_id:
			continue
		mats.append({"id": m_str, "name": String(mdata.get("name", m_str)), "count": cnt, "points": int(mdata.get("points", 1))})
	# 点数の低い主な敵素材から優先消費する
	mats.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["points"]) < int(b["points"])
	)
	for m in mats:
		if rem <= 0:
			break
		var pt: int = maxi(1, int(m["points"]))
		var take: int = mini(int(m["count"]), int(ceil(float(rem) / float(pt))))
		if take > 0:
			spend.append({"id": m["id"], "name": m["name"], "count": take, "points": take * pt})
			rem -= take * pt
	return {
		"ok": rem <= 0,
		"spend": spend,
		"mark_affix": String(FIELD_MARK_AFFIX.get(field_id, "max_hp_pct")),
	}


static func execute_sew_in(
	uid: int,
	affix_index: int,
	field_id: String,
	player_state: RefCounted,
	game_data: Node,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	var item: Dictionary = find_item_ref_by_uid(uid, player_state)
	if item.is_empty():
		return {"ok": false, "reason": "not_found"}
	var affs: Array = item.get("affixes", [])
	if affs.is_empty() or affix_index < 0 or affix_index >= affs.size():
		return {"ok": false, "reason": "no_affix"}
	var plan := plan_sew_in_consumption(field_id, player_state, game_data, 20)
	if not bool(plan["ok"]):
		return {"ok": false, "reason": "insufficient_points"}

	for sp in plan["spend"]:
		player_state.consume_material(String(sp["id"]), int(sp["count"]))

	var old_affix: Dictionary = (affs[affix_index] as Dictionary).duplicate(true)
	var new_affix := _roll_specific_affix_by_stat(String(plan["mark_affix"]), game_data, rng)
	item["last_sew_in_backup"] = {
		"index": affix_index,
		"old_affix": old_affix,
		"new_affix": new_affix.duplicate(true),
	}
	affs[affix_index] = new_affix
	item["affixes"] = affs

	if String(item.get("storage_location", "bag")) == "equipped":
		player_state.equipment_changed.emit(String(item.get("slot", "武器")))
	player_state.inventory_changed.emit()
	player_state.state_changed.emit()

	var is_lower: bool = (String(old_affix.get("stat", "")) == String(new_affix.get("stat", "")) and float(new_affix.get("value", 0.0)) < float(old_affix.get("value", 0.0)))
	return {
		"ok": true,
		"old_affix": old_affix,
		"new_affix": new_affix,
		"can_revert": true,
		"is_lower": is_lower,
	}


static func revert_last_sew_in(uid: int, player_state: RefCounted) -> bool:
	var item: Dictionary = find_item_ref_by_uid(uid, player_state)
	if item.is_empty():
		return false
	var backup: Variant = item.get("last_sew_in_backup", {})
	if not (backup is Dictionary) or backup.is_empty():
		return false
	var idx: int = int(backup.get("index", -1))
	var old_af: Variant = backup.get("old_affix", null)
	var affs: Array = item.get("affixes", [])
	if idx < 0 or idx >= affs.size() or not (old_af is Dictionary):
		return false
	affs[idx] = old_af.duplicate(true)
	item["affixes"] = affs
	item.erase("last_sew_in_backup")
	if String(item.get("storage_location", "bag")) == "equipped":
		player_state.equipment_changed.emit(String(item.get("slot", "武器")))
	player_state.inventory_changed.emit()
	player_state.state_changed.emit()
	return true


static func _calc_slot_base(slot: String, lv: int, game_data: Node) -> Dictionary:
	match slot:
		"武器":
			var per_lv: float = float(game_data.get_loot_setting("weapon_attack_per_level", 0.7))
			return {"stat": "attack", "label": "攻撃力", "value": snappedf(float(lv) * per_lv, 0.1)}
		"防具":
			var per_lv: float = float(game_data.get_loot_setting("armor_hp_per_level", 4.0))
			return {"stat": "max_hp", "label": "最大HP", "value": snappedf(float(lv) * per_lv, 1.0)}
		_:
			var per_lv: float = float(game_data.get_loot_setting("accessory_crit_damage_pct_per_level", 1.0))
			return {"stat": "crit_damage_pct", "label": "会心の強さ", "value": snappedf(float(lv) * per_lv, 0.5)}


static func _roll_specific_affix_by_stat(stat_key: String, game_data: Node, rng: RandomNumberGenerator) -> Dictionary:
	for af in game_data.affixes:
		if af is Dictionary and String(af.get("stat", "")) == stat_key:
			var lo: float = float(af.get("min", 1.0))
			var hi: float = float(af.get("max", lo))
			var raw: float = rng.randf_range(lo, hi) if rng != null else randf_range(lo, hi)
			var val: float = snappedf(raw, 0.5) if stat_key != "heal_on_kill" else float(int(round(raw)))
			return {
				"id": String(af.get("id", "")),
				"name": String(af.get("name", "")),
				"stat": stat_key,
				"value": val,
			}
	return {}


# ============================================================
# 5. 特別な敵の素材の使い道(段階6)
# ============================================================
## 金の着信履歴3個: 伝説装備の追加性能1つを、12種類から選んで付け直す
static func reroll_legendary_affix(uid: int, affix_index: int, stat: String, player_state: RefCounted, game_data: Node, need: int = 3) -> Dictionary:
	var item: Dictionary = find_item_ref_by_uid(uid, player_state)
	if item.is_empty() or String(item.get("rarity", "")) != "伝説":
		return {"ok": false, "reason": "not_legendary"}
	var affs: Array = item.get("affixes", [])
	if affix_index < 0 or affix_index >= affs.size():
		return {"ok": false, "reason": "no_affix"}
	var new_affix := _roll_specific_affix_by_stat(stat, game_data, null)
	if new_affix.is_empty() or not player_state.consume_material("mat_special_01", need):
		return {"ok": false, "reason": "insufficient_materials"}
	affs[affix_index] = new_affix
	item["affixes"] = affs
	_notify_gear(item, player_state)
	return {"ok": true, "new_affix": new_affix}


## 割れなかった殻2個: 伝説装備を、今の自分のレベルまで上げる
static func raise_legendary_level(uid: int, player_state: RefCounted, game_data: Node, need: int = 2) -> Dictionary:
	var item: Dictionary = find_item_ref_by_uid(uid, player_state)
	if item.is_empty() or String(item.get("rarity", "")) != "伝説":
		return {"ok": false, "reason": "not_legendary"}
	if int(item.get("level", 1)) >= int(player_state.level) and int(item.get("depth", 0)) >= int(player_state.depth):
		return {"ok": false, "reason": "already_at_level"}
	if not player_state.consume_material("mat_special_02", need):
		return {"ok": false, "reason": "insufficient_materials"}
	item["level"] = int(player_state.level)
	item["base_value"] = _calc_slot_base(String(item.get("slot", "武器")), int(player_state.level), game_data)["value"]
	item["depth"] = maxi(int(item.get("depth", 0)), int(player_state.depth))
	if int(item["depth"]) > 0:
		preload("res://scripts/systems/depth.gd").deepen_item(item, int(item["depth"]))
	_notify_gear(item, player_state)
	return {"ok": true, "new_level": item["level"]}


static func _notify_gear(item: Dictionary, player_state: RefCounted) -> void:
	if String(item.get("storage_location", "bag")) == "equipped":
		player_state.equipment_changed.emit(String(item.get("slot", "武器")))
	player_state.inventory_changed.emit()
	player_state.state_changed.emit()
