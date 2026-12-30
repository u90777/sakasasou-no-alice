extends Node2D
## 敵の見た目・予備動作合図・頭上HPバー・撃破演出を担当する分離コンポーネント。
## 音がなくても、色が見分けにくくても、形・動き・マークで攻撃の合図が伝わるように描く。

var enemy_id: String = ""
var enemy_level: int = 1
var is_danger_level: bool = false
var hp_ratio: float = 1.0
var is_night: bool = false
var is_windup: bool = false
var windup_progress: float = 0.0
var is_recover: bool = false
var is_dying: bool = false
var death_progress: float = 0.0
var attack_dir: Vector2 = Vector2.RIGHT
var attack_range: float = 90.0
var speech_bubble_text: String = ""

var _flash_timer: float = 0.0
var _walk_phase: float = 0.0
var _facing_left: bool = false
var _tex_normal: Texture2D
var _tex_alt: Texture2D
var _tex_signal: Texture2D

var _outline_sprite: Sprite2D
var _sprite: Sprite2D
var _bubble_label: Label
var _level_label: Label


func _ready() -> void:
	_outline_sprite = Sprite2D.new()
	_outline_sprite.name = "NightOutline"
	_outline_sprite.scale = Vector2(0.41, 0.41)
	_outline_sprite.position = Vector2(0, -32)
	_outline_sprite.modulate = Color(1.0, 0.98, 0.9, 0.0)
	add_child(_outline_sprite)

	_sprite = Sprite2D.new()
	_sprite.name = "EnemySprite"
	_sprite.scale = Vector2(0.38, 0.38)
	_sprite.position = Vector2(0, -32)
	add_child(_sprite)

	_level_label = Label.new()
	_level_label.name = "LevelLabel"
	_level_label.position = Vector2(-46, -96)
	_level_label.custom_minimum_size = Vector2(92, 20)
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_label.add_theme_font_size_override("font_size", 13)
	_level_label.add_theme_color_override("font_color", Color("#f5efe2"))
	_level_label.add_theme_color_override("font_outline_color", Color("#17131d"))
	_level_label.add_theme_constant_override("outline_size", 4)
	add_child(_level_label)

	_bubble_label = Label.new()
	_bubble_label.name = "SpeechBubble"
	_bubble_label.position = Vector2(-56, -124)
	_bubble_label.custom_minimum_size = Vector2(112, 28)
	_bubble_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bubble_label.add_theme_font_size_override("font_size", 16)
	_bubble_label.add_theme_color_override("font_color", Color("#1d1a26"))
	_bubble_label.add_theme_color_override("font_outline_color", Color("#ffffff"))
	_bubble_label.add_theme_constant_override("outline_size", 5)
	_bubble_label.visible = false
	add_child(_bubble_label)


func setup_enemy(p_enemy_id: String, p_attack_range: float, p_level: int = 1) -> void:
	enemy_id = p_enemy_id
	attack_range = p_attack_range
	enemy_level = maxi(1, p_level)
	is_danger_level = false
	hp_ratio = 1.0
	is_windup = false
	windup_progress = 0.0
	is_recover = false
	is_dying = false
	death_progress = 0.0
	speech_bubble_text = ""
	_flash_timer = 0.0
	_walk_phase = randf() * TAU

	_tex_normal = null
	_tex_alt = null
	_tex_signal = null
	match enemy_id:
		"parlor_01":
			_tex_normal = GameData.load_texture("res://assets/placeholder/bathtub.png")
			_tex_signal = GameData.load_texture("res://assets/placeholder/bathtub_signal.png")
		"parlor_02":
			_tex_normal = GameData.load_texture("res://assets/placeholder/phone_horse_run1.png")
			_tex_alt = GameData.load_texture("res://assets/placeholder/phone_horse_run2.png")
			_tex_signal = GameData.load_texture("res://assets/placeholder/phone_horse_signal.png")
		"seabed_01":
			_tex_normal = GameData.load_texture("res://assets/placeholder/umbrella.png")
			_tex_signal = GameData.load_texture("res://assets/placeholder/umbrella_signal.png")
		"seabed_02":
			_tex_normal = GameData.load_texture("res://assets/placeholder/clothespin_crab.png")
			_tex_signal = GameData.load_texture("res://assets/placeholder/clothespin_crab_signal.png")
		_:
			_tex_normal = GameData.load_texture("res://assets/placeholder/bathtub.png")
			_tex_signal = GameData.load_texture("res://assets/placeholder/bathtub_signal.png")

	if _sprite != null:
		_sprite.texture = _tex_normal
		_sprite.scale = Vector2(0.38, 0.38)
		_sprite.rotation = 0.0
		_sprite.modulate = Color.WHITE
		_sprite.position = Vector2(0, -32)
	if _outline_sprite != null:
		_outline_sprite.texture = _tex_normal
		_outline_sprite.scale = Vector2(0.41, 0.41)
		_outline_sprite.rotation = 0.0
		_outline_sprite.position = Vector2(0, -32)
	if _bubble_label != null:
		_bubble_label.visible = false
	set_level_danger(enemy_level, false)
	queue_redraw()


func set_level_danger(p_level: int, danger: bool) -> void:
	enemy_level = maxi(1, p_level)
	is_danger_level = danger
	if _level_label != null:
		_level_label.visible = not is_dying
		if danger:
			_level_label.text = "▲ Lv.%d" % enemy_level
			_level_label.add_theme_color_override("font_color", Color("#ff7676"))
		else:
			_level_label.text = "Lv.%d" % enemy_level
			_level_label.add_theme_color_override("font_color", Color("#f5efe2"))


func trigger_hit_flash() -> void:
	_flash_timer = 0.12
	queue_redraw()


func update_visual(
	delta: float,
	moving: bool,
	facing: Vector2,
	p_hp_ratio: float,
	p_is_night: bool,
	p_is_windup: bool,
	p_windup_progress: float,
	p_is_recover: bool,
	p_attack_dir: Vector2,
	p_speech: String,
	p_is_dying: bool,
	p_death_progress: float
) -> void:
	hp_ratio = clampf(p_hp_ratio, 0.0, 1.0)
	is_night = p_is_night
	is_windup = p_is_windup
	windup_progress = clampf(p_windup_progress, 0.0, 1.0)
	is_recover = p_is_recover
	attack_dir = p_attack_dir
	speech_bubble_text = p_speech
	is_dying = p_is_dying
	death_progress = clampf(p_death_progress, 0.0, 1.0)
	if absf(facing.x) > 0.1:
		_facing_left = facing.x < 0.0

	if moving:
		_walk_phase += delta * 8.0
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)

	_apply_sprite_state()
	queue_redraw()


func _apply_sprite_state() -> void:
	if _sprite == null:
		return

	var tex := _tex_normal
	if is_windup and _tex_signal != null:
		tex = _tex_signal
	elif _tex_alt != null and int(floor(_walk_phase)) % 2 == 1:
		tex = _tex_alt

	_sprite.texture = tex
	_outline_sprite.texture = tex
	_sprite.flip_h = _facing_left
	_outline_sprite.flip_h = _facing_left

	var base_scale := Vector2(0.38, 0.38)
	var base_pos := Vector2(0, -32)
	var rot := 0.0

	if is_dying:
		match enemy_id:
			"parlor_01":
				# 栓が抜けて地面に吸い込まれる
				base_scale = Vector2(0.38 * (1.0 - death_progress * 0.7), 0.38 * (1.0 - death_progress))
				base_pos = Vector2(0, -32.0 + death_progress * 32.0)
				rot = death_progress * 3.5
			"seabed_01":
				# 水たまりになって消える
				base_scale = Vector2(0.38 * (1.0 + death_progress * 0.5), 0.38 * maxf(0.05, 1.0 - death_progress))
				base_pos = Vector2(0, -32.0 + death_progress * 28.0)
			_:
				base_scale = Vector2(0.38, 0.38) * (1.0 - death_progress * 0.5)
		_sprite.modulate = Color(1, 1, 1, 1.0 - death_progress)
	else:
		if is_windup:
			# 敵ごとに音なしでもひと目で分かる形状変化
			match enemy_id:
				"parlor_01":
					# 湯が煮え立ち縁が振動する
					base_pos.x += sin(windup_progress * 40.0) * 3.5
					base_scale.y *= 1.0 + sin(windup_progress * PI) * 0.14
				"parlor_02":
					# 序盤は激しく震え、後半ふっと止まる
					if windup_progress < 0.72:
						base_pos.x += sin(windup_progress * 65.0) * 5.0
					else:
						base_scale *= Vector2(0.95, 1.08)
				"seabed_01":
					# 細く閉じて先をこちらへ向ける
					base_scale = Vector2(0.28, 0.44)
					rot = attack_dir.angle() + PI * 0.5
				"seabed_02":
					# はさみを3回鳴らすリズムで脈打つ
					var pulse := absf(sin(windup_progress * PI * 3.0))
					base_scale = Vector2(0.38 + pulse * 0.08, 0.38 - pulse * 0.05)
		elif is_recover:
			# 隙状態：少し縮んで分かりやすくする
			base_scale = Vector2(0.41, 0.33)
		else:
			base_pos.y += sin(_walk_phase) * 2.5

		if _flash_timer > 0.0:
			# 被弾時の白フラッシュ
			_sprite.modulate = Color(2.6, 2.6, 2.6, 1.0)
		elif is_recover:
			_sprite.modulate = Color(0.92, 0.94, 1.0, 1.0)
		else:
			_sprite.modulate = Color.WHITE

	_sprite.scale = base_scale
	_sprite.position = base_pos
	_sprite.rotation = rot
	_outline_sprite.scale = base_scale * 1.09
	_outline_sprite.position = base_pos
	_outline_sprite.rotation = rot
	_outline_sprite.modulate = Color(1.0, 0.98, 0.88, 0.78 if (is_night and not is_dying) else 0.0)

	if _bubble_label != null:
		_bubble_label.visible = speech_bubble_text != "" and not is_dying
		if _bubble_label.visible:
			_bubble_label.text = speech_bubble_text


func _draw() -> void:
	# 1. 足元の影（撃破時の演出含む）
	if is_dying:
		if enemy_id == "seabed_01":
			# 水たまり
			draw_set_transform(Vector2(0, 4), 0.0, Vector2(1.0, 0.45))
			draw_circle(Vector2.ZERO, lerpf(16.0, 44.0, death_progress), Color("#9cc3d8", 0.75 * (1.0 - death_progress * 0.4)))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		elif enemy_id == "seabed_02":
			# 挟んでいた片方の靴下を残す
			var sock_a := 1.0 - death_progress * 0.2
			draw_rect(Rect2(-8, -4, 16, 10), Color("#ef8f86", sock_a), true)
			draw_rect(Rect2(2, 2, 12, 7), Color("#ef8f86", sock_a), true)
			draw_rect(Rect2(-8, -4, 16, 10), Color("#1d1a26", sock_a), false, 2.0)
		return

	draw_set_transform(Vector2(0, 6), 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, 22.0, Color(0.114, 0.102, 0.149, 0.28))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 2. 予備動作の地面ガイド＆頭上合図（音なし・色覚特性でも識別できる形＋線＋文字）
	if is_windup:
		var sig_col := Color("#e4484d")
		var bright_col := Color("#fff5d6")
		var ang := attack_dir.angle()
		match enemy_id:
			"parlor_01":
				# 前方に湯をかける扇形予告
				draw_set_transform(Vector2.ZERO, ang, Vector2.ONE)
				draw_rect(Rect2(12, -26, attack_range * windup_progress, 52), Color(sig_col.r, sig_col.g, sig_col.b, 0.28), true)
				draw_rect(Rect2(12, -26, attack_range, 52), bright_col if is_night else sig_col, false, 3.0)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			"parlor_02", "seabed_01":
				# 突進ラインの予告
				var end_pt := attack_dir * attack_range
				draw_line(Vector2.ZERO, end_pt, Color(sig_col.r, sig_col.g, sig_col.b, 0.42), 18.0)
				draw_line(Vector2.ZERO, end_pt * windup_progress, bright_col if is_night else sig_col, 4.5)
				draw_circle(end_pt, 10.0, bright_col if is_night else sig_col)
			"seabed_02":
				# 横挟み予告（左右のみ）
				var side_dir := Vector2(1.0 if attack_dir.x >= 0.0 else -1.0, 0.0)
				var target := side_dir * attack_range
				draw_line(Vector2.ZERO, target, bright_col if is_night else sig_col, 5.0)
				draw_circle(target, 14.0 * windup_progress + 4.0, Color(sig_col.r, sig_col.g, sig_col.b, 0.35))
				# 3回鳴らす丸インジケータ
				var snaps := int(floor(windup_progress * 3.0)) + 1
				for i in range(mini(snaps, 3)):
					draw_circle(Vector2(-14 + i * 14, -84), 4.5, bright_col)

		# 頭上に明確な「!」三角マーク（昼夜どちらもくっきり）
		var tri := PackedVector2Array([Vector2(0, -104), Vector2(-13, -82), Vector2(13, -82)])
		draw_colored_polygon(tri, sig_col)
		draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), bright_col, 2.5, true)

	# 3. 隙状態（弱点チャンス）のリング表示
	if is_recover:
		draw_arc(Vector2(0, -30), 34.0, 0.0, TAU, 20, Color("#ffd34d", 0.85), 3.0)

	# 4. 頭上HPバー（昼夜どちらの地面でもはっきり見える縁付き）
	var bar_w := 52.0
	var bar_h := 7.0
	var bar_pos := Vector2(-bar_w * 0.5, -74.0)
	draw_rect(Rect2(bar_pos - Vector2(2, 2), Vector2(bar_w + 4, bar_h + 4)), Color("#ffffff", 0.85 if is_night else 0.35), true)
	draw_rect(Rect2(bar_pos, Vector2(bar_w, bar_h)), Color("#1d1a26", 0.9), true)
	draw_rect(Rect2(bar_pos + Vector2(1, 1), Vector2((bar_w - 2) * hp_ratio, bar_h - 2)), Color("#e4484d"), true)
