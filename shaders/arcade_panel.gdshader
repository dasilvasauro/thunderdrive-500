shader_type canvas_item;

uniform vec4 col_top : source_color = vec4(0.18, 0.45, 0.95, 1.0);
uniform vec4 col_mid : source_color = vec4(0.08, 0.24, 0.72, 1.0);
uniform vec4 col_bot : source_color = vec4(0.04, 0.10, 0.42, 1.0);
uniform vec4 bezel_col : source_color = vec4(0.84, 0.88, 0.94, 1.0);
uniform vec4 glow_col : source_color = vec4(1.0, 0.18, 0.12, 1.0);
uniform float has_bezel = 1.0;
uniform float selected = 0.0;
uniform float pressed = 0.0;
uniform float dither_amt = 0.14;
uniform float pixel_steps = 8.0;
uniform float sheen_speed = 2.6;
uniform vec2 rect_size = vec2(200.0, 56.0);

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
	vec2 px = UV * rect_size;
	float b = bayer4(px * 0.5);
	float gy = clamp(UV.y + (b - 0.5) * dither_amt + pressed * 0.06, 0.0, 1.0);
	vec3 fill = gy < 0.48 ? mix(col_top.rgb, col_mid.rgb, gy / 0.48) : mix(col_mid.rgb, col_bot.rgb, (gy - 0.48) / 0.52);
	fill = floor(fill * pixel_steps + 0.5) / pixel_steps;

	// Subtle horizontal metallic scan shine inside plate
	float spec_band = smoothstep(0.05, 0.16, UV.y) * (1.0 - smoothstep(0.20, 0.36, UV.y)) * (1.0 - pressed * 0.7);
	fill += vec3(0.18, 0.20, 0.24) * spec_band;

	// Animated diagonal sheen sweep when selected!
	if (selected > 0.5) {
		float sweep = fract(TIME * 0.55 * (sheen_speed / 2.6));
		float d = (UV.x * 0.75 + UV.y * 0.35) - (sweep * 1.9 - 0.4);
		float shine = smoothstep(0.12, 0.0, abs(d)) * 0.42;
		fill += vec3(1.0, 0.96, 0.80) * shine;
	}

	// Distance from borders in pixels
	float lx = px.x;
	float rx = rect_size.x - px.x;
	float ty = px.y;
	float by = rect_size.y - px.y;
	float min_x = min(lx, rx);
	float min_y = min(ty, by);
	float min_d = min(min_x, min_y);

	vec3 out_col = fill;
	float outer_w = has_bezel > 0.5 ? 5.0 : 2.5;
	float inner_bevel = has_bezel > 0.5 ? 8.5 : 5.5;

	// Inner 3D specular bevel (swaps on physical press!)
	if (min_d >= outer_w && min_d < inner_bevel) {
		bool is_top_left = (ty < inner_bevel && ty <= by) || (lx < inner_bevel && lx <= rx);
		if (pressed > 0.5) {
			out_col = is_top_left ? fill * 0.45 : mix(fill, vec3(1.0), 0.35);
		} else {
			out_col = is_top_left ? mix(fill, vec3(1.0), 0.55) : fill * 0.42;
		}
	}

	// Outer riveted metallic aluminum bezel frame (or pulsing neon border when selected!)
	if (min_d < outer_w) {
		if (selected > 0.5 && min_d < outer_w - 1.0) {
			float pulse = 0.65 + 0.35 * sin(TIME * 8.0);
			out_col = mix(glow_col.rgb, vec3(1.0, 0.96, 0.45), pulse * 0.55);
		} else if (has_bezel > 0.5) {
			float metal_g = clamp(UV.y + (b - 0.5) * 0.08, 0.0, 1.0);
			vec3 frame = mix(bezel_col.rgb * 1.15, bezel_col.rgb * 0.55, metal_g);
			if (min_d < 1.3) frame *= 0.18;
			out_col = frame;
		} else {
			out_col = min_d < 1.3 ? vec3(0.05, 0.05, 0.08) : bezel_col.rgb;
		}
	}

	// Corner rivets on riveted metallic plates
	if (has_bezel > 0.5) {
		vec2 rc[4];
		rc[0] = vec2(4.0, 4.0);
		rc[1] = vec2(rect_size.x - 4.0, 4.0);
		rc[2] = vec2(4.0, rect_size.y - 4.0);
		rc[3] = vec2(rect_size.x - 4.0, rect_size.y - 4.0);
		for (int i = 0; i < 4; i++) {
			float rd = length(px - rc[i]);
			if (rd < 2.2) {
				out_col = rd < 1.1 ? vec3(0.96, 0.98, 1.0) : vec3(0.18, 0.20, 0.26);
			}
		}
	}

	// Outer 1px crisp dark rim
	if (min_d < 1.1) {
		out_col = vec3(0.04, 0.04, 0.08);
	}

	COLOR = vec4(out_col, 1.0);
}
