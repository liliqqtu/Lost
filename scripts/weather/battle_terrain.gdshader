shader_type canvas_item;
render_mode unshaded;

// 战斗地形平台（80×32）天气着色器：处理受光/背光、湿润反光、积水涟漪与积雪覆盖及融化。
uniform sampler2D clouds : repeat_enable, filter_linear;
uniform float clock = 0.0;
uniform vec4 sky = vec4(0.0);
uniform vec2 front = vec2(0.0);
uniform vec2 surface = vec2(0.0);
uniform float sun = -1.0;

// 平台朝向符号（右侧我方 +1.0，左侧敌方 flip_h -1.0）保证左右平台光照与水波连续统一。
uniform float facing_sign = 1.0;

// 环境适配参数。
uniform float env_outdoor = 1.0;
uniform float env_puddle_scale = 1.0;
uniform float env_snow_scale = 1.0;
uniform float env_rock_sheen = 0.0;
uniform float env_water_ripple = 0.0;
uniform float env_tint_strength = 1.0;

// 侧视压缩比例的雨滴椭圆扩散涟漪。
float side_rings(vec2 p) {
	vec2 space = vec2(18.0, 7.0);
	vec2 id = floor(p / space);
	float seed = fract(dot(id, vec2(0.389, 0.671)));
	float age = clock * 1.6 + seed * 8.0;
	vec2 offset = vec2(sin(floor(age) * 4.7 + seed * 12.0), cos(floor(age) + seed * 16.0));
	float d = length((mod(p, space) - space * 0.5 - offset * vec2(2.8, 1.0)) * vec2(0.9, 2.5));
	return (1.0 - smoothstep(0.22, 0.9, abs(d - fract(age) * 4.6))) * (1.0 - fract(age));
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float strength = dot(sky, vec4(1.0)) + front.x + front.y;
	if (tex.a <= 0.01 || strength <= 0.0001) {
		COLOR = tex;
	} else {
		vec2 tex_size = vec2(1.0) / max(TEXTURE_PIXEL_SIZE, vec2(0.0001));
		vec2 local_px = floor(UV * tex_size) + 0.5;
		// 统一成以屏幕中心为 x=0 的平台连续坐标，避免敌方翻转导致对称反转。
		vec2 p = vec2(facing_sign * local_px.x, local_px.y);
		vec3 base = tex.rgb;
		float luma = dot(base, vec3(0.26, 0.62, 0.12));

		float arc = sun * 6.283185;
		float evening = sun < 0.0 ? 0.0 : pow(abs(cos(arc)), 5.0);
		float night = sun < 0.0 ? 0.0 : smoothstep(-0.1, 0.73, -sin(arc));
		float dawn_mix = sun < 0.0 ? 0.0 : smoothstep(-0.2, 0.2, cos(arc));
		float sun_dir_x = sun < 0.0 ? -0.75 : -cos(arc);

		// 识别平台前侧斜切厚度边沿，积水与主体积雪集中在平台顶面。
		bool front_bevel = texture(TEXTURE, UV + vec2(0.0, 4.0 * TEXTURE_PIXEL_SIZE.y)).a < 0.5;
		bool top_lip = front_bevel && texture(TEXTURE, UV - vec2(0.0, 2.0 * TEXTURE_PIXEL_SIZE.y)).a > 0.5;

		float cloud = texture(clouds, vec2((p.x * 0.65 - clock * 4.5) / 256.0, (p.y * 1.8) / 256.0)).r;
		float fleck = texture(clouds, p * 0.07).r;
		float lit = smoothstep(0.31, 0.68, cloud + 0.08 * fleck);

		vec3 day_cool = base * vec3(0.74, 0.82, 0.91) + vec3(0.015, 0.030, 0.048);
		vec3 day_warm = base * vec3(1.02, 0.99, 0.88) + vec3(0.05, 0.036, 0.010) * luma;
		vec3 day = mix(day_cool, day_warm, lit);
		vec3 moon = (base * vec3(0.26, 0.37, 0.54) + vec3(0.03, 0.055, 0.15) * luma) * (0.76 + 0.24 * cloud);
		moon += vec3(0.01, 0.018, 0.058);
		vec3 shower = mix(base, vec3(luma), 0.34) * vec3(0.58, 0.68, 0.78) + vec3(0.015, 0.04, 0.075);
		vec3 wet_fog = mix(shower, mix(base, vec3(luma), 0.27) * vec3(1.01, 0.91, 0.72) + vec3(0.028, 0.03, 0.04), 0.77);
		vec3 mist = mix(base, vec3(luma), 0.34) * vec3(0.72, 0.82, 0.86) + vec3(0.022, 0.036, 0.046);
		vec3 winter = mix(base, vec3(luma), 0.60) * vec3(0.68, 0.80, 0.94) + vec3(0.028, 0.058, 0.088);

		vec3 paint = (day * sky.x + moon * sky.y + shower * sky.z + mist * sky.w + winter * front.x + wet_fog * front.y) / max(strength, 0.001);

		// 平台顶面与前缘受光/背光面对比。
		float sun_weight = min(sky.x + evening, 1.0) * env_outdoor;
		float side_grad = clamp(0.5 - 0.35 * sun_dir_x * (p.x / 80.0), 0.0, 1.0);
		float bevel_shade = front_bevel ? -0.13 : (0.01 + 0.07 * side_grad);
		paint *= 1.0 + bevel_shade * (0.45 + 0.55 * sun_weight);

		// 积雪覆盖：保留沙土踩踏暗部与侧边垂雪边缘，随 snow_cover 消融。
		float top_surface = front_bevel ? (top_lip ? 0.32 : 0.0) : 1.0;
		float tread_mask = smoothstep(0.06, 0.22, base.r - base.b);
		float snow_noise = smoothstep(0.47, 0.80, luma + 0.28 * (fleck - 0.5));
		float snow_amt = snow_noise * (1.0 - 0.62 * tread_mask) * top_surface * surface.y * env_snow_scale * 0.80;
		paint = mix(paint, vec3(0.86, 0.93, 1.0) * (0.76 + 0.24 * luma), snow_amt);

		// 地表湿润、低洼积水与雨滴扩散涟漪。
		float rain = sky.z + front.y;
		float basin = texture(clouds, p * vec2(0.022, 0.045)).r * 0.82 + fleck * 0.18;
		float depth = basin - (0.86 - surface.x * 0.28);
		float flat_top = front_bevel ? 0.0 : 1.0;
		float pool = smoothstep(-0.01, 0.05, depth) * flat_top * smoothstep(0.0, 0.30, surface.x) * env_puddle_scale;
		float water_mask = max(pool, flat_top * env_water_ripple * 0.78);
		float wet_rim = smoothstep(-0.055, 0.0, depth) * flat_top * surface.x * env_puddle_scale * 0.20;
		paint *= 1.0 - wet_rim;
		vec3 sky_reflect = mix(vec3(0.45, 0.67, 0.79), vec3(0.18, 0.26, 0.44), clamp(sky.y / max(strength, 0.001) + night, 0.0, 1.0));
		paint = mix(paint, sky_reflect * (0.72 + 0.48 * cloud), pool * 0.62);
		float wave = texture(clouds, (p * vec2(1.8, 12.0) + vec2(clock * 11.0, 0.0)) / 256.0).r;
		float ripple = side_rings(p);
		paint += water_mask * (smoothstep(0.62, 0.80, wave) * 0.24 * max(surface.x, env_water_ripple) + min(rain, 1.0) * ripple * 0.52);

		// 山地与石台湿润岩石高光反光。
		if (env_rock_sheen > 0.01 && !front_bevel) {
			float rock_glint = smoothstep(0.55, 0.82, luma + 0.15 * fleck) * (0.35 * surface.x + 0.25 * min(sky.x + evening, 1.0));
			paint += vec3(0.20, 0.25, 0.30) * rock_glint * env_rock_sheen;
		}

		// 动态昼夜过渡。
		paint = mix(paint, moon, night * 0.78);
		vec3 dawn_col = paint * vec3(0.94, 0.90, 0.95) + vec3(0.06, 0.05, 0.07);
		vec3 dusk_col = paint * vec3(1.08, 0.81, 0.72) + vec3(0.095, 0.018, 0.025);
		paint = mix(paint, mix(dusk_col, dawn_col, dawn_mix), evening);

		float mix_alpha = clamp(strength, 0.0, 1.08) * env_tint_strength;
		COLOR = vec4(clamp(mix(base, paint, mix_alpha), 0.0, 1.0), tex.a);
	}
}
