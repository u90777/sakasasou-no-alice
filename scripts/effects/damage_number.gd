extends Node2D
## 飛び出すダメージ数字（通常・弱点・会心・回復・被弾で形と色を区別）。
## プールで使い回すため、生成・破棄の負荷を出さない。

const FMT := preload("res://scripts/systems/fmt.gd")

var _label: Label
var _vel: Vector2 = Vector2.ZERO
var _timer: float = 0.0
var _duration: float = 0.72
var _active: bool = false


func _ready() -> void:
	z_index = 40
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.position = Vector2(-60, -18)
	_label.custom_minimum_size = Vector2(120, 36)
	_label.add_theme_constant_override("outline_size", 6)
	_label.add_theme_color_override("font_outline_color", Color("#1d1a26"))
	add_child(_label)
	visible = false
	set_process(false)


func show_number(pos: Vector2, amount: int, kind: String) -> void:
	global_position = pos + Vector2(randf_range(-14.0, 14.0), randf_range(-6.0, 6.0))
	_vel = Vector2(randf_range(-28.0, 28.0), -110.0)
	_timer = _duration
	_active = true
	visible = true
	set_process(true)
	scale = Vector2(1.35, 1.35)

	match kind:
		"weakness":
			_label.text = "★%s!" % FMT.num(amount)
			_label.add_theme_font_size_override("font_size", 23)
			_label.add_theme_color_override("font_color", Color("#ffd34d"))
			scale = Vector2(1.7, 1.7)
		"crit":
			_label.text = "%s!" % FMT.num(amount)
			_label.add_theme_font_size_override("font_size", 21)
			_label.add_theme_color_override("font_color", Color("#ff9e44"))
		"heal":
			_label.text = "+%s" % FMT.num(amount)
			_label.add_theme_font_size_override("font_size", 21)
			_label.add_theme_color_override("font_color", Color("#8be28b"))
		"player_hurt":
			_label.text = "-%s" % FMT.num(amount)
			_label.add_theme_font_size_override("font_size", 24)
			_label.add_theme_color_override("font_color", Color("#ff6b72"))
		_:
			_label.text = FMT.num(amount)
			_label.add_theme_font_size_override("font_size", 17)
			_label.add_theme_color_override("font_color", Color("#ffffff"))


## 「ひらり」「くずし!」などの短い文字
func show_word(pos: Vector2, text: String, col: Color) -> void:
	global_position = pos
	_vel = Vector2(0, -70.0)
	_timer = 0.95
	_active = true
	visible = true
	set_process(true)
	scale = Vector2(1.5, 1.5)
	_label.text = text
	_label.add_theme_font_size_override("font_size", 28)
	_label.add_theme_color_override("font_color", col)


func _process(delta: float) -> void:
	if not _active:
		return
	_timer -= delta
	scale = scale.move_toward(Vector2.ONE, delta * 5.0)
	_vel.y += 240.0 * delta
	global_position += _vel * delta
	modulate.a = clampf(_timer / 0.25, 0.0, 1.0)
	if _timer <= 0.0:
		_active = false
		visible = false
		set_process(false)


func is_active() -> bool:
	return _active
