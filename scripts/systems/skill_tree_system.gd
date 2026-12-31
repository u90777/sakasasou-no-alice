extends RefCounted
## 段階3の「技の樹」（10個の節・22本の枝、下向きに伸びる逆さの樹）の計算・検証モジュール。
## 各枝の効果を小さな部品として独立定義し、レベル20(19点)で1点だけ足りない構造と無料振り直しを保証する。
## ※元になった図形の固有名や説明は一切画面に出さない。

# 画面上の配置（正規化座標 0..1：節1が一番上、育てるほど下へ伸びる逆さの樹）
# 真ん中の穴（節2・3・4・5・6・7の間）は見た目だけ置き、説明は出さない
const NODE_POSITIONS: Dictionary = {
	1:  Vector2(0.50, 0.08),  # 足元（開始点・一番上）
	2:  Vector2(0.24, 0.24),  # 強斬り
	3:  Vector2(0.76, 0.24),  # 回転斬り
	4:  Vector2(0.50, 0.34),  # 突進
	5:  Vector2(0.50, 0.54),  # 牛乳
	6:  Vector2(0.24, 0.54),  # 強斬りの枝
	7:  Vector2(0.76, 0.54),  # 牛乳の枝
	8:  Vector2(0.28, 0.74),  # 回転斬りの枝
	9:  Vector2(0.72, 0.74),  # 突進の枝
	10: Vector2(0.50, 0.91),  # 根元（一番下）
}
const CENTER_HOLE_POS := Vector2(0.50, 0.44)

const BRANCH_NODE_IDS: Array[int] = [6, 7, 8, 9]


static func get_total_points_for_level(level: int) -> int:
	# Lv.1 = 0点、レベルが上がるたびに1点（Lv.20で19点。全10節×2=20点に対し1点だけ足りない）。21からは、代わりに強化の点がもらえる（rebirth.gd）
	return clampi(level - 1, 0, 19)


static func get_spent_points(player_state: RefCounted) -> int:
	if player_state == null:
		return 0
	var total := 0
	for k in player_state.skill_ranks.keys():
		total += int(player_state.skill_ranks[k])
	return total


static func get_available_points(player_state: RefCounted) -> int:
	if player_state == null:
		return 0
	return maxi(0, get_total_points_for_level(player_state.level) + int(player_state.get("bonus_points")) - get_spent_points(player_state))


static func is_branch_node(node_id: int) -> bool:
	return BRANCH_NODE_IDS.has(node_id)


static func get_neighbors(node_id: int, game_data: Node) -> Array[int]:
	var out: Array[int] = []
	var links: Array = game_data.skill_tree_data.get("links", [])
	for pair in links:
		if pair is Array and pair.size() >= 2:
			var a: int = int(pair[0])
			var b: int = int(pair[1])
			if a == node_id and not out.has(b):
				out.append(b)
			elif b == node_id and not out.has(a):
				out.append(a)
	return out


static func can_invest(node_id: int, player_state: RefCounted, game_data: Node) -> bool:
	if player_state == null or not game_data.skill_tree_nodes_by_id.has(node_id):
		return false
	if get_available_points(player_state) <= 0:
		return false
	var cur_rank: int = int(player_state.skill_ranks.get(node_id, 0))
	if cur_rank >= 2:
		return false
	if node_id == 1:
		return true
	# すでに1段階でも取った節なら2段階目を取れる
	if cur_rank >= 1:
		return true
	# そうでなければ、道でつながった隣接節のいずれかが1段階以上であること
	for nb in get_neighbors(node_id, game_data):
		if int(player_state.skill_ranks.get(nb, 0)) >= 1:
			return true
	return false


static func invest(node_id: int, player_state: RefCounted, game_data: Node, branch_choice: int = -1) -> bool:
	if not can_invest(node_id, player_state, game_data):
		return false
	var cur_rank: int = int(player_state.skill_ranks.get(node_id, 0))
	if is_branch_node(node_id) and cur_rank == 0:
		if branch_choice != 0 and branch_choice != 1:
			return false
		player_state.skill_branches[node_id] = branch_choice
	player_state.skill_ranks[node_id] = cur_rank + 1
	player_state.tree_order.append(node_id)
	player_state.equipment_changed.emit("skill_tree")
	player_state.state_changed.emit()
	return true


static func respec_free(player_state: RefCounted) -> void:
	if player_state == null:
		return
	player_state.skill_ranks.clear()
	player_state.skill_branches.clear()
	player_state.tree_order.clear()
	player_state.plans.erase(player_state.job)   # 自分で振り直したら、前の順は使わない
	player_state.equipment_changed.emit("skill_tree")
	player_state.state_changed.emit()


# 現在の技の樹から全8枝・全パッシブの戦闘パラメータを集約する（各節ごとに独立した小さな部品）
static func evaluate_modifiers(player_state: RefCounted) -> Dictionary:
	var r: Dictionary = player_state.skill_ranks if player_state != null else {}
	var b: Dictionary = player_state.skill_branches if player_state != null else {}

	var r1: int = int(r.get(1, 0))
	var r2: int = int(r.get(2, 0))
	var r3: int = int(r.get(3, 0))
	var r4: int = int(r.get(4, 0))
	var r5: int = int(r.get(5, 0))
	var r6: int = int(r.get(6, 0))
	var r7: int = int(r.get(7, 0))
	var r8: int = int(r.get(8, 0))
	var r9: int = int(r.get(9, 0))
	var r10: int = int(r.get(10, 0))

	# 節6（強斬りの枝）: 0=通過(縦に長い範囲), 1=警報(敵を1秒/1.5秒止める)
	var strong_reach_mult: float = 1.0
	var strong_stun_sec: float = 0.0
	if r6 >= 1:
		var ch6: int = int(b.get(6, 0))
		if ch6 == 0:
			strong_reach_mult = 1.5 if r6 == 1 else 2.25
		else:
			strong_stun_sec = 1.0 if r6 == 1 else 1.5

	# 節7（牛乳の枝）: 0=特濃(回復後3秒/4.5秒被ダメ半分), 1=こぼす(足元に回復水たまり5秒/7.5秒)
	var milk_shield_sec: float = 0.0
	var milk_puddle_sec: float = 0.0
	if r7 >= 1:
		var ch7: int = int(b.get(7, 0))
		if ch7 == 0:
			milk_shield_sec = 3.0 if r7 == 1 else 4.5
		else:
			milk_puddle_sec = 5.0 if r7 == 1 else 7.5

	# 節8（回転斬りの枝）: 0=大皿(範囲1.4倍/1.6倍), 1=おかわり(1秒後に0.5倍/1.0倍でもう一度回る)
	var spin_radius_mult: float = 1.0
	var spin_encore_mult: float = 0.0
	if r8 >= 1:
		var ch8: int = int(b.get(8, 0))
		if ch8 == 0:
			spin_radius_mult = 1.4 if r8 == 1 else 1.6
		else:
			spin_encore_mult = 0.5 if r8 == 1 else 1.0

	# 節9（突進の枝）: 0=長い廊下(距離1.5倍、rank2で0.5秒止め), 1=曲がり角(2回/3回連続使用)
	var dash_distance_mult: float = 1.0
	var dash_stun_sec: float = 0.0
	var dash_max_charges: int = 1
	if r9 >= 1:
		var ch9: int = int(b.get(9, 0))
		if ch9 == 0:
			dash_distance_mult = 1.5
			if r9 >= 2:
				dash_stun_sec = 0.5
		else:
			dash_max_charges = 2 if r9 == 1 else 3

	return {
		"max_hp_pct": float(r1) * 5.0,                 # 節1: +5% / +10%
		"skill_01_mult": 1.0 + float(r2) * 0.25,       # 節2: +25% / +50%
		"skill_02_mult": 1.0 + float(r3) * 0.25,       # 節3: +25% / +50%
		"skill_03_mult": 1.0 + float(r4) * 0.25,       # 節4: +25% / +50%
		"skill_04_heal_mult": 1.0 + float(r5) * 0.25,  # 節5: +25% / +50%
		"strong_reach_mult": strong_reach_mult,
		"strong_stun_sec": strong_stun_sec,
		"milk_shield_sec": milk_shield_sec,
		"milk_puddle_sec": milk_puddle_sec,
		"spin_radius_mult": spin_radius_mult,
		"spin_encore_mult": spin_encore_mult,
		"dash_distance_mult": dash_distance_mult,
		"dash_stun_sec": dash_stun_sec,
		"dash_max_charges": dash_max_charges,
		"all_cooldown_pct": float(r10) * 10.0,         # 節10: -10% / -20%
	}
