shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// 第9关墙体：苔绿灰泥 + 等距细金线纹（壁毯经线，不是疤）+ 墙脚青苔 + 上部压暗。
// 与第12关的区别：线条是"织出来的"——等距、纤细、偶尔断线，颜色偏金偏绿；
// 没有血渍。高处压暗仍然要狠（吊线阵悬在 9—10 m，墙只是氛围底）。

uniform sampler2D wall_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D wall_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;

uniform vec3 wall_tint : source_color = vec3(0.560, 0.600, 0.520);
uniform vec3 grime_tint : source_color = vec3(0.085, 0.105, 0.082);
uniform vec3 pin_tint : source_color = vec3(0.470, 0.400, 0.220);

uniform float tex_scale = 0.17;
uniform float grime_height : hint_range(0.5, 6.0) = 1.7;
uniform float pin_spacing : hint_range(0.6, 6.0) = 2.1;
uniform float pin_amount : hint_range(0.0, 1.0) = 0.5;
uniform float top_darken : hint_range(0.0, 1.0) = 0.60;
uniform float top_start : hint_range(2.0, 30.0) = 7.0;
uniform float top_end : hint_range(6.0, 60.0) = 22.0;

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
	// 经线沿"墙面横向"铺：用 x+z 让任意朝向的墙都有等距细线
	float u = world_pos.x + world_pos.z;
	vec2 slab = vec2(u, y);

	vec3 tex = triplanar(wall_tex, world_pos, n, tex_scale);
	vec3 albedo = wall_tint * (0.66 + 0.58 * tex);

	// 大块色差
	float patch = fbm(slab * 0.04 + 4.0);
	albedo *= 0.80 + patch * 0.40;

	// 墙脚青苔：带绿的脏污，比第12关的血渍安静
	float grime_h = 1.0 - smoothstep(0.0, grime_height, max(y + 1.4, 0.0));
	float grime_mask = smoothstep(0.30, 0.72, fbm(slab * 0.26 + 9.0));
	albedo = mix(albedo, grime_tint, grime_h * (0.35 + 0.65 * grime_mask));

	// 等距细金线纹：每 pin_spacing 一根，宽约 3 cm，噪声让它偶尔断线
	float coord = u / pin_spacing;
	float cell = abs(fract(coord) - 0.5) * pin_spacing;
	float foot_u = max(fwidth(u), 0.0001);
	float line = 1.0 - smoothstep(0.012, 0.012 + foot_u * 1.4, cell);
	float life = smoothstep(0.42, 0.62, fbm(vec2(coord * 13.1, y * 0.06) + 21.0));
	line *= life * smoothstep(0.4, 2.0, y); // 线从离地半米以上开始
	albedo = mix(albedo, pin_tint, line * pin_amount);

	// 高处压暗：吊线阵在 9—10 m，墙的上半段不能抢戏
	float high = smoothstep(top_start, top_end, y);
	albedo *= mix(1.0, 1.0 - top_darken, high);

	ALBEDO = albedo;
	ROUGHNESS = mix(0.86, 0.60, line * 0.6);
	SPECULAR = 0.24;
	NORMAL_MAP = triplanar(wall_normal, world_pos, n, tex_scale);
	NORMAL_MAP_DEPTH = 0.7;
}
