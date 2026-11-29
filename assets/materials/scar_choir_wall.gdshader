shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// 第12关墙体：象牙白灰泥 + 竖向疤裂（红，极弱）+ 墙脚血渍 + 上部压暗。
// 与第6关的区别：水痕换成"疤"——竖条更宽、边缘更硬、颜色偏红；
// 高处压暗更狠（穹庭线架悬在 13 m，墙的上半段只是氛围底）。

uniform sampler2D wall_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D wall_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;

uniform vec3 wall_tint : source_color = vec3(0.700, 0.672, 0.620);
uniform vec3 grime_tint : source_color = vec3(0.100, 0.082, 0.070);
uniform vec3 scar_tint : source_color = vec3(0.360, 0.075, 0.055);

uniform float tex_scale = 0.17;
uniform float grime_height : hint_range(0.5, 6.0) = 1.9;
uniform float scar_amount : hint_range(0.0, 1.0) = 0.38;
uniform float top_darken : hint_range(0.0, 1.0) = 0.62;
uniform float top_start : hint_range(2.0, 30.0) = 8.0;
uniform float top_end : hint_range(6.0, 60.0) = 24.0;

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
	return 0.58 * vnoise(p) + 0.28 * vnoise(p * 2.11) + 0.14 * vnoise(p * 4.07);
}

vec3 triplanar(sampler2D tex, vec3 p, vec3 n, float scale) {
	vec3 w = abs(n);
	w /= max(w.x + w.y + w.z, 0.0001);
	vec3 x = texture(tex, p.zy * scale).rgb;
	vec3 y = texture(tex, p.xz * scale).rgb;
	vec3 z = texture(tex, p.xy * scale).rgb;
	return x * w.x + y * w.y + z * w.z;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(world_normal);
	float y = world_pos.y;
	vec2 slab = vec2(world_pos.x + world_pos.z, y);

	vec3 tex = triplanar(wall_tex, world_pos, n, tex_scale);
	vec3 albedo = wall_tint * (0.66 + 0.58 * tex);

	// 大块色差
	float patch = fbm(slab * 0.04 + 4.0);
	albedo *= 0.80 + patch * 0.40;

	// 墙脚脏污
	float grime_h = 1.0 - smoothstep(0.0, grime_height, max(y + 1.4, 0.0));
	float grime_mask = smoothstep(0.30, 0.72, fbm(slab * 0.26 + 9.0));
	albedo = mix(albedo, grime_tint, grime_h * (0.35 + 0.65 * grime_mask));

	// 竖向疤裂：横向高频、纵向低频；比水痕宽、硬，颜色偏暗红
	float streak = fbm(vec2(slab.x * 0.34, y * 0.045) + 21.0);
	streak = smoothstep(0.58, 0.84, streak) * smoothstep(1.0, 3.0, y);
	float streak_core = fbm(vec2(slab.x * 0.9, y * 0.12) + 33.0);
	streak_core = smoothstep(0.62, 0.80, streak_core) * streak;
	albedo = mix(albedo, scar_tint, streak * scar_amount);
	albedo = mix(albedo, scar_tint * 1.8, streak_core * scar_amount);

	// 高处压暗：穹庭吊挂的东西都在上半段，墙不能抢戏
	float high = smoothstep(top_start, top_end, y);
	albedo *= mix(1.0, 1.0 - top_darken, high);

	ALBEDO = albedo;
	ROUGHNESS = mix(0.88, 0.66, streak_core);
	SPECULAR = 0.24;
	NORMAL_MAP = triplanar(wall_normal, world_pos, n, tex_scale);
	NORMAL_MAP_DEPTH = 0.7;
}
