shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// 第9关「线之法庭」地面：骨白仙灵石板 + 嵌入地面的金色契约刻线。
// 与第12关的"疤"不同：刻线不是伤口，是墨线——细、挺、一段一段，
// 像判决书在地板上写完又被人擦掉一半。全部按世界坐标铺，跨多块
// PlaneMesh 不会有接缝；脉动只改 `etch_glow`（12 s 呼吸周期）。

uniform sampler2D stone_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D stone_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;

uniform vec3 marble_light : source_color = vec3(0.640, 0.650, 0.600);
uniform vec3 marble_dark : source_color = vec3(0.300, 0.320, 0.285);
uniform vec2 plate = vec2(2.8, 2.8);
uniform float join_depth : hint_range(0.0, 1.0) = 0.30;
uniform float grain_amount : hint_range(0.0, 2.0) = 0.44;
uniform float grime_amount : hint_range(0.0, 1.0) = 0.20;

uniform vec3 etch_color : source_color = vec3(1.0, 0.72, 0.30);
uniform float etch_glow : hint_range(0.0, 2.0) = 0.20;
uniform float etch_amount : hint_range(0.0, 1.0) = 0.55;
uniform float etch_scale : hint_range(0.02, 1.0) = 0.085;

varying vec3 world_pos;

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
}

void fragment() {
	vec2 p = world_pos.xz;
	float foot = max(max(fwidth(p.x), fwidth(p.y)), 0.00001);

	// —— 骨白石板：板幅比方砖小一号（法庭地面更像铺装），色差偏冷偏灰绿 ——
	float row = floor(p.y / plate.y);
	vec2 cell = vec2(p.x / plate.x + mod(row, 2.0) * 0.5, p.y / plate.y);
	vec2 cell_id = floor(cell);
	vec2 local = fract(cell);
	float shade = hash(cell_id + row * 5.17);

	vec3 base = mix(marble_dark, marble_light, 0.16 + 0.88 * shade);
	float vein = fbm(p * 0.16 + 2.7);
	base *= mix(1.0, 0.74 + vein * 0.52, grain_amount * 0.8);
	base = mix(base, base * vec3(0.90, 0.94, 0.90), smoothstep(0.62, 0.9, vnoise(p * 0.9)) * 0.4);

	// 板缝
	vec2 edge = min(local, 1.0 - local) * plate;
	float joint = smoothstep(0.003, max(0.04, foot * 1.3), min(edge.x, edge.y));
	base *= mix(1.0 - join_depth, 1.0, joint);

	// —— 契约刻线：噪声等值线，比疤细、走势更"笔直"（低频扰动更少） ——
	float n = fbm(p * etch_scale + 4.1);
	float band = abs(n - 0.5);
	float band_w = max(fwidth(band), 0.0002);
	float etch = 1.0 - smoothstep(0.0022, 0.0022 + band_w * 2.6, band);
	etch *= smoothstep(0.52, 0.72, fbm(p * 0.05 + 13.7)); // 只写在大约五成区域
	etch *= etch_amount;

	// 刻线内的"擦痕"：第二层细等值线打断主线的连续感
	vec2 q = vec2(p.x * 0.71 - p.y * 0.71, p.x * 0.71 + p.y * 0.71) * etch_scale * 4.2;
	float m = fbm(q + 31.0);
	float mb = abs(m - 0.5);
	float mw = max(fwidth(mb), 0.0002);
	float rub = (1.0 - smoothstep(0.006, 0.006 + mw * 2.0, mb)) * etch;
	base = mix(base, base * 0.30, etch * 0.72);
	base = mix(base, base * 1.6, rub);

	// 走向噪声：一段亮一段哑
	float alive = 0.35 + 0.65 * smoothstep(0.30, 0.75, fbm(p * etch_scale * 0.5 + 51.0));

	// 苔青脏污：低频软斑，带一点绿
	float grime = smoothstep(0.48, 0.86, fbm(p * 0.09 + 7.7)) * grime_amount;
	base *= mix(1.0, 0.66, grime);
	base = mix(base, base * vec3(0.82, 0.95, 0.80), grime * 0.5);

	ALBEDO = base;
	ROUGHNESS = 0.66;
	SPECULAR = 0.24;
	NORMAL_MAP = texture(stone_normal, p * 0.28).rgb;
	NORMAL_MAP_DEPTH = 0.5;

	// 金刻口发光：主线亮、"擦痕"处更亮（被磨开的墨口）
	EMISSION = etch_color * etch * alive * etch_glow * (0.55 + 0.55 * rub + 0.25 * vnoise(p * 1.3 + 9.0));
}
