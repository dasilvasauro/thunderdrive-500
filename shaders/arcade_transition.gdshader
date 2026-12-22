shader_type canvas_item;

uniform float progress : hint_range(0.0, 2.0) = 0.0;

void fragment() {
	if (progress <= 0.001 || progress >= 1.999) {
		COLOR = vec4(0.0);
	} else {
		// Diagonal 16-bit checkered racing stripe wipe (0->1 covers, 1->2 uncovers)
		float skew = UV.x + (UV.y - 0.5) * 0.32;
		float lead;
		float mask;
		if (progress <= 1.0) {
			lead = progress * 1.48 - 0.24;
			mask = step(skew, lead);
		} else {
			lead = (progress - 1.0) * 1.48 - 0.24;
			mask = step(lead, skew);
		}
		if (mask < 0.5) {
			COLOR = vec4(0.0);
		} else {
			float dist = abs(skew - lead);
			vec3 col;
			if (dist < 0.035) {
				col = vec3(1.0, 0.86, 0.12); // blazing gold leading edge
			} else if (dist < 0.085) {
				col = vec3(0.92, 0.14, 0.12); // crimson racing stripe
			} else if (dist < 0.13) {
				col = vec3(0.08, 0.28, 0.88); // cobalt racing stripe
			} else {
				vec2 cp = floor(UV * vec2(28.0, 16.0));
				float ch = mod(cp.x + cp.y, 2.0);
				col = mix(vec3(0.05, 0.06, 0.12), vec3(0.14, 0.16, 0.26), ch);
			}
			COLOR = vec4(col, 1.0);
		}
	}
}
