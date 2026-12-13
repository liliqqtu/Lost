shader_type canvas_item;
render_mode unshaded;

uniform sampler2D clouds : repeat_enable, filter_linear;
uniform sampler2D relief : repeat_disable, filter_linear;
uniform sampler2D terrain : repeat_disable, filter_nearest;
uniform sampler2D shapes : repeat_disable, filter_linear;
uniform vec2 extent;
uniform vec2 origin;
uniform float clock;
// 日光、月夜、阵雨、山雾，以及雪、雨雾的独立权重。
uniform vec4 sky;
uniform vec2 front;
uniform vec2 surface;
uniform float sun;
varying vec2 ground_position;

void vertex() {
	ground_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy - origin;
}

// Blender 烘焙图集：每类占 16×16 像素，RG 编码法线，B 编码局部高度。
vec3 shape_at(vec2 p, float kind) {
	vec2 within = clamp(mod(p, 16.0), vec2(0.5), vec2(15.5));
	return texture(shapes, (within + vec2(round(kind * 3.0) * 16.0, 0.0)) / vec2(64.0, 16.0)).rgb;
}

// 水洼和河面上的扩散椭圆，同一区域每次落点随时间变化。
float rings(vec2 p) {
	vec2 space = vec2(15.0, 9.0);
	vec2 id = floor(p / space);
	float seed = fract(dot(id, vec2(0.389, 0.671)));
	float age = clock * 1.45 + seed * 8.0;
	vec2 offset = vec2(sin(floor(age) * 4.7 + seed * 12.0), cos(floor(age) + seed * 16.0));
	float d = length((mod(p, space) - space * 0.5 - offset * vec2(2.5, 1.5)) * vec2(1.0, 1.7));
	return (1.0 - smoothstep(0.22, 0.9, abs(d - fract(age) * 5.0))) * (1.0 - fract(age));
}

void fragment() {
	vec2 p = floor(ground_position) + 0.5;
	vec2 uv = p / extent;
	vec3 mask = texture(relief, uv).rgb;
	vec3 kind = texture(terrain, uv).rgb;
	vec3 shape = shape_at(p, kind.r);
	float strength = dot(sky, vec4(1.0)) + front.x + front.y;
	float rain = sky.z + front.y;
	float drift = sin(clock * 2.8 + p.y * 0.31 + p.x * 0.04);
	vec3 base = COLOR.rgb;
	// 在同一瓦片内部偏移树叶或水纹，杜绝相邻图块串色。
	bool leaf = abs(kind.r - 0.6667) < 0.05 && shape.b > 0.16 && base.g > base.r;
	if ((leaf || kind.g > 0.5) && mod(p.x, 16.0) > 1.0 && mod(p.x, 16.0) < 15.0) {
		float shift = smoothstep(0.68, 1.0, abs(drift));
		vec3 next = texture(TEXTURE, UV + vec2(sign(drift) * TEXTURE_PIXEL_SIZE.x, 0.0)).rgb;
		base = mix(base, next, shift * min(strength, 1.0) * (leaf ? 0.66 : 0.38));
	}
	float luma = dot(base, vec3(0.26, 0.62, 0.12));
	float cloud = texture(clouds, (p * vec2(0.79, 1.2) - vec2(clock * 4.5, clock)) / 256.0).r;
	float fleck = texture(clouds, p * 0.063).r;
	float arc = sun * 6.283185;
	float evening = sun < 0.0 ? 0.0 : pow(abs(cos(arc)), 5.0);
	float night = sun < 0.0 ? 0.0 : smoothstep(-0.1, 0.73, -sin(arc));
	vec2 direction = normalize(vec2(sun < 0.0 ? -0.8 : -cos(arc), -0.64));
	float elevation = sun < 0.0 ? 0.86 : 0.36 + abs(sin(arc)) * 0.68;
	vec2 n = shape.rg * 2.0 - 1.0;
	float h = mask.r * 6.0 + shape.b * 10.0;
	float shade = 0.0;
	// 沿光源方向取样邻近地势，低角度阳光投下更长阴影。
	for (int i = 1; i <= 5; i++) {
		float step_px = float(i) * 3.0;
		vec2 q = p + direction * step_px;
		vec2 v = q / extent;
		float top = texture(relief, v).r * 6.0 + shape_at(q, texture(terrain, v).r).b * 10.0;
		shade = max(shade, smoothstep(0.0, 4.0, top - h - step_px * elevation));
	}
	float lit = smoothstep(0.31, 0.68, cloud + 0.08 * fleck);
	vec3 cool = base * vec3(0.65, 0.75, 0.85) + vec3(0.025, 0.043, 0.065);
	vec3 warm = base * vec3(1.04, 0.98, 0.76) + vec3(0.12, 0.065, 0.01) * luma;
	vec3 day = mix(cool, warm, lit);
	vec3 moon = (base * vec3(0.22, 0.34, 0.50) + vec3(0.04, 0.07, 0.21) * luma) * (0.67 + 0.32 * cloud + 0.15 * mask.r);
	moon += vec3(0.009, 0.017, 0.064);
	vec3 shower = mix(base, vec3(luma), 0.34) * vec3(0.59, 0.69, 0.79) + vec3(0.016, 0.044, 0.082);
	vec3 wet_fog = mix(shower, mix(base, vec3(luma), 0.27) * vec3(1.01, 0.91, 0.72) + vec3(0.028, 0.03, 0.04), 0.77);
	vec3 mist = mix(base, vec3(luma), 0.34) * vec3(0.72, 0.82, 0.86) + vec3(0.042, 0.06, 0.074);
	vec3 winter = mix(base, vec3(luma), 0.61) * vec3(0.68, 0.8, 0.94) + vec3(0.03, 0.06, 0.09);
	vec3 paint = (day * sky.x + moon * sky.y + shower * sky.z + mist * sky.w + winter * front.x + wet_fog * front.y) / max(strength, 0.001);
	float track = smoothstep(0.045, 0.21, base.r - base.b) * (1.0 - mask.r);
	float snow = smoothstep(0.51, 0.81, luma + 0.32 * (fleck - 0.5) + mask.r * 0.08);
	paint = mix(paint, vec3(0.84, 0.92, 1.0) * (0.74 + 0.28 * luma), snow * (1.0 - 0.65 * track) * (1.0 - kind.g) * surface.y * 0.91);
	// 低洼平原和道路蓄水；水边一圈深色湿土，内部映出天空和薄云。
	float basin = texture(clouds, p * vec2(0.011, 0.023)).r * 0.84 + fleck * 0.16;
	float depth = basin - (0.89 - surface.x * 0.28);
	float pool = smoothstep(-0.01, 0.045, depth) * kind.b * smoothstep(0.0, 0.35, surface.x);
	float water = max(pool, kind.g);
	float wave = texture(clouds, (p * vec2(2.0, 15.0) + vec2(clock * 12.0, 0.0)) / 256.0).r;
	paint *= 1.0 - kind.b * smoothstep(-0.052, 0.0, depth) * surface.x * 0.18;
	paint = mix(paint, vec3(0.45, 0.67, 0.79) * (0.72 + 0.55 * cloud), pool * 0.64);
	paint += water * (smoothstep(0.62, 0.8, wave) * 0.29 + min(rain, 1.0) * rings(p) * 0.56);
	paint = mix(paint, moon, night * 0.79);
	vec3 dawn = paint * vec3(0.94, 0.90, 0.94) + vec3(0.065, 0.056, 0.075);
	vec3 dusk = paint * vec3(1.08, 0.81, 0.73) + vec3(0.102, 0.018, 0.026);
	paint = mix(paint, mix(dusk, dawn, smoothstep(-0.2, 0.2, cos(arc))), evening);
	paint *= 1.0 + (0.13 * dot(n, direction) - 0.24 * shade) * (0.56 + 0.44 * min(sky.x + evening, 1.0));
	float lamp = max(night, min(sky.y / max(strength, 0.001) + 0.2 * rain, 1.0));
	paint += mask.b * vec3(1.07, 0.54, 0.12) * lamp * (0.94 + 0.06 * sin(clock * 5.2));
	COLOR.rgb = clamp(mix(base, paint, min(strength, 1.12)), 0.0, 1.0);
}
