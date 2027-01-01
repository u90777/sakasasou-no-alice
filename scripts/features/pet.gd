extends Node2D
## 連れ歩くペット。素材を拾って持ってきて、戦いも少し手伝う。倒れない。

const C := preload("res://scripts/systems/content.gd")
const COL := preload("res://scripts/systems/collection.gd")

var hub: Node2D
var main: Node
var id: String = ""
var hits_done: int = 0
var _t: float = 0.0
var _atk: float = 1.0
var _face: float = 1.0
var _hop: float = 0.0
var _moving: bool = false


func setup(p_hub: Node2D) -> void:
	hub = p_hub
	main = hub.main
	set_pet(String(hub.ws.d["pet"]))


func set_pet(p: String) -> void:
	id = p
	visible = id != ""
	if visible:
		position = main.get_player_world_pos() + Vector2(-50, 30)


func love() -> int:
	return int(hub.ws.d["pets"].get(id, {}).get("love", 0))


func strength() -> float:
	return clampf(float(love()) / COL.num("pet/max_affection", 10), 0.0, 1.0)


func tick(delta: float) -> void:
	if id == "":
		return
	_t += delta
	var wp: Vector2 = main.get_player_world_pos()
	var home := wp + Vector2(-46.0 * signf(main.player.facing.x if absf(main.player.facing.x) > 0.1 else 1.0), 26)
	var d := home - position
	_moving = d.length() > 14.0
	if d.length() > 700.0:
		position = home
	elif _moving:
		position += d * minf(1.0, delta * 3.4)
		if absf(d.x) > 6.0:
			_face = signf(d.x)
	if not main.player.is_dead:
		_fetch(delta)
		_help(delta)
	queue_redraw()


## 落ちた素材を、主人公の所まで運ぶ
func _fetch(delta: float) -> void:
	var a: Array = COL.cfg("pet/pull_px", [150, 330])
	var r := lerpf(float(a[0]), float(a[1]), strength()) * float(main.player.pickup_range_mult)
	for ld in main._loot_pool:
		if ld.is_active_drop and String(ld.drop_kind) == "material" and ld._age > 0.3:
			var to: Vector2 = main.player.global_position - ld.global_position
			if to.length() < r:
				ld.global_position += to.normalized() * 380.0 * delta


func _help(delta: float) -> void:
	_atk -= delta
	_hop = maxf(0.0, _hop - delta)
	if _atk > 0.0 or hub.in_town:
		return
	_atk = 0.3
	var best: Node2D = null
	var bd := COL.num("pet/reach_px", 230)
	for e in main.get_active_enemies():
		var dd: float = e.global_position.distance_to(main.player.global_position)
		if dd < bd and (not e.has_method("fair_game") or e.fair_game()):
			bd = dd
			best = e
	if best == null:
		return
	_atk = COL.num("pet/attack_every_sec", 2)
	_hop = 0.3
	hits_done += 1
	var a: Array = COL.cfg("pet/attack_pct", [6, 16])
	best.take_damage(maxi(1, int(main.player.attack_power * lerpf(float(a[0]), float(a[1]), strength()) / 100.0 * 2.0)), Vector2.ZERO, false, false)
	position = position.lerp(hub.to_local(best.global_position), 0.5)


func _draw() -> void:
	var tx := C.tex(id)
	if tx == null:
		return
	var up := absf(sin(_t * 9.0)) * 7.0 if _moving else sin(_t * 2.0) * 1.5
	if id == "pet_04":
		up = 46.0 + sin(_t * 2.0) * 5.0
	draw_set_transform(Vector2(0, 2), 0.0, Vector2(1, 0.4))
	draw_circle(Vector2.ZERO, 17.0, Color(0.1, 0.09, 0.14, 0.28))
	draw_set_transform(Vector2(0, -up - _hop * 40.0), 0.0, Vector2(_face, 1))
	draw_texture_rect(tx, Rect2(-28, -52, 56, 56), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
