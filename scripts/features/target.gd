extends Node2D
## 出来事の的(渡る椅子、落ちた皿)。敵と同じように攻撃が当たるが、襲ってはこない。

signal broken(target: Node2D)

const C := preload("res://scripts/systems/content.gd")

var hp: int = 1
var kind: String = ""
var velocity: Vector2 = Vector2.ZERO
var life: float = 60.0
var size_px: float = 84.0
var tex: Texture2D
var alive: bool = true
var _t: float = 0.0


func setup(p_kind: String, tex_name: String, world_pos: Vector2, p_hp: int, vel: Vector2 = Vector2.ZERO, p_life: float = 60.0) -> void:
	kind = p_kind
	tex = C.tex(tex_name)
	position = world_pos
	hp = p_hp
	velocity = vel
	life = p_life


func take_damage(amount: int, _kb: Vector2 = Vector2.ZERO, _weak: bool = false, _crit: bool = false) -> void:
	if not alive:
		return
	hp -= amount
	if hp <= 0:
		alive = false
		broken.emit(self)
		queue_free()


func _process(delta: float) -> void:
	_t += delta
	position += velocity * delta
	life -= delta
	if life <= 0.0:
		alive = false
		queue_free()
	queue_redraw()


func _draw() -> void:
	draw_set_transform(Vector2(0, 4), 0.0, Vector2(1, 0.4))
	draw_circle(Vector2.ZERO, size_px * 0.32, Color(0.1, 0.09, 0.14, 0.3))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if tex != null:
		var hop := absf(sin(_t * 8.0)) * 10.0 if velocity.length() > 1.0 else 0.0
		draw_texture_rect(tex, Rect2(-size_px * 0.5, -size_px * 0.85 - hop, size_px, size_px), false)
	draw_arc(Vector2(0, 2), size_px * 0.36, 0.0, TAU, 24, Color("#ffd34d", 0.8), 2.5)
