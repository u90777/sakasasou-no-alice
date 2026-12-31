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
uniform float grey = 0.0;

// 3x3の点の重みを、なめらかにつなぐ
float weight(vec2 u, float id) {
	vec2 q = u * 2.0;
	vec3 lo = 1.0 - step(0.5, abs((q.y < 1.0 ? w0 : w1) - id));
	vec3 hi = 1.0 - step(0.5, abs((q.y < 1.0 ? w1 : w2) - id));
	vec3 r = mix(lo, hi, q.y < 1.0 ? q.y : q.y - 1.0);
	return q.x < 1.0 ? mix(r.x, r.y, q.x) : mix(r.y, r.z, q.x - 1.0);
}

vec3 look(vec3 s0, vec3 s1, vec3 n, float big, float dr, float dp, vec2 p, vec4 lo, vec4 hi, vec4 rv, vec4 re, vec4 rl, vec4 rs, vec4 pf, vec4 pe) {
	// 地面: 2種類の模様を、曲がった縁で切り替える
	float e = n.r - rs.z;
	vec3 c = mix(s0, s1, smoothstep(0.0, 0.012, e));
	c *= 1.0 - 0.16 * (1.0 - smoothstep(0.0, 0.012, abs(e)));
	c *= mix(lo.rgb, hi.rgb, smoothstep(0.1, 0.9, big * 0.6 + n.r * 0.4)) ;
	// 川
	float hw = rs.x;
	float ad = abs(dr);
	c = mix(c, c * 0.86 + rl.rgb * 0.08, 1.0 - smoothstep(hw + 16.0, hw + 30.0, ad));
	c = mix(c, re.rgb, 1.0 - smoothstep(hw + 3.5, hw + 7.0, ad));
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
		c = mix(w, c, smoothstep(hw - 1.5, hw + 1.5, ad));
	}
	// 小道(川と重なる所は、上に通る橋に見える)
	float ap = abs(dp);
	c = mix(c, pe.rgb, 1.0 - smoothstep(rs.w + 2.5, rs.w + 5.0, ap));
	c = mix(c, pf.rgb * (0.94 + 0.10 * dot(s0, vec3(0.333))), 1.0 - smoothstep(rs.w - 1.5, rs.w + 1.5, ap));
	return c;
}

void fragment() {
	vec2 cc = org + UV;                    // 区画を1とした、世界の位置
	vec2 p = cc / 12.0;
	vec3 n = texture(cloud, p).rgb;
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
		c = look(ga, gb, n, big, dr, dp, p, lo_a, hi_a, rv_a, re_a, rl_a, rs_a, pf_a, pe_a) * tint_a.rgb;
	} else if (pick < 1.5) {
		c = look(texture(b0, tuv).rgb, texture(b1, tuv).rgb, n, big, dr, dp, p, lo_b, hi_b, rv_b, re_b, rl_b, rs_b, pf_b, pe_b) * tint_b.rgb;
	} else {
		c = look(texture(c0, tuv).rgb, texture(c1, tuv).rgb, n, big, dr, dp, p, lo_c, hi_c, rv_c, re_c, rl_c, rs_c, pf_c, pe_c) * tint_c.rgb;
	}
	c *= seam;
	// ゆっくり流れる、雲の影
	float shade = texture(cloud, cc / 8.0 + vec2(TIME * 0.0035, TIME * 0.0012)).r;
	c *= 1.0 - 0.13 * smoothstep(0.60, 0.72, shade);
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
			"pf": _col(p["fill"]), "pe": _col(p["edge"]),
		}
	_sets[key] = out
	return out


static func apply(mat: ShaderMaterial, side: String, key: String) -> void:
	var l := look_of(key)
	mat.set_shader_parameter(side + "0", l["0"])
	mat.set_shader_parameter(side + "1", l["1"])
	for k in ["lo", "hi", "rv", "re", "rl", "rs", "pf", "pe"]:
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
