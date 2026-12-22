shader_type spatial;
render_mode unshaded, cull_front, fog_disabled;

uniform sampler2D sky_tex : source_color, filter_linear, repeat_enable;
uniform float elev_min = -0.10;
uniform float elev_max = 0.72;

varying vec3 local_dir;

void vertex() {
	local_dir = VERTEX;
}

void fragment() {
	vec3 d = normalize(local_dir);
	float u = fract(atan(d.x, d.z) / 6.2831853 + 0.5);
	float elev = asin(clamp(d.y, -1.0, 1.0));
	float v = clamp(1.0 - (elev - elev_min) / (elev_max - elev_min), 0.004, 0.996);
	ALBEDO = texture(sky_tex, vec2(u, v)).rgb;
}
