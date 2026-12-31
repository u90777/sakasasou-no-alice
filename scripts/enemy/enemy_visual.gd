extends Node2D
## 敵の見た目・予備動作合図・頭上HPバー・撃破演出を担当する分離コンポーネント。
## 音がなくても、色が見分けにくくても、形・動き・マークで攻撃の合図が伝わるように描く。

const SOFT := preload("res://scripts/systems/soft.gd")
const FLOWER := preload("res://scripts/effects/flower.gd")
const C := preload("res://scripts/systems/content.gd")
# 放送12「館内の影を、順番にお返ししております」: 影が濃くなり、合図が見やすくなる
static var shadow_boost: bool = false

var mv: Dictionary = {}
var attack_point_local: Vector2 = Vector2.ZERO
var lean: float = 0.0
var outlined: bool = false
var size_k: float = 1.0                 # 絵の大きさだけを変える(当たる範囲の予告は変えない)
var enemy_id: String = ""
var enemy_level: int = 1
var is_danger_level: bool = false
var hp_ratio: float = 1.0
var is_night: bool = false
var is_windup: bool = false
var hush: bool = false                  # 芸の間は、床の予告を別の層が描く
var windup_progress: float = 0.0
var is_recover: bool = false
var is_dying: bool = false
var death_progress: float = 0.0
var attack_dir: Vector2 = Vector2.RIGHT
var attack_range: float = 90.0
var speech_bubble_text: String = ""

var lift: float = 0.0                    # 浮いている高さ
var spin: float = 0.0
var _squash: float = 0.0                 # 当たった時の、つぶれ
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
	hush = false
	windup_progress = 0.0
	is_recover = false
	is_dying = false
	death_progress = 0.0
	speech_bubble_text = ""
	lift = 0.0
	spin = 0.0
	_squash = 0.0
	_flash_timer = 0.0
	_walk_phase = randf() * TAU

	_tex_normal = null
	_tex_alt = null
	_tex_signal = null
	mv = C.move(enemy_id)
	lean = 0.0
	size_k = 1.0
	position = Vector2.ZERO
	attack_point_local = Vector2.ZERO
	match enemy_id if mv.is_empty() else "段階4以降":
		"段階4以降":
			var tn := String(mv.get("texture", "bathtub"))
			if enemy_id == "special_01":
				_tex_normal = C.tex(tn + "_1")
				_tex_alt = C.tex(tn + "_2")
			else:
				_tex_normal = C.tex(tn)
				_tex_signal = C.tex(tn + "_signal")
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


## 線だけの姿。合図の間は、線が太くなる
static var _line_mat: Array = []
## 描画の決まり。自動更新では .gdshader のファイルが届かないことがあるので、文字で持つ
const LINE_CODE := """shader_type canvas_item;
// 余白の「輪郭」: 縁取りの線だけを残し、中身を抜く。bold は、攻撃の合図の時の太さ。
uniform float bold = 0.0;

float ink(vec4 c) {
	return c.a * (1.0 - smoothstep(0.22, 0.42, (c.r + c.g + c.b) / 3.0));
}

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE * (2.0 + 4.0 * bold);
	vec4 mid = texture(TEXTURE, UV);
	float side = max(max(ink(texture(TEXTURE, UV + vec2(px.x, 0.0))), ink(texture(TEXTURE, UV - vec2(px.x, 0.0)))),
		max(ink(texture(TEXTURE, UV + vec2(0.0, px.y))), ink(texture(TEXTURE, UV - vec2(0.0, px.y)))));
	float k = max(ink(mid), side * (0.5 + 0.5 * bold));
	COLOR = vec4(mix(vec3(0.98, 0.98, 0.97), vec3(0.11, 0.10, 0.15), k), max(k, mid.a * 0.3));
}
"""


func set_outlined(on: bool) -> void:
	outlined = on
	if on and _line_mat.is_empty():
		var sh := Shader.new()
		sh.code = LINE_CODE
		for b in [0.0, 1.0]:
			var m := ShaderMaterial.new()
			m.shader = sh
			m.set_shader_parameter("bold", b)
			_line_mat.append(m)
	_sprite.material = _line_mat[0] if on else null
	_outline_sprite.visible = not on


func set_level_danger(p_level: int, danger: bool) -> void:
	enemy_level = maxi(1, p_level)
	is_danger_level = danger
	if _level_label != null:
		_level_label.visible = not is_dying
		if danger:
			_level_label.text = "▲ Lv.%d" % enemy_level
			_level_label.add_theme_color_override("font_color", Color("#ff7676"))
		elif get_parent().trk.has("chief"):
			_level_label.text = "班長 Lv.%d" % enemy_level
			_level_label.add_theme_color_override("font_color", Color("#ffd34d"))
		else:
			_level_label.text = "Lv.%d" % enemy_level
			_level_label.add_theme_color_override("font_color", Color("#f5efe2"))


func trigger_hit_flash() -> void:
	_flash_timer = 0.12
	_squash = 1.0
	queue_redraw()


## 落ちてきた
func land() -> void:
	_squash = 1.6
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
		_walk_phase += delta * 11.0
	_squash = maxf(0.0, _squash - delta * 7.0)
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

	if not is_danger_level and not get_parent().trk.has("chief"):
		_level_label.visible = not is_dying and get_parent().state in [get_parent().State.WANDER, get_parent().State.RETURN]   # 戦いの間は、画面が込み合うので出さない
	_sprite.texture = tex
	if outlined:
		_sprite.material = _line_mat[1 if is_windup else 0]
	_outline_sprite.texture = tex
	_sprite.flip_h = _facing_left
	_outline_sprite.flip_h = _facing_left

	var base_scale := Vector2(0.38, 0.38)
	var base_pos := Vector2(0, -32)
	var rot := 0.0

	if is_dying:
		# 逆さ葬: 逆さにひっくり返り、上の階へ返っていく
		rot = PI * smoothstep(0.0, 0.4, death_progress) * (-1.0 if _facing_left else 1.0)
		base_pos.y -= 26.0 * sin(minf(1.0, death_progress * 2.5) * PI) + 190.0 * pow(maxf(0.0, death_progress - 0.25) / 0.75, 2.0)
		_sprite.modulate = Color(1, 1, 1, 1.0 - smoothstep(0.65, 1.0, death_progress))
	else:
		if not mv.is_empty():
			rot = lean
			if is_windup and hush:
				base_pos.x += sin(windup_progress * 50.0) * 3.0
			elif is_windup and not hush:
				match String(mv.get("style", "")):
					"drop":
						base_pos.y -= 120.0 * smoothstep(0.0, 0.5, windup_progress)
						base_pos += attack_point_local * smoothstep(0.3, 1.0, windup_progress)
					"radial":
						base_scale *= 1.0 + (float(mv.get("swell", 1.15)) - 1.0) * windup_progress
					"sway":
						rot = -attack_dir.x * 0.5 * windup_progress
					_:
						base_pos.x += sin(windup_progress * 50.0) * 3.0
			elif is_recover:
				base_scale = Vector2(0.41, 0.33)
			else:
				base_pos.y += sin(_walk_phase) * 3.0
				if bool(mv.get("roll", false)):
					rot = sin(_walk_phase * 0.5) * 0.3
				if bool(mv.get("burrow", false)):
					base_pos.y += 12.0
		elif is_windup:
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

		# 合図では後ろへ引いて力をため、攻撃では前へ突き出す
		if is_windup and not String(mv.get("style", "")) in ["drop", "cast"]:
			base_pos -= attack_dir * 12.0 * smoothstep(0.0, 0.7, windup_progress)
		elif get_parent().state == get_parent().State.ATTACK and not String(mv.get("style", "")) in ["drop", "cast", "charge", "lunge"]:
			base_pos += attack_dir * 26.0
			base_scale *= Vector2(1.12, 0.94)
		elif not is_recover and lift <= 0.0:
			base_pos.y -= absf(sin(_walk_phase * 0.5)) * 6.0
	if _squash > 0.0:
		base_scale *= Vector2(1.0 + 0.2 * _squash, 1.0 - 0.17 * _squash)
	base_pos.y -= lift
	rot += spin

	base_scale *= size_k
	base_pos.y -= 32.0 * (size_k - 1.0)
	_level_label.position.y = -96.0 - 60.0 * (size_k - 1.0)
	_bubble_label.position.y = -124.0 - 60.0 * (size_k - 1.0)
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
		# 返した跡に、白い花が逆さに咲く
		var o := smoothstep(0.15, 0.5, death_progress)
		if o > 0.0:
			FLOWER.draw(self, Vector2(0, -46), 0.9 * o * minf(size_k, 1.6), 1.0 - smoothstep(0.8, 1.0, death_progress), o)
		return

	SOFT.blob(self, Vector2(6, 6), (56.0 if shadow_boost else 48.0) * size_k * (1.0 - 0.45 * clampf(lift / 190.0, 0.0, 1.0)), Color(0.07, 0.06, 0.16, 0.95 if shadow_boost else 0.62), 0.42)
	if mv.has("guard_cycle") and not is_windup:
		var op := bool(get_parent().trk.get("open", false))
		draw_arc(Vector2(0, -92), 10.0, 0.0, TAU, 18, Color("#4f8fd0") if op else Color("#e4484d"), 4.0)
		if not op:
			draw_line(Vector2(-7, -99), Vector2(7, -85), Color("#e4484d"), 4.0)
			draw_line(Vector2(7, -99), Vector2(-7, -85), Color("#e4484d"), 4.0)
	if mv.has("front_guard") and not get_parent().trk.has("broken") and mv.has("guard_break"):
		var gd: Vector2 = get_parent().facing
		draw_arc(gd * 10.0 + Vector2(0, -20), 34.0, gd.angle() - 0.8, gd.angle() + 0.8, 12, Color("#fbf7ea", 0.9), 6.0)
	if bool(mv.get("one_real", false)) and get_parent().is_leader:
		draw_circle(Vector2(20, -58), 5.0, Color("#ffd34d"))
	if bool(mv.get("burrow", false)) and not is_windup and not is_recover:
		# しおり魚: 地面の行にもぐっている
		draw_line(Vector2(-34, 4), Vector2(34, 4), Color("#6d4a3a"), 6.0)

	# 2. 予備動作の地面ガイド＆頭上合図（音なし・色覚特性でも識別できる形＋線＋文字）
	if is_windup and not hush:
		var sig_col := Color("#e4484d")
		var bright_col := Color("#fff5d6")
		var ang := attack_dir.angle()
		if not mv.is_empty():
			_draw_telegraph(bright_col if is_night else sig_col, sig_col)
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
	if size_k > 1.3:
		bar_w = 110.0
	# 普通の攻撃を受け止めた印
	var gm := Time.get_ticks_msec() - int(get_parent().trk.get("guard_ms", -9999)) if get_parent().get("trk") is Dictionary else 9999
	if gm < 160:
		var gc := Vector2(0, -34) * size_k
		var gr := (40.0 + 0.06 * float(gm)) * size_k
		var ga := Vector2(get_parent().facing).angle()
		draw_arc(gc, gr, ga - 1.0, ga + 1.0, 14, Color("#1d1a26", 0.7), 9.0)
		draw_arc(gc, gr, ga - 1.0, ga + 1.0, 14, Color("#dfefff", 0.95), 5.0)
	var bar_pos := Vector2(-bar_w * 0.5, -74.0 - 60.0 * (size_k - 1.0))
	if get_parent().get("trk") is Dictionary and get_parent().trk.has("poise_max"):
		# 主の体勢。いっぱいになると、くずれて動けなくなる
		var pk := clampf(float(get_parent().trk.get("poise", 0.0)) / float(get_parent().trk["poise_max"]), 0.0, 1.0)
		draw_rect(Rect2(bar_pos + Vector2(-2, 9), Vector2(bar_w + 4, 7)), Color("#1d1a26", 0.9), true)
		draw_rect(Rect2(bar_pos + Vector2(-1, 10), Vector2((bar_w + 2) * pk, 5)), Color("#ffd34d"), true)
	var tg: Node = get_parent().combat_provider
	if tg != null and tg.get("player") != null and tg.player.get("target") == get_parent():
		# 今狙っている敵の印
		for i in range(4):
			var ta := PI * 0.25 + PI * 0.5 * float(i)
			draw_arc(Vector2(0, 2), 34.0 * size_k, ta - 0.36, ta + 0.36, 6, Color("#ffd34d", 0.95), 4.0)
	# 無傷の敵の体力は、画面が込み合うので出さない
	if hp_ratio < 0.999 or size_k > 1.3:
		draw_rect(Rect2(bar_pos - Vector2(2, 2), Vector2(bar_w + 4, bar_h + 4)), Color("#ffffff", 0.85 if is_night else 0.35), true)
		draw_rect(Rect2(bar_pos, Vector2(bar_w, bar_h)), Color("#1d1a26", 0.9), true)
		draw_rect(Rect2(bar_pos + Vector2(1, 1), Vector2((bar_w - 2) * hp_ratio, bar_h - 2)), Color("#e4484d"), true)
	var fx: Node = get_parent().combat_provider
	if fx != null and fx.get("features") != null and fx.features.life != null and fx.features.life.flag("show_hp"):
		var tx := "%d/%d" % [get_parent().current_hp, get_parent().max_hp]
		draw_string_outline(ThemeDB.fallback_font, bar_pos + Vector2(-20, -6), tx, HORIZONTAL_ALIGNMENT_CENTER, bar_w + 40, 14, 5, Color("#1d1a26"))
		draw_string(ThemeDB.fallback_font, bar_pos + Vector2(-20, -6), tx, HORIZONTAL_ALIGNMENT_CENTER, bar_w + 40, 14, Color("#fff6e0"))


## 攻撃する場所を、色だけでなく形でも示す。実際に当たる範囲と同じ大きさで描く。
func _draw_telegraph(edge: Color, sig: Color) -> void:
	# 当たる時が近いほど濃くする。大勢が構えても、次に来る攻撃がわかる
	var near := windup_progress * windup_progress
	var fill := Color(sig.r, sig.g, sig.b, (0.42 if shadow_boost else 0.34) * (0.2 + 0.8 * near))
	edge.a *= 0.45 + 0.55 * near
	var w := 5.0 if shadow_boost else 3.0
	match String(mv.get("telegraph", "")):
		"target_circle":
			draw_circle(attack_point_local, attack_range, Color(0.114, 0.102, 0.149, 0.12 + 0.34 * windup_progress))
			draw_arc(attack_point_local, attack_range, 0.0, TAU, 32, edge, w)
			draw_arc(attack_point_local, attack_range * (1.0 - windup_progress) + 4.0, 0.0, TAU, 24, edge, 2.0)
		"none_big":
			# 弾や地面の予告は、このあとに出る。ここでは、始まることだけを輪で知らせる
			draw_arc(Vector2.ZERO, 70.0, -PI * 0.5, -PI * 0.5 + TAU * windup_progress, 32, edge, w + 3.0)
		"target_square":
			var q := Rect2(attack_point_local - Vector2.ONE * attack_range, Vector2.ONE * attack_range * 2.0)
			draw_rect(q, Color(0.114, 0.102, 0.149, 0.12 + 0.34 * windup_progress))
			draw_rect(q, edge, false, w)
		"row":
			var gap: int = int(get_parent().trk.get("gap", 2))
			for i in range(7):
				var o := attack_dir.orthogonal() * (float(i) - 3.0) * 46.0
				if i != gap:
					draw_dashed_line(o + attack_dir * 20.0, o + attack_dir * attack_range, edge, w + 1.0, 14.0)
		"one_aim":
			draw_dashed_line(attack_dir * 24.0, attack_dir * attack_range, edge, w, 14.0)
			draw_circle(attack_dir * attack_range * windup_progress, 8.0, edge)
		"point":
			draw_arc(attack_point_local, 26.0 - 14.0 * windup_progress, 0.0, TAU, 20, edge, w)
			draw_line(attack_point_local - Vector2(34, 0), attack_point_local + Vector2(34, 0), edge, 2.0)
		"self_circle":
			draw_circle(Vector2.ZERO, attack_range * windup_progress, fill)
			draw_arc(Vector2.ZERO, attack_range, 0.0, TAU, 36, edge, w)
		"front":
			var a := attack_dir.angle()
			var pts := PackedVector2Array([Vector2.ZERO])
			for i in range(13):
				pts.append(Vector2.from_angle(a - 1.21 + 2.42 * float(i) / 12.0) * (attack_range + 14.0))
			draw_colored_polygon(pts, fill)
			pts.append(Vector2.ZERO)
			draw_polyline(pts, edge, w)
		"line":
			draw_set_transform(Vector2.ZERO, attack_dir.angle(), Vector2.ONE)
			draw_rect(Rect2(0, -24, attack_range * windup_progress, 48), fill, true)
			draw_rect(Rect2(0, -24, attack_range, 48), edge, false, w)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"aim":
			for i in range(3):
				var d := attack_dir.rotated((float(i) - 1.0) * 0.24)
				draw_dashed_line(d * 24.0, d * attack_range, edge, w, 14.0)
		"underline":
			var p := attack_point_local
			draw_rect(Rect2(p - Vector2(78, 24), Vector2(156, 48)), fill, true)
			draw_line(p + Vector2(-78, 24), p + Vector2(-78 + 156 * windup_progress, 24), edge, 8.0)
			draw_rect(Rect2(p - Vector2(78, 24), Vector2(156, 48)), edge, false, 2.0)
		"side":
			var sx := attack_dir.x
			draw_rect(Rect2(Vector2(0.0 if sx > 0.0 else -attack_range, -46), Vector2(attack_range, 92)), fill, true)
			draw_line(Vector2(sx * 14.0, 0), Vector2(sx * attack_range, 0), edge, w + 2.0)
			draw_colored_polygon(PackedVector2Array([Vector2(sx * attack_range, -12), Vector2(sx * (attack_range + 18.0), 0), Vector2(sx * attack_range, 12)]), edge)
