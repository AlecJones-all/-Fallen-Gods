shader_type spatial;
// 第 1 关通用"积雪"材质：底面颜色 + 朝上的面自动盖雪。
//
// 为什么不用"每块盒子顶上叠一块白板"：
// 第一版就是这么做的，结果每根梁、每块碎石都顶着一片白色平板，
// 正交俯视下整屏都是漂浮的白片，立面和顶面反而分不开。
// 按世界法线判断"朝上"才是对的——墙、梁、屋顶、瓦砾各自自动吃到该有的雪。
//
// 用法：同一支 shader 换 base_color 就是焦木 / 焦石 / 灰石三套。

render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(0.235, 0.196, 0.16, 1.0);
uniform vec4 snow_color : source_color = vec4(0.94, 0.955, 0.98, 1.0);
uniform float base_roughness : hint_range(0.0, 1.0) = 0.95;
uniform float snow_start : hint_range(0.0, 1.0) = 0.52;
uniform float snow_blend : hint_range(0.05, 1.0) = 0.30;
uniform float snow_noise : hint_range(0.0, 1.0) = 0.42;
uniform float noise_scale = 0.55;
/// 炭化程度：火往上烧，墙越高越黑（0 = 不炭化）
uniform float soot : hint_range(0.0, 1.0) = 0.0;
uniform float soot_height = 7.0;
/// 竖向烟痕 / 水渍强度
uniform float streak : hint_range(0.0, 1.0) = 0.0;

varying vec3 w_normal;
varying vec3 w_pos;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

// 三线性插值的值噪声：只用来把"雪线"打碎，不需要好看，只需要不平直
float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash13(i);
	float n100 = hash13(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash13(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash13(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash13(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash13(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash13(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash13(i + vec3(1.0, 1.0, 1.0));
	return mix(
		mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y),
		mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y),
		f.z);
}

void vertex() {
	w_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// 两层世界坐标噪声：粗的一层做"整面墙的脏"，细的一层做砂砾颗粒。
	// 纯色平面在正交俯视下会读成纸片，这一步是让体量回到"石头/木头"的最小代价。
	float grain = vnoise(w_pos * 3.1) * 0.55 + vnoise(w_pos * 11.0) * 0.45;
	float up = smoothstep(snow_start, snow_start + snow_blend, w_normal.y);
	// 雪线打碎：风扫过的雪不会沿墙顶画一条直线
	float n = vnoise(w_pos * noise_scale);
	up = clamp(up + (n - 0.5) * snow_noise, 0.0, 1.0);

	// 炭化：越往上越黑，再叠一层竖向烟痕
	vec3 body = base_color.rgb;
	float burn = soot * smoothstep(0.25, 1.0, clamp(w_pos.y / soot_height, 0.0, 1.0));
	body *= 1.0 - burn * 0.72;
	if (streak > 0.001) {
		float st = vnoise(vec3((w_pos.x + w_pos.z) * 1.7, w_pos.y * 0.30, 5.0));
		body *= 1.0 - streak * smoothstep(0.55, 0.95, st) * 0.45;
	}

	ALBEDO = mix(body, snow_color.rgb, up) * (0.86 + 0.28 * grain);
	ROUGHNESS = mix(base_roughness, 0.86, up);
	METALLIC = 0.0;
}
