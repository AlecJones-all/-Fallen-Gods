shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// 第6关墙体：三平面采样的旧石灰 + 根须水渍 + 上下明度梯度。
// 之前墙角全是一块均匀的米色（读作墙纸），问题不在贴图，而在：
//   ① 没有随高度变化的光照衰减，② 没有靠近地面的脏污，③ 没有竖向水痕。
// 现在用世界 Y 做 0—14 m 的明度带，38 m 的竖井会自然暗进雾里。

uniform sampler2D wall_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D wall_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;

uniform vec3 wall_tint : source_color = vec3(0.52, 0.49, 0.44);
uniform vec3 grime_tint : source_color = vec3(0.09, 0.075, 0.068);
uniform vec3 stain_tint : source_color = vec3(0.20, 0.10, 0.085);

uniform float tex_scale = 0.19;
uniform float grime_height : hint_range(0.5, 6.0) = 1.7;   // 墙脚脏污向上爬的高度
uniform float stain_amount : hint_range(0.0, 1.0) = 0.45;
uniform float top_darken : hint_range(0.0, 1.0) = 0.55;    // 高处压暗（竖井用）
uniform float top_start : hint_range(2.0, 30.0) = 9.0;
uniform float top_end : hint_range(6.0, 60.0) = 26.0;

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
	// 贴图只取 55% 的对比度：满强度铺在整面墙上会读成"墙纸"。
	vec3 albedo = wall_tint * (0.62 + 0.62 * tex);

	// 大块色差：避免整面一个色
	float patch = fbm(slab * 0.035 + 4.0);
	albedo *= 0.78 + patch * 0.44;

	// 墙脚脏污（低频斑块 + 向上渐隐）
	float grime_h = 1.0 - smoothstep(0.0, grime_height, max(y + 1.6, 0.0));
	float grime_mask = smoothstep(0.30, 0.72, fbm(slab * 0.28 + 9.0));
	albedo = mix(albedo, grime_tint, grime_h * (0.35 + 0.65 * grime_mask));

	// 竖向水痕：横向高频、纵向低频，形成长条
	float streak = fbm(vec2(slab.x * 0.55, y * 0.055) + 21.0);
	streak = smoothstep(0.55, 0.86, streak) * smoothstep(1.2, 4.0, y);
	albedo = mix(albedo, stain_tint, streak * stain_amount);

	// 高处压暗：竖井越往上越接近背景，减少"纸板感"
	float high = smoothstep(top_start, top_end, y);
	albedo *= mix(1.0, 1.0 - top_darken, high);

	ALBEDO = albedo;
	ROUGHNESS = mix(0.9, 0.72, streak);
	SPECULAR = 0.22;
	NORMAL_MAP = triplanar(wall_normal, world_pos, n, tex_scale);
	NORMAL_MAP_DEPTH = 0.75;
}
