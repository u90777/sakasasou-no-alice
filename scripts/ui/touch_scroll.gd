extends Node
## 指で動かしやすいスクロール。棒を太くし、ボタンや行の上からなぞっても動くようにする。
## 使い方: TOUCH_SCROLL.attach(scroll)

const DRAG_PX := 14.0       # これより動いたら、押したのではなく、なぞったとみなす

var _sc: ScrollContainer
var _id: int = -1
var _from := Vector2.ZERO
var _base: float = 0.0
var _drag: bool = false
var _speed: float = 0.0
var _last_y: float = 0.0
var _last_ms: int = 0


static func attach(sc: ScrollContainer, width: float = 40.0) -> void:
	var n: Node = (load("res://scripts/ui/touch_scroll.gd") as GDScript).new()
	n._sc = sc
	n.name = "TouchScroll"
	sc.add_child(n, false, Node.INTERNAL_MODE_BACK)
	sc.scroll_deadzone = 1000000   # 二重に動かないように、元からある指の動きは使わない
	var bar := sc.get_v_scroll_bar()
	bar.custom_minimum_size.x = width
	var bg := _box(Color("#2a2336"), Color("#574c66"), 0.0)
	bg.content_margin_left = width * 0.5 + 3.0    # この分だけ、中身が棒の左に収まる
	bg.content_margin_right = width * 0.5 + 3.0
	bar.add_theme_stylebox_override("scroll", bg)
	bar.add_theme_stylebox_override("scroll_focus", bg)
	bar.add_theme_stylebox_override("grabber", _box(Color("#b8935a"), Color("#f2d08a"), 36.0))
	bar.add_theme_stylebox_override("grabber_highlight", _box(Color("#c9a567"), Color("#ffe7a8"), 36.0))
	bar.add_theme_stylebox_override("grabber_pressed", _box(Color("#ffd34d"), Color("#fff6e0"), 36.0))


static func _box(bg: Color, line: Color, half: float) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = line
	s.set_border_width_all(2)
	s.set_corner_radius_all(10)
	s.content_margin_top = half      # つまみは、短くても72pxある
	s.content_margin_bottom = half
	return s


func _input(ev: InputEvent) -> void:
	if not (ev is InputEventScreenTouch or ev is InputEventScreenDrag) or not _sc.is_visible_in_tree():
		return
	if ev is InputEventScreenTouch:
		if ev.pressed and _id < 0:
			var bar := _sc.get_v_scroll_bar()
			var p: Vector2 = ev.position
			_speed = 0.0
			if not bar.visible or not _sc.get_global_rect().has_point(p) or bar.get_global_rect().has_point(p) or _covered(p):
				return
			_id = ev.index
			_from = p
			_base = _sc.scroll_vertical
			_drag = false
			_last_y = p.y
			_last_ms = Time.get_ticks_msec()
		elif not ev.pressed and ev.index == _id:
			_id = -1
			if _drag:
				_sc.propagate_notification(Control.NOTIFICATION_SCROLL_END)
				if Time.get_ticks_msec() - _last_ms > 90:
					_speed = 0.0
			_drag = false
	elif ev.index == _id:
		var d: Vector2 = ev.position - _from
		if not _drag:
			if absf(d.x) > DRAG_PX and absf(d.x) > absf(d.y):
				_id = -1      # 横に動かしている(音量のつまみなど)
				return
			if absf(d.y) <= DRAG_PX:
				return
			_drag = true
			_from.y += signf(d.y) * DRAG_PX
			_sc.propagate_notification(Control.NOTIFICATION_SCROLL_BEGIN)   # 押しかけていたボタンを、取り消す
		_sc.scroll_vertical = int(_base - (ev.position.y - _from.y))
		var now := Time.get_ticks_msec()
		var dt := maxf(0.001, float(now - _last_ms) / 1000.0)
		_speed = lerpf(_speed, clampf((_last_y - ev.position.y) / dt, -4000.0, 4000.0), 0.5)
		_last_y = ev.position.y
		_last_ms = now


## 上に別の画面(確認の窓など)が重なっている所からは、動かさない
func _covered(p: Vector2) -> bool:
	var c: Node = _sc
	while c.get_parent() is Control:
		var par := c.get_parent()
		for i in range(c.get_index() + 1, par.get_child_count()):
			var o := par.get_child(i)
			if o is Control and o.visible and o.mouse_filter == Control.MOUSE_FILTER_STOP and o.get_global_rect().has_point(p):
				return true
		c = par
	return false


## 指を離した後、少しだけ滑って止まる
func _process(delta: float) -> void:
	if _id >= 0 or absf(_speed) < 30.0:
		if _id < 0:
			_speed = 0.0
		return
	_sc.scroll_vertical += int(round(_speed * delta))
	_speed *= exp(-delta * 5.0)
