shader_type canvas_item;
// 「赤」を売った時、景色の赤だけを灰色にする
void fragment() {
	vec4 c = COLOR;
	float other = max(c.g, c.b);
	float red = clamp((c.r - other * 1.12) * 5.0, 0.0, 1.0);
	float g = dot(c.rgb, vec3(0.35, 0.45, 0.2));
	COLOR = vec4(mix(c.rgb, vec3(g), red), c.a);
}
