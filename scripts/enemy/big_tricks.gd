extends RefCounted
## 珍しい敵12種類と、フィールドの主12種類の「1体ずつ違う所」(段階8)。
## 珍しい敵は攻撃しないで逃げる。主は、体力が半分になると、攻撃がもう1つ増える。
## 覚えておく値は e.trk に置く。trk["big"] が "rare" か "boss"、trk["minor"] は手下(倒しても何も落とさない)。

const C := preload("res://scripts/systems/content.gd")


static func hz(e: Node2D) -> Node2D:
	return e.combat_provider.get("hazards") if e.combat_provider != null else null


static func say(e: Node2D, t: String, sec: float = 1.2) -> void:
	e._speech_text = t
	e.trk["say"] = sec


static func at(e: Node2D) -> Vector2:
	return hz(e).to_local(e.global_position)


static func hero(e: Node2D) -> Vector2:
	return hz(e).to_local(e.player_ref.global_position) if e.player_ref != null else at(e)


static func every(e: Node2D, k: String, sec: float, delta: float) -> bool:
	e.trk[k] = float(e.trk.get(k, sec)) - delta
	if float(e.trk[k]) > 0.0:
		return false
	e.trk[k] = sec
	return true


static func begin(e: Node2D, kind: String) -> void:
	e.trk["big_kind"] = kind
	if kind == "boss":
		if e.visual != null:
			e.visual.size_k = float(e.mv.get("scale", 1.75))
		e.home_pos = e.global_position
	else:
		e.life_left = float(e.mv.get("life", 45))
		e.trk["dir"] = Vector2.from_angle(randf() * TAU)
	e.trk["t2"] = 0.0


## 手下を出す
static func minions(e: Node2D, id: String, n: int, hp: int, r: float) -> Array:
	var d := {"id": id, "name": String(e.enemy_name), "field": e.field_id, "class": "minor", "types": ["近づく"], "hp": hp, "attack": 1, "speed": float(C.move(id).get("speed", 90)), "range_px": 60, "windup_s": 0.8, "interval_s": 1.6, "weakness": ""}
	var before: Array = e.spawner_ref.get_active_enemies()
	e.spawner_ref.spawn_specific_group(d, e.global_position, n, 1, e.field_id)
	var out := []
	for o in e.spawner_ref.get_active_enemies():
		if not before.has(o):
			o.max_hp = maxi(1, hp)
			o.current_hp = o.max_hp
			o.attack_power = maxi(1, int(float(e.attack_power) * 0.6))
			o.enemy_level = e.enemy_level
			o.trk["minor"] = true
			o.global_position = e.global_position + Vector2.from_angle(TAU * float(out.size()) / float(n)) * r
			o.home_pos = o.global_position
			out.append(o)
	return out


static func alive(list: Array) -> Array:
	return list.filter(func(o: Variant) -> bool: return is_instance_valid(o) and o.is_active() and o.trk.has("minor"))


static func move(e: Node2D, v: Vector2, delta: float) -> void:
	if v.length_squared() > 1.0:
		e.facing = v.normalized()
	e.velocity = v * e._speed_mult() + e._knockback_vel
	if e.move_and_slide() and e.trk.has("dir"):
		e.trk["dir"] = Vector2(e.trk["dir"]).rotated(1.9)
	show(e, delta, v.length_squared() > 1.0)


static func show(e: Node2D, delta: float, moving: bool) -> void:
	if e.visual != null:
		e.visual.update_visual(delta, moving, e.facing, float(e.current_hp) / float(maxi(e.max_hp, 1)), e.is_on_night_ground, false, 0.0, bool(e.trk.get("open", false)), e.attack_dir, e._speech_text, false, 0.0)


# ================ 1コマごと。true なら、いつもの動きをしない
static func tick(e: Node2D, delta: float) -> bool:
	if not e.trk.has("big_kind") or hz(e) == null or e.player_ref == null:
		return false
	e.trk["t2"] = float(e.trk["t2"]) + delta
	return _rare(e, delta) if String(e.trk["big_kind"]) == "rare" else _boss(e, delta)


static func _away(e: Node2D, delta: float, k: float = 1.0) -> Vector2:
	# 逃げる向きを、少しずつ変える。追い詰められた時は横へ抜ける
	var from: Vector2 = e.global_position - e.player_ref.global_position
	if every(e, "turn", 1.1, delta):
		e.trk["dir"] = from.normalized().rotated(randf_range(-0.9, 0.9))
	var far := clampf(1.3 - from.length() / 900.0, 0.35, 1.0)   # 離れすぎると、ゆっくりになる
	return Vector2(e.trk["dir"]) * e.move_speed * k * far


static func _rare(e: Node2D, delta: float) -> bool:
	var trk: Dictionary = e.trk
	var h := hz(e)
	var me := at(e)
	var d: float = e.global_position.distance_to(e.player_ref.global_position)
	if trk.has("stop"):
		trk["stop"] = float(trk["stop"]) - delta
		trk["open"] = true
		if float(trk["stop"]) <= 0.0:
			trk.erase("stop")
			trk["open"] = false
			e._speech_text = ""
		move(e, Vector2.ZERO, delta)
		return true
	var k := 1.0
	match e.enemy_id:
		"parlor_07":
			if every(e, "drop", 0.55, delta):
				h.add_patch(me, 34.0, 7.0, "cards", false, false)
			# 名刺を3枚踏むと、近い所に戻ってくる
			for q in h.patches:
				if String(q["kind"]) == "cards" and not q.has("trod") and Vector2(q["p"]).distance_to(hero(e)) < 40.0:
					q["trod"] = true
					trk["steps"] = int(trk.get("steps", 0)) + 1
					if int(trk["steps"]) % 3 == 0:
						e.global_position = e.player_ref.global_position + Vector2.from_angle(randf() * TAU) * 170.0
						trk["stop"] = 1.4
						say(e, "お呼びですか", 1.4)
		"seabed_07":
			# 跳ねて、着地した瞬間だけ当たりやすい
			var c := fmod(float(trk["t2"]), 1.3) / 1.3
			trk["open"] = c > 0.72
			if e.visual != null:
				e.visual.position.y = -sin(clampf(c / 0.72, 0.0, 1.0) * PI) * 90.0
			k = 1.25 if c < 0.72 else 0.0
			if c >= 0.72 and int(trk.get("hop", -1)) != int(float(trk["t2"]) / 1.3):
				trk["hop"] = int(float(trk["t2"]) / 1.3)
				AudioManager.play_sfx("bell_call", 0.1, -10.0)
		"ceiling_07":
			e.modulate = Color(0.12, 0.1, 0.16, 0.62)   # 姿はなく、影だけが見える
			if every(e, "drop", 0.5, delta):
				h.add_patch(me, 24.0, 3.0, "dark", false, false)   # 足あとだけが残る
			trk["calm"] = float(trk.get("calm", 0.0)) + delta if e.player_ref.velocity.length() < 8.0 else 0.0
			if float(trk["calm"]) > 10.0:
				if d > 130.0:
					move(e, (e.player_ref.global_position - e.global_position).normalized() * e.move_speed, delta)
				else:
					move(e, Vector2.ZERO, delta)
				return true
		"valley_07":
			if not trk.has("copies"):
				_typos(e)
		"receiver_07":
			if every(e, "drop", 0.7, delta):
				for i in range(3):
					h.add_patch(me + Vector2(randf_range(-150, 150), randf_range(-110, 110)), 46.0, 2.6, "cards", false, false)
			e.modulate.a = 1.0 if fmod(float(trk["t2"]), 3.0) < 1.6 else 0.45
		"ear_07":
			# 普通の攻撃だけなら、逃げ足が半分。技を使うと遠くへ移る
			var calm := e.combat_provider.get("features") != null and bool(e.combat_provider.features.life.clock - e.combat_provider.features.life._last_skill > 1.0)
			if not calm and not trk.has("fled"):
				trk["fled"] = true
				e.global_position = e.player_ref.global_position + (e.global_position - e.player_ref.global_position).normalized() * 640.0
				say(e, "(静かになった)", 1.6)
			elif calm:
				trk.erase("fled")
			k = 0.5
			e.modulate.a = 0.75
		"sleep_07":
			if every(e, "wake", 3.0, delta):
				for o in e.combat_provider.get_active_enemies():
					if o != e and o.has_method("taunt") and o.state == o.State.WANDER and o.global_position.distance_to(e.global_position) < 380.0:
						o.state = o.State.CHASE
			if fmod(float(trk["t2"]), 4.0) > 2.6:
				trk["open"] = true
				say(e, "(口を閉じている)", 0.2)
				k = 0.0
			else:
				trk["open"] = false
		"mail_07":
			if every(e, "drop", 0.6, delta):
				h.add_patch(me, 22.0, 12.0, "coin", false, false)
			for q in h.patches:
				if String(q["kind"]) == "coin" and not q.has("trod") and Vector2(q["p"]).distance_to(hero(e)) < 36.0:
					q["trod"] = true
					q["life"] = 0.05
					trk["coins"] = int(trk.get("coins", 0)) + 1
					AudioManager.play_sfx("pickup", 0.1, -6.0)
					e.combat_provider.features.ws.d["coins"] = int(e.combat_provider.features.ws.d["coins"]) + 1
					if int(trk["coins"]) % 10 == 0:
						trk["stop"] = 3.0
						say(e, "(一枚、足りない)", 3.0)
			k = maxf(0.5, 1.0 - 0.05 * float(trk.get("coins", 0)))
		"sewn_07":
			if every(e, "drop", 0.5, delta):
				h.add_patch(me, 44.0, 3.0, "cut", true, false)
		"desert_07":
			if not trk.has("out"):
				if d < 125.0 or int(trk["hits"]) > 0:
					trk["out"] = true
					say(e, "(空席です)", 1.2)
				move(e, Vector2.ZERO, delta)
				return true
		"inside_out_07":
			# 窓から窓へ移る。頭の明かりが当たっている向きへは行けない
			if every(e, "drop", 2.4, delta):
				var dir: Vector2 = e.player_ref.facing.rotated(randf_range(1.2, 5.0))
				e.global_position = e.player_ref.global_position + dir * 330.0
				trk["stop"] = 0.9
				say(e, "(いません)", 0.9)
				return true
		"iron_07":
			if int(trk["hits"]) >= 3 and not trk.has("torn"):
				_tear(e)
				return true
	move(e, _away(e, delta, k), delta)
	return true


static func _tear(e: Node2D) -> void:
	e.trk["torn"] = true
	e.trk["stop"] = 4.0
	say(e, "(袋が破れた)", 4.0)


## 誤植: 3体に見える。元の姿と違う1体が本物
static func _typos(e: Node2D) -> void:
	e.enemy_name = String(["誤植", "娯植", "誤埴", "呉植"][randi() % 4])
	var fakes := minions(e, "minor_typo", 2, 1, 120.0)
	for f in fakes:
		f.trk["fake"] = true
		f.trk["lead"] = e
		f.life_left = e.life_left
	e.trk["copies"] = fakes
	say(e, "", 0.1)


# ================ 主
static func _boss(e: Node2D, delta: float) -> bool:
	var trk: Dictionary = e.trk
	var h := hz(e)
	if not trk.has("p2") and e.current_hp * 2 <= e.max_hp:
		trk["p2"] = true
		e.mv = e.mv.duplicate()
		e.mv.merge(e.mv.get("phase2", {}), true)
		if e.mv.has("range"):
			e.attack_range = float(e.mv["range"])
		e.combat_provider.hud.show_toast(String(e.mv.get("half_text", "動きが変わりました")), Color("#ffd870"), 2.8)
		if e.enemy_id == "parlor_08":
			_split(e)
	match e.enemy_id:
		"parlor_08":
			if trk.has("legs"):
				return _legs(e, delta)
		"receiver_08":
			return _phones(e, delta)
		"valley_08":
			if e.state in [e.State.WANDER, e.State.CHASE] and not trk.has("say"):
				var ls: Array = e.mv.get("lines", ["…"])
				e._speech_text = String(ls[int(float(trk["t2"]) / 4.0) % ls.size()])
		"inside_out_08":
			for i in range(trk.get("houses", []).size() - 1, -1, -1):
				var q: Array = trk["houses"][i]
				q[1] = float(q[1]) - delta
				if hero(e).distance_to(q[0]) < 46.0:
					# 落ちた家の玄関に入ると、大家の後ろに出る
					trk["houses"].remove_at(i)
					e.player_ref.global_position = e.global_position - e.facing * 95.0
					e.trk["turned"] = 1.2
					AudioManager.play_sfx("door_open", 0.02)
				elif float(q[1]) <= 0.0:
					trk["houses"].remove_at(i)
			if trk.has("turned"):
				trk["turned"] = float(trk["turned"]) - delta
				if float(trk["turned"]) <= 0.0:
					trk.erase("turned")
				move(e, Vector2.ZERO, delta)
				return true
		"mail_08":
			if e.state == e.State.CHASE:
				_mimic(e)
		"sleep_08":
			trk["open"] = e.state == e.State.RECOVER
	return false


## 応接室長: 3脚に分かれる
static func _split(e: Node2D) -> void:
	e._release_slot()
	e.state = e.State.CHASE
	e.trk["legs"] = minions(e, "minor_sofa", 3, maxi(1, e.current_hp / 3), 130.0)
	e.trk["first"] = -1.0
	e.modulate.a = 0.3


static func _legs(e: Node2D, delta: float) -> bool:
	var trk: Dictionary = e.trk
	var left := alive(trk["legs"])
	if left.is_empty():
		trk.erase("legs")
		e.modulate.a = 1.0
		e.current_hp = 0
		e._begin_death()
		return true
	if left.size() < 3:
		trk["first"] = 5.0 if float(trk["first"]) < 0.0 else float(trk["first"]) - delta
		if float(trk["first"]) <= 0.0:
			trk["first"] = -1.0
			var back := minions(e, "minor_sofa", 1, int(left[0].max_hp), 130.0)
			trk["legs"] = left + back
			e.combat_provider.hud.show_toast("椅子が1脚、戻ってきました。5秒以内に、残りも倒しましょう", Color("#ffb3a8"), 2.6)
	var c := Vector2.ZERO
	for o in left:
		c += o.global_position
	e.global_position = c / float(left.size())
	e.current_hp = maxi(1, mini(e.max_hp / 2, left.size() * int(left[0].max_hp)))
	show(e, delta, false)
	return true


## 代表番号: 鳴っている受話器を5本倒すと、幹が3秒開く
static func _phones(e: Node2D, delta: float) -> bool:
	var trk: Dictionary = e.trk
	if trk.has("open_left"):
		trk["open"] = true
		trk["open_left"] = float(trk["open_left"]) - delta
		say(e, "(幹が開いている)", 0.2)
		if float(trk["open_left"]) <= 0.0:
			trk.erase("open_left")
			trk["open"] = false
			trk["phones"] = minions(e, "minor_receiver", 5, maxi(1, e.max_hp / 40), 190.0)
		show(e, delta, false)
		return true
	if not trk.has("phones"):
		trk["phones"] = minions(e, "minor_receiver", 5, maxi(1, e.max_hp / 40), 190.0)
	elif alive(trk["phones"]).is_empty():
		trk["open_left"] = 3.0
		e._release_slot()
		e.state = e.State.CHASE
	return false


## 差出人不明: 主人公が前に使った技を、遅い動きでまねる
static func _mimic(e: Node2D) -> void:
	var last := String(e.combat_provider.features.deep.last_skill) if e.combat_provider.get("features") != null else ""
	if String(e.trk.get("mimic", "-")) == last or e.trk.has("p2") and int(float(e.trk["t2"]) / 5.0) % 2 == 0:
		return
	e.trk["mimic"] = last
	var way: Array = {"skill_01": ["tongue", "front", 190.0], "skill_02": ["radial", "self_circle", 170.0], "skill_03": ["charge", "line", 260.0]}.get(last, ["melee", "front", 130.0])
	e.mv = e.mv.duplicate()
	e.mv["style"] = way[0]
	e.mv["telegraph"] = way[1]
	e.attack_range = float(way[2])
	if e.visual != null:
		e.visual.mv = e.mv
		e.visual.attack_range = e.attack_range


# ---------------- 主の攻撃(弾と、地面の予告)
static func cast(e: Node2D, kind: String) -> bool:
	var h := hz(e)
	var me := at(e)
	var to := hero(e)
	var dir: Vector2 = e.attack_dir
	var a: int = e.attack_power
	var p2: bool = e.trk.has("p2")
	match kind:
		"tide":
			# 3本の波。どの波にも、すき間が1つある
			for w in range(3):
				var gap := randi_range(3, 9)
				for i in range(13):
					if absi(i - gap) > 1:
						h.add_shot2({"p": me + dir.orthogonal() * (float(i) - 6.0) * 44.0, "v": dir * 205.0, "dmg": a, "r": 19.0, "life": 3.0 + 1.05 * float(w), "wait": 0.05 + 1.05 * float(w), "text": "〜"})
				if p2:
					h.add_shot2({"p": me, "v": (to - me).normalized() * 170.0, "dmg": maxi(1, a / 2), "r": 14.0, "life": 4.0, "wait": 0.5 + 1.05 * float(w), "text": "○"})
		"phones":
			for i in range(4 if p2 else 3):
				h.add_drop(to + (Vector2.from_angle(randf() * TAU) * 60.0 if i > 0 else Vector2.ZERO), 62.0, 0.75 + 0.42 * float(i), a, 0, "phone_tree")
			if p2:
				var s := Vector2.from_angle(randf() * TAU)
				h.add_line(to - s * 260.0, to + s * 260.0, 28.0, 1.5, a)
		"heart":
			# 心音は2回ずつ。2回目の後が、近づく時
			h.add_wave(me, 330.0, 270.0, a)
			h.add_shot2({"p": me, "v": Vector2.ZERO, "dmg": 0, "r": 0.0, "life": 0.01})
			e.get_tree().create_timer(0.55, false).timeout.connect(func() -> void:
				if e.is_active():
					h.add_wave(at(e), 330.0, 270.0, a))
		"dark":
			h.add_patch(me, 210.0, 5.0, "dark", true, false)
			h.add_wave(me, 240.0, 240.0, a)
		"crowd":
			# 四方から押し寄せる。向かって1方向だけ、出口が空く
			var ex: Vector2 = [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN][randi() % 4]
			h.add_line(to - ex * 200.0, to + ex * 42.0, 330.0, 1.05, a)
			e.trk["hp_was"] = e.player_ref.current_hp
			if p2:
				_ring(e, to, 280.0, a, 12)
		"houses":
			var n := 3 if p2 else 1
			for i in range(n):
				var q := to + (Vector2.from_angle(randf() * TAU) * 150.0 if i > 0 else Vector2.ZERO)
				h.add_drop(q, 84.0, 1.0 + 0.45 * float(i), a, 0, "walking_house", func(p: Vector2) -> void:
					h.add_patch(p + Vector2(0, 40), 40.0, 6.0, "doorway", false, false)
					if e.is_active():
						e.trk["houses"] = e.trk.get("houses", []) + [[p + Vector2(0, 40), 6.0]])
			for i in range(3):
				h.add_shot2({"p": me, "v": dir.rotated((float(i) - 1.0) * 0.3) * 230.0, "dmg": maxi(1, a / 2), "r": 13.0, "life": 1.7, "text": "⚷"})
		"mist":
			for i in range(4):
				h.add_patch(me + dir * (70.0 + 62.0 * float(i)), 42.0 + 10.0 * float(i), 4.0, "mist", true, false)
			for i in range(5):
				h.add_shot2({"p": me + Vector2(0, -10), "v": dir.rotated((float(i) - 2.0) * 0.17) * 215.0, "dmg": a, "r": 17.0, "life": 1.5, "text": "白"})
			if p2:
				h.add_wave(me, 260.0, 230.0, a)
		"cloth":
			h.add_wave(me, 360.0, 260.0, a)
		"preface":
			var t := String(["まずはじめに", "そもそも", "本文の前に", "繰り返しになりますが"][randi() % 4])
			for i in range(t.length()):
				h.add_shot2({"p": me + Vector2(0, -20), "v": dir * 235.0, "dmg": a, "r": 16.0, "life": 1.8 + 0.16 * float(i), "wait": 0.16 * float(i), "text": t[i]})
			if p2:
				_ring(e, to, 270.0, a, 11)
		"rain3":
			for i in range(5):
				h.add_drop(to + Vector2.from_angle(randf() * TAU) * randf_range(0.0, 170.0), 58.0, 0.8 + 0.25 * float(i), a, 0, "sewn_envelope")
		_:
			return false
	return true


## 輪で囲む。必ず2つ分のすき間がある
static func _ring(e: Node2D, c: Vector2, r: float, dmg: int, n: int) -> void:
	var gap := randi() % n
	for i in range(n):
		if i == gap or i == (gap + 1) % n:
			continue
		var d := Vector2.from_angle(TAU * float(i) / float(n))
		hz(e).add_shot2({"p": c + d * r, "v": -d * 120.0, "dmg": dmg, "r": 16.0, "life": 2.9, "wait": 0.7, "text": "座" if e.enemy_id == "desert_08" else "文"})


static func on_finish(e: Node2D) -> void:
	var trk: Dictionary = e.trk
	match e.enemy_id:
		"ceiling_08":
			trk["foot"] = 1 - int(trk.get("foot", 0))
			if e.visual != null:
				e.visual.lean = 0.12 if int(trk["foot"]) == 0 else -0.12
		"desert_08":
			# 出口から出ると、かたまりがほどける
			if trk.has("hp_was") and e.player_ref.current_hp >= int(trk["hp_was"]) and randf() < 0.5:
				e.apply_stun(2.0)
				say(e, "(ほどけた)", 2.0)
		"valley_08":
			e._speech_text = "。"


# ================ 受けた時
static func modify(e: Node2D, amount: int, knockback: Vector2) -> int:
	var trk: Dictionary = e.trk
	if trk.has("fake"):
		return amount
	if not trk.has("big_kind"):
		return amount
	var heavy := bool(e.last_hit.get("heavy", false))
	var behind := knockback.length_squared() > 1.0 and (-knockback.normalized()).dot(e.facing) < -0.2
	match e.enemy_id:
		"seabed_07":
			if not bool(trk.get("open", false)):
				amount = maxi(1, amount / 3)
		"valley_07":
			amount *= 4      # 本物を当てれば、すぐに捕まる
		"sleep_07", "sleep_08":
			if bool(trk.get("open", false)):
				amount = int(float(amount) * 1.5)
		"iron_07":
			if heavy and not trk.has("torn"):
				_tear(e)
			elif not trk.has("torn"):
				amount = maxi(1, amount / 2)
		"parlor_08":
			if trk.has("legs"):
				return 0
		"receiver_08":
			amount = int(float(amount) * 1.8) if bool(trk.get("open", false)) else maxi(1, amount / 4)
		"ear_07":
			trk.erase("fled")
		"sewn_08":
			# 横腹の縫い目に4回当てると、口が開いて3秒動かない
			if absf(knockback.normalized().dot(e.facing)) < 0.75 and not e.is_stunned():
				trk["seam"] = int(trk.get("seam", 0)) + 1
				say(e, "縫い目 %d/4" % int(trk["seam"]), 0.9)
				if int(trk["seam"]) >= 4:
					trk["seam"] = 0
					e._stun_timer = 3.0
					e._release_slot()
					e.state = e.State.CHASE
					say(e, "(口が開いた)", 3.0)
		"iron_08":
			if behind and e.state == e.State.WINDUP:
				e._release_slot()
				e.state = e.State.RECOVER
				e._state_timer = 1.8
				say(e, "(瓶が外れた)", 1.8)
	if String(trk["big_kind"]) == "boss" and amount >= e.current_hp and e.enemy_id == "parlor_08" and not trk.has("p2"):
		return maxi(1, e.current_hp - 1)
	return amount


static func on_death(e: Node2D) -> void:
	if e.trk.has("fake") and is_instance_valid(e.trk.get("lead")) and e.trk["lead"].is_active():
		say(e.trk["lead"], "(それは、正しいほうです)", 1.4)
	for k in ["copies", "phones", "legs"]:
		for o in alive(e.trk.get(k, [])):
			o.deactivate()
	if e.visual != null:
		e.visual.position = Vector2.ZERO
