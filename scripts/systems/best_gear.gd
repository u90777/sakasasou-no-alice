extends RefCounted
## 「おすすめ」の装備選び。攻撃の強さと、倒れにくさを1つの点にして比べる。
## かたよった装備(良い所と困る所がある物)は、自動では選ばない。

static func score(ps: RefCounted, eq: Dictionary) -> float:
	var s: Dictionary = ps.compute_stats(GameData, eq)
	var hit := float(s["attack"]) * (1.0 + float(s["crit_chance"]) * (float(s["crit_multiplier"]) - 1.0))
	var power := hit / float(s["attack_interval"]) * (0.6 + 0.4 * float(s["skill_damage_mult"]) / float(s["cooldown_mult"]))
	var tough := float(s["max_hp"]) / (1.0 - float(s["damage_reduce"]))
	return pow(maxf(power, 0.01), 0.65) * pow(tough, 0.35)


static func is_better(ps: RefCounted, item: Dictionary, now: float = -1.0) -> bool:
	if String(item.get("odd_id", "")) != "":
		return false
	var slot := String(item.get("slot", ""))
	var cur: Variant = ps.equipment.get(slot, null)
	if cur is Dictionary and String(cur.get("odd_id", "")) != "":
		return false      # 自分で選んだかたよった装備は、勝手に外さない
	var eq: Dictionary = ps.equipment.duplicate(false)
	eq[slot] = item
	return score(ps, eq) > (now if now >= 0.0 else score(ps, ps.equipment)) * 1.001


## 今より良くなる装備を、良くなる順に全部着ける。着けた物の名前を返す
static func wear_best(ps: RefCounted) -> Array:
	var out := []
	for round in range(2):            # そろいの効果で順番が変わることがあるので、2回見る
		for slot in ["武器", "防具", "飾り"]:
			var now := score(ps, ps.equipment)
			var best: Dictionary = {}
			var bs := now * 1.001
			for it in ps.inventory:
				if String(it.get("slot", "")) != slot or not is_better(ps, it, now):
					continue
				var eq: Dictionary = ps.equipment.duplicate(false)
				eq[slot] = it
				var v := score(ps, eq)
				if v > bs:
					bs = v
					best = it
			if not best.is_empty() and ps.equip_gear(int(best["uid"])):
				out.append(String(best["name"]))
	return out


static func has_better(ps: RefCounted) -> bool:
	var now := score(ps, ps.equipment)
	for it in ps.inventory:
		if is_better(ps, it, now):
			return true
	return false
