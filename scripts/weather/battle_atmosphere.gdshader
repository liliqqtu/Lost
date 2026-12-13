shader_type canvas_item;
render_mode unshaded;

// 战斗特写远/近景大气层：丁达尔光束、流动山雾（带角色清晰区减雾）及夜间氛围光。
uniform sampler2D clouds : repeat_enable, filter_linear;
uniform float clock = 0.0;
uniform vec4 sky = vec4(0.0);
uniform vec2 front = vec2(0.0);
uniform float sun = -1.0;

// 0 = 远景大气层（背景与角色之间），1 = 近景大气层（角色上方、UI/法术下方）。
uniform int layer_role = 0;
uniform vec2 scene_bounds = vec2(0.05, 0.65);
uniform float horizon_uv = 0.35;
uniform float camera_offset = 0.0;

// 两位参战单位屏幕 UV 中心，用于近景减雾保持角色轮廓与动作清晰。
uniform vec2 player_uv = vec2(0.64, 0.56);
uniform vec2 enemy_uv = vec2(0.36, 0.56);

// 环境适配参数。
uniform float env_outdoor = 1.0;
uniform float env_sunbeam_scale = 1.0;
uniform float env_mist_scale = 1.0;
uniform float env_indoor_lamp = 0.0;

void fragment() {
	float strength = dot(sky, vec4(1.0)) + front.x + front.y;
	float bottom_limit = layer_role == 0 ? scene_bounds.y : min(scene_bounds.y + 0.06, 0.73);
	if (strength <= 0.0001 || UV.y < scene_bounds.x || UV.y >= bottom_limit) {
		COLOR = vec4(0.0);
	} else {
		vec2 p = floor(UV * vec2(240.0, 160.0)) + 0.5 + vec2(camera_offset, 0.0);
		float scene_span = max(scene_bounds.y - scene_bounds.x, 0.001);
		float scene_t = clamp((UV.y - scene_bounds.x) / scene_span, 0.0, 1.0);
		float bottom_fade = layer_role == 0 ? 1.0 : (1.0 - smoothstep(scene_bounds.y - 0.02, bottom_limit, UV.y));

		float arc = sun * 6.283185;
		float evening = sun < 0.0 ? 0.0 : pow(abs(cos(arc)), 5.0);
		float night = sun < 0.0 ? 0.0 : smoothstep(-0.1, 0.73, -sin(arc));
		float dusk_factor = sun < 0.0 ? 0.0 : evening * smoothstep(-0.6, 0.6, -cos(arc));

		// 角色附近适当减雾与降光罩，避免遮挡战斗动作。
		float dist_p = length((UV - player_uv) * vec2(1.45, 1.0));
		float dist_e = length((UV - enemy_uv) * vec2(1.45, 1.0));
		float actor_clear = layer_role == 0 ? 1.0 : mix(0.24, 1.0, smoothstep(0.07, 0.23, min(dist_p, dist_e)));

		vec3 color = vec3(0.0);
		float alpha = 0.0;

		// 1. 丁达尔光束（日光及黄昏斜照）：采用柔和连续光柱，避免细碎条纹与雨丝混淆。
		if ((sky.x > 0.0 || evening > 0.0) && env_sunbeam_scale > 0.01) {
			float sun_cos = cos(arc);
			float slant = sun < 0.0 ? 0.52 : (sun_cos * 0.80 + 0.24 * (1.0 - abs(sun_cos)));
			float x = (p.x - slant * p.y) / (1.0 + p.y * 0.0014);
			float beam = texture(clouds, vec2(x * 1.35 - clock * 1.8, 74.0 + clock * 1.2) / 256.0).r;
			float shaft = texture(clouds, vec2(x * 2.75 - clock * 3.1, 136.0 + clock * 0.9) / 256.0).r;
			float sky_haze = 0.78 + 0.22 * texture(clouds, (p - vec2(clock * 3.5, 0.0)) / 256.0).r;
			float rays = (0.34 * smoothstep(0.42, 0.78, beam) + 0.16 * smoothstep(0.46, 0.80, shaft)) * sky_haze;
			float vertical_fade = (1.0 - smoothstep(0.32, 1.08, scene_t)) * smoothstep(0.0, 0.14, scene_t);
			float role_gain = layer_role == 0 ? 0.78 : 0.24;
			float light = rays * (sky.x + 0.72 * evening) * env_sunbeam_scale * vertical_fade * role_gain * actor_clear;
			vec3 ray_col = mix(vec3(1.0, 0.94, 0.72), vec3(1.0, 0.62, 0.34), dusk_factor);
			color += ray_col * light;
			alpha += light;
		}

		// 2. 分层流动雾气：远景集中在山腰与地平线，近景紧贴地表缓慢流动。
		if (sky.z + sky.w + front.x + front.y > 0.0 && env_mist_scale > 0.01) {
			float speed_mult = layer_role == 0 ? 1.0 : 1.55;
			vec2 wind = vec2(clock * 6.5 * speed_mult, -clock * 0.6);
			float eddy = texture(clouds, (p - wind) / 160.0).r;
			vec2 drift = p + vec2(10.0, 14.0) * (eddy - 0.5);
			float low = texture(clouds, (drift * vec2(0.75, 2.4) - wind) / 256.0).r;
			float high = texture(clouds, (drift * vec2(1.15, 3.8) - wind * 1.9) / 256.0).r;
			float mist = smoothstep(0.28, 0.74, low * 0.6 + high * 0.4);

			float band = layer_role == 0
				? smoothstep(0.16, 0.56, scene_t) * (1.0 - 0.25 * smoothstep(0.78, 1.0, scene_t))
				: smoothstep(0.44, 0.92, scene_t);
			float role_weight = layer_role == 0 ? 0.68 : 0.42;

			float fog = ((0.06 + 0.48 * mist) * sky.w + (0.03 + 0.14 * mist) * front.x) * band * role_weight * env_mist_scale * actor_clear;
			float damp = (0.07 + 0.34 * mist) * front.y * band * role_weight * env_mist_scale * actor_clear;
			float rain_mist = (0.015 + 0.13 * mist) * sky.z * band * role_weight * env_mist_scale * actor_clear;

			vec3 mist_col = vec3(0.89, 0.95, 1.0) * fog + vec3(0.95, 0.98, 0.87) * damp + vec3(0.64, 0.80, 0.92) * rain_mist;
			color += mist_col * (1.0 - 0.58 * night);
			alpha += fog + damp + rain_mist;
		}

		// 3. 月夜柔和冷色空气层（室内加入温和暖光气晕）。
		if ((sky.y > 0.0 || night > 0.0) && layer_role == 0) {
			float night_w = max(sky.y, night);
			float atm = (0.07 + 0.11 * (1.0 - scene_t)) * night_w * env_outdoor;
			color += vec3(0.10, 0.18, 0.44) * atm;
			alpha += atm;
			if (env_indoor_lamp > 0.01) {
				float lamp_glow = 0.12 * env_indoor_lamp * night_w * smoothstep(0.35, 0.95, scene_t);
				color += vec3(0.95, 0.58, 0.18) * lamp_glow;
				alpha += lamp_glow;
			}
		}

		alpha *= bottom_fade;
		COLOR = vec4(color / max(0.0001, alpha), clamp(alpha, 0.0, 0.54));
	}
}
