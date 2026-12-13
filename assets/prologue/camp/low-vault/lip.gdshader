shader_type canvas_item;
uniform bool left_edge = false;
varying float fade_alpha;

void vertex() {
	fade_alpha = COLOR.a;
	COLOR.a = 1.0;
}

void fragment() {
	vec2 pixel = UV / TEXTURE_PIXEL_SIZE;
	float width = 1.0 / TEXTURE_PIXEL_SIZE.x;
	float inset = left_edge ? width - pixel.x : min(pixel.x, width - pixel.x);
	float weight = smoothstep(0.0, 27.0, inset) * smoothstep(0.0, 19.0, pixel.y);
	COLOR.a *= mix(1.0, fade_alpha, weight);
}
