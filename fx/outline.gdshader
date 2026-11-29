shader_type spatial;
// Inverted-hull outline. Use as next_pass on character materials.
render_mode cull_front, unshaded, shadows_disabled;

uniform vec4 outline_color : source_color = vec4(0.09, 0.06, 0.14, 1.0);
uniform float thickness = 0.03;

void vertex() {
	VERTEX += NORMAL * thickness;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
