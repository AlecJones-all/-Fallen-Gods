shader_type spatial;
render_mode diffuse_burley, cull_disabled;

// 塌坑底部的根须膜：深到发黑的红膜，靠"发亮的细脉"读出血肉，而不是整块红。
// 用 UV 铺（PlaneMesh 0—1），repeat 由 repeat_scale 控制。

uniform vec3 flesh_dark : source_color = vec3(0.055, 0.014, 0.016);
uniform vec3 flesh_base : source_color = vec3(0.23, 0.045, 0.048);
uniform vec3 vein_color : source_color = vec3(1.0, 0.32, 0.20);
uniform float glow : hint_range(0.0, 3.0) = 0.55;
uniform float alpha : hint_range(0.0, 1.0) = 0.97;
uniform vec2 repeat_scale = vec2(5.0, 3.0);
uniform float vein_width : hint_range(0.002, 0.08) = 0.022;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	return 0.56 * vnoise(p) + 0.28 * vnoise(p * 2.13) + 0.16 * vnoise(p * 4.31);
}

void fragment() {
	vec2 p = UV * repeat_scale;

	float n = fbm(p * 1.15);
	float band = abs(n - 0.5);
	float w = max(fwidth(band), 0.0002);
	float vein = 1.0 - smoothstep(vein_width, vein_width + w * 2.0, band);

	// 次级细脉：让主脉旁边再长出毛细血管
	float n2 = fbm(p * 3.7 + 9.0);
	float vein2 = 1.0 - smoothstep(0.008, 0.008 + w * 2.0, abs(n2 - 0.5));
	vein2 *= 0.45;

	float pool = smoothstep(0.45, 0.85, fbm(p * 0.7 + 3.0));
	vec3 albedo = mix(flesh_dark, flesh_base, pool * 0.7 + vein * 0.3);

	ALBEDO = albedo;
	ROUGHNESS = mix(0.45, 0.75, pool);
	SPECULAR = 0.5;
	ALPHA = alpha;
	EMISSION = vein_color * (vein * 1.0 + vein2) * glow;
}
