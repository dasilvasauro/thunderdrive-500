shader_type canvas_item;

uniform float speed = 0.42;
uniform float strength = 0.72;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float sweep = fract(TIME * speed) * 2.2 - 0.6;
	float diag = (UV.x * 0.85 + UV.y * 0.32) - sweep;
	float shine = smoothstep(0.11, 0.0, abs(diag)) * strength;
	float thin = smoothstep(0.025, 0.0, abs(diag - 0.06)) * strength * 0.6;
	vec3 col = tex.rgb + vec3(1.0, 0.96, 0.78) * (shine + thin) * tex.a;
	COLOR = vec4(min(col, vec3(1.0)), tex.a);
}
