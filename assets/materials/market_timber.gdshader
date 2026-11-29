shader_type spatial;

// 第 3 关「绞架市集」木作：栅栏 / 围板 / 门楼 / 远景屋排。
// 对应第 4 关 chapel_ashlar 的角色：按面法线取面内坐标，程序化板条 + 木纹 + 雨渍。
// 木材经年淋雨：板面上部偏灰、板缝与贴地处发黑，竖向挂雨痕。
uniform vec4 wood_tint : source_color = vec4(0.290, 0.220, 0.168, 1.0);
uniform float plank_h = 0.16;
varying vec3 pos;
varying vec3 face;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

float dust(vec2 p) {
	vec2 f = fract(p), i = floor(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 h = fract(sin(dot(i, vec2(13.1, 73.7)) + vec4(0.0, 13.1, 73.7, 86.8)) * 12716.43);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

void fragment() {
	vec3 n = abs(normalize(face));
	vec2 uv = n.y > 0.68 ? pos.xz : vec2(n.x > n.z ? pos.z : pos.x, pos.y);
	// 竖板条沿"高度"方向切；横放的梁木（n.y 大的面）则沿 x 切
	vec2 board_uv = n.y > 0.68 ? vec2(uv.y, uv.x) : uv;
	float broad = dust(board_uv * 1.15);
	float speck = dust(board_uv * 5.3) * 0.67 + dust(board_uv * 17.0) * 0.33;

	// 板缝：每隔 plank_h 一道横缝，缝宽随噪声走，远看不断线
	float edge = abs(fract(board_uv.y / plank_h) - 0.5);
	float joint = smoothstep(0.030, 0.055 + 0.05 * speck, edge * plank_h * 2.0);
	// 竖向雨痕：拉长的暗条纹
	float streak = dust(vec2(board_uv.x * 7.0, board_uv.y * 0.30));
	float rain = smoothstep(0.55, 0.85, streak) * 0.20;

	// 木材三色调：底色 + 宽斑 + 细斑，板缝压暗，贴地处泥污
	float patina = (0.62 + 0.24 * broad + 0.20 * speck) * mix(0.55, 1.0, joint);
	vec3 col = wood_tint.rgb * patina;
	col *= mix(vec3(1.04, 1.00, 0.95), vec3(0.86, 0.90, 0.98), broad); // 受雨面偏冷
	col = mix(col, col * vec3(0.62, 0.66, 0.72), rain);
	float grime = 1.0 - smoothstep(0.0, 0.85, pos.y);
	col = mix(col, col * vec3(0.55, 0.56, 0.52), grime * 0.5);
	ALBEDO = col;
	ROUGHNESS = 0.88;
}
