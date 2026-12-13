// 像素艺术动态天空着色器（Godot 4.7 canvas_item）
shader_type canvas_item;
render_mode unshaded;

// 256x256 无缝灰度噪声云图
uniform sampler2D clouds : repeat_enable, filter_linear;
// 驱动云层飘移与星光闪烁的时钟
uniform float clock;
// 落日过渡参数（0白昼 1橙紫落日）
uniform float amber;
// 视角水平偏航对应的像素偏移
uniform float yaw;
// 气候强度：x日光 y月夜 z雨 w雾（0..1.5）
uniform vec4 climate;
// 降雪气候强度（仅改变天色云态，不画雪花）
uniform float snow;
// 地平线屏幕纵坐标（像素，镜头下俯可达-180）
uniform float horizon = 49.0;

// 二维坐标无正弦哈希，生成稳定随机值
float hash12(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// 采样两阶叠加的无缝噪声以生成积云轮廓
float cloud_fbm(vec2 uv) {
	return texture(clouds, uv).r * 0.65 + texture(clouds, uv * 2.03 + vec2(0.37, 0.61)).r * 0.35;
}

// 计算单层视差云朵的明暗着色与不透明度
vec4 cloud_layer(vec2 uv, float thresh, vec3 lit_col, vec3 dark_col) {
	float n = cloud_fbm(uv);
	float n_up = cloud_fbm(uv - vec2(0.0, 0.035));
	float a = smoothstep(thresh, thresh + 0.06, n);
	float shade = clamp(0.45 + (n - n_up) * 4.2, 0.0, 1.0);
	return vec4(mix(dark_col, lit_col, shade), a);
}

// 片元主函数：量化240x160像素并合成天色、日月星辰、双层云与雨雪雾
void fragment() {
	vec2 p = floor(UV * vec2(240.0, 160.0));
	float a = clamp(amber, 0.0, 1.0);
	float day_k = 1.0 - clamp(climate.y, 0.0, 1.0);
	float night_k = clamp(climate.y, 0.0, 1.5);
	float rain = clamp(climate.z, 0.0, 1.5);
	float fog = clamp(climate.w, 0.0, 1.5);
	float sn = clamp(snow, 0.0, 1.5);
	float grad = clamp(max(horizon - p.y, 0.0) / 49.0, 0.0, 1.0);
	vec3 day_sky = mix(vec3(250.0, 250.0, 221.0) / 255.0, vec3(48.0, 134.0, 212.0) / 255.0, grad);
	vec3 sun_sky = mix(vec3(0.98, 0.54, 0.18), mix(vec3(0.76, 0.30, 0.46), vec3(0.24, 0.16, 0.44), grad), grad);
	vec3 sky = mix(day_sky, sun_sky, a) * day_k + mix(vec3(0.11, 0.17, 0.30), vec3(0.04, 0.06, 0.14), grad) * night_k;
	float weather = clamp(rain * 0.85 + sn * 0.65, 0.0, 1.0);
	vec3 ov_col = (vec3(0.40, 0.45, 0.52) * rain + vec3(0.78, 0.84, 0.90) * sn) / max(rain + sn, 0.001);
	vec3 ov_lit = ov_col * (day_k + night_k * 0.26);
	sky = mix(sky, ov_lit, weather * 0.72);
	float above = (1.0 - smoothstep(horizon - 2.0, horizon + 1.0, p.y));
	float sky_vis = above * clamp(1.0 - weather * 0.9 - fog * 0.5, 0.0, 1.0);
	float sun_d = length(p - vec2(151.0 - yaw, horizon - 35.0 + a * 13.0));
	float sun_core = step(sun_d, 4.8);
	vec3 sun_col = mix(mix(vec3(1.0, 0.94, 0.70), vec3(1.0, 0.46, 0.16), a), mix(vec3(1.0, 0.99, 0.88), vec3(1.0, 0.82, 0.36), a), sun_core);
	sky = mix(sky, sun_col * min(day_k, 1.2), max(sun_core, (1.0 - smoothstep(4.5, 13.0, sun_d)) * 0.38) * sky_vis * clamp(day_k, 0.0, 1.0));
	vec2 mp = p - vec2(135.0 - yaw, horizon - 31.0);
	float moon_disc = step(length(mp), 4.5) * step(3.8, length(mp - vec2(2.2, -1.6)));
	sky = mix(sky, vec3(0.95, 0.97, 1.0), max(moon_disc, (1.0 - smoothstep(2.0, 9.0, length(mp))) * 0.16) * sky_vis * clamp(night_k, 0.0, 1.0));
	float sh = hash12(floor(vec2(p.x + yaw * 0.15, p.y - horizon) + 0.5));
	float tw = 0.55 + 0.45 * sin(clock * (1.8 + fract(sh * 53.0) * 2.4) + sh * 62.8);
	sky += vec3(0.88, 0.93, 1.0) * step(0.988, sh) * step(4.8, length(mp)) * tw * night_k * clamp(1.0 - day_k * 0.7, 0.0, 1.0) * (1.0 - smoothstep(horizon - 14.0, horizon - 2.0, p.y)) * clamp(1.0 - weather - fog * 0.7, 0.0, 1.0);
	float thresh = 0.57 - clamp(rain * 0.24 + sn * 0.16, 0.0, 0.38);
	vec3 c_lit = mix(mix(vec3(0.98, 0.99, 1.0), vec3(1.0, 0.68, 0.42), a) * day_k + vec3(0.24, 0.31, 0.46) * night_k, ov_lit * 1.15, weather);
	vec3 c_dark = mix(mix(vec3(0.75, 0.84, 0.94), vec3(0.45, 0.28, 0.46), a) * day_k + vec3(0.09, 0.13, 0.22) * night_k, ov_lit * mix(0.54, 0.78, sn / max(rain + sn, 0.001)), weather);
	float c_mask = (1.0 - smoothstep(horizon - 10.0, horizon + 1.0, p.y));
	vec4 c1 = cloud_layer(vec2((p.x + yaw * 0.25 + clock * 2.0) / 192.0, (p.y - horizon) / 84.0), thresh, c_lit, c_dark);
	vec4 c2 = cloud_layer(vec2((p.x + yaw * 0.55 + clock * 4.5) / 136.0 + 0.37, (p.y - horizon) / 64.0 + 0.29), thresh + 0.03, c_lit, c_dark);
	sky = mix(mix(sky, c1.rgb, c1.a * c_mask * 0.85), c2.rgb, c2.a * c_mask * 0.95);
	vec3 fog_col = mix(mix(vec3(250.0, 250.0, 221.0) / 255.0, vec3(0.94, 0.56, 0.32), a * 0.8) * day_k + vec3(0.14, 0.20, 0.34) * night_k, ov_lit, weather * 0.65);
	COLOR = vec4(clamp(mix(sky, fog_col, clamp(fog * (0.42 + 0.58 * (1.0 - grad * 0.65)), 0.0, 1.0)), 0.0, 1.0), 1.0);
}
