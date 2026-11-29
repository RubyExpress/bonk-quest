shader_type spatial;
// Same as toon.gdshader, plus an alpha uniform. BeanRig swaps to this while your own bean
// fades out of the camera's way, and back to the opaque shader once it is solid again.

uniform vec4 albedo : source_color = vec4(1.0);
uniform int bands = 2;
uniform float rim_strength = 0.4;
uniform float checker_scale = 0.0; // 0 = off; otherwise tile size in meters
uniform float checker_dark = 0.86;
uniform float flash = 0.0; // 0..1 white hit flash
uniform float alpha = 1.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 col = albedo.rgb;
	if (checker_scale > 0.0) {
		vec2 c = floor(world_pos.xz / checker_scale);
		if (mod(c.x + c.y, 2.0) > 0.5) {
			col *= checker_dark;
		}
	}
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO = mix(col, vec3(1.0), flash);
	EMISSION = col * rim * rim_strength + vec3(flash * 0.8);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	ALPHA = alpha;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float shadow = smoothstep(0.35, 0.65, ATTENUATION);
	float b = float(max(bands, 1));
	// Quantize with a thin smooth edge so bands don't shimmer.
	float scaled = ndl * b;
	float q = (floor(scaled) + smoothstep(0.35, 0.65, fract(scaled))) / b;
	q = mix(q, ndl, 0.15); // a touch of gradient so big shapes don't look flat
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * q * shadow;
}
