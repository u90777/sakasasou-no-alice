extends Node2D
## 主人公（アリス）の見た目専用コンポーネント。
## 動きのプログラム(player.gd)と分離しており、頭(かさ・明かり)・体・電源コードを個別に差し替えられる。

const FLOWER := preload("res://scripts/effects/flower.gd")
const LOOK := preload("res://scripts/player/hero_look.gd")
const C := preload("res://scripts/systems/content.gd")

var look: Dictionary = {}              # 空なら、最初の版の絵のまま
var gesture_id: String = ""            # 身ぶりの間だけ入る
var gesture_time: float = 0.0
var mounted: bool = false
var light_strength: float = 1.0        # 設定の「光の強さ」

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


const JOB_FX_SEC := 0.45
const SLASH_SEC := [0.16, 0.16, 0.24]
var _job_to: Vector2 = Vector2.ZERO
var _job_r: float = 0.0
var adv_rains: Array = []                # 上級職の長雨と、回り続ける皿
var adv_points: Array = []               # 非常灯を落とした所(画面の座標)
var job: String = "swordsman"
var _cord_node: Node2D
var _body_node: Node2D
var _ghost_node: Node2D                 # 残像
var _ghosts: Array[Dictionary] = []      # 世界の座標で覚える { p, t, flip }
var _ghost_t: float = 0.0
var _step: int = 0                       # 何回目の攻撃か
var _roll_t: float = 0.0
var _roll_len: float = 0.2
var _roll_dir: Vector2 = Vector2.RIGHT
var _head_node: Node2D
var _fx_node: Node2D
var _cord_phase: float = 0.0


func _ready() -> void:
	_build_layers()


func _build_layers() -> void:
	# 1. 電源コード（足元から6時方向・画面外まで引きずる）
	_cord_node = Node2D.new()
	_cord_node.name = "CordPart"
	_cord_node.z_index = -2
	add_child(_cord_node)

	_ghost_node = Node2D.new()
	_ghost_node.name = "Ghosts"
	_ghost_node.draw.connect(_draw_ghosts)
	add_child(_ghost_node)

	# 2. 体（差し替え可能なSprite層＋夜の明るい縁取り層）
	_body_node = Node2D.new()
	_body_node.name = "BodyPart"
	add_child(_body_node)

	_body_node.draw.connect(_draw_body)

	# 3. 頭（電気スタンドの明かり・かさ差し替え用ノード）
	_head_node = Node2D.new()
	_head_node.name = "HeadPart"
	_head_node.position = Vector2(0, -64)
	add_child(_head_node)

	# 4. 攻撃・技の演出層
	_fx_node = Node2D.new()
	_fx_node.name = "FxLayer"
	_fx_node.z_index = 5
	_fx_node.draw.connect(func() -> void:
		if _skill_fx_timer > 0.0 and _fx_on_top():
			_draw_skill_fx(_fx_node)
		if not adv_rains.is_empty():
			_draw_rains(_fx_node))
	add_child(_fx_node)


func set_look(p_look: Dictionary) -> void:
	look = p_look
	light_color = LOOK.light_color(look) if not look.is_empty() else Color("#ffe7a8")
	cord_color = LOOK.cord_color(look) if not look.is_empty() else Color("#2d2738")
	queue_redraw()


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
		_walk_timer += delta * 9.5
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

	_roll_t = maxf(0.0, _roll_t - delta)
	_tick_ghosts(delta)
	_update_body_sprite()
	_fx_node.queue_redraw()
	queue_redraw()


func play_attack_anim(dir: Vector2, step: int = 0) -> void:
	_step = step
	_attack_anim_timer = 0.24 if step == 2 else 0.18
	if dir.length_squared() > 0.001:
		_facing = dir.normalized()
	_skill_fx_type = "slash"
	_skill_fx_timer = SLASH_SEC[step]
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


## 魔法使いの雨粒、弓使いの針。どちらも、線の先が当たる所
func play_shot(p_job: String, to: Vector2) -> void:
	_skill_fx_type = "shot_" + p_job
	_job_to = to
	_skill_fx_timer = 0.16
	queue_redraw()


func play_job_fx(kind: String, to: Vector2, r: float) -> void:
	_skill_fx_type = "job_" + kind
	_job_to = to
	_job_r = r
	_skill_fx_dir = to.normalized() if to.length() > 1.0 else _facing
	_skill_fx_timer = JOB_FX_SEC
	_attack_anim_timer = 0.28
	queue_redraw()


func play_roll(dir: Vector2, sec: float) -> void:
	_roll_t = sec
	_roll_len = maxf(sec, 0.01)
	_roll_dir = dir
	if absf(dir.x) > 0.1:
		_facing = dir
	queue_redraw()


## 突き抜け斬りの跡。to: 斬り始めた所
func play_pierce(to: Vector2) -> void:
	_skill_fx_type = "pierce"
	_job_to = to
	_skill_fx_timer = 0.24
	_attack_anim_timer = 0.2
	_step = 2
	queue_redraw()


## 速く動いた時だけ、うすい残像を残す
func _tick_ghosts(delta: float) -> void:
	for i in range(_ghosts.size() - 1, -1, -1):
		_ghosts[i]["t"] = float(_ghosts[i]["t"]) - delta * 4.5
		if float(_ghosts[i]["t"]) <= 0.0:
			_ghosts.remove_at(i)
	_ghost_t -= delta
	var v: Variant = get_parent().get("velocity")
	if v is Vector2 and v.length() > 520.0 and not mounted and _ghost_t <= 0.0:
		_ghost_t = 0.035
		_ghosts.append({"p": global_position, "t": 1.0, "flip": _facing.x < -0.1})
	if _ghost_node != null:
		_ghost_node.queue_redraw()


func _draw_ghosts() -> void:
	for g in _ghosts:
		var at := to_local(g["p"])
		if at.length() < 400.0:
			LOOK.draw(_ghost_node, at, look, "walk1", bool(g["flip"]), 0.4, Color(0.75, 0.88, 1.0, 0.34 * float(g["t"])))


## 体の傾きと伸び縮み。攻撃では前へ乗り出し、回避では低くなって傾く
func _lean_body() -> void:
	var rot := 0.0
	var off := Vector2.ZERO
	var sc := Vector2.ONE
	var sx := -1.0 if _facing.x < 0.0 else 1.0
	if _roll_t > 0.0:
		var k := sin(clampf(_roll_t / _roll_len, 0.0, 1.0) * PI)
		rot = signf(_roll_dir.x if absf(_roll_dir.x) > 0.1 else sx) * 0.75 * k
		sc = Vector2(1.0 + 0.16 * k, 1.0 - 0.26 * k)
	elif _attack_anim_timer > 0.0 and gesture_id == "" and not mounted:
		var len := 0.24 if _step == 2 else 0.18
		var k := clampf(_attack_anim_timer / len, 0.0, 1.0)
		var push := sin(k * PI)
		off = _facing * (16.0 if _step == 2 else 10.0) * push
		rot = sx * [0.16, -0.12, 0.3][_step] * push
		sc = Vector2(1.0 + 0.07 * push, 1.0 - 0.05 * push)
	elif _is_moving and not mounted and gesture_id == "":
		var hop := absf(sin(_walk_timer * PI * 0.5))
		off.y = -4.0 * hop
		rot = _facing.x * 0.07
	_body_node.position = off
	_body_node.rotation = rot
	_body_node.scale = sc


func play_hurt_flash() -> void:
	_hurt_flash_timer = 0.16
	queue_redraw()


func _update_body_sprite() -> void:
	if _body_node != null:
		_lean_body()
		_body_node.queue_redraw()
	if gesture_id != "":
		gesture_time += 1.0 / 60.0


func _draw_body() -> void:
	var pose := "idle"
	if _attack_anim_timer > 0.0:
		pose = "attack"
	elif _is_moving and not mounted:
		pose = "walk1" if int(floor(_walk_timer)) % 2 == 0 else "walk2"
	var flip := _facing.x < -0.1
	var at := Vector2.ZERO
	var tilt := 0.0
	if mounted:
		# 走る寝台に横たわる
		var bed := C.tex("running_bed_%d" % (1 + int(floor(_walk_timer * 1.6)) % 2))
		if bed != null:
			_body_node.draw_set_transform(Vector2(0, -22), 0.0, Vector2(-0.62 if flip else 0.62, 0.62))
			_body_node.draw_texture(bed, Vector2(-128, -128))
			match String(look.get("装い", {}).get("寝台", "")):
				"recipe_19":   # たたまれた帆
					_body_node.draw_line(Vector2(-84, 0), Vector2(-84, -112), Color("#1d1a26"), 9.0)
					_body_node.draw_colored_polygon(PackedVector2Array([Vector2(-80, -108), Vector2(-6, -40), Vector2(-80, -22)]), Color("#fbf7ea"))
					_body_node.draw_polyline(PackedVector2Array([Vector2(-80, -108), Vector2(-6, -40), Vector2(-80, -22)]), Color("#1d1a26"), 5.0)
				"recipe_20":   # 貝の寝具
					for i in range(6):
						_body_node.draw_circle(Vector2(-86, -4) + Vector2.from_angle(-PI * 0.5 + (float(i) - 2.5) * 0.36) * 46.0, 15.0, Color("#1d1a26"))
					for i in range(6):
						_body_node.draw_circle(Vector2(-86, -4) + Vector2.from_angle(-PI * 0.5 + (float(i) - 2.5) * 0.36) * 46.0, 11.0, Color("#f0c4bc"))
			_body_node.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		at = Vector2(0, -26 + sin(_walk_timer * 3.0) * 2.0)
	match gesture_id:
		"gesture_02":
			tilt = 0.7 * smoothstep(0.0, 0.5, gesture_time) * (1.0 - smoothstep(1.4, 2.0, gesture_time))
		"gesture_03", "sit":
			at.y += 8.0
		"gesture_04":
			at.y += 16.0
		"gesture_06":
			tilt = 0.45 * smoothstep(0.0, 0.4, gesture_time)
		"gesture_08":
			at.y -= absf(sin(gesture_time * 6.0)) * 10.0
			tilt = sin(gesture_time * 6.0) * 0.25
			flip = int(gesture_time * 2.0) % 2 == 1
		"gesture_12":
			flip = not flip
			tilt = -0.2
	# 夜の地面では明るい縁取りを出して視認性を保つ
	if _is_night:
		for o in [Vector2(-3, 0), Vector2(3, 0), Vector2(0, -3), Vector2(0, 3)]:
			LOOK.draw(_body_node, at + o, look, pose, flip, 0.4, Color(4.0, 3.9, 3.4, 0.5), tilt, false)
	var m := Color(1.0, 0.55, 0.55) if _hurt_flash_timer > 0.0 else body_tint
	LOOK.draw(_body_node, at, look, pose, flip, 0.4, m, tilt)
	if job != "swordsman" and gesture_id == "" and not mounted:
		_draw_tool(at, -1.0 if flip else 1.0, pose == "attack")
	if gesture_id == "gesture_04":
		_body_node.draw_colored_polygon(PackedVector2Array([Vector2(-44, -8), Vector2(44, -8), Vector2(52, 22), Vector2(-52, 22)]), Color("#c98f8f"))
		_body_node.draw_polyline(PackedVector2Array([Vector2(-44, -8), Vector2(44, -8), Vector2(52, 22), Vector2(-52, 22), Vector2(-44, -8)]), Color("#1d1a26"), 3.0)


## 手に持つ傘と弓。攻撃の時は前へ出す
func _draw_tool(at: Vector2, sx: float, up: bool) -> void:
	var ink := Color("#1d1a26")
	_body_node.draw_set_transform(at + Vector2(sx * (30.0 if up else 25.0), -20), sx * (0.5 if up else 0.12), Vector2(sx, 1))
	if job == "mage":
		_body_node.draw_colored_polygon(PackedVector2Array([Vector2(0, -46), Vector2(9, 4), Vector2(-9, 4)]), ink)
		_body_node.draw_colored_polygon(PackedVector2Array([Vector2(0, -40), Vector2(6, 1), Vector2(-6, 1)]), Color("#5b74a8"))
		_body_node.draw_line(Vector2(0, 2), Vector2(0, 20), ink, 5.0)
		_body_node.draw_arc(Vector2(-5, 20), 5.0, 0.0, PI, 8, ink, 4.0)
	else:
		_body_node.draw_arc(Vector2(-14, -12), 34.0, -1.05, 1.05, 14, ink, 8.0)
		_body_node.draw_arc(Vector2(-14, -12), 34.0, -1.05, 1.05, 14, Color("#c9a35f"), 4.0)
		_body_node.draw_line(Vector2(-14, -12) + Vector2.from_angle(-1.05) * 34.0, Vector2(-14, -12) + Vector2.from_angle(1.05) * 34.0, Color("#fbf7ea"), 2.0)
	_body_node.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw() -> void:
	# 1. 足元の丸い影
	draw_set_transform(Vector2(0, 6), 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, 24.0, Color(0.114, 0.102, 0.149, 0.28))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 2. 足元から6時方向（+Y）へ長く伸びて画面外へ続く電源コード
	var cord_pts := PackedVector2Array()
	var dance := 3.0 if gesture_id == "gesture_08" else 1.0
	var segs := 14
	var total_len := 840.0
	for i in range(segs + 1):
		var t := float(i) / float(segs)
		var sway := sin(_cord_phase + t * 4.5) * (10.0 + 18.0 * t) * dance
		var lag_x := -_facing.x * 16.0 * sin(t * PI)
		cord_pts.append(Vector2(sway + lag_x, 4.0 + t * total_len))
	draw_polyline(cord_pts, Color("#1d1a26"), 5.5, true)
	draw_polyline(cord_pts, cord_color.lightened(0.18), 2.5, true)

	# 3. 頭の電気スタンドの明かり（HP割合に応じて明るさが変わる・激しい点滅は使わず穏やかに息づく）
	var head_pos := Vector2(0, -60)
	var breathe := 1.0 + sin(_cord_phase * 0.7) * 0.035
	var brightness := lerpf(0.18, 1.0, _hp_ratio) * breathe * light_strength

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
	if _skill_fx_timer > 0.0 and not _fx_on_top():
		_draw_skill_fx(self)


## 振った跡や飛ぶ物は敵の上に、床に広がる物は敵の下に描く
func _fx_on_top() -> bool:
	return _skill_fx_type in ["slash", "pierce", "shot_mage", "shot_archer", "skill_01", "skill_02", "job_needle", "job_twelve"]


## 長雨は、下から上へ降る。皿は、主人公の周りを回る
func _draw_rains(ci: Node2D) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var ink := Color("#1d1a26")
	for r in adv_rains:
		var rr := float(r["r"])
		if bool(r["follow"]):
			for i in range(6):
				var a := Vector2.from_angle(now * 7.0 + TAU * float(i) / 6.0) * rr * Vector2(0.86, 0.66) + Vector2(0, -20)
				ci.draw_circle(a, 19.0, ink)
				ci.draw_circle(a, 16.0, Color("#fbf7ea"))
				ci.draw_arc(a, 9.0, 0.0, TAU, 14, Color("#6f8aa8"), 3.0)
			continue
		var at: Vector2 = Vector2(r["at"]) - global_position
		ci.draw_circle(at, rr, Color(0.36, 0.55, 0.75, 0.16))
		ci.draw_arc(at, rr, 0.0, TAU, 40, Color("#bfe6ff", 0.8), 3.0)
		for i in range(22):
			var c := at + Vector2.from_angle(float(i) * 2.4) * rr * sqrt(float(i + 1) / 23.0) * 0.95
			var u := fposmod(now * 1.7 + float(i) * 0.37, 1.0)
			ci.draw_line(c + Vector2(0, -80.0 * u), c + Vector2(0, -80.0 * u - 20.0), Color("#8fc4e8", 1.0 - u), 4.0)


func _draw_skill_fx(ci: Node2D) -> void:
	var ang := _skill_fx_dir.angle()
	var jp := clampf(_skill_fx_timer / JOB_FX_SEC, 0.0, 1.0)
	var ink := Color("#1d1a26")
	match _skill_fx_type:
		"shot_mage":
			var q := clampf(_skill_fx_timer / 0.16, 0.0, 1.0)
			var tip := Vector2(0, -30).lerp(_job_to + Vector2(0, -16), 1.0 - q * 0.6)
			ci.draw_line(Vector2(0, -30), tip, Color("#8fc4e8", 0.55 * q), 5.0)
			ci.draw_circle(tip, 11.0, ink)
			ci.draw_circle(tip, 8.0, Color("#bfe6ff"))
			ci.draw_arc(_job_to + Vector2(0, -8), 80.0 * (1.0 - q * 0.5), 0.0, TAU, 24, Color("#bfe6ff", 0.7 * q), 4.0)
		"shot_archer":
			var q := clampf(_skill_fx_timer / 0.16, 0.0, 1.0)
			ci.draw_line(Vector2(0, -26), _job_to + Vector2(0, -26), Color(ink, 0.8 * q), 8.0)
			ci.draw_line(Vector2(0, -26), _job_to + Vector2(0, -26), Color("#fbf7ea", q), 4.0)
			ci.draw_circle(_job_to + Vector2(0, -26), 7.0, Color(ink, q))
		"job_rain":
			ci.draw_circle(_job_to, _job_r, Color(0.36, 0.55, 0.75, 0.24 * jp))
			ci.draw_arc(_job_to, _job_r, 0.0, TAU, 40, Color("#bfe6ff", jp), 5.0)
			for i in range(16):
				var a := float(i) * 2.4
				var c := _job_to + Vector2.from_angle(a) * _job_r * sqrt(float(i + 1) / 17.0) * 0.95 + Vector2(0, -90.0 * (1.0 - jp))
				ci.draw_line(c, c + Vector2(0, 24), Color("#8fc4e8", jp), 5.0)
		"job_blackout":
			ci.draw_circle(Vector2.ZERO, _job_r, Color(0.07, 0.06, 0.12, 0.42 * jp))
			ci.draw_arc(Vector2.ZERO, _job_r, 0.0, TAU, 44, Color("#ffe7a8", jp), 5.0)
		"job_needle":
			var d := _job_to.normalized()
			var n := d.orthogonal() * 16.0
			ci.draw_colored_polygon(PackedVector2Array([Vector2(0, -20) + n * 0.4, _job_to + Vector2(0, -20), Vector2(0, -20) - n * 0.4, Vector2(0, -20) - d * 26.0]), Color(ink, jp))
			ci.draw_line(Vector2(0, -20), _job_to * 0.96 + Vector2(0, -20), Color("#e8c373", jp), 5.0)
			ci.draw_circle(Vector2(0, -20), 12.0, Color(ink, jp))
		"job_twelve":
			for i in range(12):
				var d := Vector2.from_angle(TAU * float(i) / 12.0)
				var a := d * _job_r * (1.0 - jp) + Vector2(0, -20)
				ci.draw_line(a, a + d * 64.0, Color(ink, jp), 10.0)
				ci.draw_line(a, a + d * 60.0, Color("#e8c373", jp), 5.0)
			ci.draw_arc(Vector2.ZERO, _job_r, 0.0, TAU, 44, Color("#e8c373", 0.6 * jp), 3.0)
		"job_gate":
			# 遮断機。赤と白の棒が下りる
			var gd := _job_to.normalized()
			var up := Vector2(0, -120.0 * smoothstep(0.75, 1.0, jp))
			for i in range(8):
				var a := _job_to * (float(i) / 8.0) + Vector2(0, -26)
				ci.draw_line(a + up * float(i) / 8.0, a + _job_to / 8.0 + up * float(i + 1) / 8.0, Color(ink, jp), 20.0)
				ci.draw_line(a + up * float(i) / 8.0, a + _job_to / 8.0 + up * float(i + 1) / 8.0, Color("#c8505a" if i % 2 == 0 else "#fbf7ea", jp), 13.0)
			ci.draw_circle(gd * 12.0 + Vector2(0, -26), 11.0, Color("#ffd34d", jp))
		"job_tower":
			for i in range(8):
				var a := _job_to * (float(i + 1) / 8.0) * smoothstep(1.0, 0.5, jp) + Vector2(0, -20.0 - 60.0 * float(i) / 8.0 * smoothstep(0.5, 1.0, jp))
				ci.draw_circle(a, 27.0, Color(ink, jp))
				ci.draw_circle(a, 23.0, Color("#fbf7ea", jp))
				ci.draw_arc(a, 14.0, 0.0, TAU, 18, Color("#6f8aa8", jp), 3.0)
		"job_lamps":
			for q: Vector2 in adv_points:
				var a := q - global_position
				ci.draw_colored_polygon(PackedVector2Array([a + Vector2(-12, -190), a + Vector2(12, -190), a + Vector2(46, 8), a + Vector2(-46, 8)]), Color(1.0, 0.91, 0.55, 0.45 * jp))
				ci.draw_circle(a + Vector2(0, -190), 13.0, Color(ink, jp))
				ci.draw_circle(a + Vector2(0, -188), 9.0, Color("#ffe7a8", jp))
		"job_drawer", "job_hop":
			# 入った所と、出た所
			for q: Vector2 in ([_job_to, Vector2.ZERO] if _skill_fx_type == "job_drawer" else [_job_to]):
				ci.draw_rect(Rect2(q + Vector2(-34, -16), Vector2(68, 34)), Color("#a8734a", jp))
				ci.draw_rect(Rect2(q + Vector2(-34, -16), Vector2(68, 34)), Color(ink, jp), false, 4.0)
				ci.draw_circle(q + Vector2(0, 10), 5.0, Color("#e8c373", jp))
			ci.draw_dashed_line(_job_to, Vector2.ZERO, Color("#fbf7ea", jp), 4.0, 14.0)
		"slash":
			# 1回目と2回目は逆向きに振り、3回目は大きく振り抜く
			var a := 1.0 - clampf(_skill_fx_timer / float(SLASH_SEC[_step]), 0.0, 1.0)
			var wide: float = [1.15, 1.15, 1.95][_step]
			var rad: float = [92.0, 98.0, 128.0][_step]
			var dir := -1.0 if _step == 1 else 1.0
			var from := ang - wide * dir
			var head := from + 2.0 * wide * dir * minf(1.0, a * 1.7)
			var tail := from + 2.0 * wide * dir * clampf(a * 1.8 - 0.8, 0.0, 1.0)
			_crescent(ci, Vector2(0, -24), rad + 4.0, 34.0 if _step == 2 else 24.0, tail, head, Color(ink, 0.75 * (1.0 - a)))
			_crescent(ci, Vector2(0, -24), rad, 26.0 if _step == 2 else 17.0, tail, head, Color("#ffe08a" if _step == 2 else "#fffaf0", 1.0 - a * 0.7))
		"pierce":
			var pk := clampf(_skill_fx_timer / 0.24, 0.0, 1.0)
			var a0 := _job_to + Vector2(0, -26)
			var a1 := Vector2(0, -26) - _job_to.normalized() * 34.0
			var sd := (a1 - a0).normalized().orthogonal()
			ci.draw_colored_polygon(PackedVector2Array([a0, a0.lerp(a1, 0.6) + sd * 26.0 * pk, a1, a0.lerp(a1, 0.6) - sd * 26.0 * pk]), Color(ink, 0.6 * pk))
			ci.draw_colored_polygon(PackedVector2Array([a0, a0.lerp(a1, 0.6) + sd * 17.0 * pk, a1, a0.lerp(a1, 0.6) - sd * 17.0 * pk]), Color("#fffaf0", minf(1.0, pk * 1.6)))
		"job_flip":
			# 逆さ葬: 床の輪が開き、白い花が逆さに咲く
			var u := 1.0 - jp
			ci.draw_circle(Vector2.ZERO, _job_r * smoothstep(0.0, 0.4, u), Color(0.16, 0.13, 0.3, 0.3 * jp))
			for i in range(3):
				ci.draw_arc(Vector2.ZERO, _job_r * smoothstep(0.0, 0.5, u) * (1.0 - 0.16 * float(i)), 0.0, TAU, 60, Color("#ffe08a", jp), 7.0 - 2.0 * float(i))
			for i in range(12):
				var q := Vector2.from_angle(TAU * float(i) / 12.0) * _job_r * 0.72
				FLOWER.draw(ci, q + Vector2(0, -110.0 * smoothstep(0.0, 0.6, u)), 1.5, minf(1.0, jp * 2.0), smoothstep(0.0, 0.5, u))
		"skill_01":
			# 強斬り：剣が一瞬だけ踏切の遮断機になる（黄と黒の縞棒）
			var p := clampf(_skill_fx_timer / 0.32, 0.0, 1.0)
			ci.draw_set_transform(Vector2(0, -24), ang, Vector2.ONE)
			var bar_len := 165.0
			var bar_h := 22.0
			ci.draw_rect(Rect2(10.0, -bar_h * 0.5, bar_len, bar_h), Color("#f2c94c", p), true)
			for i in range(6):
				var sx := 18.0 + float(i) * 26.0
				ci.draw_rect(Rect2(sx, -bar_h * 0.5, 13.0, bar_h), Color("#1d1a26", p), true)
			ci.draw_rect(Rect2(10.0, -bar_h * 0.5, bar_len, bar_h), Color("#1d1a26", p), false, 3.0)
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"skill_02":
			# 回転斬り：白い皿が周囲へ飛び散る
			var t := 1.0 - clampf(_skill_fx_timer / 0.42, 0.0, 1.0)
			var alpha := 1.0 - t * 0.85
			var radius := lerpf(36.0, 180.0, t)
			ci.draw_arc(Vector2(0, -20), radius, 0.0, TAU, 32, Color(0.97, 0.96, 0.93, alpha * 0.65), 4.0)
			for i in range(8):
				var pa := float(i) * (TAU / 8.0) + t * 4.5
				var pos := Vector2(0, -20) + Vector2(cos(pa), sin(pa)) * radius
				ci.draw_circle(pos, 13.0, Color("#f7f4ec", alpha))
				ci.draw_arc(pos, 13.0, 0.0, TAU, 16, Color("#1d1a26", alpha), 2.5)
				ci.draw_arc(pos, 7.0, 0.0, TAU, 12, Color("#9cc3d8", alpha * 0.7), 1.8)
		"skill_03":
			# 突進：足元に廊下が敷かれる
			var p := clampf(_skill_fx_timer / 0.36, 0.0, 1.0)
			ci.draw_set_transform(Vector2(0, 0), ang, Vector2.ONE)
			ci.draw_rect(Rect2(-190.0, -26.0, 220.0, 52.0), Color("#c69c6d", p * 0.85), true)
			ci.draw_rect(Rect2(-190.0, -14.0, 220.0, 28.0), Color("#a8434b", p * 0.85), true)
			ci.draw_rect(Rect2(-190.0, -26.0, 220.0, 52.0), Color("#1d1a26", p * 0.9), false, 3.0)
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"skill_04":
			# 回復：胸の引き出しから牛乳を1杯注いで飲む
			var t := 1.0 - clampf(_skill_fx_timer / 0.55, 0.0, 1.0)
			var alpha := 1.0 - t * 0.85
			var rise := Vector2(0, -34.0 - t * 28.0)
			ci.draw_rect(Rect2(rise.x - 10.0, rise.y - 12.0, 20.0, 24.0), Color("#f8f7f2", alpha), true)
			ci.draw_rect(Rect2(rise.x - 10.0, rise.y - 12.0, 20.0, 24.0), Color("#1d1a26", alpha), false, 2.5)
			ci.draw_arc(Vector2(0, -24), 24.0 + t * 36.0, 0.0, TAU, 24, Color("#f5f3ea", alpha * 0.75), 3.0)


## 三日月の形。a から b まで、先へ行くほど太い
func _crescent(ci: Node2D, c: Vector2, r: float, w: float, a: float, b: float, col: Color) -> void:
	if absf(b - a) < 0.12:
		return
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for i in range(13):
		var t := float(i) / 12.0
		var d := Vector2.from_angle(lerpf(a, b, t))
		outer.append(c + d * r)
		inner.append(c + d * (r - w * sin(PI * minf(1.0, 0.08 + t * 0.86)) - 0.8))
	inner.reverse()
	outer.append_array(inner)
	ci.draw_colored_polygon(outer, col)
