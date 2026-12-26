shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled;

// 城堡纯室内大厅地表着色器：棋盘方砖石地、红金仪式绒毯、壁炬暖火光晕、高窗透光，并彻底屏蔽室内雨积水与积雪。
uniform sampler2D clouds : repeat_enable, filter_linear;
uniform float clock;
uniform float haze = 0.55;
uniform float amber = 0.0;
uniform bool local_scene = false;
uniform vec4 west;
uniform vec4 east;
uniform vec4 climate;
uniform float snow;
uniform vec2 ground_cover;
varying vec3 world;
varying float kind;
varying float key_light;
varying float up;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	kind = round(COLOR.a * 255.0);
	up = NORMAL.y;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float noise_at(vec2 p) {
	return texture(clouds, p).r;
}

void fragment() {
	vec3 c = COLOR.rgb;
	vec2 p = world.xz;
	float far = max(0.0, -world.z);
	// 室内雾气刻意弱化且保持暗调建筑纵深。
	float mist = clamp(1.0 - exp(-max(0.0, far - 5.0) * 0.012 * haze), 0.0, 0.52);
	float fleck = noise_at(world.xy * 0.22 + p * 0.28);
	float self_lit = 0.0;

	// 火盆炉火径向暖光（近地石面与壁柱映出柔和火光，夜间与黄昏自动增强）。
	float fire_glow = 0.0;
	vec2 fz_list = vec2(-11.5, -5.5);
	for (int s = -1; s <= 1; s += 2) {
		float bx = float(s) * 6.18;
		float d1 = length(world.xz - vec2(bx, fz_list.x));
		float d2 = length(world.xz - vec2(bx, fz_list.y));
		float d3 = length(world.xz - vec2(bx, 0.8));
		fire_glow += exp(-d1 * 0.52) + exp(-d2 * 0.52) + exp(-d3 * 0.52);
	}
	float torch_strength = local_scene ? mix(0.42, 0.95, clamp(climate.y + amber * 0.55 + climate.z * 0.35, 0.0, 1.0)) : 0.45;
	float pulse = 0.92 + 0.08 * sin(clock * 6.5 + world.x * 1.4);

	if (kind == 2.0) {
		// 城堡大厅棋盘磨光地砖与中央红金王室仪毯。
		float grain = noise_at(p * vec2(0.8, 0.8));
		vec2 tile_uv = p * vec2(0.58, 0.68);
		vec2 cell_id = floor(tile_uv);
		vec2 cell_f = fract(tile_uv);
		float checker = mod(cell_id.x + cell_id.y, 2.0);
		float grout = 1.0 - smoothstep(0.0, 0.06, min(cell_f.x, 1.0 - cell_f.x)) * smoothstep(0.0, 0.06, min(cell_f.y, 1.0 - cell_f.y));
		float slab_v = hash21(cell_id);

		vec3 tile_light = vec3(0.52, 0.50, 0.54);
		vec3 tile_dark = vec3(0.39, 0.39, 0.46);
		c = mix(tile_dark, tile_light, checker) + (slab_v - 0.5) * 0.045 + (floor(grain * 4.0) - 1.5) * 0.022;
		c = mix(c, vec3(0.24, 0.24, 0.30), grout * 0.72);

		// 东西横贯交锋红毯 + 通向王座台阶的纵轴通道毯（保留深红底调避免亮红干扰红衣角色）。
		float horiz_band = (1.0 - smoothstep(1.25, 1.48, abs(p.y))) * (1.0 - smoothstep(5.4, 5.9, abs(p.x)));
		float vert_band = (1.0 - smoothstep(1.35, 1.58, abs(p.x))) * smoothstep(-16.2, -15.6, p.y) * (1.0 - smoothstep(1.25, 1.48, p.y));
		float rug_mask = max(horiz_band, vert_band);
		float trim_h = smoothstep(0.14, 0.0, abs(abs(p.y) - 1.24)) * (1.0 - smoothstep(5.4, 5.8, abs(p.x)));
		float trim_v = smoothstep(0.14, 0.0, abs(abs(p.x) - 1.32)) * smoothstep(-16.0, -15.4, p.y) * (1.0 - smoothstep(0.95, 1.25, p.y));
		float trim = max(trim_h, trim_v) * rug_mask;
		vec3 rug_col = vec3(0.46, 0.20, 0.25) + (floor(grain * 3.0) - 1.0) * 0.025;
		vec3 gold_col = vec3(0.72, 0.58, 0.30);
		c = mix(c, rug_col, rug_mask * 0.94);
		c = mix(c, gold_col, trim * 0.85);
		// 室内微弱打蜡抛光窗光带，禁止室外积水或积雪覆盖。
		float window_shaft = smoothstep(0.55, 0.85, sin(p.x * 0.63 + 1.57)) * smoothstep(-15.0, -2.0, p.y) * (1.0 - smoothstep(-2.0, 2.5, p.y));
		float day_shaft = local_scene ? (1.0 - clamp(climate.y * 0.7 + climate.z * 0.5, 0.0, 0.85)) : 0.75;
		c += vec3(0.08, 0.09, 0.11) * window_shaft * day_shaft * (1.0 - rug_mask * 0.6);
	} else if (kind == 0.0) {
		// 城堡内部整砌条石墙与壁柱。
		float wall_x = world.x + world.z * 0.55;
		float w_row = floor(world.y * 1.40);
		vec2 b_uv = vec2(wall_x * 0.72 + 0.5 * mod(w_row, 2.0), world.y * 1.40);
		vec2 b_f = fract(b_uv);
		float b_joint = 1.0 - smoothstep(0.0, 0.08, min(b_f.x, 1.0 - b_f.x)) * smoothstep(0.0, 0.09, min(b_f.y, 1.0 - b_f.y));
		float b_var = hash21(floor(b_uv));
		c *= 0.90 + 0.18 * b_var + (floor(fleck * 4.0) - 1.5) * 0.026;
		c = mix(c, c * 0.70, b_joint * 0.52);
		float base_dark = smoothstep(1.1, 0.0, world.y);
		c = mix(c, c * 0.80, base_dark * 0.35);
	} else if (kind == 3.0) {
		// 后壁高拱花格玻璃窗：随室外日照/落日/月夜平滑变色，但不露室外云朵或雨滴。
		vec2 pan_uv = world.xy * 1.35;
		float lead = step(0.88, max(fract(pan_uv.x), fract(pan_uv.y)));
		vec3 glass_day = vec3(0.68, 0.82, 0.94);
		vec3 glass_sunset = vec3(0.95, 0.66, 0.42);
		vec3 glass_night = vec3(0.32, 0.48, 0.78);
		vec3 glass_rain = vec3(0.48, 0.56, 0.64);
		vec3 glass = mix(glass_day, glass_sunset, amber);
		if (local_scene) {
			float overcast = clamp(climate.z * 0.7 + snow * 0.45 + climate.w * 0.4, 0.0, 0.85);
			glass = mix(glass, glass_rain, overcast);
			glass = mix(glass, glass_night, clamp(climate.y, 0.0, 1.0));
		}
		c = mix(glass, vec3(0.24, 0.24, 0.30), lead * 0.75);
		self_lit = 0.88;
	} else if (kind == 6.0) {
		c += (floor(fleck * 4.0) - 1.5) * 0.03;
		if (COLOR.r > 0.65 && COLOR.b < 0.30) {
			float flicker = 0.86 + 0.14 * sin(clock * 8.2 + world.x * 3.1);
			c = vec3(1.0, 0.78, 0.28) * flicker;
			self_lit = 1.0;
		} else {
			// 旗帜与挂毯不受室外风吹摆动，仅随环境火光照亮。
			self_lit = 0.22;
		}
	}

	// 将柔和暖橙火盆辉光叠加到室内石面。
	c += vec3(0.34, 0.18, 0.05) * clamp(fire_glow * 0.55, 0.0, 0.75) * torch_strength * pulse * (1.0 - self_lit * 0.8);

	// 室内环境雾保持为沉稳的厅堂深紫灰空气透视（即使外面下雪下大雨也不染雪或泛冰蓝雨雾）。
	vec3 hall_fog = vec3(0.27, 0.26, 0.33);
	if (local_scene) {
		float dusk_t = amber * 0.45;
		float night_t = clamp(climate.y, 0.0, 1.0);
		c *= mix(vec3(1.0), vec3(0.96, 0.84, 0.76), dusk_t * (1.0 - self_lit));
		c = mix(c, c * vec3(0.62, 0.66, 0.82) + vec3(0.035, 0.028, 0.042), night_t * 0.55 * (1.0 - self_lit));
		hall_fog = mix(hall_fog, vec3(0.34, 0.24, 0.26), dusk_t);
		hall_fog = mix(hall_fog, vec3(0.14, 0.15, 0.24), night_t * 0.75);
	}

	c = mix(c, hall_fog, mist * (1.0 - self_lit * 0.85));
	c *= 1.0 - 0.22 * smoothstep(1.0, 4.8, world.z);
	c = floor(clamp(c, vec3(0.0), vec3(1.0)) * 36.0 + 0.5) / 36.0;
	ALBEDO = pow(c, vec3(2.2));
	key_light = (1.0 - mist) * (1.0 - self_lit);
	EMISSION = ALBEDO * mix(vec3(0.99), vec3(0.45, 0.50, 0.62), key_light);
}

void light() {
	float facing = abs(dot(NORMAL, LIGHT));
	float band = floor(facing * 4.0 + 0.5) / 4.0;
	// 柔化日光阴影在敞顶侧墙边缘形成的硬斜切线，让室内地面保持平稳火光与漫反射层次。
	float soft_atten = mix(0.62, 1.0, ATTENUATION);
	DIFFUSE_LIGHT += key_light * (0.24 + 0.68 * band) * soft_atten * LIGHT_COLOR / PI;
}
