shader_type spatial;

uniform sampler2D worn_stone : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool graybox = false;
varying vec2 floor_pos;

void vertex() {
	floor_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

// How wide one screen pixel is in world metres. Every hairline below is floored by it:
// a line narrower than a pixel then widens and fades instead of blinking on and off
// as the camera creeps a fraction of a pixel (the 1.2 cm brass inlay did exactly that).
float footprint(vec2 p) {
	return max(max(fwidth(p.x), fwidth(p.y)), 0.00001);
}

// A line of half-width `width` centred on |x| = 0. Once the footprint passes the line width
// the mask is scaled by width / w, so the ink keeps its total energy: at the design camera
// this is untouched, at a distance or a grazing angle it dissolves into the stone instead of
// smearing into a fat band.
float band(float x, float width, float foot) {
	float w = max(width, foot * 0.75);
	float aa = max(fwidth(x), foot * 0.6);
	float mask = 1.0 - smoothstep(w - aa, w + aa, abs(x));
	return mask * (width / w);
}

float rubble(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	vec2 w=f*f*(3.0-2.0*f);
	vec4 h=fract(sin(dot(i,vec2(23.7,81.3))+vec4(0,23.7,81.3,105.0))*15437.16);
	return mix(mix(h.x,h.y,w.x),mix(h.z,h.w,w.x),w.y);
}
void fragment() {
	vec2 p = floor_pos;
	float foot = footprint(p);

	// --- 石板铺装：1.35 m（X）× 2.05 m（Z），沿中轴错缝 ---
	vec2 slab = p + 0.048*vec2(rubble(p*2.5),rubble(p.yx*3.3));
	float row = floor(slab.x / 1.35);
	vec2 brick = vec2(slab.x / 1.35, slab.y / 2.05 + mod(row, 2.0) * 0.5);
	vec2 grid = min(fract(brick), 1.0 - fract(brick)) * vec2(1.35, 2.05);
	// Mortar joints: the ramp grows to at least a pixel and the darkening fades in proportion,
	// so a far floor reads as plain stone instead of a crawling grid of dark lines.
	float edge = min(grid.x, grid.y);
	float ramp = max(0.028, foot * 1.2);
	float joint = smoothstep(0.005, ramp, edge);
	joint = mix(1.0, joint, min(0.028 / ramp, 1.0));
	float variation = fract(sin(dot(floor(brick), vec2(41.7, 73.9))) * 1573.1);
	float grain = dot(texture(worn_stone, p * 0.36).rgb, vec3(0.3, 0.55, 0.15));
	// Large slate flags are mottled at three scales; polished edges pick up the window light.
	float cloud = dot(texture(worn_stone, p * 0.073).rgb, vec3(0.30,0.55,0.15));
	float fleck = texture(worn_stone, p*1.35).g;
	float weather = 0.46*rubble(p*0.7)+0.32*rubble(p*2.6)+0.22*rubble(p*9.7);
	float vein = rubble(p*0.64 + rubble(p*2.3)*0.26);
	float fracture = 1.0-smoothstep(0.005,0.024+foot*0.14,abs(vein-0.47));
	float chip = smoothstep(0.60,0.80,weather)*0.15;
	vec3 stone = mix(vec3(0.059,0.067,0.081),vec3(0.135,0.14,0.149),variation);
	stone *= (0.56+weather*0.90+0.14*grain);
	vec3 color = mix(stone, vec3(0.40,0.372,0.325), chip);
	color *= mix(0.60,1.0,joint)*(1.0-0.24*fracture);
	color += vec3(0.075,0.070,0.060)*(1.0-smoothstep(0.01,0.055,abs(edge-0.047)))*weather;
	if (!graybox) {
		float r = length(p);
		float a = atan(p.y,p.x+0.00001);
		float axis = band(abs(p.x)-3.85,0.07,foot) * smoothstep(7.15,7.45,r);
		float outer = max(band(r-6.63,0.055,foot),band(r-7.17,0.082,foot));
		float inner = max(band(r-2.12,0.062,foot),band(r-2.37,0.035,foot));
		// Laurel leaves are cut in pairs from pale stone; worn joints divide the tesserae.
		float phase = fract(a*42.0/6.2831853);
		float leaf = abs((r-6.89) - (phase-0.5)*0.36) + abs(phase-0.5)*0.38;
		float laurel = 1.0-smoothstep(0.145,0.19,leaf);
		float worn = 0.63 + 0.36*sin(a*3.0+0.4)*sin(a*7.0-0.3);
		float inlay = max(max(inner,axis),max(outer,laurel)*worn);
		float gaps = smoothstep(0.02,0.13,abs(fract(a*144.0/6.2831853)-0.5));
		color = mix(color,vec3(0.49,0.425,0.31)*(0.62+grain*0.65),inlay*(0.82+0.18*gaps));
		float inner_aisle = 1.0-smoothstep(8.4,10.5,abs(p.x));
		color *= mix(0.81,1.0,inner_aisle);
		color += vec3(0.04,0.032,0.015)*band(abs(p.x)-13.4,0.11,foot);
	}
	NORMAL_MAP = normalize(vec3((grain-cloud)*0.18,(fleck-grain)*0.18,1.0))*0.5+0.5;
	ALBEDO = color;
	ROUGHNESS = 0.84;
}
