extends RefCounted
## エリアの景色を決める部品(2026-12-31、みやさんの「エリアの変わり映えが無い」への直し)。
## 地面(色のむら、川、小道、エリアの境目)は1枚の描画の決まりで塗り、四角い継ぎ目を出さない。
## 川と小道は模様だけで、歩く速さも当たり判定も変えない。数値は data/config/scenery.json。

const C := preload("res://scripts/systems/content.gd")
## 自動更新では .gdshader のファイルが届かないことがあるので、文字で持つ
const GROUND_CODE := """shader_type canvas_item;
render_mode unshaded;
uniform sampler2D a0 : repeat_enable, filter_linear;
uniform sampler2D a1 : repeat_enable, filter_linear;
uniform sampler2D b0 : repeat_enable, filter_linear;
uniform sampler2D b1 : repeat_enable, filter_linear;
uniform sampler2D c0 : repeat_enable, filter_linear;
uniform sampler2D c1 : repeat_enable, filter_linear;
uniform sampler2D cloud : repeat_enable, filter_linear;
uniform vec2 org;
uniform vec3 w0;                 // 3x3の点に、どのエリアが出るか(0=a, 1=b, 2=c)
uniform vec3 w1;
uniform vec3 w2;
uniform float kinds = 1.0;
uniform vec4 tint_a = vec4(1.0);
uniform vec4 tint_b = vec4(1.0);
uniform vec4 tint_c = vec4(1.0);
uniform vec4 lo_a; uniform vec4 hi_a; uniform vec4 lo_b; uniform vec4 hi_b; uniform vec4 lo_c; uniform vec4 hi_c;
uniform vec4 rv_a; uniform vec4 re_a; uniform vec4 rl_a; uniform vec4 rs_a;
uniform vec4 rv_b; uniform vec4 re_b; uniform vec4 rl_b; uniform vec4 rs_b;
uniform vec4 rv_c; uniform vec4 re_c; uniform vec4 rl_c; uniform vec4 rs_c;
uniform vec4 pf_c; uniform vec4 pe_c;
uniform vec4 pf_a; uniform vec4 pe_a; uniform vec4 pf_b; uniform vec4 pe_b;
uniform vec4 av_a; uniform vec4 av_b; uniform vec4 av_c;      // 地面の模様の、平均の色
uniform float grey = 0.0;

// 模様の絵の目を、角の出ないなめらかな曲線でつなぐ
vec3 smooth_noise(vec2 uv) {
	vec2 st = uv * 768.0 - 0.5;
	vec2 i = floor(st);
	vec2 f = st - i;
	vec2 a = f * f * (3.0 - 2.0 * f);
	f = mix(f, a, 0.35);
	vec2 w1a = (4.0 + f * f * (3.0 * f - 6.0)) / 6.0;
	vec2 w0a = (1.0 - f) * (1.0 - f) * (1.0 - f) / 6.0;
	vec2 w3a = f * f * f / 6.0;
	vec2 g0 = w0a + w1a;
	vec2 g1 = 1.0 - g0;
	vec2 p0 = (i - 1.0 + w1a / g0 + 0.5) / 768.0;
	vec2 p1 = (i + 1.0 + w3a / g1 + 0.5) / 768.0;
	return (texture(cloud, p0).rgb * g0.x + texture(cloud, vec2(p1.x, p0.y)).rgb * g1.x) * g0.y
		+ (texture(cloud, vec2(p0.x, p1.y)).rgb * g0.x + texture(cloud, p1).rgb * g1.x) * g1.y;
}

// 3x3の点の重みを、なめらかにつなぐ
float weight(vec2 u, float id) {
	vec2 q = u * 2.0;
	vec3 lo = 1.0 - step(0.5, abs((q.y < 1.0 ? w0 : w1) - id));
	vec3 hi = 1.0 - step(0.5, abs((q.y < 1.0 ? w1 : w2) - id));
	vec3 r = mix(lo, hi, q.y < 1.0 ? q.y : q.y - 1.0);
	return q.x < 1.0 ? mix(r.x, r.y, q.x) : mix(r.y, r.z, q.x - 1.0);
}

vec3 look(vec3 s0, vec3 s1, vec3 n, float big, float dr, float dp, vec2 p, vec4 lo, vec4 hi, vec4 rv, vec4 re, vec4 rl, vec4 rs, vec4 pf, vec4 pe, vec4 av, vec3 up, vec2 br) {
	// 地面: 2種類の模様を、曲がった縁で切り替える
	float e = n.r - rs.z;
	vec3 c = mix(s0, s1, smoothstep(0.0, 0.012, e));
	// 模様は、すり切れた所と残った所がある(壁紙のように、くり返しが目立たないように)
	c = mix(av.rgb, c, 0.22 + 0.62 * smoothstep(0.30, 0.72, br.x * 0.55 + n.r * 0.45));
	c *= mix(lo.rgb, hi.rgb, smoothstep(0.1, 0.9, big * 0.6 + n.r * 0.4));
	// 筆のむら: 明るい所は暖かく、暗い所は冷たく
	float tone = (br.x - 0.5) * 0.38 + (br.y - 0.5) * 0.30 + (big - 0.5) * 0.35;
	c *= 1.0 + tone * vec3(0.40, 0.36, 0.26);
	c = mix(c, c * vec3(0.80, 0.86, 1.02), smoothstep(0.02, 0.10, br.y - br.x * 0.55 - 0.26) * 0.30);
	c *= 1.0 - 0.20 * (1.0 - smoothstep(0.0, 0.014, abs(e)));
	float side = clamp((abs(up.g) - abs(dr)) / 11.0, -1.0, 1.0);      // 正なら、川から見て光の来る側
	float side_p = clamp((abs(up.b) - abs(dp)) / 11.0, -1.0, 1.0);
	// 川
	float hw = rs.x;
	float ad = abs(dr);
	hw *= 1.0 + 0.10 * (br.x - 0.5);
	float bank = 1.0 - smoothstep(hw + 5.0, hw + 34.0, ad);
	c = mix(c, c * mix(vec3(0.80), rl.rgb * 0.5 + 0.42, 0.35), bank * 0.85);
	c *= 1.0 - 0.30 * bank * side;
	c = mix(c, re.rgb * (0.85 - 0.35 * side), 1.0 - smoothstep(hw + 1.0, hw + 6.5, ad));
	if (ad < hw + 2.0) {
		vec3 w = mix(rv.rgb, re.rgb, 0.45 * smoothstep(hw * 0.35, hw, ad));
		float k = rs.y;
		if (k < 0.5 || k > 3.5) {
			// 流れに沿った、細い照り返し(ゆっくり動く)
			float g1 = abs(dr - hw * 0.42 * sin(p.x * 6.2831853 * 5.0 + 1.0));
			float g2 = abs(dr + hw * 0.50 * cos(p.y * 6.2831853 * 6.0));
			float q = (p.x * 27.0 + p.y * 22.0) * 6.2831853;
			w = mix(w, rl.rgb, 0.5 * (1.0 - smoothstep(1.5, 3.5, g1)) * smoothstep(0.25, 0.6, sin(q + TIME * 0.5)));
			w = mix(w, rl.rgb, 0.4 * (1.0 - smoothstep(1.0, 3.0, g2)) * smoothstep(0.4, 0.7, sin(q * 1.31 - TIME * 0.4)));
			if (k > 3.5) { w = mix(w, vec3(0.98, 0.96, 0.9), 0.8 * (1.0 - smoothstep(2.0, 3.5, abs(ad - hw + 12.0))) * step(0.0, sin((p.x + p.y) * 6.2831853 * 30.0))); }
		} else if (k < 1.5) {
			w = mix(w, rv.rgb * 1.16, step(0.62, fract(sin(dot(floor(p * 128.0), vec2(12.9898, 78.233))) * 437.585)) * 0.55);
			w = mix(w, rl.rgb, 1.0 - smoothstep(4.0, 6.0, abs(ad - hw * 0.56)));
			w = mix(w, vec3(0.80, 0.82, 0.84), 1.0 - smoothstep(1.0, 2.4, abs(ad - hw * 0.56)));
		} else if (k < 2.5) {
			float lane = (dr + hw) / 13.0;
			float id = floor(lane);
			float edge = abs(fract(lane) - 0.5);
			vec3 cc = mod(id, 4.0) == 1.0 ? rl.rgb : (mod(id, 4.0) == 3.0 ? vec3(0.62, 0.27, 0.24) : rv.rgb * 1.25);
			w = mix(cc, re.rgb, smoothstep(0.34, 0.42, edge));
		} else {
			float cl = texture(cloud, p * 3.0 + vec2(TIME * 0.004, 0.0)).r;
			w = mix(rv.rgb, rl.rgb, smoothstep(0.62, 0.66, cl));
			w = mix(w, rv.rgb * 0.8, 1.0 - smoothstep(0.0, 16.0, hw - ad));
		}
		// 深さ: 真ん中ほど深く、光の側の岸は水面に影を落とし、反対の岸は明るい
		w *= 0.80 + 0.30 * smoothstep(0.0, hw, ad);
		w *= 1.0 - 0.52 * max(side, 0.0) * smoothstep(hw - 24.0, hw - 2.0, ad);
		w += rl.rgb * 0.26 * max(-side, 0.0) * smoothstep(hw - 20.0, hw - 5.0, ad);
		w *= 1.0 + (br.y - 0.5) * 0.35;
		if (k < 0.5) {
			// 岸に寄せる、細い泡
			float foam = sin(ad * 0.55 - TIME * 0.9 + br.x * 14.0);
			w = mix(w, rl.rgb * 0.5 + 0.5, 0.40 * smoothstep(0.80, 0.98, foam) * smoothstep(hw - 20.0, hw - 6.0, ad));
			float gl = texture(cloud, p * 9.0 + vec2(TIME * 0.006, -TIME * 0.009)).r;
			float g3 = texture(cloud, p * 13.0 - vec2(TIME * 0.007, TIME * 0.004)).r;
			w = mix(w, rl.rgb * 0.55 + 0.45, 0.55 * smoothstep(0.80, 0.90, gl * 0.55 + g3 * 0.55) * (1.0 - smoothstep(hw * 0.5, hw, ad)));
		}
		c = mix(w, c, smoothstep(hw - 1.5, hw + 1.5, ad));
	}
	// 小道(川と重なる所は、上に通る橋に見える)
	float ap = abs(dp);
	float pw = rs.w * (1.0 + 0.55 * (br.y - 0.5) + 0.30 * (br.x - 0.5));
	float worn = 1.0 - smoothstep(pw - 9.0, pw + 5.0, ap);
	c *= 1.0 - 0.22 * (1.0 - smoothstep(pw, pw + 16.0, ap)) * (0.6 + 0.6 * side_p);
	vec3 dirt = pf.rgb * (0.90 + 0.34 * (br.x - 0.5) + 0.30 * (br.y - 0.5));
	dirt = mix(dirt, pe.rgb, 0.42 * smoothstep(0.55, 0.80, br.y) + 0.30 * smoothstep(pw * 0.45, pw, ap));
	dirt *= 1.0 - 0.24 * side_p * smoothstep(pw * 0.4, pw, ap);
	c = mix(c, dirt, worn * 0.92);
	return c;
}

void fragment() {
	vec2 cc = org + UV;                    // 区画を1とした、世界の位置
	vec2 p = cc / 12.0;
	vec3 n = smooth_noise(p);
	vec3 up = texture(cloud, p + vec2(-0.0011, -0.0014)).rgb;       // 光の来る側(左上)の、すぐとなり
	up.gb = (up.gb - 0.5) * 256.0;
	vec2 br = vec2(texture(cloud, cc * vec2(1.875, 2.8125) + 0.21).r, texture(cloud, cc * vec2(5.0, 9.0) + 0.63).r);
	float big = texture(cloud, cc / 48.0 + 0.37).r;
	// 緑と青には、中心の線からの距離(±128画素)が入っている
	float dr = (n.g - 0.5) * 256.0;
	float dp = (n.b - 0.5) * 256.0;
	vec2 tuv = cc * 2.0;
	float pick = 0.0;
	float seam = 1.0;
	if (kinds > 1.5) {
		// いちばん重いエリアを出す。境目は、模様に沿って曲がる
		vec2 u = UV + (vec2(n.r, texture(cloud, p + 0.5).r) - 0.5) * 0.5 * smoothstep(0.0, 0.25, UV) * smoothstep(0.0, 0.25, 1.0 - UV);
		float va = weight(u, 0.0);
		float vb = weight(u, 1.0);
		float vc = weight(u, 2.0);
		pick = va >= max(vb, vc) ? 0.0 : (vb >= vc ? 1.0 : 2.0);
		float top = max(va, max(vb, vc));
		float mid = va + vb + vc - top - min(va, min(vb, vc));
		seam = 1.0 - 0.42 * (1.0 - smoothstep(0.012, 0.03, top - mid)) * step(0.001, mid);
	}
	vec3 ga = texture(a0, tuv).rgb; vec3 gb = texture(a1, tuv).rgb;
	vec3 c;
	if (pick < 0.5) {
		c = look(ga, gb, n, big, dr, dp, p, lo_a, hi_a, rv_a, re_a, rl_a, rs_a, pf_a, pe_a, av_a, up, br) * tint_a.rgb;
	} else if (pick < 1.5) {
		c = look(texture(b0, tuv).rgb, texture(b1, tuv).rgb, n, big, dr, dp, p, lo_b, hi_b, rv_b, re_b, rl_b, rs_b, pf_b, pe_b, av_b, up, br) * tint_b.rgb;
	} else {
		c = look(texture(c0, tuv).rgb, texture(c1, tuv).rgb, n, big, dr, dp, p, lo_c, hi_c, rv_c, re_c, rl_c, rs_c, pf_c, pe_c, av_c, up, br) * tint_c.rgb;
	}
	c *= seam;
	c *= 1.0 + (fract(sin(dot(floor(cc * 512.0), vec2(12.9898, 78.233))) * 43758.547) - 0.5) * 0.035;
	// ゆっくり流れる、雲の影
	float shade = texture(cloud, cc / 8.0 + vec2(TIME * 0.0035, TIME * 0.0012)).r;
	c *= mix(vec3(1.0), vec3(0.83, 0.86, 0.95), smoothstep(0.52, 0.78, shade));
	if (grey > 0.5) {
		float red = clamp((c.r - max(c.g, c.b) * 1.12) * 5.0, 0.0, 1.0);
		c = mix(c, vec3(dot(c, vec3(0.35, 0.45, 0.2))), red);
	}
	COLOR = vec4(c, COLOR.a);
}
"""

static var _shader: Shader
static var _img: Image
static var _sets: Dictionary = {}
const KEEP_FIELDS := 1
static var _art: Dictionary = {}
static var _recent: Array[String] = []


static func cfg() -> Dictionary:
	return C.dict("config/scenery.json")


static func field(key: String) -> Dictionary:
	return cfg().get("fields", {}).get(key, {})


## 地面の見え方の名前。応接間の野は、昼と夜で別の景色
static func key_of(sample: Dictionary) -> String:
	var fid := String(sample.get("primary", ""))
	return "parlor_night" if fid == "parlor" and bool(sample.get("is_night", false)) else fid


static func field_of_key(key: String) -> String:
	return "parlor" if key == "parlor_night" else key


static func material() -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = GROUND_CODE
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("cloud", C.tex("scenery_noise"))
	return m


## 名所の絵。大きいので、今いるエリアの分だけ持ち、ほかは手放す(使っている間は、部品の側が持つ)
static func art(key: String, tex_name: String) -> Texture2D:
	var fid := field_of_key(key)
	if not _art.has(fid):
		_art[fid] = {}
	if _recent.is_empty() or _recent[0] != fid:
		_recent.erase(fid)
		_recent.push_front(fid)
		while _recent.size() > KEEP_FIELDS:
			_art.erase(_recent.pop_back())
	if not _art[fid].has(tex_name):
		_art[fid][tex_name] = GameData.load_texture("res://assets/placeholder/%s.png" % tex_name)
	return _art[fid][tex_name]


static func _col(s: String) -> Color:
	return Color(s)


## 描画の決まりへ渡す値を、エリアごとに1度だけ組み立てる
static func look_of(key: String) -> Dictionary:
	if _sets.has(key):
		return _sets[key]
	# 地面の絵も大きいので、最近の3つだけ覚える(描いている間は、描画の決まりの側が持つ)
	while _sets.size() >= 3:
		_sets.erase(_sets.keys()[0])
	var f := field(key)
	var out: Dictionary = {}
	if not f.is_empty():
		var g: Dictionary = f["ground"]
		var r: Dictionary = f["river"]
		var p: Dictionary = f["path"]
		var grounds: Array = GameData.get_field_def(field_of_key(key)).get("grounds", [])
		var t0: Texture2D = null
		var t1: Texture2D = null
		if grounds.size() > 0:
			var i0 := 1 if key == "parlor_night" and grounds.size() > 1 else 0
			var i1 := i0 if key.begins_with("parlor") else mini(1, grounds.size() - 1)
			t0 = GameData.load_texture(String(grounds[i0].get("texture", "")))
			t1 = GameData.load_texture(String(grounds[i1].get("texture", "")))
		out = {
			"base": Color(String(GameData.get_field_def(field_of_key(key)).get("colors", {}).get("ground_alt" if key == "parlor_night" else "ground", "#8fae72"))),
			"0": t0, "1": t1,
			"lo": _col(g["lo"]), "hi": _col(g["hi"]),
			"rv": _col(r["fill"]), "re": _col(r["edge"]), "rl": _col(r["light"]),
			"rs": Vector4(float(r["half"]), float(r["kind"]), float(g["patch"]), float(p["half"])),
			"pf": _col(p["fill"]), "pe": _col(p["edge"]), "av": _col(g.get("avg", "#b0a890")),
		}
	_sets[key] = out
	return out


static func apply(mat: ShaderMaterial, side: String, key: String) -> void:
	var l := look_of(key)
	mat.set_shader_parameter(side + "0", l["0"])
	mat.set_shader_parameter(side + "1", l["1"])
	for k in ["lo", "hi", "rv", "re", "rl", "rs", "pf", "pe", "av"]:
		mat.set_shader_parameter("%s_%s" % [k, side], l[k])


## 地面と同じ模様の値を、プログラムの側でも読む(茂みと広場、川を避けるため)。区画を1とした位置で渡す
static func noise_at(c: Vector2) -> Color:
	if _img == null:
		var t := C.tex("scenery_noise")
		_img = t.get_image() if t != null else null
		if _img == null:
			_img = Image.create(8, 8, false, Image.FORMAT_RGB8)
			_img.fill(Color(0.5, 0.2, 0.2))
		elif _img.is_compressed():
			_img.decompress()
		if _img.get_width() > 256:
			_img = _img.duplicate()
			_img.resize(256, 256)      # 置き場所を選ぶだけなので、粗くてよい
	var s := Vector2(_img.get_size())
	return _img.get_pixel(int(fposmod(c.x / 12.0, 1.0) * s.x) % int(s.x), int(fposmod(c.y / 12.0, 1.0) * s.y) % int(s.y))


## 川か小道の中か(大体の幅)。物を置く時に避ける
static func on_way(c: Vector2, half: float) -> bool:
	var n := noise_at(c)
	return absf(n.g - 0.5) * 256.0 < half + 26.0 or absf(n.b - 0.5) * 256.0 < 44.0
