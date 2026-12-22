shader_type canvas_item;

uniform vec4 col_top : source_color = vec4(0.06, 0.14, 0.42, 1.0);
uniform vec4 col_mid : source_color = vec4(0.18, 0.08, 0.36, 1.0);
uniform vec4 col_bot : source_color = vec4(0.08, 0.05, 0.18, 1.0);
uniform float show_checkers = 1.0;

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

void fragment() {
	vec2 px = UV * vec2(320.0, 180.0);
	float dither = (bayer4(px) - 0.5) * 0.10;

	// Pixel-stepped vertical Bayer-dithered gradient
	float gy = clamp(UV.y + dither, 0.0, 1.0);
	vec3 bg = gy < 0.5 ? mix(col_top.rgb, col_mid.rgb, gy * 2.0) : mix(col_mid.rgb, col_bot.rgb, (gy - 0.5) * 2.0);
	bg = floor(bg * 10.0 + 0.5) / 10.0;

	// Drifting diagonal arcade speed bands & subtle diamond grid
	float diag = sin((UV.x * 16.0 - UV.y * 8.0) - TIME * 1.15);
	float streak = smoothstep(0.62, 0.92, diag) * 0.11;
	float diag2 = sin((UV.x * 28.0 - UV.y * 14.0) - TIME * 2.1);
	float streak2 = smoothstep(0.84, 0.98, diag2) * 0.09;
	vec2 dp = abs(fract(px / 14.0 + vec2(TIME * 0.12, 0.0)) - 0.5);
	float diamond = step(dp.x + dp.y, 0.22) * 0.05;
	bg += vec3(0.45, 0.65, 1.0) * (streak + diamond) + vec3(1.0, 0.72, 0.2) * streak2;

	// Iconic Daytona scrolling checkered top & bottom borders + rainbow speed trim
	if (show_checkers > 0.5) {
		float edge_top = step(UV.y, 0.068);
		float edge_bot = step(0.932, UV.y);
		float in_chk = max(edge_top, edge_bot);
		if (in_chk > 0.5) {
			float sx = floor((UV.x * 32.0) + TIME * 2.2 * (edge_top > 0.5 ? 1.0 : -1.0));
			float sy = floor(UV.y * 44.0);
			float ch = mod(sx + sy, 2.0);
			bg = mix(vec3(0.08, 0.09, 0.14), vec3(0.95, 0.96, 1.0), ch);
		}
		// Rainbow speed trim stripes inside checkered edges
		float d_edge = min(UV.y, 1.0 - UV.y);
		if (d_edge > 0.068 && d_edge < 0.094) {
			float band = (d_edge - 0.068) / 0.026;
			vec3 trim = vec3(1.0, 0.86, 0.10);
			if (band < 0.34) trim = vec3(0.10, 0.32, 0.95);
			else if (band < 0.67) trim = vec3(0.95, 0.16, 0.12);
			// Animated shimmer traveling across trim bar
			float sh = smoothstep(0.7, 1.0, sin(UV.x * 14.0 - TIME * 4.5)) * 0.35;
			bg = trim + vec3(sh);
		}
	}

	COLOR = vec4(bg, 1.0);
}
