shader_type canvas_item;
render_mode blend_add;

uniform vec2 sun_uv = vec2(0.75, 0.22);
uniform float aspect = 1.777;
uniform float intensity : hint_range(0.0, 1.5) = 0.0;
uniform vec3 ray_col : source_color = vec3(1.0, 0.90, 0.65);

void fragment() {
	if (intensity <= 0.001) {
		COLOR = vec4(0.0);
	} else {
		vec2 d = UV - sun_uv;
		vec2 da = vec2(d.x * aspect, d.y);
		float dist = length(da);
		float ang = atan(da.y, da.x);

		// Soft crepuscular sun shafts radiating outward with zero center pinch singularity
		float r1 = pow(max(0.0, 0.5 + 0.5 * sin(ang * 7.0 + TIME * 0.12)), 2.2);
		float r2 = pow(max(0.0, 0.5 + 0.5 * sin(ang * 11.0 - TIME * 0.08 + 1.4)), 2.6);
		float r3 = pow(max(0.0, 0.5 + 0.5 * sin(ang * 16.0 + TIME * 0.16 - 0.7)), 3.0);
		float shaft_mask = smoothstep(0.03, 0.18, dist) * smoothstep(1.05, 0.08, dist);
		float shafts = (r1 * 0.50 + r2 * 0.32 + r3 * 0.22) * exp(-dist * 1.45) * shaft_mask;

		// Soft circular solar disc & smooth atmospheric bloom
		float disc = smoothstep(0.065, 0.012, dist) * 0.65;
		float core = exp(-dist * dist * 16.0) * 0.45;
		float halo = exp(-dist * 2.8) * 0.24;

		// Subtle arcade lens flare ghosts along the center axis
		vec2 dir = vec2(0.5, 0.5) - sun_uv;
		vec2 g1 = (UV - (sun_uv + dir * 0.65)) * vec2(aspect, 1.0);
		vec2 g2 = (UV - (sun_uv + dir * 1.25)) * vec2(aspect, 1.0);
		vec2 g3 = (UV - (sun_uv + dir * 1.55)) * vec2(aspect, 1.0);
		float fl1 = smoothstep(0.065, 0.02, length(g1)) * 0.16;
		float fl2 = smoothstep(0.042, 0.015, length(g2)) * 0.14;
		float fl3 = (smoothstep(0.095, 0.075, length(g3)) - smoothstep(0.075, 0.055, length(g3))) * 0.10;

		vec3 col = ray_col * (shafts * 0.68 + disc + core + halo)
			+ vec3(1.0, 0.85, 0.55) * fl1
			+ vec3(0.55, 0.92, 1.0) * fl2
			+ vec3(1.0, 0.68, 0.45) * fl3;

		COLOR = vec4(col * intensity, 1.0);
	}
}
