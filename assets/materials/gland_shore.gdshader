shader_type spatial;
// cull_disabled：同一份着色器要同时给水平滩面和竖直崖壁用，
// 崖壁是单面条带，开背面剔除会在水平机位下整片消失。
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

// 第 8 关「腺海」滩面 / 礁台。
//
// 只有一件事必须由着色器做：**潮线要跟着水位动**。
// 上一版把潮间带单独做成一块 "wet" 材质，结果是水线一动、湿沙留在原地，
// 潮水看起来像一块盖上去的板子。这里改成按"离水面的高度"算湿度，
// 水位每帧从脚本推 `wet_level`，湿痕就跟着潮水爬。

uniform sampler2D sand_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 wet_tint : source_color = vec4(0.52, 0.53, 0.64, 1.0);
uniform float tex_scale = 0.09;
uniform float wet_level = -0.3;
uniform float wet_band = 0.35;

varying vec3 v_world;
varying vec3 v_normal;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// 三平面采样：滩面是水平面，崖壁是竖直面，用一套 UV 会把贴图拉成长条。
	vec3 n = abs(normalize(v_normal));
	vec3 w = normalize(pow(n, vec3(4.0)));
	vec3 p = v_world * tex_scale;
	vec3 c = texture(sand_tex, p.zy).rgb * w.x
		+ texture(sand_tex, p.xz).rgb * w.y
		+ texture(sand_tex, p.xy).rgb * w.z;

	// 潮线：水面以上 wet_band 米之内是湿的，越靠水越暗越亮（反照率降、光泽升）。
	float above = v_world.y - wet_level;
	float wet = 1.0 - smoothstep(0.0, wet_band, above);
	// 注意：别在平地上加"水线亮痕"。滩面是水平的，`above` 处处相同，
	// 那道痕会沿噪声掩膜铺满整片滩，变成一条条对角亮带（上一版就是这样）。

	vec3 col = c * tint.rgb;
	col = mix(col, col * wet_tint.rgb, wet * 0.62);
	ALBEDO = col;
	ROUGHNESS = mix(0.92, 0.20, wet * 0.92);
	SPECULAR = mix(0.32, 0.58, wet);
	METALLIC = 0.0;
}
