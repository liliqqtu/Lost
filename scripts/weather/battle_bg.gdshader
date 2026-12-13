shader_type canvas_item;
render_mode unshaded;

// 战斗特写远景背景天气着色器：保留信箱黑边，按天空与远地层次呈现六种天气及昼夜变化。
uniform sampler2D clouds : repeat_enable, filter_linear;
uniform float clock = 0.0;
uniform vec4 sky = vec4(0.0);
uniform vec2 front = vec2(0.0);
uniform vec2 surface = vec2(0.0);
uniform float sun = -1.0;

// 有效画面上下边界（UV.y）与地平线位置，用于隔绝上下纯黑信箱区域。
uniform vec2 scene_bounds = vec2(0.05, 0.65);
uniform float horizon_uv = 0.35;

// 环境适配参数。
uniform float env_outdoor = 1.0;
uniform float env_mist_boost = 1.0;
uniform float env_snow_scale = 1.0;
uniform float env_wet_scale = 1.0;
uniform float env_rock_sheen = 0.0;
uniform float env_water_ripple = 0.0;
uniform float env_indoor_lamp = 0.0;
uniform float env_tint_strength = 1.0;

float pixel_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float strength = dot(sky, vec4(1.0)) + front.x + front.y;
	if (strength <= 0.0001 || UV.y < scene_bounds.x || UV.y >= scene_bounds.y) {
		COLOR = tex;
	} else {
		vec2 p = floor(UV * vec2(240.0, 160.0)) + 0.5;
		vec3 base = tex.rgb;
		float luma = dot(base, vec3(0.26, 0.62, 0.12));
		float scene_span = max(scene_bounds.y - scene_bounds.x, 0.001);
		float scene_t = clamp((UV.y - scene_bounds.x) / scene_span, 0.0, 1.0);
		float horizon_t = clamp((horizon_uv - scene_bounds.x) / scene_span, 0.1, 0.9);

		// 结合垂直位置与蓝天色度分离远景天空与山丘/地面像素。
		float sky_spatial = 1.0 - smoothstep(horizon_t - 0.10, horizon_t + 0.08, scene_t);
		float sky_chroma = smoothstep(0.02, 0.14, base.b - base.r * 0.82);
		float sky_mask = env_outdoor * clamp(sky_spatial * (0.45 + 0.55 * sky_chroma), 0.0, 1.0);
		float frame_guard = smoothstep(0.04, 0.18, luma);

		float arc = sun * 6.283185;
		float evening = sun < 0.0 ? 0.0 : pow(abs(cos(arc)), 5.0);
		float night = sun < 0.0 ? 0.0 : smoothstep(-0.1, 0.73, -sin(arc));
		float dawn_mix = sun < 0.0 ? 0.0 : smoothstep(-0.2, 0.2, cos(arc));
		float sun_x = sun < 0.0 ? 0.22 : clamp(0.50 - 0.36 * cos(arc), 0.08, 0.92);
		float sun_y = sun < 0.0 ? scene_bounds.x + 0.06 : mix(horizon_uv - 0.02, scene_bounds.x + 0.05, clamp(sin(arc), 0.0, 1.0));

		float cloud = texture(clouds, vec2((p.x * 0.55 - clock * 4.5) / 256.0, (p.y * 1.45) / 256.0)).r;
		float cloud2 = texture(clouds, vec2((p.x * 0.9 - clock * 7.5) / 256.0, (p.y * 2.1 + 48.0) / 256.0)).r;
		float fleck = texture(clouds, p * 0.055).r;
		float lit = smoothstep(0.32, 0.68, cloud + 0.07 * fleck);

		// 1. 日光：保留天空湛蓝与云影层次，远景地面呈冷云影与暖阳交替，避免过度泛黄。
		vec3 day_sky = base * mix(vec3(0.92, 0.96, 1.02), vec3(1.04, 1.01, 0.94), lit);
		float sun_glow = exp(-length((UV - vec2(sun_x, sun_y)) * vec2(1.0, 2.2)) * 4.2);
		day_sky += vec3(0.14, 0.12, 0.04) * sun_glow * env_outdoor * frame_guard;
		vec3 day_cool = base * vec3(0.74, 0.82, 0.92) + vec3(0.015, 0.030, 0.050);
		vec3 day_warm = base * vec3(1.02, 0.99, 0.89) + vec3(0.055, 0.040, 0.010) * luma;
		vec3 day = mix(mix(day_cool, day_warm, lit), day_sky, sky_mask);

		// 2. 月夜：深蓝靛紫夜空、微弱星光与冷月晕，地面保留轮廓可读性。
		vec3 night_sky = mix(vec3(0.055, 0.085, 0.22), vec3(0.14, 0.20, 0.37), scene_t / max(horizon_t, 0.2));
		night_sky *= 0.84 + 0.24 * cloud;
		float moon_glow = exp(-length((UV - vec2(0.76, scene_bounds.x + 0.09)) * vec2(1.0, 2.0)) * 5.0);
		night_sky += vec3(0.14, 0.20, 0.34) * moon_glow;
		float star_cell = pixel_hash(floor(p));
		float star_twinkle = 0.55 + 0.45 * sin(clock * 2.4 + star_cell * 60.0);
		if (sky_mask > 0.5 && env_outdoor > 0.5 && star_cell > 0.992 && cloud < 0.52 && scene_t < horizon_t * 0.85) {
			night_sky += vec3(0.62, 0.74, 0.95) * star_twinkle * frame_guard;
		}
		vec3 night_land = (base * vec3(0.25, 0.36, 0.55) + vec3(0.025, 0.045, 0.13) * luma) * (0.76 + 0.24 * cloud);
		night_land += vec3(0.01, 0.018, 0.06);
		vec3 moon = mix(night_land, night_sky * frame_guard, sky_mask * 0.82);

		// 3. 阵雨：阴沉蓝灰雨云与微湿暗调地面。
		vec3 shower_sky = mix(base, vec3(luma), 0.48) * vec3(0.47, 0.56, 0.67) * (0.85 + 0.22 * cloud2);
		vec3 shower_land = mix(base, vec3(luma), 0.36) * vec3(0.56, 0.66, 0.77) + vec3(0.015, 0.04, 0.075);
		vec3 shower = mix(shower_land, shower_sky, sky_mask);

		// 4. 山雾：空气透视雾化，远处山峰与地平线对比度柔和下降。
		float mist_depth = (1.0 - smoothstep(horizon_t - 0.05, 1.0, scene_t)) * 0.46 + 0.20 * cloud2;
		vec3 mist_base = mix(base, vec3(luma), 0.36) * vec3(0.71, 0.81, 0.86) + vec3(0.04, 0.058, 0.072);
		vec3 mist = mix(mist_base, vec3(0.68, 0.79, 0.84) * frame_guard, clamp(mist_depth * env_mist_boost, 0.0, 0.72));

		// 5. 落雪：清冷蓝白冬季天色与远景山丘地面覆雪。
		vec3 winter_sky = mix(base, vec3(luma), 0.46) * vec3(0.72, 0.81, 0.92) + vec3(0.04, 0.07, 0.11) * frame_guard;
		vec3 winter_land = mix(base, vec3(luma), 0.58) * vec3(0.69, 0.80, 0.93) + vec3(0.025, 0.055, 0.085);
		vec3 winter = mix(winter_land, winter_sky, sky_mask);

		// 6. 雨雾：沿用地图明亮灰绿调性并协调远景朦胧度。
		vec3 wet_fog_land = mix(shower_land, mix(base, vec3(luma), 0.27) * vec3(1.01, 0.91, 0.72) + vec3(0.028, 0.03, 0.04), 0.77);
		vec3 wet_fog_sky = mix(shower_sky, vec3(0.74, 0.82, 0.76) * frame_guard, 0.52);
		vec3 wet_fog = mix(wet_fog_land, wet_fog_sky, sky_mask);
		wet_fog = mix(wet_fog, vec3(0.73, 0.80, 0.74) * frame_guard, (1.0 - smoothstep(horizon_t - 0.05, 0.95, scene_t)) * 0.28);

		vec3 paint = (day * sky.x + moon * sky.y + shower * sky.z + mist * sky.w + winter * front.x + wet_fog * front.y) / max(strength, 0.001);

		// 远景地面积雪与湿润反光。
		float far_snow = smoothstep(0.46, 0.78, luma + 0.28 * (fleck - 0.5)) * (1.0 - sky_mask) * frame_guard;
		paint = mix(paint, vec3(0.84, 0.92, 1.0) * (0.76 + 0.26 * luma), far_snow * surface.y * env_snow_scale * 0.68);

		// 远景山地岩石高光与水域波光。
		float rain_weight = sky.z + front.y;
		float wet_val = surface.x * env_wet_scale;
		if (env_rock_sheen > 0.01 && sky_mask < 0.5) {
			float sheen = smoothstep(0.52, 0.78, luma) * (0.4 + 0.6 * lit) * (0.35 * wet_val + 0.25 * sky.x);
			paint += vec3(0.18, 0.24, 0.30) * sheen * env_rock_sheen;
		}
		if (env_water_ripple > 0.01 && scene_t > 0.62 && base.b > base.r + 0.04) {
			float shimmer = smoothstep(0.62, 0.82, texture(clouds, vec2((p.x * 0.35 + clock * 10.0) / 256.0, p.y * 0.12)).r);
			paint += vec3(0.20, 0.30, 0.38) * shimmer * env_water_ripple * (0.35 + 0.5 * wet_val);
		}

		// 动态昼夜：深夜向月夜渐变，清晨/黄昏向地平线冷暖晨曦夕照过渡。
		paint = mix(paint, moon, night * 0.78);
		vec3 dawn_col = paint * vec3(0.95, 0.90, 0.96) + vec3(0.06, 0.05, 0.075) * frame_guard;
		vec3 dusk_col = paint * vec3(1.07, 0.80, 0.72) + vec3(0.095, 0.018, 0.024) * frame_guard;
		float horizon_glow = exp(-abs(UV.y - horizon_uv) * 14.0) * env_outdoor * frame_guard;
		dusk_col += vec3(0.28, 0.12, 0.05) * horizon_glow * exp(-abs(UV.x - sun_x) * 2.2);
		dawn_col += vec3(0.16, 0.12, 0.20) * horizon_glow;
		paint = mix(paint, mix(dusk_col, dawn_col, dawn_mix), evening);

		// 室内火把/壁炉暖色微光（仅夜间在底层远景温和补光）。
		if (env_indoor_lamp > 0.01) {
			float lamp_weight = max(night, sky.y / max(strength, 0.001));
			float torch_band = exp(-length((UV - vec2(0.5, scene_bounds.y - 0.12)) * vec2(1.4, 3.2)) * 2.2);
			paint += vec3(0.24, 0.11, 0.03) * torch_band * env_indoor_lamp * lamp_weight * (0.92 + 0.08 * sin(clock * 5.0));
		}

		float mix_alpha = clamp(strength, 0.0, 1.08) * env_tint_strength;
		COLOR = vec4(clamp(mix(base, paint, mix_alpha), 0.0, 1.0), tex.a);
	}
}
