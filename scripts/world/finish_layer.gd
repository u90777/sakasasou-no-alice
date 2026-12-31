extends CanvasLayer
## 画面全体の仕上げ。明るい所のにじみ、影は青く光は暖かい色合い、縁の落ち込み。ボタンや文字には掛けない。
## 設定「絵の仕上げ」で切れる。端末が重い時は、自動で休む。

const CODE := """shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float night = 0.0;
uniform float power = 1.0;
uniform vec4 air = vec4(1.0, 0.95, 0.85, 1.0);

void fragment() {
	vec3 c = textureLod(screen, SCREEN_UV, 0.0).rgb;
	vec3 b1 = textureLod(screen, SCREEN_UV, 3.0).rgb;
	vec3 b2 = textureLod(screen, SCREEN_UV, 4.6).rgb;
	// にじみ: 明るい所だけが、まわりへあふれる
	vec3 glow = max(b1 - 0.74, 0.0) * 0.60 + max(b2 - 0.66, 0.0) * 0.65;
	vec3 o = c + glow * mix(0.55, 1.1, night) * (1.0 - c * 0.6);
	// 色合い: 影は青紫へ、光は、そのエリアの光の色へ
	float l = dot(o, vec3(0.30, 0.59, 0.11));
	o = mix(o, o * vec3(0.86, 0.91, 1.12), (1.0 - smoothstep(0.05, 0.55, l)) * 0.65);
	o = mix(o, o * (0.62 + air.rgb * 0.36), smoothstep(0.45, 0.95, l) * 0.6);
	// 明暗をはっきりさせ、色を少しだけ深く
	o = mix(o, o * o * (3.0 - 2.0 * o), 0.34);
	l = dot(o, vec3(0.30, 0.59, 0.11));
	o = mix(vec3(l), o, 1.10);
	// 縁の落ち込み
	vec2 q = SCREEN_UV - vec2(0.5, 0.47);
	o *= 1.0 - 0.42 * smoothstep(0.28, 0.95, dot(q, q) * 2.1);
	COLOR = vec4(mix(c, clamp(o, 0.0, 1.0), power), 1.0);
}
"""

var on: bool = true
var _rect: ColorRect
var _mat: ShaderMaterial
var _slow: float = 0.0
var _t: float = 0.0
var resting: bool = false          # 重いので休んでいる


func _ready() -> void:
	layer = 6
	var sh := Shader.new()
	sh.code = CODE
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _mat
	add_child(_rect)


func set_on(v: bool) -> void:
	on = v
	resting = false
	_slow = 0.0
	visible = on


func set_air(light: Color, night: float) -> void:
	_mat.set_shader_parameter("air", light)
	_mat.set_shader_parameter("night", night)


## 6秒ほど続けて遅い時は、起動している間だけ、この仕上げを休む
func _process(delta: float) -> void:
	_t += delta
	if not on or resting or _t < 0.5:
		return
	_t = 0.0
	if Engine.get_frames_drawn() < 300:
		return
	_slow = maxf(0.0, _slow + (0.5 if Engine.get_frames_per_second() < 38.0 else -0.5))
	if _slow >= 6.0:
		resting = true
		visible = false
