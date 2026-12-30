extends Node2D
## 地面に落ちた装備・素材アイテムの表示と拾い上げ（自動吸着・満杯時残留）を担当するプール対応ノード。
## 珍しさごとに色・形・光の柱・音を変え、伝説は揺れと品のある光で分かりやすく演出する（激しい点滅は使わない）。

signal picked_up(drop_node: Node2D, kind: String, payload: Dictionary)
signal inventory_full_touched(drop_node: Node2D, payload: Dictionary)

const CRAFT := preload("res://scripts/systems/craft_system.gd")
const LOOT_ROLLER := preload("res://scripts/systems/loot_roller.gd")

const BASE_GEAR_PICKUP_RADIUS: float = 54.0
const BASE_MAT_MAGNET_RADIUS: float = 148.0
const BASE_MAT_COLLECT_RADIUS: float = 34.0
const DESPAWN_DIST: float = 2800.0

var is_active_drop: bool = false
var drop_kind: String = ""  # "gear" | "material"
var payload: Dictionary = {}
var rarity: String = "普通"
var display_label: String = ""
var _color: Color = Color.WHITE
var _age: float = 0.0
var _pop_vel: Vector2 = Vector2.ZERO
var _full_msg_cooldown: float = 0.0
var _player_ref: Node2D = null
var _state_ref: RefCounted = null
var _pickup_range_mult: float = 1.0

var _bag_tex: Texture2D = null
var _label: Label = null


func _ready() -> void:
	_bag_tex = GameData.load_texture("res://assets/placeholder/drop_bag.png")
	_label = Label.new()
	_label.name = "DropLabel"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.position = Vector2(-96, -74)
	_label.custom_minimum_size = Vector2(192, 24)
	_label.add_theme_font_size_override("font_size", 14)
	_label.add_theme_color_override("font_outline_color", Color("#141118"))
	_label.add_theme_constant_override("outline_size", 4)
	_label.visible = false
	add_child(_label)
	deactivate()


func activate_gear(item: Dictionary, pos: Vector2, player: Node2D, state: RefCounted) -> void:
	is_active_drop = true
	drop_kind = "gear"
	payload = item
	rarity = String(item.get("rarity", "普通"))
	display_label = "【%s】%s" % [rarity, String(item.get("name", "装備"))]
	_color = LOOT_ROLLER.get_rarity_color(rarity)
	_age = 0.0
	_full_msg_cooldown = 0.0
	_player_ref = player
	_state_ref = state
	global_position = pos
	_pop_vel = Vector2.from_angle(randf() * TAU) * randf_range(55.0, 105.0)
	visible = true
	set_process(true)

	if _label != null:
		_label.text = display_label
		_label.add_theme_color_override("font_color", _color)
		_label.visible = (rarity == "希少" or rarity == "伝説")
		_label.position = Vector2(-96, -112 if rarity == "伝説" else -86)
	queue_redraw()


func activate_material(mat_drop: Dictionary, pos: Vector2, player: Node2D, state: RefCounted) -> void:
	is_active_drop = true
	drop_kind = "material"
	payload = mat_drop
	rarity = "素材"
	display_label = String(mat_drop.get("name", "素材"))
	_color = Color("#e7d2a8")
	_age = 0.0
	_full_msg_cooldown = 0.0
	_player_ref = player
	_state_ref = state
	global_position = pos
	_pop_vel = Vector2.from_angle(randf() * TAU) * randf_range(40.0, 85.0)
	visible = true
	set_process(true)

	if _label != null:
		_label.visible = false
	queue_redraw()


func deactivate() -> void:
	is_active_drop = false
	drop_kind = ""
	payload = {}
	visible = false
	set_process(false)
	if _label != null:
		_label.visible = false


func set_pickup_range_multiplier(mult: float) -> void:
	_pickup_range_mult = maxf(0.5, mult)


func shift_origin(offset: Vector2) -> void:
	global_position += offset


func _process(delta: float) -> void:
	if not is_active_drop:
		return
	_age += delta
	if _full_msg_cooldown > 0.0:
		_full_msg_cooldown = maxf(0.0, _full_msg_cooldown - delta)

	# 出現直後の小気味よいポップ移動
	if _pop_vel.length_squared() > 4.0:
		global_position += _pop_vel * delta
		_pop_vel = _pop_vel.move_toward(Vector2.ZERO, 340.0 * delta)

	if _player_ref != null and is_instance_valid(_player_ref) and not bool(_player_ref.get("is_dead")):
		var to_p: Vector2 = _player_ref.global_position - global_position
		var dist: float = to_p.length()
		if dist > DESPAWN_DIST:
			deactivate()
			return

		if drop_kind == "material":
			# 素材は近づくだけで自動吸着して拾う（持ち物枠を使わない）
			var magnet_r: float = BASE_MAT_MAGNET_RADIUS * _pickup_range_mult
			if _age >= 0.18 and dist <= magnet_r:
				var pull_speed: float = lerpf(240.0, 560.0, 1.0 - clampf(dist / magnet_r, 0.0, 1.0))
				global_position += to_p.normalized() * pull_speed * delta
				dist = _player_ref.global_position.distance_to(global_position)
			if _age >= 0.15 and dist <= BASE_MAT_COLLECT_RADIUS:
				var p_copy: Dictionary = payload.duplicate(true)
				deactivate()
				picked_up.emit(self, "material", p_copy)
				return
		else:
			# 装備は触れると拾う。満杯(60/60)のときは地面に残して案内を出す
			var pick_r: float = BASE_GEAR_PICKUP_RADIUS * _pickup_range_mult
			if _age >= 0.25 and dist <= pick_r:
				if _state_ref != null and _state_ref.is_inventory_full() and not CRAFT.should_auto_dismantle(payload, _state_ref):
					if _full_msg_cooldown <= 0.0:
						_full_msg_cooldown = 2.6
						inventory_full_touched.emit(self, payload)
				else:
					var g_copy: Dictionary = payload.duplicate(true)
					deactivate()
					picked_up.emit(self, "gear", g_copy)
					return

	queue_redraw()


func _draw() -> void:
	if not is_active_drop:
		return

	var bob: float = sin(_age * 3.2) * 3.5
	var breathe: float = 0.84 + 0.16 * sin(_age * 2.4)

	# 地面の影
	draw_set_transform(Vector2(0, 6), 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, 14.0 if drop_kind == "material" else 19.0, Color(0.08, 0.07, 0.10, 0.34))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	if drop_kind == "material":
		# 素材：温かみのある小さなひし形クリスタル＆優しい輪
		draw_arc(Vector2(0, 2), 12.0, 0.0, TAU, 16, Color(_color.r, _color.g, _color.b, 0.38 * breathe), 2.0)
		var pts := PackedVector2Array([
			Vector2(0, -14 + bob),
			Vector2(10, -4 + bob),
			Vector2(0, 6 + bob),
			Vector2(-10, -4 + bob),
		])
		draw_colored_polygon(pts, _color)
		draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color("#231c1a"), 2.2, true)
		draw_circle(Vector2(-2, -7 + bob), 2.2, Color("#fffaf0"))
		return

	# 装備：珍しさごとの光の柱・輪・形（色覚特性・音なしでも見分けられる）
	match rarity:
		"普通":
			draw_arc(Vector2(0, 2), 16.0, 0.0, TAU, 20, Color(_color.r, _color.g, _color.b, 0.45), 2.0)
		"上質":
			draw_rect(Rect2(-9, -62, 18, 64), Color(_color.r, _color.g, _color.b, 0.22 * breathe), true)
			draw_rect(Rect2(-3, -68, 6, 70), Color(_color.r, _color.g, _color.b, 0.42 * breathe), true)
			draw_arc(Vector2(0, 2), 20.0, 0.0, TAU, 22, Color(_color.r, _color.g, _color.b, 0.72), 2.5)
		"希少":
			draw_rect(Rect2(-14, -96, 28, 98), Color(_color.r, _color.g, _color.b, 0.24 * breathe), true)
			draw_rect(Rect2(-5, -108, 10, 110), Color(0.82, 0.93, 1.0, 0.52 * breathe), true)
			draw_arc(Vector2(0, 2), 24.0, 0.0, TAU, 24, Color(_color.r, _color.g, _color.b, 0.85), 3.0)
			# 周囲を回る小さな星
			for i in range(3):
				var a: float = _age * 1.8 + float(i) * (TAU / 3.0)
				draw_circle(Vector2(cos(a) * 18.0, -24.0 + sin(a) * 10.0), 2.6, Color("#d8edff", 0.85))
		"伝説":
			# 荘厳なアンティークゴールドの光の柱（激しい点滅は使わず、穏やかに呼吸する）
			draw_rect(Rect2(-22, -165, 44, 168), Color(_color.r, _color.g, _color.b, 0.22 * breathe), true)
			draw_rect(Rect2(-10, -185, 20, 188), Color(1.0, 0.92, 0.65, 0.46 * breathe), true)
			draw_rect(Rect2(-3, -195, 6, 198), Color(1.0, 0.98, 0.86, 0.72 * breathe), true)
			draw_arc(Vector2(0, 2), 30.0, 0.0, TAU, 28, Color(_color.r, _color.g, _color.b, 0.92), 3.2)
			draw_arc(Vector2(0, 2), 20.0, 0.0, TAU, 24, Color("#fff7dc", 0.75 * breathe), 2.0)
			for i in range(4):
				var a: float = _age * 1.4 + float(i) * (TAU * 0.25)
				var py: float = -18.0 - fmod(_age * 28.0 + float(i) * 32.0, 128.0)
				draw_circle(Vector2(cos(a) * 14.0, py), 2.8, Color("#fff2bd", 0.8))

	# 装備ポーチ本体
	if _bag_tex != null:
		var sz := Vector2(36, 36) if rarity != "伝説" else Vector2(44, 44)
		draw_texture_rect(_bag_tex, Rect2(-sz.x * 0.5, -sz.y + 4.0 + bob, sz.x, sz.y), false)

	# 頭上の珍しさ形マーク（色なしでも識別できる形：普通=丸、上質=ひし形、希少=星、伝説=王冠星）
	var cy: float = -34.0 + bob
	match rarity:
		"上質":
			var d := PackedVector2Array([Vector2(0, cy - 7), Vector2(6, cy), Vector2(0, cy + 7), Vector2(-6, cy)])
			draw_colored_polygon(d, _color)
		"希少":
			var s_pts := PackedVector2Array([
				Vector2(0, cy - 9), Vector2(3, cy - 3), Vector2(9, cy), Vector2(3, cy + 3),
				Vector2(0, cy + 9), Vector2(-3, cy + 3), Vector2(-9, cy), Vector2(-3, cy - 3),
			])
			draw_colored_polygon(s_pts, _color)
		"伝説":
			var l_pts := PackedVector2Array([
				Vector2(0, cy - 12), Vector2(4, cy - 4), Vector2(12, cy), Vector2(4, cy + 4),
				Vector2(0, cy + 12), Vector2(-4, cy + 4), Vector2(-12, cy), Vector2(-4, cy - 4),
			])
			draw_colored_polygon(l_pts, Color("#fff4c4"))
			draw_polyline(l_pts, Color("#231810"), 1.8, true)
