shader_type spatial;

// 第 3 关「绞架市集」地面：夯泥 + 碎石 + 车辙 + 雨后水洼。
// 全程序化（不挂贴图），世界坐标采样，三段平面拼接处纹理自然连续。
// 摆位约定：中央走道沿 Z 轴（车辙压在 |x|≈1.35 两条暗带），水洼靠低频噪声阈值。
uniform bool graybox = false;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	vec2 p = wpos.xz;
	if (graybox) {
		ALBEDO = vec3(0.115, 0.125, 0.115);
		ROUGHNESS = 0.95;
	} else {
		// 夯泥底：三尺度云斑，湿冷灰褐（阴雨下整体压暗）
		float m1 = vnoise(p * 0.55);
		float m2 = vnoise(p * 2.1);
		float m3 = vnoise(p * 7.3);
		float cloud = m1 * 0.62 + m2 * 0.38;
		vec3 mud = mix(vec3(0.098, 0.088, 0.072), vec3(0.198, 0.180, 0.150), cloud);
		mud *= 0.88 + m3 * 0.24;

		// 碎石：高频阈值撒点，稍亮稍冷
		float gravel = smoothstep(0.74, 0.92, vnoise(p * 11.0 + 3.7));
		mud = mix(mud, vec3(0.255, 0.245, 0.228), gravel * 0.45);

		// 车辙：中央走道两条沿 Z 的压实暗带，边缘被噪声打断
		float rut_wobble = 0.24 * (vnoise(vec2(p.y * 0.55, p.x * 0.4)) - 0.5);
		float rut = 1.0 - smoothstep(0.12, 0.30, abs(abs(p.x + rut_wobble) - 1.35));
		mud *= mix(1.0, 0.70, rut * (0.55 + 0.45 * vnoise(p * vec2(0.9, 0.28))));

		// 中央走道被踩得板结，两侧泥更松更暗
		float path = 1.0 - smoothstep(3.4, 7.0, abs(p.x));
		mud *= mix(0.82, 1.0, path * 0.55);

		// 雨后水洼：低频阈值成片，比泥更暗一层，映一点冷天光
		float pud = smoothstep(0.63, 0.79, vnoise(p * 0.33 + vec2(7.7, 2.1)));
		pud *= 0.55 + 0.45 * smoothstep(0.35, 0.65, vnoise(p * 1.7 + 11.3));
		vec3 col = mix(mud, vec3(0.052, 0.066, 0.078), pud * 0.82);
		col += vec3(0.020, 0.026, 0.032) * pud * m1;

		ALBEDO = col;
		ROUGHNESS = mix(0.93, 0.52, pud * 0.9);
		SPECULAR = 0.25;
	}
}
