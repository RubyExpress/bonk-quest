shader_type spatial;
// Brawl storm wall: an open cylinder, bright at the ground and fading upward,
// with slow diagonal stripes so it reads as moving even when the ring is holding still.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 base_color : source_color = vec4(1.0, 0.25, 0.6, 1.0);
uniform vec4 glow_color : source_color = vec4(1.0, 0.75, 0.95, 1.0);
uniform float ground_y = -10.0; // local y of the floor (mesh is centered, node raised)
uniform float fade_height = 14.0; // meters above the floor where it is fully gone
uniform float stripes = 120.0;

varying float local_y;

void vertex() {
	local_y = VERTEX.y;
}

void fragment() {
	float h = clamp((local_y - ground_y) / fade_height, 0.0, 1.0);
	float body = pow(1.0 - h, 1.6);
	float band = 0.5 + 0.5 * sin((UV.x * stripes + local_y * 0.6) * 6.2831 * 0.25 - TIME * 1.5);
	band = smoothstep(0.55, 0.95, band);
	// Brighter where you look along the wall, so it stays visible edge-on.
	float rim = 1.0 - abs(dot(NORMAL, VIEW));
	vec3 col = mix(base_color.rgb, glow_color.rgb, band * 0.6 + rim * 0.3);
	ALBEDO = col;
	ALPHA = clamp(body * (0.55 + 0.25 * band) + rim * body * 0.3, 0.0, 0.9);
}
