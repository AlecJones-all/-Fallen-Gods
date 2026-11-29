shader_type spatial;
// 第 1 关通用表面：石砌 / 木板 / 白灰墙 / 屋顶共用一支，靠 uniform 换皮。
//
// 为什么不再用纯色 + 噪声（`village_snow.gdshader` 的做法）：纯色在正交俯视下
// 无论怎么叠噪声都读成"纸片"。第 4 关的 ashlar 已经证明：三平面贴图 + 明暗分层
// 才是让体量回到石头/木头的最小代价。这里把同一套机制参数化，一关内三种材质。
//
// 雪一律按世界法线盖（`snow_start` 越低越容易积雪），不叠白板——
// 每个盒子顶上放白片会让整屏都是漂浮的白平板，立面和顶面反而分不开。
//
// `footprint`：正交相机下一像素多少米，用来把细线（墙脚、烟痕）在远处融掉。

render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float tex_mix : hint_range(0.0, 1.0) = 0.0;
uniform float tex_scale = 0.45;
uniform vec4 tint : source_color = vec4(0.45, 0.44, 0.47, 1.0);
uniform float base_roughness : hint_range(0.0, 1.0) = 0.92;

uniform vec4 snow_color : source_color = vec4(0.60, 0.66, 0.78, 1.0);
/// 法线朝上到什么程度开始积雪（0.5 = 45° 以上全雪）
uniform float snow_start : hint_range(0.0, 1.0) = 0.55;
uniform float snow_blend : hint_range(0.02, 1.0) = 0.28;
uniform float snow_noise : hint_range(0.0, 1.0) = 0.40;
uniform float snow_amount : hint_range(0.0, 1.0) = 1.0;
/// 雪的明度倍率：屋顶雪压一档，否则俯视下屋顶比地面还亮，抢掉街面
uniform float snow_level : hint_range(0.0, 1.5) = 1.0;
uniform float snow_scale = 0.60;

/// 炭化：火往上烧，越高越黑（0 = 不炭化）
uniform float soot : hint_range(0.0, 1.0) = 0.0;
uniform float soot_height = 7.0;
/// 竖向烟痕 / 水渍
uniform float streak : hint_range(0.0, 1.0) = 0.0;
/// 墙脚脏污：贴地一圈压暗，能立刻把墙"按"在地上
uniform float grime : hint_range(0.0, 1.0) = 0.55;
uniform float grime_height = 1.6;

uniform float graybox : hint_range(0.0, 1.0) = 0.0;

varying vec3 w_pos;
varying vec3 w_normal;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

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
	vec3 n = normalize(w_normal);

	// —— 三平面采样：盒子被非均匀缩放时 UV 会拉伸，世界坐标采样不受影响 ——
	vec3 body = tint.rgb;
	if (tex_mix > 0.001) {
		vec3 w = pow(abs(n), vec3(4.0));
		w /= (w.x + w.y + w.z);
		vec2 uvx = w_pos.zy * tex_scale;
		vec2 uvy = w_pos.xz * tex_scale;
		vec2 uvz = w_pos.xy * tex_scale;
		vec3 tex = texture(albedo_tex, uvx).rgb * w.x
			+ texture(albedo_tex, uvy).rgb * w.y
			+ texture(albedo_tex, uvz).rgb * w.z;
		// 贴图给的是明暗关系，色相仍由 tint 决定，三种材质才能共用一张图。
		// 增益必须收在 0.55—1.25：给到 1.55 时 tint 0.55 的灰墙会被推到 0.93，
		// 整条街读成白盒子（第一版就是这样过曝的）。
		float lum = dot(tex, vec3(0.299, 0.587, 0.114));
		body = mix(tint.rgb, tint.rgb * mix(0.55, 1.25, lum), tex_mix);
	}

	// —— 雪：按世界法线，雪线用噪声打碎 ——
	float nz = vnoise(w_pos * snow_scale);
	float up = smoothstep(snow_start, snow_start + snow_blend, n.y + (nz - 0.5) * snow_noise);
	up *= snow_amount;

	// —— 炭化：越高越黑 + 竖向烟痕 ——
	float burn = soot * smoothstep(0.18, 1.0, clamp(w_pos.y / max(soot_height, 0.1), 0.0, 1.0));
	body *= 1.0 - burn * 0.72;
	if (streak > 0.001) {
		// 沿墙长方向的低频、竖直方向的高频 = 一条条往下淌的烟痕
		float st = vnoise(vec3((w_pos.x + w_pos.z) * 1.8, w_pos.y * 0.26, 4.0));
		body *= 1.0 - streak * smoothstep(0.52, 0.92, st) * 0.5;
	}

	// —— 墙脚脏污：贴地一圈压暗 + 灰 ——
	float base = 1.0 - smoothstep(0.0, grime_height, w_pos.y);
	body = mix(body, body * 0.42, base * grime);

	// 雪面斑驳：雪不是一张白纸，风扫、化冻、落灰都会留下大尺度明暗。
	// 两层颗粒 + 一层低频斑块，纯白平铺在正交俯视下等于没画材质。
	float grain = vnoise(w_pos * 2.7) * 0.55 + vnoise(w_pos * 11.0) * 0.45;
	float mottle = vnoise(w_pos * 0.55) * 0.6 + vnoise(w_pos * 1.7) * 0.4;
	body *= 0.88 + 0.26 * grain;
	vec3 snow = snow_color.rgb * snow_level * (0.72 + 0.30 * mottle) * (0.94 + 0.12 * grain);

	if (graybox > 0.5) {
		ALBEDO = vec3(0.56, 0.57, 0.60);
		ROUGHNESS = 0.9;
		METALLIC = 0.0;
	} else {
		ALBEDO = mix(body, snow, up);
		ROUGHNESS = mix(base_roughness, 0.88, up);
		METALLIC = 0.0;
	}
}
