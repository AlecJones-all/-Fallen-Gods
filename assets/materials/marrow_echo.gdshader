shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, shadows_disabled, depth_draw_never;

// 「旧世界回声」：从狼口中吐出的半透明记忆团。
// 三层叠加：菲涅尔亮边（雾膜）→ 流动噪点（撕裂胶片）→ 暖芯（家中那盏灯）。

uniform vec4 membrane_color : source_color = vec4(0.55, 0.68, 0.66, 1.0);
uniform vec4 film_color : source_color = vec4(0.80, 0.90, 0.86, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.82, 0.52, 1.0);
uniform float wisp_scale = 2.6;
uniform float flow_speed = 0.45;
uniform float rim_power = 2.2;
uniform float film_amount = 0.55;
uniform float core_amount = 0.40;
uniform float intensity = 1.0;

float _hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float _noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(_hash(i), _hash(i + vec2(1.0, 0.0)), u.x),
		mix(_hash(i + vec2(0.0, 1.0)), _hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float _wisps(vec2 uv, float t) {
	vec2 p = uv * wisp_scale;
	float v = 0.0;
	float amp = 0.55;
	for (int i = 0; i < 3; i++) {
		v += _noise(p + vec2(t * (0.6 + float(i) * 0.35), -t * (0.4 + float(i) * 0.22))) * amp;
		p *= 2.13;
		amp *= 0.5;
	}
	return v;
}

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	float t = TIME * flow_speed;
	// 上下各有一套相位，胶片才像"两层记忆叠着撕"。
	float w_a = _wisps(UV * 2.0 + vec2(0.0, floor(UV.y * 6.0) * 0.37), t);
	float w_b = _wisps(UV * 3.1 + vec2(4.7, 1.3), t * 1.35);
	float film = smoothstep(0.42, 0.85, w_a * 0.6 + w_b * 0.55);
	// 撕裂边：噪声抬高的地方才透出胶片，边缘保持雾膜。
	float tear = smoothstep(0.35, 0.9, w_b);
	vec3 col = membrane_color.rgb * rim * 1.35;
	col = mix(col, film_color.rgb, film * film_amount * (0.4 + 0.6 * tear));
	// 暖芯：靠近视线中心且靠近"记忆平面"中心时透出暖光。
	float core = (1.0 - rim) * core_amount * (0.55 + 0.45 * sin(t * 2.2));
	col += core_color.rgb * core * smoothstep(0.2, 0.9, w_a);
	ALBEDO = col * intensity;
	// 撕裂处最亮，边缘只留薄雾。
	ALPHA = clamp((rim * 0.85 + film * 0.5 + core) * intensity, 0.0, 1.0);
}
