extends RefCounted
## 選んだ見た目(data/character.json)を、絵の重ね方に直す。主人公、鏡の前、前の自分で共通に使う。
## 見た目だけを扱い、当たる範囲や強さには関係しない。

const C := preload("res://scripts/systems/content.gd")

const SHADES := {"丸": "round", "三角": "triangle", "筒": "cylinder", "花": "flower", "波": "wave", "逆さ": "inverted", "帽子": "hat", "布": "cloth"}
const CLOTHES := {"前掛け": "apron", "燕尾服": "tailcoat", "作業着": "overall", "寝間着": "pajama"}
const COLORS := {
	"生成り": "#f6ead0", "赤": "#d9626a", "紺": "#5b74a8", "緑": "#7fae74", "黄": "#f0cf6a", "灰": "#b9b6bd",
	"白": "#fbf8f0", "黒": "#5a5666", "紫": "#a886c0",
}
const LIGHTS := {"電球色": "#ffe7a8", "白": "#fbfbff", "桃": "#ffc9d2", "水": "#bfe6ff", "薄緑": "#cdf3c6", "薄紫": "#ddcbff"}
const CORDS := {"布巻き": "#a8835c", "黒": "#2d2738", "ねじれ": "#6d7f96", "三つ編み": "#b0606a"}
const HEIGHTS := {"低め": 0.93, "ふつう": 1.0, "高め": 1.07}
const BUILDS := {"細め": 0.92, "ふつう": 1.0, "がっしり": 1.1}


static func choices() -> Dictionary:
	return C.dict("character.json").get("choices", {})


static func default_look() -> Dictionary:
	var out := {}
	var def: Array = C.dict("character.json").get("default", [])
	var i := 0
	for k in choices().keys():
		out[k] = def[i] if i < def.size() else choices()[k][0]
		i += 1
	return out


static func random_look() -> Dictionary:
	var out := {}
	for k in choices().keys():
		var a: Array = choices()[k]
		out[k] = a[randi() % a.size()]
	return out


static func light_color(look: Dictionary) -> Color:
	return Color(String(LIGHTS.get(look.get("明かりの色", "電球色"), "#ffe7a8")))


static func cord_color(look: Dictionary) -> Color:
	return Color(String(CORDS.get(look.get("コード", "黒"), "#2d2738")))


static func size_of(look: Dictionary) -> Vector2:
	return Vector2(float(BUILDS.get(look.get("体つき", "ふつう"), 1.0)), float(HEIGHTS.get(look.get("背の高さ", "ふつう"), 1.0)))


## 足元を at に合わせて描く。look が空なら、最初の版の絵のまま描く。
static func draw(ci: CanvasItem, at: Vector2, look: Dictionary, pose: String = "idle", flip: bool = false, k: float = 0.4, mod: Color = Color.WHITE, shade_tilt: float = 0.0, tint_body: bool = true) -> void:
	var sz := size_of(look)
	var sx := (-1.0 if flip else 1.0) * k * sz.x
	var sy := k * sz.y
	var foot := at + Vector2(0, 17)   # 絵の中心は足元より上
	if look.is_empty():
		var t := C.tex("hero_" + pose)
		if t != null:
			ci.draw_set_transform(at + Vector2(0, -34), shade_tilt * 0.3, Vector2(sx, sy))
			ci.draw_texture(t, Vector2(-128, -128), mod)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	var cloth_c := Color(String(COLORS.get(look.get("服の色", "白"), "#fbf8f0"))) if tint_body else Color.WHITE
	var shade_c := Color(String(COLORS.get(look.get("かさの色", "生成り"), "#f6ead0"))) if tint_body else Color.WHITE
	var layers := [
		["hero_legs_" + pose, Color.WHITE],
		["hero_cloth_" + String(CLOTHES.get(look.get("服", "前掛け"), "apron")), cloth_c],
		["hero_arms_" + pose, Color.WHITE],
		["hero_neck", Color.WHITE],
		["hero_shade_" + String(SHADES.get(look.get("かさの形", "丸"), "round")), shade_c],
	]
	for i in range(layers.size()):
		var tx := C.tex(String(layers[i][0]))
		if tx == null:
			continue
		var off := Vector2(-128, -255.5)
		if i == 4 and shade_tilt != 0.0:
			# かさは首の付け根を軸に傾ける
			var pivot := foot + Vector2(0, -150.0 * sy)
			ci.draw_set_transform(pivot, shade_tilt, Vector2(sx, sy))
			off = Vector2(-128, -105.5)
		else:
			ci.draw_set_transform(foot, 0.0, Vector2(sx, sy))
		ci.draw_texture(tx, off, layers[i][1] * mod)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
