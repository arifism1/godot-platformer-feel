shader_type canvas_item;
// 1-px dark outline around opaque pixels so the hero reads on busy backgrounds.
uniform vec4 outline_color : source_color = vec4(0.08, 0.09, 0.14, 1.0);

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec2 px = TEXTURE_PIXEL_SIZE;
	float n = texture(TEXTURE, UV + vec2(px.x, 0.0)).a + texture(TEXTURE, UV - vec2(px.x, 0.0)).a
		+ texture(TEXTURE, UV + vec2(0.0, px.y)).a + texture(TEXTURE, UV - vec2(0.0, px.y)).a;
	if (c.a < 0.1 && n > 0.0) {
		COLOR = outline_color;
	} else {
		COLOR = c * COLOR;
	}
}
