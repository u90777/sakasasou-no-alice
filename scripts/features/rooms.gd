extends Node2D
## 扉の向こうや、壁の裏の部屋。1部屋ずつ、決まった場所に描く。野とはつながっていない。
## 部屋の中では、野の敵も出来事も止まる。出ると、入った所へ戻る。

const C := preload("res://scripts/systems/content.gd")
const POS := Vector2(-129600, -86400)

var hub: Node2D
var main: Node
var spec: Dictionary = {}          # 今いる部屋。空なら、部屋の外
var back_pos: Vector2 = Vector2.ZERO
var time_in: float = 0.0


func setup(p_hub: Node2D) -> void:
	hub = p_hub
	main = hub.main
	visible = false
	z_index = -5          # 主人公と敵より、必ず下に描く


func active() -> bool:
	return not spec.is_empty()


static func area() -> Rect2:
	return Rect2(POS - Vector2(1500, 1100), Vector2(3000, 2200))


func rect() -> Rect2:
	var s: Vector2 = spec.get("size", Vector2(1040, 640))
	return Rect2(POS - s * 0.5, s)


## s: { title, size, tint, floor, props:[{tex,pos,size}], items:[{key,kind,pos,tex,label,size,...}], text }
func enter(s: Dictionary) -> void:
	if not active():
		back_pos = main.get_player_world_pos()
	spec = s
	time_in = 0.0
	visible = true
	hub.hazards.clear()
	hub.dismount()
	main.spawner.clear_all()
	main.spawner.paused = true
	AudioManager.play_sfx("door_open", 0.02)
	main.teleport_to_world_pos(POS + Vector2(0, rect().size.y * 0.5 - 90.0))
	main.hud.show_banner(String(s.get("title", "")), 3.4)
	queue_redraw()


func leave() -> void:
	if not active():
		return
	drop()
	AudioManager.play_sfx("door_open", 0.02)
	main.teleport_to_world_pos(back_pos)
	hub.save("room")


## 移動はせず、部屋だけを閉じる(ワープした時、倒れた時)
func drop() -> void:
	spec = {}
	visible = false
	hub.hazards.clear()
	main.spawner.clear_all()
	main.spawner.paused = false


func nearest(wp: Vector2) -> Dictionary:
	if not active():
		return {}
	var best := {}
	var bd := 118.0
	for o in spec.get("items", []):
		if not bool(o.get("gone", false)) and wp.distance_to(o["pos"]) < bd:
			bd = wp.distance_to(o["pos"])
			best = o
	var ex := POS + Vector2(0, rect().size.y * 0.5 - 40.0)
	if not bool(spec.get("no_exit", false)) and wp.distance_to(ex) < minf(110.0, bd):
		best = {"key": "room_out", "kind": "room_out", "pos": ex, "label": "部屋を出る"}
	return best


func tick(delta: float) -> void:
	if not active():
		return
	time_in += delta
	var wp: Vector2 = main.get_player_world_pos()
	if not rect().grow(400.0).has_point(wp):
		drop()          # ワープなどで外へ出た
		return
	var r := rect().grow(-26.0)
	var q := wp.clamp(r.position + Vector2(0, 60), r.end)
	if q != wp:
		main.player.global_position = hub.to_global(q)
	for e in main.spawner.get_active_enemies():
		var ep: Vector2 = hub.to_local(e.global_position)
		var eq := ep.clamp(r.position + Vector2(0, 60), r.end)
		if eq != ep:
			e.global_position = hub.to_global(eq)
	queue_redraw()


func _draw() -> void:
	if not active():
		return
	var r := rect()
	var ink := Color("#1d1a26")
	draw_rect(area(), Color("#1d1a26"))
	var fl := C.tex(String(spec.get("floor", "ground_inside_1")))
	var tint: Color = spec.get("tint", Color.WHITE)
	if fl != null:
		draw_texture_rect(fl, r, true, tint)
	else:
		draw_rect(r, Color("#d8c8a8") * tint)
	# 奥の壁
	var wall := Color(String(spec.get("wall", "#7a8fa0")))
	draw_rect(Rect2(r.position + Vector2(0, -150), Vector2(r.size.x, 190)), wall)
	for i in range(int(r.size.x / 52.0)):
		draw_line(r.position + Vector2(26 + i * 52, -150), r.position + Vector2(26 + i * 52, 40), wall.lightened(0.14), 8.0)
	draw_line(r.position + Vector2(0, 40), r.position + Vector2(r.size.x, 40), ink, 6.0)
	draw_rect(Rect2(r.position + Vector2(0, -150), r.size + Vector2(0, 150)), ink, false, 10.0)
	if not bool(spec.get("no_exit", false)):
		var ex := POS + Vector2(0, r.size.y * 0.5)
		draw_rect(Rect2(ex + Vector2(-60, -12), Vector2(120, 24)), Color("#e7c98a"))
		draw_rect(Rect2(ex + Vector2(-60, -12), Vector2(120, 24)), ink, false, 4.0)
	var list: Array = spec.get("props", []) + spec.get("items", [])
	for o in list:
		if bool(o.get("gone", false)):
			continue
		var p: Vector2 = o["pos"]
		var sz := float(o.get("size", 100.0))
		draw_set_transform(p + Vector2(0, 2), 0.0, Vector2(1, 0.4))
		draw_circle(Vector2.ZERO, sz * 0.32, Color(0.1, 0.09, 0.14, 0.26))
		draw_set_transform(p, float(o.get("rot", 0.0)), Vector2(1, -1) if bool(o.get("flip", false)) else Vector2.ONE)
		var tx := C.tex(String(o["tex"])) if String(o["tex"]) != "" else null
		if tx != null:
			draw_texture_rect(tx, Rect2(Vector2(-sz * 0.5, -sz * 0.93), Vector2(sz, sz)), false, o.get("mod", Color.WHITE))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if o.has("paint"):
			o["paint"].call(self, p)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if String(o.get("caption", "")) != "":
			preload("res://scripts/features/residents.gd").draw_label(self, p + Vector2(0, 10), String(o["caption"]), 15, Color("#fff6e0"), Color(0.11, 0.09, 0.15, 0.78))
