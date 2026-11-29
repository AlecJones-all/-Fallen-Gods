shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// 第2关远景剪影：墙外 6—20 m 的断墙、骨拱残架用这一支。
// 目的只有一个——21:9 两端不露黑。所以它不参与光照（unshaded），
// 只用竖直渐变把"地面高度"与"天空"压在一起，再让雾把它吃掉一半。

uniform vec3 base_color : source_color = vec3(0.150, 0.146, 0.150);
uniform vec3 top_color : source_color = vec3(0.108, 0.106, 0.116);
uniform vec3 haze_color : source_color = vec3(0.190, 0.192, 0.205);
uniform float haze_height : hint_range(0.0, 8.0) = 1.6;
uniform float noise_amount : hint_range(0.0, 1.0) = 0.35;
uniform float scale = 0.55;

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
	float y = world_pos.y;
	vec3 col = mix(base_color, top_color, smoothstep(0.0, 5.5, y));
	// 贴地一段雾色，剪影的脚不会像被刀切过
	col = mix(haze_color, col, smoothstep(0.0, haze_height, y));
	float n = vnoise(vec2(world_pos.x + world_pos.z, y * 1.7) * scale);
	col *= 1.0 - noise_amount * 0.5 + noise_amount * n;
	ALBEDO = col;
	ROUGHNESS = 1.0;
}
