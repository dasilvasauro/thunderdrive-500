shader_type canvas_item;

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

float fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p *= 2.04;
		a *= 0.5;
	}
	return s;
}

float bayer4(vec2 p) {
	ivec2 ip = ivec2(mod(floor(p), 4.0));
	int idx = ip.y * 4 + ip.x;
	if (idx == 0) return 0.0 / 16.0;
	if (idx == 1) return 8.0 / 16.0;
	if (idx == 2) return 2.0 / 16.0;
	if (idx == 3) return 10.0 / 16.0;
	if (idx == 4) return 12.0 / 16.0;
	if (idx == 5) return 4.0 / 16.0;
	if (idx == 6) return 14.0 / 16.0;
	if (idx == 7) return 6.0 / 16.0;
	if (idx == 8) return 3.0 / 16.0;
	if (idx == 9) return 11.0 / 16.0;
	if (idx == 10) return 1.0 / 16.0;
	if (idx == 11) return 9.0 / 16.0;
	if (idx == 12) return 15.0 / 16.0;
	if (idx == 13) return 7.0 / 16.0;
	if (idx == 14) return 13.0 / 16.0;
	return 5.0 / 16.0;
}

vec3 fire_palette(float h) {
	// Fiery energy rising from glowing white-yellow core -> orange -> crimson -> magenta -> royal indigo
	vec3 c0 = vec3(0.06, 0.03, 0.18);
	vec3 c1 = vec3(0.32, 0.05, 0.36);
	vec3 c2 = vec3(0.78, 0.08, 0.18);
	vec3 c3 = vec3(1.00, 0.38, 0.04);
	vec3 c4 = vec3(1.00, 0.84, 0.16);
	vec3 c5 = vec3(1.00, 0.98, 0.78);
	if (h < 0.22) return mix(c0, c1, h / 0.22);
	if (h < 0.45) return mix(c1, c2, (h - 0.22) / 0.23);
	if (h < 0.68) return mix(c2, c3, (h - 0.45) / 0.23);
	if (h < 0.86) return mix(c3, c4, (h - 0.68) / 0.18);
	return mix(c4, c5, (h - 0.86) / 0.14);
}

void fragment() {
	vec2 px = UV * vec2(320.0, 180.0);
	// Pixelate subtly for crisp 16-bit energy plumes
	vec2 puv = floor(px) / vec2(320.0, 180.0);
	float t = TIME;

	// Rising swirling plasma/flame energy flow (bottom -> top)
	float sway = sin(puv.y * 7.5 + t * 2.2) * 0.16;
	vec2 q = vec2(puv.x * 5.2 + sway, puv.y * 3.8 + t * 1.15);
	float n1 = fbm(q);
	vec2 q2 = vec2(puv.x * 9.0 - n1 * 1.4, puv.y * 5.6 + t * 1.95);
	float n2 = fbm(q2);
	float energy = n1 * 0.56 + n2 * 0.44;

	// Hotter near bottom edge, rising colored tongues sweeping all the way up
	float height_bias = (1.0 - puv.y);
	float center_boost = 1.0 - abs(puv.x - 0.5) * 0.52;
	float h = clamp((1.0 - height_bias) * 0.65 + energy * 0.82 - 0.22 + center_boost * 0.16, 0.0, 1.0);

	// Extra vertical neon energy ribbons rising through the flames
	float rib = smoothstep(0.68, 0.92, sin(puv.x * 26.0 + n1 * 6.0) * 0.5 + 0.5) * smoothstep(0.15, 0.85, energy);
	h = clamp(h + rib * 0.16, 0.0, 1.0);

	// 16-bit ordered Bayer dithering + quantized palette steps
	float d = (bayer4(px) - 0.5) * 0.11;
	float hq = floor(clamp(h + d, 0.0, 1.0) * 11.0 + 0.5) / 11.0;
	vec3 col = fire_palette(hq);

	// Rising bright glowing ember sparks
	vec2 sp_uv = puv * vec2(36.0, 22.0) + vec2(sin(t * 0.6 + puv.y * 5.0) * 0.6, t * 4.2);
	vec2 sp_cell = floor(sp_uv);
	vec2 sp_f = fract(sp_uv) - 0.5;
	float rnd = hash21(sp_cell);
	if (rnd > 0.91 && length(sp_f) < 0.22) {
		float flicker = 0.65 + 0.35 * sin(t * 14.0 + rnd * 40.0);
		col = mix(col, vec3(1.0, 0.95, 0.55), flicker * 0.9);
	}

	// Darken center band gently so logo & buttons stay razor-readable
	float band_shade = 1.0 - 0.18 * exp(-pow((UV.y - 0.48) / 0.28, 2.0));
	col *= band_shade;

	// Scrolling checkered top & bottom racing strips + shimmering rainbow speed trim
	float edge_top = step(UV.y, 0.068);
	float edge_bot = step(0.932, UV.y);
	if (max(edge_top, edge_bot) > 0.5) {
		float sx = floor((UV.x * 36.0) + t * 2.8 * (edge_top > 0.5 ? 1.0 : -1.0));
		float sy = floor(UV.y * 44.0);
		float ch = mod(sx + sy, 2.0);
		col = mix(vec3(0.06, 0.07, 0.12), vec3(0.96, 0.97, 1.0), ch);
	}
	float d_edge = min(UV.y, 1.0 - UV.y);
	if (d_edge > 0.068 && d_edge < 0.095) {
		float b = (d_edge - 0.068) / 0.027;
		vec3 trim = vec3(1.0, 0.88, 0.12);
		if (b < 0.33) trim = vec3(0.10, 0.34, 0.96);
		else if (b < 0.66) trim = vec3(0.96, 0.14, 0.12);
		float sh = smoothstep(0.65, 1.0, sin(UV.x * 16.0 - t * 5.2)) * 0.38;
		col = trim + vec3(sh);
	}

	COLOR = vec4(col, 1.0);
}
