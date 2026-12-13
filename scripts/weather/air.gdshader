shader_type canvas_item;
render_mode unshaded;

// 大气层只绘制透光、雾带与灯晕。采样坐标固定在地图像素上，镜头移动时不会跟屏漂移。
uniform sampler2D clouds : repeat_enable, filter_linear;
uniform sampler2D relief : repeat_disable, filter_linear;
uniform vec2 extent;
uniform float clock;
uniform vec4 sky;
uniform vec2 front;
uniform float sun;

void fragment() {
	vec2 p = floor(UV * extent) + 0.5;
	vec4 mask = texture(relief, p / extent);
	vec3 color = vec3(0.0);
	float alpha = 0.0;
	float fade = 1.0 - 0.46 * mask.a;
	float sunset = sun < 0.0 ? 0.0 : pow(abs(cos(sun * 6.283185)), 5.0);
	float night = sun < 0.0 ? 0.0 : smoothstep(-0.1, 0.73, -sin(sun * 6.283185));
	if (sky.x > 0.0 || sunset > 0.0) {
		// 成束的光柱沿同一消失方向扩散，细光丝随云缘缓慢游动。
		float x = (p.x - (sun < 0.0 ? 0.54 : cos(sun * 6.283185)) * p.y) / (1.0 + p.y * 0.0014);
		float beam = texture(clouds, vec2(x * 2.5 - clock * 2.0, 76.0 + clock * 1.7) / 256.0).r;
		float thread = texture(clouds, vec2(x * 11.0 - clock * 6.0, 124.0 + clock * 1.5) / 256.0).r;
		float haze = 0.55 + 0.45 * texture(clouds, (p - vec2(clock * 5.0, 0.0)) / 256.0).r;
		float rays = (0.41 * smoothstep(0.39, 0.76, beam) + 0.14 * smoothstep(0.5, 0.79, thread)) * haze;
		float light = rays * (sky.x + 0.72 * sunset) * fade;
		color += mix(vec3(1.0, 0.926, 0.63), vec3(1.0, 0.62, 0.35), sunset * smoothstep(-0.6, 0.6, -cos(sun * 6.283185))) * light;
		alpha += light;
	}
	if (sky.y > 0.0 || night > 0.0) {
		float glow = (0.17 + 0.21 * mask.b) * max(sky.y, night);
		color += mix(vec3(0.085, 0.16, 0.42), vec3(1.0, 0.62, 0.18), smoothstep(0.04, 0.68, mask.b)) * glow;
		alpha += glow;
	}
	if (sky.z + sky.w + front.x + front.y > 0.0) {
		// 两层不同速度的雾带。用低频扰动打散直线，降低山顶的雾量。
		vec2 wind = vec2(clock * 6.0, -clock * 0.85);
		float eddy = texture(clouds, (p - wind) / 176.0).r;
		vec2 drift = p + vec2(12.0, 22.0) * (eddy - 0.5);
		float low = texture(clouds, (drift * vec2(0.84, 2.2) - wind) / 256.0).r;
		float high = texture(clouds, (drift * vec2(1.2, 3.6) - wind * 2.1) / 256.0).r;
		float mist = smoothstep(0.28, 0.74, low * 0.59 + high * 0.41 + 0.08 * mask.g - 0.11 * mask.r);
		float fog = ((0.07 + 0.57 * mist) * sky.w + (0.04 + 0.15 * mist) * front.x) * fade;
		float damp = (0.095 + 0.39 * mist) * front.y * fade;
		float rain = (0.015 + 0.15 * mist) * sky.z * fade;
		color += (vec3(0.89, 0.95, 1.0) * fog + vec3(0.96, 0.98, 0.88) * damp + vec3(0.64, 0.8, 0.92) * rain) * (1.0 - 0.6 * night);
		alpha += fog + damp + rain;
	}
	COLOR = vec4(color / max(0.0001, alpha), min(alpha, 0.68));

}
