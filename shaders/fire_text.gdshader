shader_type canvas_item;

uniform float y_min = 6.0;
uniform float y_max = 34.0;
uniform float speed = 6.2;
uniform float pixel_steps = 8.0;

varying vec2 v_local;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	v_local = VERTEX;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float lum = dot(COLOR.rgb, vec3(0.299, 0.587, 0.114));
	float mask_fill = smoothstep(0.32, 0.65, lum);

	// 0.0 = top of glyph (cooler flame crimson), 1.0 = bottom (incandescent white-gold)
	float gy = clamp((v_local.y - y_min) / max(y_max - y_min, 1.0), 0.0, 1.0);

	// 2-octave upward-scrolling noise so flames lick up through the letters
	float n1 = vnoise(vec2(v_local.x * 0.075, v_local.y * 0.085 + TIME * speed));
	float n2 = vnoise(vec2(v_local.x * 0.075 * 2.15 + 3.7, v_local.y * 0.085 * 2.15 + TIME * speed * 0.75));
	float turb = (n1 * 0.65 + n2 * 0.35) - 0.5;

	float heat = clamp(gy * 0.86 + 0.14 + turb * 0.56 + sin(TIME * 11.0 + v_local.x * 0.09) * 0.08, 0.0, 1.0);
	heat = floor(heat * pixel_steps + 0.5) / pixel_steps;

	vec3 c_deep = vec3(0.72, 0.04, 0.02);
	vec3 c_scarlet = vec3(0.98, 0.18, 0.02);
	vec3 c_orange = vec3(1.0, 0.56, 0.04);
	vec3 c_yellow = vec3(1.0, 0.92, 0.22);
	vec3 c_core = vec3(1.0, 0.99, 0.84);

	vec3 fire_col;
	if (heat < 0.28) {
		fire_col = mix(c_deep, c_scarlet, heat / 0.28);
	} else if (heat < 0.56) {
		fire_col = mix(c_scarlet, c_orange, (heat - 0.28) / 0.28);
	} else if (heat < 0.82) {
		fire_col = mix(c_orange, c_yellow, (heat - 0.56) / 0.26);
	} else {
		fire_col = mix(c_yellow, c_core, (heat - 0.82) / 0.18);
	}

	vec3 out_col = mix(COLOR.rgb, vec3(0.24, 0.02, 0.01), 0.35);
	vec3 final_col = mix(out_col, fire_col, mask_fill);
	COLOR = vec4(final_col, tex.a * COLOR.a);
}
