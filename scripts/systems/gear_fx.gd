extends RefCounted
## そろえた装備の効果。仕立て(段階7)、名前付きのそろい(段階8)、かたよった装備(段階8)。
## 2つの効果は性能に足し、3つの効果は、戦いの出来事(当てた、受けた、回復した)で働く。

const TWO := {
	"parlor": {"max_hp_pct": 10}, "seabed": {"heal_on_kill": 2}, "ceiling": {"crit_damage_pct": 20}, "valley": {"skill_damage_pct": 10},
	"receiver": {"cooldown_pct": 6}, "ear": {"pickup_range_pct": 40}, "sleep": {"damage_reduce_pct": 6}, "mail": {"material_pct": 15},
	"sewn": {"crit_chance_pct": 5}, "desert": {"move_speed_pct": 6}, "inside_out": {"attack_pct": 8}, "iron": {"attack_speed_pct": 7},
	"set_01": {"max_hp_pct": 15}, "set_02": {"move_speed_pct": 10}, "set_03": {"material_pct": 30}, "set_04": {"cooldown_pct": 8},
}
const ODD := {
	"odd_01": {"attack_pct": 100}, "odd_02": {"move_speed_pct": -30}, "odd_03": {"attack_speed_pct": 60}, "odd_04": {"crit_damage_pct": 150, "cooldown_pct": -50},
	"odd_05": {"max_hp_pct": -40}, "odd_06": {"attack_pct": -20},
}

var pl: Node2D
var n: Dictionary = {}          # そろい -> 着けている数
var odd: Dictionary = {}        # かたよった装備の id -> true
var _still: float = 0.0
var _unhurt: float = 0.0
var _hurt_left: float = 0.0
var _dash_left: float = 0.0
var _last_skill: String = ""
var _skills: Dictionary = {}
var _free_next: bool = false
var _pick_t: float = 0.0
var _picks: int = 0
var _mat_n: int = 0
var _hits: Dictionary = {}
var _regen: float = 0.0
var _crowd_t: float = 0.0
var _crowd: bool = false
var _revive_cd: float = 0.0
var _chair_cd: float = 0.0


static func counts(eq: Dictionary) -> Dictionary:
	var out := {}
	for it in eq.values():
		if not (it is Dictionary) or it.is_empty():
			continue
		var k := String(it.get("set_id", ""))
		if k == "" and int(it.get("tailor_step", 0)) >= 2:
			k = String(it.get("field_id", ""))
		if k != "":
			out[k] = int(out.get(k, 0)) + 1
	return out


static func mods(eq: Dictionary) -> Dictionary:
	var out := {}
	var c := counts(eq)
	for k in c.keys():
		if int(c[k]) >= 2 and TWO.has(k):
			_add(out, TWO[k])
	for it in eq.values():
		if it is Dictionary and ODD.has(String(it.get("odd_id", ""))):
			_add(out, ODD[String(it["odd_id"])])
	return out


static func _add(out: Dictionary, src: Dictionary) -> void:
	for s in src.keys():
		out[s] = float(out.get(s, 0.0)) + float(src[s])


func refresh(p: Node2D, eq: Dictionary) -> void:
	pl = p
	n = counts(eq)
	odd.clear()
	for it in eq.values():
		if it is Dictionary and String(it.get("odd_id", "")) != "":
			odd[String(it["odd_id"])] = true


func full(k: String) -> bool:
	return int(n.get(k, 0)) >= 3


func tick(delta: float) -> void:
	_revive_cd = maxf(0.0, _revive_cd - delta)
	_chair_cd = maxf(0.0, _chair_cd - delta)
	if n.is_empty():
		return
	_still = _still + delta if pl.velocity.length() < 8.0 else 0.0
	_unhurt += delta
	_hurt_left = maxf(0.0, _hurt_left - delta)
	_dash_left = maxf(0.0, _dash_left - delta)
	_pick_t = maxf(0.0, _pick_t - delta)
	if _pick_t <= 0.0:
		_picks = 0
	if full("sleep") and _unhurt >= 5.0 and pl.current_hp < pl.max_hp and not pl.is_dead:
		_regen += float(pl.max_hp) * 0.01 * delta
		if _regen >= 1.0:
			pl.current_hp = mini(pl.max_hp, pl.current_hp + int(_regen))
			_regen -= float(int(_regen))
			pl.hp_changed.emit(pl.current_hp, pl.max_hp)
	if full("desert"):
		_crowd_t -= delta
		if _crowd_t <= 0.0:
			_crowd_t = 0.3
			_crowd = pl._get_active_enemies().filter(func(e: Node2D) -> bool: return e.global_position.distance_to(pl.global_position) < 260.0).size() >= 5


## 攻撃全体の倍率
func power() -> float:
	var k := 1.0
	if full("ear"):
		k += 0.01 * float(mini(20, _picks))
	if full("desert") and _crowd:
		k += 0.2
	if full("inside_out") and _hurt_left > 0.0:
		k += 0.25
	if full("set_02") and _dash_left > 0.0:
		k += 0.3
	return k


## 技を使う時。この技の倍率を返す
func use_skill(id: String) -> float:
	var k := 1.0
	if full("valley") and _last_skill != "" and _last_skill != id:
		k *= 1.2
	if full("set_04") and _unhurt >= 5.0 and id != "skill_04":
		k *= 1.8
		_unhurt = 0.0
	_last_skill = id
	if id == "skill_03":
		_dash_left = 3.0
	return k


## 待ち時間の倍率。4つ全部使った次の1回は 0
func cooldown(id: String) -> float:
	if not full("receiver"):
		return 1.0
	if _free_next:
		_free_next = false
		_skills.clear()
		return 0.0
	_skills[id] = true
	_free_next = _skills.size() >= 4
	return 1.0


func no_crit() -> bool:
	return odd.has("odd_03")


func sure_crit(e: Node) -> bool:
	if not full("sewn"):
		return false
	var id := e.get_instance_id()
	if not _hits.has(id) and _hits.size() > 60:
		_hits.clear()
	_hits[id] = int(_hits.get(id, 0)) + 1
	if int(_hits[id]) >= 6:
		_hits[id] = 0
		return true
	return false


func on_crit(e: Node2D) -> void:
	if full("ceiling") and _chair_cd <= 0.0 and pl.combat_provider != null and pl.combat_provider.get("hazards") != null:
		_chair_cd = 0.4
		var h: Node2D = pl.combat_provider.hazards
		h.add_drop(h.to_local(e.global_position), 60.0, 0.3, 0, int(pl.attack_power * 0.8), "falling_chair")


## 受けるダメージの倍率
func on_hurt() -> float:
	var k := 0.5 if full("parlor") and _still >= 1.0 else 1.0
	if odd.has("odd_02"):
		k *= 0.5
	_still = 0.0
	_unhurt = 0.0
	_hurt_left = 3.0
	return k


func on_heal() -> void:
	if not full("seabed") and not full("set_01"):
		return
	for e in pl._get_active_enemies():
		if e.global_position.distance_to(pl.global_position) > 230.0:
			continue
		if full("seabed") and "slow_timer" in e:
			e.slow_timer = maxf(e.slow_timer, 1.0)
		if full("set_01"):
			e.take_damage(int(pl.attack_power * 1.5), Vector2.ZERO, false, false)


## 素材を拾った時。もう1個届くなら 1 を返す
func on_pick(material: bool) -> int:
	_picks = mini(20, _picks + 1)
	_pick_t = 10.0
	if material and full("mail"):
		_mat_n += 1
		if _mat_n % 10 == 0:
			return 1
	return 0


func dash_trail(a: Vector2, b: Vector2) -> void:
	if full("iron") and pl.combat_provider != null and pl.combat_provider.get("hazards") != null:
		var h: Node2D = pl.combat_provider.hazards
		h.add_slide(h.to_local(a), h.to_local(b), 3.0, true)


## 昨日の上着: 倒れても1回だけ起き上がる(3分に1回)
func revive() -> bool:
	if odd.has("odd_06") and _revive_cd <= 0.0:
		_revive_cd = 180.0
		return true
	return false
