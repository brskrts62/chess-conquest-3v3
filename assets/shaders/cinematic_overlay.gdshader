shader_type canvas_item;
// WebGL gl_compatibility-safe procedural film/stone grain (~2%) and soft radial vignette.

uniform float grain_strength : hint_range(0.0, 0.08) = 0.022;
uniform float vignette_strength : hint_range(0.0, 0.6) = 0.30;
uniform float vignette_softness : hint_range(0.2, 1.0) = 0.62;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 centered = UV - vec2(0.5);
	float dist = length(centered * vec2(1.15, 1.0));
	float vig = smoothstep(0.38, 0.38 + vignette_softness, dist) * vignette_strength;
	float n = hash12(floor(FRAGCOORD.xy)) - 0.5;
	vec3 grain_col = vec3(n > 0.0 ? 0.93 : 0.05);
	float grain_alpha = abs(n) * grain_strength * 2.0;
	float final_alpha = clamp(vig + grain_alpha, 0.0, 0.55);
	vec3 final_rgb = mix(vec3(0.035, 0.042, 0.055), grain_col, clamp(grain_alpha / max(final_alpha, 0.0001), 0.0, 1.0));
	COLOR = vec4(final_rgb, final_alpha);
}
