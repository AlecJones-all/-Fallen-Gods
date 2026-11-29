shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// 第12关「疤之唱诗班」地面：象牙白大理石 + 缝合状疤线（缝里透出暗红脉动）。
// 与第6关的"错缝石板+血须"不同：疤是一整条从地板贯穿到墙面的"伤口"，
// 所以疤线里加了垂直于走向的缝合刻痕（第二层噪声等值线，只在疤带内出现）。
// 全部按世界坐标铺，跨多块 PlaneMesh 不会有接缝；脉动只改 `scar_glow`。

uniform sampler2D stone_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D stone_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;

uniform vec3 marble_light : source_color = vec3(0.600, 0.575, 0.545);
uniform vec3 marble_dark : source_color = vec3(0.295, 0.285, 0.270);
uniform vec2 plate = vec2(3.4, 2.4);
uniform float join_depth : hint_range(0.0, 1.0) = 0.34;
uniform float grain_amount : hint_range(0.0, 2.0) = 0.5;
uniform float grime_amount : hint_range(0.0, 1.0) = 0.24;

uniform vec3 scar_color : source_color = vec3(0.86, 0.20, 0.13);
uniform float scar_glow : hint_range(0.0, 2.0) = 0.30;
uniform float scar_amount : hint_range(0.0, 1.0) = 0.62;
uniform float scar_scale : hint_range(0.02, 1.0) = 0.11;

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

	// —— 大块象牙大理石：拼缝少、板色差大，与第4关小白砖拉开档次 ——
	float row = floor(p.y / plate.y);
	vec2 cell = vec2(p.x / plate.x + mod(row, 2.0) * 0.5, p.y / plate.y);
	vec2 cell_id = floor(cell);
	vec2 local = fract(cell);
	float shade = hash(cell_id + row * 5.17);

	vec3 base = mix(marble_dark, marble_light, 0.16 + 0.88 * shade);
	// 大理石纹：低频灰脉 + 高频斑，两样都压在 40% 强度以下，俯视才不会读成脏地板
	float vein = fbm(p * 0.16 + 2.7);
	float mottle = vnoise(p * 0.9);
	base *= mix(1.0, 0.72 + vein * 0.56, grain_amount * 0.8);
	base = mix(base, base * vec3(0.92, 0.90, 0.94), smoothstep(0.62, 0.9, mottle) * 0.5);

	// 板缝：比石板浅（大理石接缝细）
	vec2 edge = min(local, 1.0 - local) * plate;
	float joint = smoothstep(0.003, max(0.04, foot * 1.3), min(edge.x, edge.y));
	base *= mix(1.0 - join_depth, 1.0, joint);

	// —— 疤：噪声等值线。疤中心黑（旧伤），缝口透红光（活伤） ——
	float n = fbm(p * scar_scale + 4.1);
	float band = abs(n - 0.5);
	float band_w = max(fwidth(band), 0.0002);
	float scar = 1.0 - smoothstep(0.004, 0.004 + band_w * 3.4, band);
	scar *= smoothstep(0.46, 0.66, fbm(p * 0.045 + 13.7)); // 只长在约六成区域
	scar *= scar_amount;

	// 疤内缝合刻痕：另一层旋转噪声的细等值线，只在疤带内出现
	vec2 q = vec2(p.x * 0.71 - p.y * 0.71, p.x * 0.71 + p.y * 0.71) * scar_scale * 3.4;
	float m = fbm(q + 31.0);
	float mb = abs(m - 0.5);
	float mw = max(fwidth(mb), 0.0002);
	float stitch = (1.0 - smoothstep(0.004, 0.004 + mw * 2.0, mb)) * scar;
	// 缝合刻痕压暗疤身，形成"一针一针"的读法
	float suture = stitch * 0.85;

	// 走向噪声：疤不是均匀发光，一段亮一段死
	float alive = 0.35 + 0.65 * smoothstep(0.30, 0.75, fbm(p * scar_scale * 0.5 + 51.0));

	// 墙脚脏污（低频斑块改中频：大块软斑在俯视下读成"影子"）
	float grime = smoothstep(0.46, 0.86, fbm(p * 0.09 + 7.7)) * grime_amount;

	base = mix(base, base * 0.16, scar * 0.8);
	base = mix(base, base * 0.5, suture);
	base *= mix(1.0, 0.62, grime);

	ALBEDO = base;
	ROUGHNESS = 0.68;
	SPECULAR = 0.22;
	NORMAL_MAP = texture(stone_normal, p * 0.28).rgb;
	NORMAL_MAP_DEPTH = 0.5;

	// 疤口发光：中心亮、边缘暗；缝合刻痕处更亮（针眼渗光）
	EMISSION = scar_color * scar * alive * scar_glow * (0.55 + 0.45 * stitch + 0.30 * vnoise(p * 1.3 + 9.0));
}
