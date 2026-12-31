extends Node2D
## 身代わりの外套。敵がねらう相手として振る舞うだけで、傷つかない。

var is_dead: bool = false
var in_safe_zone: bool = false
var body_scale: float = 1.0
var facing: Vector2 = Vector2.DOWN
var hits: int = 0


func take_damage(_amount: int) -> void:
	hits += 1


func apply_slow(_sec: float) -> void:
	pass


func shove(_v: Vector2, _sec: float) -> void:
	pass
