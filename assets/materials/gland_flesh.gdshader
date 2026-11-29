shader_type spatial;
render_mode diffuse_burley;

// 第 8 关「腺海」腺体组织 / 骨膜岩石。
//
// 源件（Meshy 出的 5—6K 面小件）贴在滩面上是"摆件"，不是"长在那儿的东西"：
// 边缘和滩面之间没有过渡，也没有生命感。这里做三件事，都很轻：
//   1. 沿法线呼吸（腺体）或不动（骨，breathe_amp = 0）
//   2. 边缘 fresnel 自发光，和海的脉络同色系、同 12 s 心跳
//   3. 压饱和：源贴图偏奶白，直接摆会和滩面脱节

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 rim_color : source_color = vec4(0.45, 0.80, 0.76, 1.0);
uniform float rim_amount = 0.22;
uniform float breathe_amp = 0.0;
uniform float breathe_speed = 1.15;
uniform float pulse_period = 12.0;

void vertex() {
	if (breathe_amp > 0.0) {
		// 用实例世界位置错开相位：同一批腺体不能整片一起胀，那读成"整体在抖"。
		vec3 origin = MODEL_MATRIX[3].xyz;
		float phase = sin(TIME * breathe_speed + (origin.x + origin.z) * 0.42);
		VERTEX += NORMAL * phase * breathe_amp;
	}
}

void fragment() {
	vec3 tex = texture(albedo_tex, UV).rgb;
	ALBEDO = tex * tint.rgb;
	ROUGHNESS = 0.74;
	METALLIC = 0.0;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	float pulse = 0.55 + 0.45 * sin(TIME * 6.2831853 / pulse_period);
	EMISSION = rim_color.rgb * fres * rim_amount * pulse;
}
