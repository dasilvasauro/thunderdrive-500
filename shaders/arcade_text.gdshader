shader_type canvas_item;

uniform vec4 fill_top : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 fill_bot : source_color = vec4(1.0, 0.68, 0.08, 1.0);
uniform float line_h = 20.0;
uniform float animated = 0.0;
uniform float pixel_steps = 6.0;

varying vec2 v_local;

void vertex() {
	v_local = VERTEX;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	// Note: in Godot 4 CanvasItem font rendering, RGB is pure white/outline color and alpha carries glyph + outline
	// Wait: with font_outline_color=BLACK, COLOR already blends outline (dark) vs fill (bright) in vertex color!
	float lum = dot(COLOR.rgb, vec3(0.299, 0.587, 0.114));
	float mask_fill = smoothstep(0.32, 0.65, lum);

	float wave = animated > 0.5 ? sin(TIME * 4.5 + v_local.x * 0.055) * 0.22 : 0.0;
	float gy = clamp(fract(v_local.y / max(line_h, 6.0)) * 0.9 + 0.05 + wave, 0.0, 1.0);
	vec3 gcol = mix(fill_top.rgb, fill_bot.rgb, gy);
	gcol = floor(gcol * pixel_steps + 0.5) / pixel_steps;

	if (animated > 0.5) {
		float sh = smoothstep(0.76, 1.0, sin(TIME * 5.2 - v_local.x * 0.045)) * 0.45;
		gcol = min(gcol + vec3(sh), vec3(1.0));
	}

	vec3 final_col = mix(COLOR.rgb, gcol, mask_fill);
	COLOR = vec4(final_col, tex.a * COLOR.a);
}
