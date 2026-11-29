shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// 第2关「什一税道」地面：压实土路 + 双车辙 + 湿泥低粗糙度 + 可选石板。
// 场地整体绕 Y 转 135°，所以世界坐标里的"沿路/横路"不能靠轴对齐——
// 由脚本推两个 uniform：road_axis（世界 XZ 的沿路单位向量）、road_origin（本地原点的世界 XZ）。
// 车辙、排水沟、路缘收边全部按 (along, lateral) 这套局部坐标算，跟旋转无关。

uniform sampler2D road_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D road_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;

uniform vec3 dirt_tint : source_color = vec3(0.420, 0.375, 0.325);
uniform vec3 mud_tint : source_color = vec3(0.270, 0.225, 0.185);
uniform vec3 stone_tint : source_color = vec3(0.345, 0.335, 0.315);
uniform vec3 wet_tint : source_color = vec3(0.100, 0.098, 0.096);

uniform vec2 road_axis = vec2(0.7071, -0.7071);
uniform vec2 road_origin = vec2(0.0, 0.0);
uniform float rut_offset : hint_range(0.0, 2.0) = 1.28;   // 车辙中心离路轴的横向距离
uniform float rut_width : hint_range(0.05, 0.8) = 0.46;
uniform float tex_scale : hint_range(0.05, 1.5) = 0.30;
uniform float wet_amount : hint_range(0.0, 1.0) = 0.52;
uniform float stone_mix : hint_range(0.0, 1.0) = 0.0;      // 1 = 石板铺装（卡口段）
uniform float edge_fade : hint_range(0.0, 3.0) = 0.55;     // 路面边缘向泥地过渡的宽度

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
	return 0.55 * vnoise(p) + 0.29 * vnoise(p * 2.13) + 0.16 * vnoise(p * 4.31);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = world_pos.xz - road_origin;
	vec2 axis = normalize(road_axis);
	vec2 side = vec2(-axis.y, axis.x);
	float along = dot(p, axis);
	float lateral = dot(p, side);
	float absl = abs(lateral);

	// —— 基础土色：两张不同尺度的噪声混，避免整片均匀色块
	float n_lo = fbm(p * tex_scale * 0.45);
	float n_hi = vnoise(p * tex_scale * 5.0);
	vec3 tex = texture(road_tex, p * tex_scale).rgb;
	vec3 col = dirt_tint * (0.62 + 0.72 * tex.r);
	col = mix(col, mud_tint, smoothstep(0.55, 0.95, n_lo) * 0.55);
	col *= 0.86 + 0.28 * n_hi;
	float grit = vnoise(p * 26.0);
	col *= 0.94 + 0.12 * grit;

	// —— 车辙：两条压实的深色带 + 内侧挤出的亮土埂（只压色不抬几何）
	float rut = exp(-pow((absl - rut_offset) / rut_width, 2.0));
	float rut_inner = exp(-pow((absl - rut_offset * 0.52) / (rut_width * 1.6), 2.0));
	col = mix(col, dirt_tint * 0.70, rut * 0.78);
	col += vec3(0.020, 0.017, 0.014) * rut_inner * (1.0 - rut);

	// —— 湿泥：低频斑块，压暗 + 强反光（这片湿气是"刚下过雨"的全部信息）
	float wet_mask = smoothstep(0.54, 0.88, fbm(p * 0.62 + vec2(11.0, 4.0)));
	wet_mask = max(wet_mask, rut * 0.42) * wet_amount;
	wet_mask = mix(wet_mask, 0.0, stone_mix * 0.75);
	col = mix(col, wet_tint, wet_mask * 0.68);

	// —— 石板（卡口段）：错缝条石 + 灰缝
	// 0.95 × 1.15 m 一块，奇数皮错半块；灰缝按到格心的距离算。
	// 原值 1.55 × 1.90 m 在 36° 俯角下读作广场砖，不是村道。
	float row = floor(along / 0.95);
	float lat_s = (lateral + mod(row, 2.0) * 0.58) / 1.15;
	vec2 cell = vec2(along / 0.95, lat_s);
	vec2 f = fract(cell);
	vec2 cedge = min(f, vec2(1.0) - f);
	float mortar = 1.0 - smoothstep(0.010, 0.045, min(cedge.x, cedge.y));
	vec3 stone = stone_tint * (0.82 + 0.30 * hash(floor(cell)));
	stone *= 0.92 + 0.14 * n_hi;
	stone = mix(stone, stone * 0.38, mortar * 0.85);
	col = mix(col, stone, stone_mix);

	// —— 路缘：靠边收一道湿暗带，再向泥地过渡
	float edge = smoothstep(3.15 - edge_fade, 3.15, absl);
	col = mix(col, mud_tint * 0.85, edge * 0.55);

	// —— 雨点涟漪：每个 0.55 m 的格子里随机冒一个环，按时间扩散再消失。
	// 不用粒子：贴地位置天然正确（粒子在正交下容易"浮在空中"）、不占 draw call，
	// 也不会有"雨停在地下还在冒"的问题。石板段也算湿，用 stone_mix 补一半。
	float splash_wet = max(wet_mask, stone_mix * 0.55);
	vec2 g = p / 0.62;
	vec2 gid = floor(g);
	vec2 guv = fract(g);
	// 只用两次 hash：一次定格子的圆心与相位，一次定这一格有没有雨点。
	// 原来四次（圆心 x/y、相位、命中）在同屏像素上多花 30 fps。
	float h0 = hash(gid);
	float h1 = hash(gid + 7.7);
	float life = fract(TIME * 1.15 + h0 * 7.0);
	float ring_r = 0.06 + life * 0.34;
	float ring = 1.0 - smoothstep(0.0, 0.035, abs(length(guv - vec2(h0, h1) * 0.5 - 0.25) - ring_r));
	ring *= (1.0 - life) * splash_wet * step(h1, 0.52);
	col += vec3(0.30, 0.34, 0.40) * ring * 0.62;

	// 湿处抬一点天空的冷色、把粗糙度压到 0.45：没有真实反射时，
	// 这两条是"地面是湿的"唯一能读出来的信号。
	col = mix(col, col * 1.16 + wet_tint * 0.10, wet_mask * 0.55);
	ALBEDO = col;
	ROUGHNESS = mix(mix(0.94, 0.45, wet_mask), 0.80, stone_mix);
	SPECULAR = 0.18;
	METALLIC = wet_mask * 0.04;
	// 世界三平面法线只取顶面，地面侧壁不需要法线细节
	NORMAL_MAP = texture(road_normal, p * tex_scale).rgb;
	NORMAL_MAP_DEPTH = 0.55;
}
