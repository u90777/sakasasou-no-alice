shader_type canvas_item;
// 余白の「輪郭」: 縁取りの線だけを残し、中身を抜く。bold は、攻撃の合図の時の太さ。
uniform float bold = 0.0;

float ink(vec4 c) {
	return c.a * (1.0 - smoothstep(0.22, 0.42, (c.r + c.g + c.b) / 3.0));
}

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE * (2.0 + 4.0 * bold);
	vec4 mid = texture(TEXTURE, UV);
	float side = max(max(ink(texture(TEXTURE, UV + vec2(px.x, 0.0))), ink(texture(TEXTURE, UV - vec2(px.x, 0.0)))),
		max(ink(texture(TEXTURE, UV + vec2(0.0, px.y))), ink(texture(TEXTURE, UV - vec2(0.0, px.y)))));
	float k = max(ink(mid), side * (0.5 + 0.5 * bold));
	COLOR = vec4(mix(vec3(0.98, 0.98, 0.97), vec3(0.11, 0.10, 0.15), k), max(k, mid.a * 0.3));
}
