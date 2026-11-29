shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// 第6关「根须阶梯」地面：旧石灰错缝石板 + 有机裂缝（裂缝里透出极弱的血色）。
// 全部按世界坐标铺，跨多块 PlaneMesh/BoxMesh 也不会有接缝。
// 心跳脉动只改 `vein_glow`，不改几何。

uniform sampler2D stone_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D stone_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;

uniform vec3 stone_light : source_color = vec3(0.315, 0.305, 0.278);
uniform vec3 stone_dark : source_color = vec3(0.105, 0.102, 0.096);
uniform vec2 plate = vec2(2.6, 1.7);
uniform float join_depth : hint_range(0.0, 1.0) = 0.55;
uniform float grain_amount : hint_range(0.0, 2.0) = 0.75;
uniform float wet_amount : hint_range(0.0, 1.0) = 0.18;
uniform float grime_amount : hint_range(0.0, 1.0) = 0.35;

uniform vec3 vein_color : source_color = vec3(1.0, 0.30, 0.18);
uniform float vein_glow : hint_range(0.0, 2.0) = 0.30;
uniform float vein_amount : hint_range(0.0, 1.0) = 0.55;
uniform float vein_scale : hint_range(0.02, 1.0) = 0.19;

varying vec3 world_pos;
varying vec3 world_normal;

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
	return 0.55 * vnoise(p) + 0.30 * vnoise(p * 2.07) + 0.15 * vnoise(p * 4.13);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = world_pos.xz;
	float foot = max(max(fwidth(p.x), fwidth(p.y)), 0.00001);

	// —— 错缝石板 ——
	float row = floor(p.y / plate.y);
	vec2 cell = vec2(p.x / plate.x + mod(row, 2.0) * 0.5, p.y / plate.y);
	vec2 cell_id = floor(cell);
	vec2 local = fract(cell);
	float shade = hash(cell_id + row * 7.13);

	vec3 base = mix(stone_dark, stone_light, 0.30 + 0.70 * shade);
	float grain = dot(texture(stone_tex, p * 0.33).rgb, vec3(0.33, 0.5, 0.17));
	base *= mix(1.0, 0.55 + grain * 1.05, grain_amount);

	// 板缝：按像素覆盖宽度做 AA，远处不会闪成噪点
	vec2 edge = min(local, 1.0 - local) * plate;
	float joint = smoothstep(0.004, max(0.05, foot * 1.4), min(edge.x, edge.y));
	base *= mix(1.0 - join_depth, 1.0, joint);

	// —— 有机裂缝：噪声等值线 ——
	float n = fbm(p * vein_scale);
	float band = abs(n - 0.5);
	float band_w = max(fwidth(band), 0.0002);
	float vein = 1.0 - smoothstep(0.003, 0.003 + band_w * 2.2, band);
	// 只让约一半区域长裂缝，且夹在石板缝里也不显得规则
	vein *= smoothstep(0.42, 0.62, fbm(p * 0.07 + 11.3));
	vein *= vein_amount;

	// —— 湿斑与脏污 ——
	float wet = smoothstep(0.48, 0.86, fbm(p * 0.11 + 3.1)) * wet_amount;
	float grime = smoothstep(0.38, 0.78, fbm(p * 0.045 + 7.7)) * grime_amount;

	base = mix(base, base * 0.22, vein * 0.85);
	base = mix(base, base * vec3(0.55, 0.62, 0.60), wet * 0.55);
	base *= mix(1.0, 0.55, grime);

	ALBEDO = base;
	ROUGHNESS = mix(0.94, 0.24, wet);
	SPECULAR = mix(0.18, 0.72, wet);
	METALLIC = mix(0.0, 0.12, wet);

	NORMAL_MAP = texture(stone_normal, p * 0.33).rgb;
	NORMAL_MAP_DEPTH = 0.6;

	EMISSION = vein_color * vein * (vein_glow * (0.55 + 0.45 * vnoise(p * 1.7 + 5.0)));
}
