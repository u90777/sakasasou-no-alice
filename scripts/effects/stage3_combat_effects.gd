extends Node2D
## 段階3の戦闘空間エフェクト（伝説「火曜日」の追尾皿・技の枝「こぼす」の回復水たまり）をプール管理するノード。

const MAX_PLATES := 20
const MAX_PUDDLES := 6

var _plates: Array[Dictionary] = []
var _puddles: Array[Dictionary] = []
var combat_provider: Node = null
var player_ref: Node2D = null


func _ready() -> void:
	z_index = 6
	for _i in range(MAX_PLATES):
		_plates.append({
			"active": false,
			"pos": Vector2.ZERO,
			"vel": Vector2.ZERO,
			"life": 0.0,
			"max_life": 3.0,
			"damage": 10,
			"hit_cooldown": 0.0,
			"rot": 0.0,
		})
	for _i in range(MAX_PUDDLES):
		_puddles.append({
			"active": false,
			"pos": Vector2.ZERO,
			"life": 0.0,
			"max_life": 5.0,
			"radius": 78.0,
			"tick_timer": 0.0,
			"heal_per_tick": 6,
		})


func setup(p_player: Node2D, p_combat: Node) -> void:
	player_ref = p_player
	combat_provider = p_combat


func clear_all() -> void:
	for pl in _plates:
		pl["active"] = false
	for pd in _puddles:
		pd["active"] = false
	queue_redraw()


func shift_origin(offset: Vector2) -> void:
	for pl in _plates:
		if bool(pl["active"]):
			pl["pos"] = Vector2(pl["pos"]) + offset
	for pd in _puddles:
		if bool(pd["active"]):
			pd["pos"] = Vector2(pd["pos"]) + offset


func spawn_homing_plates(origin: Vector2, damage: int, count: int = 4) -> void:
	for i in range(count):
		var slot := _acquire_plate()
		if slot.is_empty():
			break
		var ang: float = float(i) * (TAU / float(max(count, 1)))
		slot["active"] = true
		slot["pos"] = origin + Vector2.from_angle(ang) * 28.0
		slot["vel"] = Vector2.from_angle(ang) * 260.0
		slot["life"] = 0.0
		slot["max_life"] = 3.0
		slot["damage"] = maxi(1, damage)
		slot["hit_cooldown"] = 0.0
		slot["rot"] = ang


func spawn_milk_puddle(pos: Vector2, duration: float, heal_per_tick: int) -> void:
	var slot := _acquire_puddle()
	if slot.is_empty():
		slot = _puddles[0]
	slot["active"] = true
	slot["pos"] = pos
	slot["life"] = 0.0
	slot["max_life"] = maxf(1.0, duration)
	slot["radius"] = 84.0
	slot["tick_timer"] = 0.45
	slot["heal_per_tick"] = maxi(1, heal_per_tick)


func get_active_plate_count() -> int:
	var c := 0
	for pl in _plates:
		if bool(pl["active"]):
			c += 1
	return c


func get_active_puddle_count() -> int:
	var c := 0
	for pd in _puddles:
		if bool(pd["active"]):
			c += 1
	return c


func _acquire_plate() -> Dictionary:
	for pl in _plates:
		if not bool(pl["active"]):
			return pl
	return {}


func _acquire_puddle() -> Dictionary:
	for pd in _puddles:
		if not bool(pd["active"]):
			return pd
	return {}


func _physics_process(delta: float) -> void:
	var enemies: Array = combat_provider.get_active_enemies() if (combat_provider != null and combat_provider.has_method("get_active_enemies")) else []
	var any_drawn := false

	# 1. 伝説「火曜日」の追尾皿（3秒間近くの敵を追いかけて命中）
	for pl in _plates:
		if not bool(pl["active"]):
			continue
		var life: float = float(pl["life"]) + delta
		if life >= float(pl["max_life"]):
			pl["active"] = false
			continue
		pl["life"] = life
		pl["rot"] = float(pl["rot"]) + delta * 12.0
		var hc: float = maxf(0.0, float(pl["hit_cooldown"]) - delta)
		pl["hit_cooldown"] = hc

		var pos: Vector2 = Vector2(pl["pos"])
		var vel: Vector2 = Vector2(pl["vel"])
		var target: Node2D = _find_nearest_enemy(pos, enemies, 420.0)
		if target != null:
			var desired := (target.global_position - pos).normalized() * 320.0
			vel = vel.lerp(desired, clampf(delta * 7.0, 0.0, 1.0))
		pos += vel * delta
		pl["pos"] = pos
		pl["vel"] = vel

		if hc <= 0.0 and target != null and pos.distance_to(target.global_position) <= 34.0:
			var kb := vel.normalized() * 90.0
			target.take_damage(int(pl["damage"]), kb, false, false)
			pl["hit_cooldown"] = 0.45
			if combat_provider != null and combat_provider.has_method("on_hit_impact"):
				combat_provider.on_hit_impact(target.global_position, false)
		any_drawn = true

	# 2. 技の枝「こぼす」の回復する水たまり
	for pd in _puddles:
		if not bool(pd["active"]):
			continue
		var life: float = float(pd["life"]) + delta
		if life >= float(pd["max_life"]):
			pd["active"] = false
			continue
		pd["life"] = life
		var tt: float = float(pd["tick_timer"]) - delta
		if tt <= 0.0:
			tt = 1.0
			if player_ref != null and is_instance_valid(player_ref) and not bool(player_ref.get("is_dead")):
				if player_ref.global_position.distance_to(Vector2(pd["pos"])) <= float(pd["radius"]):
					if player_ref.has_method("apply_external_heal"):
						player_ref.apply_external_heal(int(pd["heal_per_tick"]))
		pd["tick_timer"] = tt
		any_drawn = true

	if any_drawn or visible:
		queue_redraw()


func _find_nearest_enemy(pos: Vector2, enemies: Array, max_dist: float) -> Node2D:
	var best: Node2D = null
	var best_d2: float = max_dist * max_dist
	for e in enemies:
		if e == null or not is_instance_valid(e):
			continue
		var d2: float = pos.distance_squared_to(e.global_position)
		if d2 <= best_d2:
			best_d2 = d2
			best = e
	return best


func _draw() -> void:
	for pd in _puddles:
		if not bool(pd["active"]):
			continue
		var t: float = clampf(float(pd["life"]) / maxf(float(pd["max_life"]), 0.01), 0.0, 1.0)
		var alpha: float = minf(1.0, (1.0 - t) * 3.0) * 0.55
		var pos: Vector2 = Vector2(pd["pos"])
		var r: float = float(pd["radius"])
		draw_set_transform(pos, 0.0, Vector2(1.0, 0.55))
		draw_circle(Vector2.ZERO, r, Color(0.96, 0.98, 1.0, alpha))
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 28, Color("#c8f0e4", alpha * 1.4), 3.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	for pl in _plates:
		if not bool(pl["active"]):
			continue
		var pos: Vector2 = Vector2(pl["pos"])
		draw_circle(pos, 11.0, Color("#fffaf0", 0.95))
		draw_arc(pos, 11.0, 0.0, TAU, 16, Color("#231c28", 0.85), 2.0)
		draw_arc(pos, 6.5, 0.0, TAU, 12, Color("#d4a94f", 0.85), 1.6)
