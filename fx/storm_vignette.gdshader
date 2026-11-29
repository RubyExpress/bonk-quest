shader_type canvas_item;
// Pink pulse around the screen edges while you're outside the storm ring.

uniform float strength = 0.0; // 0..1, faded in and out by the mode
uniform vec4 tint : source_color = vec4(1.0, 0.2, 0.55, 1.0);

void fragment() {
	vec2 d = UV - vec2(0.5);
	float edge = smoothstep(0.25, 0.75, length(d * vec2(1.2, 1.0)));
	float pulse = 0.8 + 0.2 * sin(TIME * 5.0);
	COLOR = vec4(tint.rgb, edge * strength * pulse * 0.75);
}
