shader_type spatial;
// 第 1 关墙外远景：雾里的村子只留剪影。
//
// 之前用 `far` 平色 StandardMaterial，21:9 下墙外就是一排同色的方块，
// 既没有远近也没有高度差——跟没画一样。这里做三件事：
// 1. 竖直渐变（越高越淡），让屋顶和墙体分开；
// 2. 按到相机的距离混向雾色（正交相机下这是唯一可用的空气透视）；
// 3. 极低对比的竖向纹理，避免整块纯色。

render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_disabled;

uniform vec4 far_color : source_color = vec4(0.20, 0.225, 0.28, 1.0);
uniform vec4 fog_color : source_color = vec4(0.07, 0.08, 0.105, 1.0);
uniform float fade_start = 28.0;
uniform float fade_end = 74.0;
uniform float fade_strength : hint_range(0.0, 1.0) = 0.85;
uniform float height_span = 12.0;
uniform float graybox : hint_range(0.0, 1.0) = 0.0;

varying vec3 w_pos;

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
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float h = clamp(w_pos.y / height_span, 0.0, 1.0);
	vec3 col = far_color.rgb * (0.66 + 0.62 * h);
	// 竖向纹理：像烧过的木板/烟柱，强度很低，只避免"纯色块"
	float st = vnoise(vec3((w_pos.x + w_pos.z) * 1.1, w_pos.y * 0.30, 1.0));
	col *= 0.92 + 0.16 * st;
	// 空气透视：正交相机下没有距离雾，只能自己按到相机的距离混雾色
	float d = distance(CAMERA_POSITION_WORLD, w_pos);
	col = mix(col, fog_color.rgb, smoothstep(fade_start, fade_end, d) * fade_strength);

	if (graybox > 0.5) {
		ALBEDO = vec3(0.50);
	} else {
		ALBEDO = col;
	}
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}
