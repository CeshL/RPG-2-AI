shader_type canvas_item;
render_mode unshaded, blend_add;

uniform vec4 light_color : source_color;
uniform vec4 dust_color : source_color;
instance uniform vec2 travel = vec2(90.0, 200.0);
instance uniform float half_width = 42.0;
instance uniform float phase = 0.0;

// 横向坐标以光锥半宽为单位。每条光丝有独立的摆幅、亮度与消长周期。
float filament(float x, float center, float width, float clock, float depth) {
	float drift = 0.12 * sin(clock + depth * 1.3) + 0.06 * sin(1.7 * clock);
	float pulse = 0.55 + 0.45 * sin(clock * 1.24 + center * 9.0);
	float d = (x - center - drift) / width;
	return exp2(-d * d) * pulse;
}

// 使用区块逻辑像素，1px / 2px 光点不会随光束斜切。每格只算一颗并留足漂移余量。
float motes(vec2 pixel, float time) {
	vec2 cell_size = vec2(11.0, 14.0);
	vec2 cell = floor(pixel / cell_size);
	vec3 seed = fract((cell.xyx + phase) * vec3(0.1031, 0.1030, 0.0973));
	seed += dot(seed, seed.yzx + 33.33);
	vec3 r = fract((seed.xxy + seed.yzz) * seed.zyx);
	float clock = time * (0.44 + 0.37 * r.z) + 6.283 * r.x;
	vec2 drift = vec2(3.5 * sin(clock), 4.9 * cos(clock * 0.83 + r.y * 6.283));
	vec2 point = floor(0.5 * cell_size + drift);
	vec2 delta = floor(pixel) - cell * cell_size - point;
	float size = 1.0 + step(0.72, r.y);
	if (min(delta.x, delta.y) < 0.0 || max(delta.x, delta.y) >= size) {
		return 0.0;
	}
	return smoothstep(-0.82, 0.94, sin(clock * 2.6 + r.z * 19.0));
}

void fragment() {
	vec2 pixel = UV * vec2(travel.x + 2.0 * half_width, travel.y);
	float depth = UV.y;
	float wind = TIME * 0.46 + phase;
	float offset = pixel.x - half_width - travel.x * depth;
	// 冠心固定，靠近地面时与光斑同步摆动。
	offset -= 2.6 * smoothstep(0.0, 0.90, depth) * sin(wind);
	float width = mix(15.0, half_width - 4.0, depth);
	float x = offset / width;
	float envelope = smoothstep(0.0, 0.18, depth) * (1.0 - smoothstep(0.81, 1.0, depth));
	envelope *= 1.0 - smoothstep(0.35, 1.0, abs(x));
	envelope *= COLOR.a;

	// 宽雾承载主要亮度，五条重叠的柔纹只改变局部透光率。
	float strands = 0.30 * filament(x, -0.56, 0.29, wind * 0.86, depth);
	strands += 0.38 * filament(x, -0.22, 0.36, wind * 1.12 + 1.7, depth);
	strands += 0.24 * filament(x, 0.08, 0.20, wind * 1.38 + 4.2, depth);
	strands += 0.34 * filament(x, 0.36, 0.32, wind * 0.95 + 2.1, depth);
	strands += 0.23 * filament(x, 0.66, 0.23, wind * 1.21 + 0.6, depth);
	float haze = (0.46 + 0.05 * sin(wind * 1.3)) * exp2(-1.5 * x * x);
	float glow = light_color.a * min(1.0, haze + strands);
	float sparkle = motes(pixel, TIME);
	// 加法混合由 alpha 控制总增量，微尘亮起时替换雾光，避免把两份亮度叠在路面上。
	COLOR = vec4(mix(light_color.rgb, dust_color.rgb, sparkle), envelope * mix(glow, dust_color.a, sparkle));
}
