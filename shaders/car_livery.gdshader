shader_type spatial;
render_mode cull_back, specular_schlick_ggx;

uniform sampler2D tex_shading : source_color, filter_linear_mipmap;
uniform sampler2D tex_patterns : filter_nearest_mipmap;
uniform sampler2D tex_digits : source_color, filter_linear_mipmap;
uniform sampler2D tex_sponsors : source_color, filter_linear_mipmap;

uniform vec3 c1 : source_color = vec3(0.88, 0.09, 0.09);
uniform vec3 c2 : source_color = vec3(0.09, 0.28, 0.88);
uniform vec3 c3 : source_color = vec3(1.0, 0.85, 0.0);
uniform vec3 skirt_col : source_color = vec3(0.76, 0.78, 0.82);
uniform vec3 num_col : source_color = vec3(1.0, 0.90, 0.12);

uniform int pattern_idx = 0;
uniform int num_tens = 4;
uniform int num_ones = 1;
uniform int sponsor_idx = 0;
uniform int sponsor2_idx = 5;
uniform float is_rival = 0.0;

vec4 sample_sponsor(vec2 local_uv, int idx) {
	int ci = idx % 16;
	vec2 cell = vec2(float(ci % 4), float(ci / 4));
	vec2 atlas_uv = (cell + clamp(local_uv, vec2(0.0), vec2(1.0))) * vec2(0.25, 0.25);
	return texture(tex_sponsors, atlas_uv);
}

vec4 sample_number(vec2 local_uv) {
	if (num_tens < 0) {
		// Single digit centered
		if (local_uv.x < 0.25 || local_uv.x > 0.75) return vec4(0.0);
		float gx = (local_uv.x - 0.25) * 2.0;
		vec2 atlas_uv = vec2((float(num_ones % 10) + gx) * 0.1, local_uv.y);
		return texture(tex_digits, atlas_uv);
	} else {
		// Two digits side by side (crop cell padding so digits sit tightly & boldly)
		if (local_uv.x < 0.5) {
			float gx = 0.14 + local_uv.x * 2.0 * 0.72;
			vec2 atlas_uv = vec2((float(num_tens % 10) + gx) * 0.1, local_uv.y);
			return texture(tex_digits, atlas_uv);
		} else {
			float gx = 0.14 + (local_uv.x - 0.5) * 2.0 * 0.72;
			vec2 atlas_uv = vec2((float(num_ones % 10) + gx) * 0.1, local_uv.y);
			return texture(tex_digits, atlas_uv);
		}
	}
}

void fragment() {
	// 1. Sample 4x2 livery paint mask
	int pi = pattern_idx % 8;
	vec2 p_cell = vec2(float(pi % 4), float(pi / 4));
	vec2 p_uv = (p_cell + UV) * vec2(0.25, 0.5);
	vec4 m = texture(tex_patterns, p_uv);
	float msum = max(m.r + m.g + m.b + m.a, 0.001);
	vec3 col = (c1 * m.r + c2 * m.g + c3 * m.b + skirt_col * m.a) / msum;

	// 2. Sponsor logos stamped directly onto paint zones
	// Hood logo
	if (UV.x >= 0.09 && UV.x <= 0.41 && UV.y >= 0.14 && UV.y <= 0.30) {
		vec2 luv = (UV - vec2(0.09, 0.14)) / vec2(0.32, 0.16);
		vec4 sp = sample_sponsor(luv, sponsor_idx);
		col = mix(col, sp.rgb, sp.a);
	}
	// Trunk deck logo (very visible from chase camera!)
	if (UV.x >= 0.09 && UV.x <= 0.41 && UV.y >= 0.79 && UV.y <= 0.895) {
		vec2 luv = (UV - vec2(0.09, 0.79)) / vec2(0.32, 0.105);
		vec4 sp = sample_sponsor(luv, sponsor_idx);
		col = mix(col, sp.rgb, sp.a);
	}
	// Rear fascia banner logo (dead center in close arcade chase cam!)
	if (UV.x >= 0.06 && UV.x <= 0.44 && UV.y >= 0.902 && UV.y <= 0.955) {
		vec2 luv = (UV - vec2(0.06, 0.902)) / vec2(0.38, 0.053);
		vec4 sp = sample_sponsor(luv, sponsor2_idx);
		col = mix(col, sp.rgb, sp.a);
	}
	// Rear quarter panel logo (side profile)
	if (UV.x >= 0.84 && UV.x <= 0.965 && UV.y >= 0.39 && UV.y <= 0.62) {
		vec2 luv = (UV - vec2(0.84, 0.39)) / vec2(0.125, 0.23);
		vec4 sp = sample_sponsor(luv, sponsor_idx);
		col = mix(col, sp.rgb, sp.a);
	}

	// 3. Bold slanted NASCAR racing numbers (white core tinted by num_col, black border kept)
	// Roof number
	if (UV.x >= 0.10 && UV.x <= 0.40 && UV.y >= 0.49 && UV.y <= 0.63) {
		vec2 nuv = (UV - vec2(0.10, 0.49)) / vec2(0.30, 0.14);
		vec4 dg = sample_number(nuv);
		float lum = dot(dg.rgb, vec3(0.333));
		vec3 tinted = mix(vec3(0.04, 0.04, 0.06), num_col, smoothstep(0.25, 0.75, lum));
		col = mix(col, tinted, dg.a);
	}
	// Huge door number (both sides)
	if (UV.x >= 0.71 && UV.x <= 0.84 && UV.y >= 0.39 && UV.y <= 0.71) {
		vec2 nuv = (UV - vec2(0.71, 0.39)) / vec2(0.13, 0.32);
		vec4 dg = sample_number(nuv);
		float lum = dot(dg.rgb, vec3(0.333));
		vec3 tinted = mix(vec3(0.04, 0.04, 0.06), num_col, smoothstep(0.25, 0.75, lum));
		col = mix(col, tinted, dg.a);
	}

	// 4. Composite shading sheet (windshield, braces, window net, grille, headlights, arches, decals)
	vec4 sh = texture(tex_shading, UV);
	col = mix(col, sh.rgb, sh.a);

	// 5. Metallic clearcoat polish + subtle rim glow for named Rivals
	float rival_rim = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 3.0) * is_rival * 0.25;
	ALBEDO = col;
	ROUGHNESS = 0.26;
	METALLIC = mix(0.18, 0.42, is_rival);
	SPECULAR = 0.65;
	EMISSION = col * rival_rim;
}
