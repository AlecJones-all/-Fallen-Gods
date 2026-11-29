shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

// 竖井光柱：加色混合的锥体，正面朝向相机处最亮、轮廓处淡出。
// 不用体积雾/GI，纯几何体，1 个 draw call。

uniform vec3 tint : source_color = vec3(0.78, 0.88, 0.96);
uniform float strength : hint_range(0.0, 1.0) = 0.085;
uniform float top_fade : hint_range(0.0, 1.0) = 0.25;
uniform float bottom_fade : hint_range(0.0, 1.0) = 0.45;
uniform float ground_fade : hint_range(0.0, 4.0) = 2.2;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// NORMAL / VIEW 都是视图空间；正面越朝相机，说明越靠近光柱中轴
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float body = pow(facing, 1.35);

	float v = clamp(UV.y, 0.0, 1.0);
	float fade = smoothstep(0.0, bottom_fade, v) * (1.0 - smoothstep(1.0 - top_fade, 1.0, v));

	// 落地附近散开、变淡
	fade *= smoothstep(0.0, ground_fade, world_pos.y + 4.0);

	ALBEDO = tint * strength;
	ALPHA = body * fade;
}
