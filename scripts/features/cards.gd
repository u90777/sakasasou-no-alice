extends RefCounted
## 規則の変わる札遊び(段階8)の決まりだけ。画面は deep_pages.gd。賭け金はない。
## 札は {n: 1〜7, c: 0赤 1青 2黄}。5回のうち3回取ると勝ち。勝った人が規則を1つ足し、5つを超えると古いものから消える。

const C := preload("res://scripts/systems/content.gd")
const COLORS := ["赤", "青", "黄"]

var hands: Array = [[], []]      # 0 あなた / 1 相手
var won: Array = [0, 0]
var lead: int = 0                # 先に出す人
var turn: int = 0                # 何回目か(0〜4)
var table: Array = [null, null]
var last: Array = [null, null]   # 前の回に出した札
var floor_card: Array = [null, null]   # 床に置いた札
var log_lines: Array = []
var small_next: bool = false
var peeked: bool = false
var undo_left: bool = false
var over: int = -1               # 勝った人。-1 なら続いている
var rules: Array = []
var rng := RandomNumberGenerator.new()


static func all_rules() -> Array:
	return C.dict("card_game.json").get("extra_rules", [])


static func rule_text(id: String) -> String:
	for r in all_rules():
		if String(r["id"]) == id:
			return String(r["text"])
	return ""


func has(id: String) -> bool:
	return rules.has(id)


func start(p_rules: Array, p_seed: int = -1) -> void:
	if p_seed >= 0:
		rng.seed = p_seed
	else:
		rng.randomize()
	rules = p_rules.duplicate()
	var deck := []
	for c in range(3):
		for n in range(1, 8):
			deck.append({"n": n, "c": c})
	for i in range(deck.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: Variant = deck[i]
		deck[i] = deck[j]
		deck[j] = t
	hands = [deck.slice(0, 5), deck.slice(5, 10)]
	won = [0, 0]
	lead = rng.randi() % 2
	turn = 0
	table = [null, null]
	last = [null, null]
	floor_card = [null, null]
	log_lines = []
	small_next = has("rule_01")
	peeked = false
	undo_left = has("rule_10")
	over = -1
	if has("rule_07"):
		# 手札を1枚ずつ、床に置く。床の札は、最後の回に使える(手札は5枚のまま足す)
		for w in range(2):
			hands[w].append(deck[10 + w])
	if lead == 1:
		_enemy_play()


func color_of(card: Dictionary) -> int:
	var c := int(card["c"])
	return 1 if has("rule_02") and c == 0 else c


## 出した札の強さ
func power(who: int, card: Dictionary) -> int:
	var n := int(card["n"])
	if has("rule_03") and n == 4:
		n = 0
	if has("rule_05") and last[who] != null and color_of(last[who]) == color_of(card):
		n += 1
	if has("rule_09") and table[0] != null and table[1] != null and color_of(table[0]) != color_of(table[1]):
		n += 2
	return n


func put_floor(i: int) -> void:
	if not has("rule_07") or floor_card[0] != null or i < 0 or i >= hands[0].size():
		return
	floor_card[0] = hands[0].pop_at(i)
	hands[1].sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["n"]) < int(b["n"]))
	floor_card[1] = hands[1].pop_front()


func must_floor() -> bool:
	return has("rule_07") and floor_card[0] == null and over < 0


func peek() -> Dictionary:
	if not has("rule_04") or peeked or hands[1].is_empty():
		return {}
	peeked = true
	return hands[1][rng.randi() % hands[1].size()]


func _enemy_play() -> void:
	var h: Array = hands[1]
	var best := 0
	if table[0] == null:
		best = rng.randi() % h.size()
	else:
		# 勝てる札のうち、いちばん弱い札。なければ、いちばん惜しくない札
		var bv := 999
		for i in range(h.size()):
			table[1] = h[i]
			var w := _winner(1 - lead if table[0] == null else lead)
			var v := int(h[i]["n"]) + (0 if w == 1 else 100)
			if w != 1 and small_next:
				v = 200 - int(h[i]["n"])
			if v < bv:
				bv = v
				best = i
		table[1] = null
	table[1] = h.pop_at(best)


func _winner(first: int) -> int:
	var a := power(0, table[0])
	var b := power(1, table[1])
	if a == b:
		return first
	var hi := 0 if a > b else 1
	return 1 - hi if small_next else hi


## あなたが札を出す。true なら、この回が決まった
func play(i: int) -> bool:
	if over >= 0 or i < 0 or i >= hands[0].size() or must_floor():
		return false
	table[0] = hands[0].pop_at(i)
	if table[1] == null:
		_enemy_play()
	return true


## 出した札を引っ込める(相手の札は、そのまま)
func undo() -> bool:
	if not undo_left or table[0] == null:
		return false
	undo_left = false
	hands[0].append(table[0])
	table[0] = null
	return true


## 回を決めて、次へ
func settle() -> int:
	var w := _winner(lead)
	won[w] = int(won[w]) + 1
	log_lines.append("%d回目: あなた %s(%d) / 相手 %s(%d) → %s" % [turn + 1, name_of(table[0]), power(0, table[0]), name_of(table[1]), power(1, table[1]), "あなた" if w == 0 else "相手"])
	lead = w
	if has("rule_08"):
		for x in range(2):
			if int(table[x]["n"]) == 7 and int(table[1 - x]["n"]) != 7:
				lead = x
	last = table.duplicate()
	table = [null, null]
	small_next = false
	turn += 1
	if turn >= 5 or int(won[0]) >= 3 or int(won[1]) >= 3:
		over = 0 if int(won[0]) > int(won[1]) else 1
	elif lead == 1:
		_enemy_play()
	return w


static func name_of(c: Variant) -> String:
	return "" if c == null else "%s%d" % [COLORS[int(c["c"])], int(c["n"])]


## 相手が先に出した札を見せるか。「最後の札は、裏のまま出す」の時は見せない
func enemy_shown() -> String:
	if table[1] == null:
		return ""
	return "裏のままの札" if has("rule_06") and turn == 4 and table[0] == null else name_of(table[1])


## 勝った人が規則を1つ足す
static func add_rule(list: Array, id: String) -> Array:
	var out := list.duplicate()
	if not out.has(id):
		out.append(id)
	while out.size() > 5:
		out.pop_front()
	return out
