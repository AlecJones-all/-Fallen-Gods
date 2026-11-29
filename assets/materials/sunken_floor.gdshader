shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// 第 5 关沉没大教堂的湿石地面：错缝石板 + 低洼湿斑，湿处降粗糙度反光。
// 与第 4 关的 chapel_pavement 分开，那边带铜嵌线和窗色光斑，是礼拜堂专用。

uniform sampler2D stone_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float wet_amount : hint_range(0.0, 1.0) = 0.7;
uniform float tint_strength : hint_range(0.0, 1.0) = 0.35;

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

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	float foot = max(max(fwidth(p.x), fwidth(p.y)), 0.00001);

	float row = floor(p.y / 1.3);
	vec2 brick = vec2(p.x / 2.2 + mod(row, 2.0) * 0.5, p.y / 1.3);
	vec2 grid = min(fract(brick), 1.0 - fract(brick)) * vec2(2.2, 1.3);
	float edge = min(grid.x, grid.y);
	float joint = smoothstep(0.006, max(0.05, foot * 1.4), edge);

	vec3 base = mix(vec3(0.075, 0.088, 0.094), vec3(0.19, 0.19, 0.175), hash(floor(brick)));
	float grain = dot(texture(stone_tex, p * 0.32).rgb, vec3(0.33, 0.5, 0.17));
	base *= 0.78 + 0.6 * grain;

	float wet = vnoise(p * 0.21) * 0.62 + vnoise(p * 0.78) * 0.38;
	wet = smoothstep(0.34, 0.86, wet) * wet_amount;

	vec3 color = base * mix(0.52, 1.0, joint);
	color = mix(color, color * vec3(0.72, 0.92, 0.95), wet * tint_strength);
	color *= mix(1.0, 0.58, wet);

	ALBEDO = color;
	ROUGHNESS = mix(0.93, 0.1, wet);
	SPECULAR = mix(0.18, 0.78, wet);
	METALLIC = mix(0.0, 0.2, wet);
}
