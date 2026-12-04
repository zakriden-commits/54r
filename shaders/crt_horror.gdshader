shader_type canvas_item;

uniform float scanline_strength : hint_range(0.0, 0.6) = 0.22;
uniform float grain_strength : hint_range(0.0, 0.4) = 0.09;
uniform float vignette_strength : hint_range(0.0, 1.5) = 0.65;
uniform float flicker_strength : hint_range(0.0, 0.2) = 0.04;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec4 col = vec4(0.0, 0.0, 0.0, 0.0);

	// Scanlines
	float scan = sin(uv.y * 900.0 + TIME * 4.0) * 0.5 + 0.5;
	float dark = scan * scanline_strength;

	// Film grain
	float g = (hash(uv * 500.0 + fract(TIME * 17.0)) - 0.5) * grain_strength;

	// Vignette
	vec2 d = uv - vec2(0.5);
	float vig = dot(d, d) * vignette_strength * 2.2;

	// Subtle horror flicker
	float flick = sin(TIME * 23.0) * sin(TIME * 7.3) * flicker_strength;

	float alpha = clamp(dark + vig + flick + abs(g), 0.0, 0.85);
	COLOR = vec4(0.03 + g * 0.5, 0.03 + g * 0.4, 0.03 + g * 0.4, alpha);
}
