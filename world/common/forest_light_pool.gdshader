shader_type canvas_item;
render_mode unshaded, blend_add;

uniform vec4 light_color : source_color;
instance uniform float phase = 0.0;

float hash(vec2 p) {
	vec3 v = fract(p.xyx * 0.1031);
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float leaves(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x),
			mix(hash(i + vec2(0, 1)), hash(i + vec2(1)), f.x), f.y);
}

void fragment() {
	float wind = TIME * 0.46 + phase;
	vec2 sway = vec2(2.6 * sin(wind), 0.9 * cos(wind * 1.17));
	vec2 uv = UV - sway / vec2(104.0, 48.0);
	vec2 p = uv * vec2(9.0, 6.0) + phase;
	p.x += 0.22 * sin(1.5 * wind + p.y);
	float openings = leaves(p) * 0.66 + leaves(p * 2.5 + sway * 0.4) * 0.34;
	float dapples = smoothstep(0.25, 0.74, openings);
	float feather = 1.0 - smoothstep(0.75, 0.94, length(UV * 2.0 - 1.0));
	float mask = sqrt(texture(TEXTURE, uv).a) * feather;
	float glow = (0.91 + 0.09 * sin(wind * 1.3)) * (0.32 + 0.83 * dapples);
	COLOR = vec4(light_color.rgb, light_color.a * min(1.0, glow * mask));
}
