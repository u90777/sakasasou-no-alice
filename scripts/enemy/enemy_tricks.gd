extends RefCounted
## 段階7以降の敵の「1体ずつ違う所」。どの敵がどれを使うかは data/config/enemy_moves.json に書く。
## 覚えておく値は e.trk(出るたびに空になる辞書)に置く。

const C := preload("res://scripts/systems/content.gd")
const BIG := preload("res://scripts/enemy/big_tricks.gd")


static func hz(e: Node2D) -> Node2D:
	return e.combat_provider.get("hazards") if e.combat_provider != null else null


static func mates(e: Node2D) -> Array:
	return e.group.filter(func(g: Variant) -> bool: return is_instance_valid(g) and g != e and g.is_active() and g.group == e.group)


static func say(e: Node2D, t: String, sec: float = 1.2) -> void:
	e._speech_text = t
	e.trk["say"] = sec


## 出た時
static func begin(e: Node2D) -> void:
	e.trk = {"t": 0.0, "miss": 0, "hits": 0}


# ---------------- 1コマごと。true を返すと、いつもの動きをしない
static func tick(e: Node2D, delta: float) -> bool:
	var mv: Dictionary = e.mv
	var trk: Dictionary = e.trk
	trk["t"] = float(trk["t"]) + delta
	if trk.has("say"):
		trk["say"] = float(trk["say"]) - delta
		if float(trk["say"]) <= 0.0:
			trk.erase("say")
			e._speech_text = ""
	if trk.has("big_kind") and BIG.tick(e, delta):
		return true
	if trk.has("bow_out"):
		# おじぎをして帰る
		trk["bow_out"] = float(trk["bow_out"]) - delta
		if float(trk["bow_out"]) <= 0.0:
			e.deactivate()
		return true
	if trk.has("run"):
		trk["run"] = float(trk["run"]) - delta
		if float(trk["run"]) <= 0.0:
			trk.erase("run")
		elif e.player_ref != null:
			var away: Vector2 = (e.global_position - e.player_ref.global_position).normalized()
			e.facing = away
			e.velocity = away * e.move_speed * 1.1 * e._speed_mult() + e._knockback_vel
			e.move_and_slide()
			e._cooldown_timer = maxf(0.2, e._cooldown_timer)
			_show(e, delta, true)
			return true
	if mv.has("grow_every"):
		var g := mini(int(float(trk["t"]) / float(mv["grow_every"])), 3)
		if g > int(trk.get("grown", 0)):
			trk["grown"] = g
			e.max_hp = int(float(e.max_hp) * 1.15)
			e.current_hp = mini(e.max_hp, e.current_hp + int(float(e.max_hp) * 0.15))
			say(e, "(少し大きくなった)")
		if e.visual != null:
			e.visual.size_k = 1.0 + 0.12 * float(g)
	if mv.has("speed_up_sec"):
		var cyc: float = fmod(float(trk["t"]), float(mv["speed_up_sec"])) / float(mv["speed_up_sec"])
		trk["speed"] = 1.0 + 0.5 * cyc
	if mv.has("guard_cycle"):
		trk["open"] = fmod(float(trk["t"]), float(mv["guard_cycle"]) * 2.0) >= float(mv["guard_cycle"])
	if mv.has("gate_words"):
		var w: Array = mv["gate_words"]
		var on := fmod(float(trk["t"]), 5.0) >= 2.0
		trk["gate"] = on
		if e.state in [e.State.WANDER, e.State.CHASE]:
			e._speech_text = String(w[1 if on else 0])
	if mv.has("chase_text") and e.state == e.State.CHASE and not trk.has("say"):
		e._speech_text = String(mv["chase_text"])
	if mv.has("numbered") and e.state in [e.State.WANDER, e.State.CHASE]:
		e._speech_text = str(int(trk.get("no", 1)))
	if trk.has("carry") and e.player_ref != null:
		trk["carry"] = float(trk["carry"]) - delta
		if float(trk["carry"]) <= 0.0:
			trk.erase("carry")
		elif e.player_ref.has_method("shove"):
			e.player_ref.shove(Vector2(e.trk["carry_dir"]) * 170.0, 0.06)
			e.global_position = e.player_ref.global_position + Vector2(0, -46)
	return false


static func _show(e: Node2D, delta: float, moving: bool) -> void:
	if e.visual != null:
		e.visual.update_visual(delta, moving, e.facing, float(e.current_hp) / float(maxi(e.max_hp, 1)), e.is_on_night_ground, false, 0.0, false, e.attack_dir, e._speech_text, false, 0.0)


static func speed(e: Node2D) -> float:
	var k := float(e.trk.get("speed", 1.0))
	if e.mv.has("gate_words") and not bool(e.trk.get("gate", false)):
		k = 0.0
	return k


## 囲む敵: 主人公のまわりに並ぶ。必ず1体分のすき間が空く
static func surround(e: Node2D, to_player: Vector2) -> Variant:
	if not bool(e.mv.get("surround", false)) or e._cooldown_timer <= 0.15 or to_player.length() > 420.0:
		return null
	var live: Array = e.group.filter(func(g: Variant) -> bool: return is_instance_valid(g) and g.is_active() and g.group == e.group)
	var i := live.find(e)
	if i < 0 or live.size() < 3:
		return null
	var a := TAU * float(i) / float(live.size() + 1) + float(e.trk["t"]) * 0.25
	var r := maxf(96.0, float(e.attack_range) + 34.0)
	var goal: Vector2 = e.player_ref.global_position + Vector2.from_angle(a) * r
	var d: Vector2 = goal - e.global_position
	return d.normalized() * e.move_speed if d.length() > 14.0 else Vector2.ZERO


static func can_attack(e: Node2D) -> bool:
	if e.mv.has("gate_words") and not bool(e.trk.get("gate", false)):
		return false
	if e.trk.has("closed") and float(e.trk["closed"]) > float(e.trk["t"]):
		return false
	return true


# ---------------- 攻撃を始める時
static func on_windup(e: Node2D) -> void:
	var mv: Dictionary = e.mv
	if mv.has("wake_px"):
		for o in e.combat_provider.get_active_enemies():
			if o != e and o.has_method("is_stunned") and o.state == o.State.WANDER and o.global_position.distance_to(e.global_position) <= float(mv["wake_px"]):
				o.state = o.State.CHASE
	if String(mv.get("cast", "")) == "row":
		e.trk["gap"] = [1, 2, 4, 5][randi() % 4]
	if String(mv.get("cast", "")) == "spark":
		e.trk["side"] = Vector2.from_angle(randf() * TAU)


## 弾や、地面の予告を使う攻撃
static func cast(e: Node2D) -> void:
	var h := hz(e)
	if h == null:
		return
	var at: Vector2 = h.to_local(e.attack_point)
	var me: Vector2 = h.to_local(e.global_position)
	if BIG.cast(e, String(e.mv["cast"])):
		return
	match String(e.mv["cast"]):
		"rain":
			h.add_drop(at, e.attack_range if e.attack_range < 120.0 else 74.0, 0.55, e.attack_power, 0, "", func(p: Vector2) -> void: h.add_patch(p, 74.0, 3.0, "grass", true, false))
		"three":
			var r := float(e.mv.get("cast_radius", 48.0))
			for i in range(3):
				var q := at + Vector2.from_angle(float(e.trk["t"]) + TAU * float(i) / 3.0) * r * 1.15
				h.add_drop(q, r, 0.5 + 0.28 * float(i), e.attack_power, 0, String(e.mv.get("cast_tex", "")))
		"furniture":
			h.add_wave(me, e.attack_range, 420.0, e.attack_power)
			for i in range(2):
				h.add_drop(at + Vector2.from_angle(randf() * TAU) * 90.0 * float(i), 70.0, 0.8 + 0.3 * float(i), e.attack_power, 0, "falling_chair")
		"wave":
			h.add_wave(me, e.attack_range, 300.0, e.attack_power)
		"spark":
			var d: Vector2 = e.trk.get("side", Vector2.RIGHT)
			h.add_line(at - d * 170.0, at + d * 170.0, 26.0, 0.7, e.attack_power)
			h.lines[-1]["ed"] = e.attack_power * 2
		"row":
			var dir: Vector2 = e.attack_dir
			for i in range(7):
				if i != int(e.trk.get("gap", 2)):
					h.add_shot2({"p": me + dir.orthogonal() * (float(i) - 3.0) * 46.0, "v": dir * 215.0, "dmg": e.attack_power, "r": 15.0, "life": e.attack_range / 215.0, "text": "次は終点です。"[i]})


## 撃つ敵の弾
static func shoot(e: Node2D) -> void:
	var h := hz(e)
	if h == null:
		return
	var s: Dictionary = e.mv.get("shot", {})
	var n := int(s.get("n", 3))
	var spd := float(s.get("speed", 230.0))
	var txt := String(s.get("text", ""))
	if s.has("names"):
		var nm: Array = s["names"][randi() % s["names"].size()]
		txt = String(nm[0])
		spd = float(nm[1])
	for i in range(n):
		var stag := float(s.get("stagger", 0.0)) * float(i)
		var ang := 0.0 if stag > 0.0 else (float(i) - float(n - 1) * 0.5) * 0.24
		h.add_shot2({"p": h.to_local(e.global_position + Vector2(0, -20 if not bool(s.get("low", false)) else 0)), "v": e.attack_dir.rotated(ang) * spd, "dmg": e.attack_power, "r": float(s.get("r", 13.0)), "life": e.attack_range / spd * 1.25 + stag, "wait": stag, "low": bool(s.get("low", false)), "homing": float(s.get("homing", 0.0)), "text": txt, "tex": String(s.get("tex", ""))})


# ---------------- 当てた時
static func on_hit_player(e: Node2D, tgt: Node2D) -> void:
	var mv: Dictionary = e.mv
	e.trk["miss"] = 0
	if mv.has("push") and tgt.has_method("shove"):
		var d: Vector2 = (tgt.global_position - e.global_position).normalized()
		tgt.shove(d * float(mv["push"]) * 5.0, 0.2)
	if mv.has("delay_attack") and tgt.get("_attack_timer") != null:
		tgt._attack_timer = maxf(tgt._attack_timer, float(mv["delay_attack"]))
		if e.combat_provider != null and e.combat_provider.get("hud") != null:
			e.combat_provider.hud.show_toast("(内緒ですが…)次の攻撃が少し遅れます", Color("#ffd9c9"), 1.6)
	if mv.has("carry"):
		e.trk["carry"] = float(mv["carry"])
		e.trk["carry_dir"] = Vector2.from_angle(randf() * TAU)


static func on_finish(e: Node2D) -> void:
	if e.trk.has("big_kind"):
		BIG.on_finish(e)
	var mv: Dictionary = e.mv
	var h := hz(e)
	if not e._attack_hit_applied:
		e.trk["miss"] = int(e.trk["miss"]) + 1
	if mv.has("rest_after_miss") and int(e.trk["miss"]) >= int(mv["rest_after_miss"]):
		e.trk["miss"] = 0
		e._state_timer = 3.0
		e._speech_text = "(帽子を脱いで休む)"
	if h != null and mv.has("leave"):
		var l: Array = mv["leave"]   # [種類, 半径, 秒, 主人公が遅くなる, 敵が遅くなる]
		var p: Vector2 = e.attack_point if String(mv["style"]) in ["drop", "underline"] else e.global_position
		h.add_patch(h.to_local(p), float(l[1]), float(l[2]), String(l[0]), bool(l[3]), bool(l[4]))
	if h != null and bool(mv.get("slide_path", false)) and e.trk.has("from"):
		h.add_slide(h.to_local(e.trk["from"]), h.to_local(e.global_position), 4.0)
	if mv.has("run_after"):
		e.trk["run"] = float(mv["run_after"])


## 突進が壁や家具に当たった時。true なら、向きを変えて続ける
static func on_wall(e: Node2D) -> bool:
	if mv_int(e, "bounce") > int(e.trk.get("bounced", 0)):
		e.trk["bounced"] = int(e.trk.get("bounced", 0)) + 1
		var n: Vector2 = e.get_slide_collision(0).get_normal() if e.get_slide_collision_count() > 0 else -e.attack_dir
		e.attack_dir = e.attack_dir.bounce(n).normalized()
		e._state_timer = maxf(e._state_timer, 0.35)
		return true
	if e.mv.has("wall_stun"):
		e._release_slot()
		e.state = e.State.RECOVER
		e._state_timer = float(e.mv["wall_stun"])
		e._speech_text = "(はさまった)"
		e._cooldown_timer = e.attack_interval
	return false


static func mv_int(e: Node2D, k: String) -> int:
	return int(e.mv.get(k, 0))


# ---------------- 攻撃を受けた時。直した後のダメージを返す
static func modify(e: Node2D, amount: int, knockback: Vector2) -> int:
	var mv: Dictionary = e.mv
	var trk: Dictionary = e.trk
	var hit: Dictionary = e.last_hit
	var heavy := bool(hit.get("heavy", false))
	var wide := bool(hit.get("wide", false))
	var dash := bool(hit.get("dash", false))
	trk["hits"] = int(trk["hits"]) + 1
	trk.erase("carry")
	if trk.has("big_kind"):
		amount = BIG.modify(e, amount, knockback)
		if amount <= 0:
			return 0
	if mv.has("guard_cycle"):
		var front := knockback.length_squared() > 1.0 and (-knockback.normalized()).dot(e.facing) > 0.2
		if front and not bool(trk.get("open", false)) and e.state != e.State.RECOVER:
			amount = maxi(1, amount / 2)
	if mv.has("guard_break") and not trk.has("broken"):
		if (String(mv["guard_break"]) == "heavy" and heavy) or (String(mv["guard_break"]) == "dash" and dash):
			trk["broken"] = true
			say(e, String(mv.get("break_text", "(守りが外れた)")))
	if bool(mv.get("hide", false)) and e.state in [e.State.WANDER, e.State.CHASE] and not e.is_stunned():
		if dash:
			e.apply_stun(1.5)
			say(e, "(飛び出した)", 1.5)
		else:
			say(e, "(もぐっている)", 0.7)
			return 0
	if bool(mv.get("thin", false)) and knockback.length_squared() > 1.0 and absf(knockback.normalized().dot(e.facing)) < 0.5:
		amount = maxi(1, amount / 2)
	if bool(mv.get("hush", false)) and e.state == e.State.WINDUP:
		e._release_slot()
		e.state = e.State.RECOVER
		e._state_timer = 1.4
		e._speech_text = "やっぱりいいです"
	if mv.has("wide_stun") and wide:
		e.apply_stun(float(mv["wide_stun"]))
	if mv.has("heavy_stun") and heavy:
		e.apply_stun(float(mv["heavy_stun"]))
		say(e, String(mv.get("heavy_text", "")), float(mv["heavy_stun"]))
	if mv.has("dash_topple") and dash and e.state == e.State.ATTACK:
		e.apply_stun(float(mv["dash_topple"]))
		say(e, "(転んだ)", 1.6)
	if mv.has("share") and not bool(e.get_meta("sharing", false)):
		# つながった仲間、くっついた仲間にも当たる
		if String(mv.get("share_when", "")) != "heavy" or heavy:
			for g in mates(e):
				if g.global_position.distance_to(e.global_position) <= float(mv.get("share_px", 90.0)):
					g.set_meta("sharing", true)
					g.last_hit = {}
					g.take_damage(maxi(1, int(float(amount) * float(mv["share"]))), Vector2.ZERO, false, false)
					g.set_meta("sharing", false)
	if mv.has("peel_after") and int(trk["hits"]) == int(mv["peel_after"]) and not trk.has("peeled"):
		trk["peeled"] = true
		if e.spawner_ref != null and e.spawner_ref.has_method("spawn_specific_group"):
			var weak: Dictionary = e.enemy_data.duplicate()
			weak["hp"] = int(float(weak["hp"]) * 0.4)
			var before: Array = e.spawner_ref.get_active_enemies()
			e.spawner_ref.spawn_specific_group(weak, e.global_position + Vector2(40, 0), 1, e.enemy_level, e.field_id)
			for o in e.spawner_ref.get_active_enemies():
				if not before.has(o):
					o.trk["peeled"] = true
					o.modulate = Color(1.0, 0.86, 0.92)
	return amount


static func guard_off(e: Node2D) -> bool:
	return e.trk.has("broken")


# ---------------- 倒した時
static func on_death(e: Node2D) -> void:
	if e.trk.has("big_kind") or e.trk.has("fake"):
		BIG.on_death(e)
	var mv: Dictionary = e.mv
	var ms := mates(e)
	var h := hz(e)
	if mv.has("kill_stun"):
		var ks: Array = mv["kill_stun"]
		if (e.group.size() - ms.size()) == int(ks[0]):
			for g in ms:
				g.apply_stun(float(ks[1]))
				say(g, String(mv.get("kill_text", "(しびれている)")), float(ks[1]))
	if bool(mv.get("pair", false)):
		var i: int = e.group.find(e)
		var j := i + 1 if i % 2 == 0 else i - 1
		if i >= 0 and j < e.group.size():
			var g: Variant = e.group[j]
			if is_instance_valid(g) and g.is_active() and g.group == e.group and not g.trk.has("bow_out"):
				g._release_slot()
				g.trk["bow_out"] = 1.1
				say(g, "(おじぎ)", 1.1)
				if e.combat_provider != null and e.combat_provider.has_method("drop_material_of"):
					e.combat_provider.drop_material_of(e.enemy_id, g.global_position)
	if mv.has("chain_pop"):
		for g in ms:
			if g.global_position.distance_to(e.global_position) <= 120.0:
				g.last_hit = {}
				g.take_damage.call_deferred(maxi(1, int(float(g.max_hp) * float(mv["chain_pop"]))), Vector2.ZERO, false, false)
	if bool(mv.get("numbered", false)) and e.group.size() > 0:
		var ok := bool(e.group[0].get_meta("in_order", true)) if is_instance_valid(e.group[0]) else false
		for g in ms:
			if int(g.trk.get("no", 0)) < int(e.trk.get("no", 0)):
				ok = false
		if is_instance_valid(e.group[0]):
			e.group[0].set_meta("in_order", ok)
		if ok and ms.is_empty() and e.combat_provider != null and e.combat_provider.has_method("drop_material_of"):
			e.combat_provider.drop_material_of(e.enemy_id, e.global_position)
	if bool(mv.get("one_real", false)) and e.is_leader:
		for g in ms:
			g._release_slot()
			g.trk["bow_out"] = 0.9
			say(g, "(たたまれた)", 0.9)
	if h != null and mv.has("leave_dead"):
		var l: Array = mv["leave_dead"]
		h.add_patch(h.to_local(e.global_position), float(l[1]), float(l[2]), String(l[0]), bool(l[3]), bool(l[4]))
