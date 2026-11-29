shader_type spatial;
// Full-screen depth-edge outline for world geometry (boxes, ramps) where hull outlines gap.
// Applied to a 2x2 QuadMesh that covers the screen.
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform vec4 line_color : source_color = vec4(0.09, 0.06, 0.14, 1.0);
uniform float threshold = 0.25;
uniform float max_distance = 120.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float lin_depth(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_tex, uv).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 v = inv_proj * vec4(vec3(uv, d) * 2.0 - 1.0, 1.0);
#else
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
#endif
	return -v.z / v.w;
}

void fragment() {
	vec2 px = 1.0 / VIEWPORT_SIZE;
	float c = lin_depth(SCREEN_UV, INV_PROJECTION_MATRIX);
	float l = lin_depth(SCREEN_UV - vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float r = lin_depth(SCREEN_UV + vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float u = lin_depth(SCREEN_UV - vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	float d = lin_depth(SCREEN_UV + vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	// Second difference catches creases and silhouettes, scaled by distance.
	float e = abs(l + r - 2.0 * c) + abs(u + d - 2.0 * c);
	e /= max(c, 0.5);
	float edge = step(threshold * 0.1, e) * step(c, max_distance);
	vec3 scene = texture(screen_tex, SCREEN_UV).rgb;
	ALBEDO = mix(scene, line_color.rgb, edge * 0.85);
}
