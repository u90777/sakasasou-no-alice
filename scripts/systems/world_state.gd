extends RefCounted
## 主人公の強さ以外で、保存する記録をまとめる。場所、依頼、街、物語、集めた物など。
## 新しい項目は defaults() に足すだけでよい。古い記録に無い項目は、最初の値で補う。

var d: Dictionary = {}


func _init() -> void:
	d = defaults()


static func defaults() -> Dictionary:
	return {
		"name": "アリス",
		"appearance": {},
		"pos": [0.0, 60.0],
		"respawn": [0.0, 60.0],
		"landmarks": {}, "doors": {}, "cells": {}, "spheres": {},
		"part": 0, "part_count": 0, "part_time": 0.0, "weather": 0,
		"drink": "", "drink_left": 0.0,
		"quests": {}, "quests_done": {},
		"daily": {"last_day": 0, "cards": 0, "serial": 0, "active": [], "done": 0},
		"lost_carry": [], "lost_done": {}, "gift": "",
		"story": {}, "heard": {}, "met": {}, "last_line": {}, "talk_turn": {}, "chapter2_part": -1,
		"bonds": {"nemu": 0, "kado": 0, "yoru": 0}, "party": [], "bond_seen": {},
		"kills": {}, "total_kills": 0, "gear_log": {},
		"notices": {}, "notice_spots": {}, "night_flips": {},
		"past_selves": [], "familiar": {},
		"recordings": [], "tickets": -1, "judge_wins": 0, "judge_best": 0.0,
		"tutorial": 0, "play_seconds": 0.0, "session_seconds": 0.0, "callbacks": [], "used_spots": {},
		# 段階7
		"weather_t": 0.0, "hidden_open": false, "last_point": false, "fish": {}, "gather": {}, "pity": {}, "tools": {}, "furniture": {}, "half": false,
		"buffs": {}, "bait": "", "pets": {}, "pet": "", "heads": {}, "head": "", "titles": {}, "title": "", "radio": {}, "tune": "", "photos": [], "outfit": {},
		"swap": "", "signs": {}, "back_wait": {}, "foes": {}, "milestones": {}, "marks": {}, "fight_pos": [0.0, 60.0], "ignored_calls": 0, "questions": {}, "rooms_seen": {}, "told": {},
		# 段階8
		"depth": 0, "depth_open": 1, "depth_kills": 0, "coins": 0, "words_sold": {}, "paths": {}, "big_next": {}, "big_best": {},
		"keys": {}, "keys_opened": {}, "talks": {}, "talk_spot": {}, "talks_done": 0,
		"maze_bag": [], "maze_best": 0, "maze_clears": 0, "cards": {"won": 0, "lost": 0, "rules": {}},
		"home": {"items": {}, "floor": 0, "wall": 0, "night": false, "door": "", "savings": 0, "lot_day": -1, "letters": 0, "letter_kills": 0},
		# 段階9
		"answered": false, "leaf": false, "laters": 0, "said": {}, "heard4": {}, "heard9": {}, "marks9": {}, "walked": 0.0, "ach": {}, "walks": 0,
		"guild": {"on": false, "name": "", "crest": "crest_a", "color": 0, "kills": 0, "gifts": [], "help_part": -1},
		"hired": {}, "hired_kills": 0, "fest": {"on": false, "n": 0, "theme": 0, "lamps": 0}, "race": {"won": 0, "lost": 0, "run": 0, "hunt": 0},
		"stairs": {"quiet": 0, "fought": 0}, "dust_hold": 0, "trades": 0,
		# 段階10
		"arena": {"order": [], "pillars": 1, "got": {}, "wins": 0, "best": 100, "first": false},
		"council": {"side": -1, "plots": {}, "kills": {}, "t": 0.0, "taken": 0, "goal": false, "won": 0, "wares": {}},
		# 段階11
		"rep": {"pt": {}, "extra": {}, "tickets": 0, "played": 0.0, "ins": {}},
		"garden": {"beds": [], "seeds": {}, "done": {}, "at": 0.0},
		"maps": {"hold": [], "serial": 0, "miss": 0, "dug": 0, "got": {}},
		"tie": {"who": "", "kind": "", "count": 0, "ever": {}, "gift": "", "talked": {}, "t": 0.0, "mail": [], "sent": 0, "read": 0},
		# 名所めぐり: 見た名所(絵の名前)、そろえたエリア
		"sights": {}, "sight_areas": {}, "heard_kills": 0,
		"idle": {"at": 0.0, "carry": 0.0, "got": 0},
	}


func to_dict() -> Dictionary:
	return d.duplicate(true)


func from_dict(src: Dictionary) -> void:
	d = defaults()
	_merge(d, src)


static func _merge(dst: Dictionary, src: Dictionary) -> void:
	for k in src.keys():
		var v: Variant = src[k]
		if not dst.has(k):
			dst[k] = v.duplicate(true) if (v is Dictionary or v is Array) else v
			continue
		var cur: Variant = dst[k]
		if cur is Dictionary:
			if v is Dictionary:
				_merge(cur, v)
		elif cur is Array:
			if v is Array:
				dst[k] = v.duplicate(true)
		elif (cur is int or cur is float) and (v is int or v is float):
			dst[k] = int(v) if cur is int else float(v)
		elif typeof(cur) == typeof(v):
			dst[k] = v


func vec(key: String) -> Vector2:
	var a: Array = d.get(key, [0, 0])
	return Vector2(float(a[0]), float(a[1])) if a.size() >= 2 else Vector2.ZERO


func set_vec(key: String, v: Vector2) -> void:
	d[key] = [v.x, v.y]


func bump(group: String, key: String, n: int = 1) -> int:
	var g: Dictionary = d[group]
	g[key] = int(g.get(key, 0)) + n
	return int(g[key])


func has(group: String, key: String) -> bool:
	return d[group].has(key)


func bond_level(who: String) -> int:
	return bond_level_for(int(d["bonds"].get(who, 0)))


static func bond_level_for(points: int) -> int:
	var steps: Array = preload("res://scripts/systems/content.gd").cfg("companion/bond_points", [0, 40, 140, 360, 800])
	var lv := 0
	for s in steps:
		if points >= int(s):
			lv += 1
	return clampi(lv, 1, 5)
