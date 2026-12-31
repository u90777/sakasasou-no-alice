extends Node2D
## 主人公の周囲の区画だけを少しずつ読み込み、離れた区画は消さずに使い回す管理ノード。
## 歩く速さの2.5倍で走り続けてもフレームが止まらず、メモリーも増え続けない設計。

signal landmark_discovered(landmark_name: String, world_pos: Vector2)

const CHUNK_SCRIPT := preload("res://scripts/world/world_chunk.gd")
const VIEW_RADIUS_CHUNKS := 3         # 7x7 = 49区画（2.5倍速でも十分先読みできる）
const POOL_SIZE := 64
const MAX_CHUNKS_PER_FRAME := 1       # 少しずつ作って画面の一瞬の停止を防ぐ
const LANDMARK_DISCOVER_RADIUS := 230.0

var layout: RefCounted
var world_origin: Vector2 = Vector2.ZERO
var visited_landmarks: Dictionary = {}  # key -> world_pos

var _pool: Array[Node2D] = []
var _active: Dictionary = {}            # Vector2i -> WorldChunk
var _pending_queue: Array[Vector2i] = []
var _time: float = 0.0
var _pending_set: Dictionary = {}
var _last_center_chunk: Vector2i = Vector2i(999999, 999999)


func _ready() -> void:
	z_index = -10
	for i in range(POOL_SIZE):
		var c := CHUNK_SCRIPT.new()
		c.name = "Chunk_%02d" % i
		add_child(c)
		_pool.append(c)


func setup(p_layout: RefCounted) -> void:
	layout = p_layout
	_last_center_chunk = Vector2i(999999, 999999)


func force_rebuild_all(player_world_pos: Vector2, p_world_origin: Vector2) -> void:
	world_origin = p_world_origin
	for key in _active.keys():
		_active[key].deactivate()
	_active.clear()
	_pending_queue.clear()
	_pending_set.clear()
	_last_center_chunk = Vector2i(999999, 999999)
	update_around(player_world_pos, p_world_origin, true)


func shift_origin(offset: Vector2, new_world_origin: Vector2) -> void:
	world_origin = new_world_origin
	for c in _active.values():
		c.position += offset


func update_around(player_world_pos: Vector2, p_world_origin: Vector2, immediate: bool = false) -> void:
	if layout == null:
		return
	world_origin = p_world_origin

	var csize := float(layout.chunk_px)
	var center := Vector2i(int(floor(player_world_pos.x / csize)), int(floor(player_world_pos.y / csize)))

	if center != _last_center_chunk:
		_last_center_chunk = center
		_recycle_far_chunks(center)
		_enqueue_needed_chunks(center)

	# 少しずつ生成（初回や瞬間移動直後だけ一括生成して空白を見せない）
	var budget := 49 if immediate else MAX_CHUNKS_PER_FRAME
	var built := 0
	while built < budget and not _pending_queue.is_empty():
		var coord: Vector2i = _pending_queue.pop_front()
		_pending_set.erase(coord)
		if _active.has(coord):
			continue
		if maxi(absi(coord.x - center.x), absi(coord.y - center.y)) > VIEW_RADIUS_CHUNKS:
			continue
		var slot := _acquire_chunk()
		if slot == null:
			break
		slot.configure(coord.x, coord.y, layout, world_origin, visited_landmarks)
		_active[coord] = slot
		built += 1

	_check_landmark_discovery(player_world_pos)
	_time += get_process_delta_time()
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var c: Node2D = _active.get(center + Vector2i(dx, dy), null)
			if c != null:
				c.animate(_time, player_world_pos - Vector2(c.chunk_coord) * csize)


func get_active_chunk_count() -> int:
	return _active.size()


func get_pool_size() -> int:
	return _pool.size()


func get_chunk(coord: Vector2i) -> Node2D:
	return _active.get(coord, null)


func _recycle_far_chunks(center: Vector2i) -> void:
	var to_remove: Array[Vector2i] = []
	for coord in _active.keys():
		if maxi(absi(coord.x - center.x), absi(coord.y - center.y)) > VIEW_RADIUS_CHUNKS + 1:
			to_remove.append(coord)
	for coord in to_remove:
		_active[coord].deactivate()
		_active.erase(coord)


func _enqueue_needed_chunks(center: Vector2i) -> void:
	var newly_needed: Array[Vector2i] = []
	for dy in range(-VIEW_RADIUS_CHUNKS, VIEW_RADIUS_CHUNKS + 1):
		for dx in range(-VIEW_RADIUS_CHUNKS, VIEW_RADIUS_CHUNKS + 1):
			var coord := Vector2i(center.x + dx, center.y + dy)
			if not _active.has(coord) and not _pending_set.has(coord):
				newly_needed.append(coord)
				_pending_set[coord] = true

	# 主人公に近い区画から優先して並べる
	newly_needed.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da := (a - center).length_squared()
		var db := (b - center).length_squared()
		return da < db
	)
	for coord in newly_needed:
		_pending_queue.append(coord)


func _acquire_chunk() -> Node2D:
	for c in _pool:
		if not c.is_configured:
			return c
	return null


func _check_landmark_discovery(player_world_pos: Vector2) -> void:
	for c in _active.values():
		var lm: Dictionary = c.landmark_info
		if lm.is_empty():
			continue
		var key := String(lm["key"])
		if visited_landmarks.has(key):
			continue
		var lm_world: Vector2 = lm["world_pos"]
		if player_world_pos.distance_to(lm_world) <= LANDMARK_DISCOVER_RADIUS:
			visited_landmarks[key] = lm_world
			c.mark_landmark_visited()
			AudioManager.play_sfx("landmark_found", 0.0)
			landmark_discovered.emit(String(lm["name"]), lm_world)


func get_active_coords() -> Array:
	return _active.keys()


func redraw_all() -> void:
	for c in _active.values():
		c.queue_redraw()


## 条件に合う区画だけを、その場で作り直す(照明やページめくり)。地面はゆっくり入れ替わる。
func rebuild_where(filter: Callable) -> int:
	var n := 0
	for coord in _active.keys():
		if filter.call(coord):
			var c: Node2D = _active[coord]
			c.fade_from_current()
			c.configure(coord.x, coord.y, layout, world_origin, visited_landmarks)
			n += 1
	return n
