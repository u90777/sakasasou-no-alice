extends RefCounted
## 深さ(段階8)。レベル20から、敵と戦利品の強さを、上限なく上げられる。いつでも下げられる。
## 数値は data/balance.json の depth と、data/config/stage8.json の depth。

const C := preload("res://scripts/systems/content.gd")
const ACT := preload("res://scripts/systems/action.gd")
const MAX_INT := 4.0e18


static func cfg(k: String, def: float) -> float:
	return float(GameData.balance.get("depth", {}).get(k, def))


static func own(k: String, def: float) -> float:
	return float(C.dict("config/stage8.json").get("depth", {}).get(k, def))


static func hp_k(d: int) -> float:
	return pow(1.0 + cfg("enemy_hp_pct", 18.0) / 100.0, float(d))


static func attack_k(d: int) -> float:
	return pow(1.0 + cfg("enemy_attack_pct", 8.0) / 100.0, float(d))


static func gear_k(d: int) -> float:
	return pow(1.0 + cfg("gear_pct", 10.0) / 100.0, float(d))


## レベル20の強さで書いてある相手を、今のレベルに合わせる倍率。敵の伸び方(enemy_growth)と同じ
static func grown(lv: int, stat: String) -> float:
	var k := float(GameData.get_enemy_growth_setting(stat, 10.0)) / 100.0
	return (1.0 + k * float(maxi(lv, 20) - 1)) / (1.0 + k * 19.0)


static func grown_hp(lv: int) -> float:
	return grown(lv, "hp_pct_per_level")


static func grown_attack(lv: int) -> float:
	return grown(lv, "attack_pct_per_level")


static func unlocked(ps: RefCounted) -> bool:
	return C.stage() >= 8 and int(ps.level) >= int(ps.GROWN)


## 今の段で、次の段へ進むまでに倒す数
static func need() -> int:
	return int(own("kills_to_next", 30))


## 選べるいちばん深い段。着いたことのある段で、決まった数を倒すと、1つ先が開く
static func deepest(ws: RefCounted) -> int:
	return int(ws.d["depth_open"])


static func current(ws: RefCounted, ps: RefCounted) -> int:
	return clampi(int(ws.d["depth"]), 0, deepest(ws)) if unlocked(ps) else 0


## 倒した時。先の段が開いたら true
static func on_kill(ws: RefCounted, ps: RefCounted) -> bool:
	if not unlocked(ps) or current(ws, ps) < deepest(ws):
		return false
	ws.d["depth_kills"] = int(ws.d["depth_kills"]) + 1
	if int(ws.d["depth_kills"]) < need():
		return false
	ws.d["depth_kills"] = 0
	ws.d["depth_open"] = deepest(ws) + 1
	return true


static func big_int(v: float) -> int:
	return int(round(minf(v, MAX_INT)))


## 深い所はもともと体力が多いので、増やした分を少しずつ戻す(深さ20で、増やす前と同じ)
static func ease_hp(d: int) -> float:
	return lerpf(1.0, ACT.num("enemy/hp_deep_k", 1.45) / maxf(0.1, ACT.num("enemy/hp_k", 1.45)), clampf(float(d) / 20.0, 0.0, 1.0))


static func deepen_enemy(e: Node2D, d: int) -> void:
	if d <= 0:
		return
	e.max_hp = maxi(1, big_int(float(e.max_hp) * hp_k(d) * ease_hp(d)))
	e.current_hp = e.max_hp
	e.attack_power = big_int(float(e.attack_power) * attack_k(d)) if e.attack_power > 0 else 0


static func deepen_item(it: Dictionary, d: int) -> void:
	if d > 0:
		it["depth"] = d
		it["base_value"] = snappedf(float(it["base_value"]) * gear_k(d), 0.1)
