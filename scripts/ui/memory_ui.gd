extends "res://scripts/ui/prologue_ui.gd"
## 上の世界の思い出を見る場面。1枚の絵を、ゆっくり動かしながら、短い文を順に出す。

var _pic_id: String = ""
var _mem: Array = []
var _all: float = 0.0


func slides() -> Array:
	return _mem


func play(pic: String, lines: Array, done: Callable = Callable()) -> void:
	_pic_id = pic
	_all = 0.0
	_mem = lines.map(func(l: String) -> Dictionary: return {"text": l, "scene": "memory"})
	AudioManager.play_sfx("landmark_found", 0.0, -8.0)
	open({}, done)


func _show() -> void:
	super._show()
	if _i == slides().size() - 1:
		_next_btn.text = "思い出を閉じる"


func _process(delta: float) -> void:
	super._process(delta)
	if visible:
		_all += delta


## 頭の明かりが広がるように、まん中から見えてくる
func _draw_pic() -> void:
	var z := _pic.size
	_pic.draw_rect(Rect2(Vector2.ZERO, z), Color("#17131f"))
	var tx := C.tex("mem_" + _pic_id)
	if tx == null:
		return
	var k := 1.03 + 0.05 * minf(1.0, _all / 30.0)
	var h := z.y * k
	var w := maxf(z.x * k, h * 16.0 / 9.0)
	var a := smoothstep(0.0, 1.4, _all)
	_pic.draw_texture_rect(tx, Rect2((z.x - w) * 0.5, (z.y - h) * 0.35, w, h), false, Color(1, 1, 1, a))
	for i in range(22):
		var u := fposmod(_all * 0.03 + float((i * 37) % 100) / 100.0, 1.0)
		var p := Vector2(z.x * fposmod(float((i * 61) % 97) / 97.0 + 0.02 * sin(_all * 0.4 + float(i)), 1.0), z.y * (1.0 - u))
		_pic.draw_circle(p, 1.5 + float(i % 3), Color(1.0, 0.92, 0.7, 0.28 * a * sin(PI * u)))
