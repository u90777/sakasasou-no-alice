extends Node2D
## 主人公（アリス）の見た目専用コンポーネント。
## 動きのプログラム(player.gd)と分離しており、頭(かさ・明かり)・体・電源コードを個別に差し替えられる。

var shade_color: Color = Color("#f2ead7")
var light_color: Color = Color("#ffe7a8")
var cord_color: Color = Color("#2d2738")
var body_tint: Color = Color.WHITE

var _hp_ratio: float = 1.0
var _is_night: bool = false
var _facing: Vector2 = Vector2.RIGHT
var _walk_timer: float = 0.0
var _is_moving: bool = false
var _attack_anim_timer: float = 0.0
var _hurt_flash_timer: float = 0.0
var _skill_fx_type: String = ""
var _skill_fx_timer: float = 0.0
var _skill_fx_dir: Vector2 = Vector2.RIGHT

var _tex_idle: Texture2D
var _tex_walk1: Texture2D
var _tex_walk2: Texture2D
var _tex_attack: Texture2D

var _cord_node: Node2D
var _body_node: Node2D
var _body_sprite: Sprite2D
var _outline_sprite: Sprite2D
var _head_node: Node2D
var _fx_node: Node2D
var _cord_phase: float = 0.0


func _ready() -> void:
	_load_textures()
	_build_layers()


func _load_textures() -> void:
	_tex_idle = GameData.load_texture("res://assets/placeholder/hero_idle.png")
	_tex_walk1 = GameData.load_texture("res://assets/placeholder/hero_walk1.png")
	_tex_walk2 = GameData.load_texture("res://assets/placeholder/hero_walk2.png")
	_tex_attack = GameData.load_texture("res://assets/placeholder/hero_attack.png")


func _build_layers() -> void:
	# 1. 電源コード（足元から6時方向・画面外まで引きずる）
	_cord_node = Node2D.new()
	_cord_node.name = "CordPart"
	_cord_node.z_index = -2
	add_child(_cord_node)

	# 2. 体（差し替え可能なSprite層＋夜の明るい縁取り層）
	_body_node = Node2D.new()
	_body_node.name = "BodyPart"
	add_child(_body_node)

	_outline_sprite = Sprite2D.new()
	_outline_sprite.name = "NightOutline"
	_outline_sprite.texture = _tex_idle
	_outline_sprite.scale = Vector2(0.43, 0.43)
	_outline_sprite.position = Vector2(0, -34)
	_outline_sprite.modulate = Color(1.0, 0.98, 0.88, 0.0)
	_body_node.add_child(_outline_sprite)

	_body_sprite = Sprite2D.new()
	_body_sprite.name = "BodySprite"
	_body_sprite.texture = _tex_idle
	_body_sprite.scale = Vector2(0.40, 0.40)
	_body_sprite.position = Vector2(0, -34)
	_body_node.add_child(_body_sprite)

	# 3. 頭（電気スタンドの明かり・かさ差し替え用ノード）
	_head_node = Node2D.new()
	_head_node.name = "HeadPart"
	_head_node.position = Vector2(0, -64)
	add_child(_head_node)

	# 4. 攻撃・技の演出層
	_fx_node = Node2D.new()
	_fx_node.name = "FxLayer"
	_fx_node.z_index = 5
	add_child(_fx_node)


func set_appearance(p_shade_color: Color, p_light_color: Color, p_body_tint: Color, p_cord_color: Color) -> void:
	shade_color = p_shade_color
	light_color = p_light_color
	body_tint = p_body_tint
	cord_color = p_cord_color
	queue_redraw()


func update_state(delta: float, is_moving: bool, facing: Vector2, hp_ratio: float, is_night: bool) -> void:
	_is_moving = is_moving
	if facing.length_squared() > 0.001:
		_facing = facing.normalized()
	_hp_ratio = clampf(hp_ratio, 0.0, 1.0)
	_is_night = is_night

	if is_moving:
		_walk_timer += delta * 7.5
		_cord_phase += delta * 5.0
	else:
		_walk_timer = 0.0
		_cord_phase += delta * 1.2

	if _attack_anim_timer > 0.0:
		_attack_anim_timer = maxf(0.0, _attack_anim_timer - delta)
	if _hurt_flash_timer > 0.0:
		_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - delta)
	if _skill_fx_timer > 0.0:
		_skill_fx_timer = maxf(0.0, _skill_fx_timer - delta)

	_update_body_sprite()
	queue_redraw()


func play_attack_anim(dir: Vector2) -> void:
	_attack_anim_timer = 0.18
	if dir.length_squared() > 0.001:
		_facing = dir.normalized()
	_skill_fx_type = "slash"
	_skill_fx_timer = 0.16
	_skill_fx_dir = _facing
	queue_redraw()


func play_skill_fx(skill_id: String, dir: Vector2) -> void:
	_skill_fx_type = skill_id
	_skill_fx_dir = dir.normalized() if dir.length_squared() > 0.001 else _facing
	match skill_id:
		"skill_01":
			_skill_fx_timer = 0.32
			_attack_anim_timer = 0.28
		"skill_02":
			_skill_fx_timer = 0.42
			_attack_anim_timer = 0.35
		"skill_03":
			_skill_fx_timer = 0.36
		"skill_04":
			_skill_fx_timer = 0.55
		_:
			_skill_fx_timer = 0.25
	queue_redraw()


func play_hurt_flash() -> void:
	_hurt_flash_timer = 0.16
	queue_redraw()


func _update_body_sprite() -> void:
	if _body_sprite == null:
		return
	var tex: Texture2D = _tex_idle
	if _attack_anim_timer > 0.0 and _tex_attack != null:
		tex = _tex_attack
	elif _is_moving:
		var step := int(floor(_walk_timer)) % 2
		tex = _tex_walk1 if step == 0 and _tex_walk1 != null else (_tex_walk2 if _tex_walk2 != null else _tex_idle)

	_body_sprite.texture = tex
	_outline_sprite.texture = tex
	var flip_x := _facing.x < -0.1
	_body_sprite.flip_h = flip_x
	_outline_sprite.flip_h = flip_x

	# 夜の地面では明るい縁取りを出して視認性を保つ
	_outline_sprite.modulate = Color(1.0, 0.98, 0.85, 0.72 if _is_night else 0.0)
	if _hurt_flash_timer > 0.0:
		_body_sprite.modulate = Color(1.0, 0.55, 0.55, 1.0)
	else:
		_body_sprite.modulate = body_tint


func _draw() -> void:
	# 1. 足元の丸い影
	draw_set_transform(Vector2(0, 6), 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, 24.0, Color(0.114, 0.102, 0.149, 0.28))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 2. 足元から6時方向（+Y）へ長く伸びて画面外へ続く電源コード
	var cord_pts := PackedVector2Array()
	var segs := 14
	var total_len := 840.0
	for i in range(segs + 1):
		var t := float(i) / float(segs)
		var sway := sin(_cord_phase + t * 4.5) * (10.0 + 18.0 * t)
		var lag_x := -_facing.x * 16.0 * sin(t * PI)
		cord_pts.append(Vector2(sway + lag_x, 4.0 + t * total_len))
	draw_polyline(cord_pts, Color("#1d1a26"), 5.5, true)
	draw_polyline(cord_pts, cord_color.lightened(0.18), 2.5, true)

	# 3. 頭の電気スタンドの明かり（HP割合に応じて明るさが変わる・激しい点滅は使わず穏やかに息づく）
	var head_pos := Vector2(0, -60)
	var breathe := 1.0 + sin(_cord_phase * 0.7) * 0.035
	var brightness := lerpf(0.18, 1.0, _hp_ratio) * breathe

	# かさの下から足元へ落ちる温かい光の円錐（昼はほのかに、夜はくっきり）
	var cone_alpha := (0.20 if _is_night else 0.09) * brightness
	var cone_w := lerpf(42.0, 88.0, _hp_ratio)
	var cone_poly := PackedVector2Array([
		head_pos + Vector2(-18.0, 12.0),
		head_pos + Vector2(18.0, 12.0),
		Vector2(cone_w, 20.0),
		Vector2(-cone_w, 20.0),
	])
	draw_colored_polygon(cone_poly, Color(light_color.r, light_color.g, light_color.b, cone_alpha))

	# 夜地面では周囲を広く照らす多層の温かい光輪
	if _is_night:
		var outer_r := lerpf(105.0, 235.0, _hp_ratio) * breathe
		draw_circle(head_pos, outer_r, Color(light_color.r, light_color.g, light_color.b, 0.09 * brightness))
		draw_circle(head_pos, outer_r * 0.66, Color(light_color.r, light_color.g, light_color.b, 0.14 * brightness))
		draw_circle(head_pos, outer_r * 0.36, Color(1.0, 0.96, 0.82, 0.20 * brightness))

	# 昼でも映えるアンティーク電球の柔らかな後光と芯の輝き
	draw_circle(head_pos + Vector2(0, 6), 34.0 * brightness + 10.0, Color(light_color.r, light_color.g, light_color.b, 0.20 * brightness))
	draw_circle(head_pos + Vector2(0, 14), 7.5 * lerpf(0.7, 1.0, _hp_ratio), Color(1.0, 0.99, 0.92, 0.65 + 0.35 * clampf(_hp_ratio, 0.0, 1.0)))

	# 4. 攻撃・技の演出（デペイズマン表現）
	if _skill_fx_timer > 0.0:
		_draw_skill_fx()


func _draw_skill_fx() -> void:
	var ang := _skill_fx_dir.angle()
	match _skill_fx_type:
		"slash":
			var a := clampf(_skill_fx_timer / 0.16, 0.0, 1.0)
			draw_arc(Vector2(0, -24), 76.0, ang - 0.9, ang + 0.9, 14, Color(0.98, 0.96, 0.88, a * 0.9), 8.0)
			draw_arc(Vector2(0, -24), 76.0, ang - 0.9, ang + 0.9, 14, Color(0.114, 0.102, 0.149, a * 0.8), 2.5)
		"skill_01":
			# 強斬り：剣が一瞬だけ踏切の遮断機になる（黄と黒の縞棒）
			var p := clampf(_skill_fx_timer / 0.32, 0.0, 1.0)
			draw_set_transform(Vector2(0, -24), ang, Vector2.ONE)
			var bar_len := 165.0
			var bar_h := 22.0
			draw_rect(Rect2(10.0, -bar_h * 0.5, bar_len, bar_h), Color("#f2c94c", p), true)
			for i in range(6):
				var sx := 18.0 + float(i) * 26.0
				draw_rect(Rect2(sx, -bar_h * 0.5, 13.0, bar_h), Color("#1d1a26", p), true)
			draw_rect(Rect2(10.0, -bar_h * 0.5, bar_len, bar_h), Color("#1d1a26", p), false, 3.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"skill_02":
			# 回転斬り：白い皿が周囲へ飛び散る
			var t := 1.0 - clampf(_skill_fx_timer / 0.42, 0.0, 1.0)
			var alpha := 1.0 - t * 0.85
			var radius := lerpf(36.0, 180.0, t)
			draw_arc(Vector2(0, -20), radius, 0.0, TAU, 32, Color(0.97, 0.96, 0.93, alpha * 0.65), 4.0)
			for i in range(8):
				var pa := float(i) * (TAU / 8.0) + t * 4.5
				var pos := Vector2(0, -20) + Vector2(cos(pa), sin(pa)) * radius
				draw_circle(pos, 13.0, Color("#f7f4ec", alpha))
				draw_arc(pos, 13.0, 0.0, TAU, 16, Color("#1d1a26", alpha), 2.5)
				draw_arc(pos, 7.0, 0.0, TAU, 12, Color("#9cc3d8", alpha * 0.7), 1.8)
		"skill_03":
			# 突進：足元に廊下が敷かれる
			var p := clampf(_skill_fx_timer / 0.36, 0.0, 1.0)
			draw_set_transform(Vector2(0, 0), ang, Vector2.ONE)
			draw_rect(Rect2(-190.0, -26.0, 220.0, 52.0), Color("#c69c6d", p * 0.85), true)
			draw_rect(Rect2(-190.0, -14.0, 220.0, 28.0), Color("#a8434b", p * 0.85), true)
			draw_rect(Rect2(-190.0, -26.0, 220.0, 52.0), Color("#1d1a26", p * 0.9), false, 3.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"skill_04":
			# 回復：胸の引き出しから牛乳を1杯注いで飲む
			var t := 1.0 - clampf(_skill_fx_timer / 0.55, 0.0, 1.0)
			var alpha := 1.0 - t * 0.85
			var rise := Vector2(0, -34.0 - t * 28.0)
			draw_rect(Rect2(rise.x - 10.0, rise.y - 12.0, 20.0, 24.0), Color("#f8f7f2", alpha), true)
			draw_rect(Rect2(rise.x - 10.0, rise.y - 12.0, 20.0, 24.0), Color("#1d1a26", alpha), false, 2.5)
			draw_arc(Vector2(0, -24), 24.0 + t * 36.0, 0.0, TAU, 24, Color("#f5f3ea", alpha * 0.75), 3.0)
