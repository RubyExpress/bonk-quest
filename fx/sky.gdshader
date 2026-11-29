shader_type sky;
// Stylized gradient sky with a soft sun and banded cartoon clouds.

uniform vec3 top_color : source_color = vec3(0.30, 0.55, 0.98);
uniform vec3 horizon_color : source_color = vec3(0.98, 0.80, 0.70);
uniform vec3 ground_color : source_color = vec3(0.45, 0.38, 0.60);
uniform vec3 cloud_color : source_color = vec3(1.0, 0.97, 0.95);
uniform float cloud_amount = 0.5;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p *= 2.1;
		a *= 0.5;
	}
	return v;
}

void sky() {
	float y = EYEDIR.y;
	vec3 col = y > 0.0 ? mix(horizon_color, top_color, pow(y, 0.6)) : mix(horizon_color, ground_color, pow(-y, 0.5));
	if (y > 0.02) {
		vec2 uv = EYEDIR.xz / (y + 0.15) * 1.5 + vec2(TIME * 0.01, 0.0);
		float n = fbm(uv);
		float cloud = smoothstep(1.0 - cloud_amount, 1.05 - cloud_amount, n) * smoothstep(0.02, 0.2, y);
		col = mix(col, cloud_color, cloud * 0.95);
	}
	float sd = dot(EYEDIR, LIGHT0_DIRECTION);
	col += LIGHT0_COLOR * (smoothstep(0.9993, 0.9996, sd) * 2.0 + pow(max(sd, 0.0), 64.0) * 0.25);
	COLOR = col;
}
