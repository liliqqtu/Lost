shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled;

// 荒漠地表着色器：控制沙面中等明度以突出亮色角色、风蚀砂岩地层与热雾地平线。
uniform sampler2D clouds : repeat_enable, filter_linear;
uniform float clock;
uniform float haze = 1.0;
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

void vertex() {
	kind = round(COLOR.a * 255.0);
	up = NORMAL.y;
	if (local_scene) {
		vec4 biome = VERTEX.x < 0.0 ? west : east;
		if (kind == 9.0) {
			VERTEX.y *= 0.90 + biome.y * 0.40;
		} else if (kind == 5.0 && VERTEX.z < -26.0) {
			VERTEX.y *= 0.92 + biome.y * 0.25;
		}
	}
	if (kind == 4.0 || kind == 8.0) {
		float wave = sin(clock * 2.1 + VERTEX.x * 1.1 + VERTEX.z * 0.8);
		VERTEX.x += wave * 0.055 * (kind == 4.0 ? min(1.0, VERTEX.y * 3.5) : 0.4);
	}
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float noise_at(vec2 p) {
	return texture(clouds, p).r;
}

void fragment() {
	vec3 c = COLOR.rgb;
	vec2 p = world.xz;
	float far = max(0.0, -world.z);
	float mist = clamp(1.0 - exp(-max(0.0, far - 3.0) * 0.019 * haze), 0.0, 0.89);
	float patches = noise_at(p / 16.0 + vec2(clock * 0.011, 0.0));
	float fleck = noise_at(world.xy * 0.22 + p * 0.28);
	float self_lit = 0.0;

	if (kind == 2.0) {
		// 风蚀沙纹与背风冷灰褐影面；中度明度确保亮色披风与白发角色不融进背景。
		float clump = noise_at(p / 4.8);
		float grain = noise_at(p * vec2(0.85, 1.1));
		float ripple_phase = p.y * 5.6 + p.x * 1.15 + clump * 4.5 + sin(p.x * 0.48) * 1.4;
		float ripple = smoothstep(0.25, 0.78, 0.5 + 0.5 * sin(ripple_phase));
		float dune_lit = dot(normalize(NORMAL), normalize(vec3(0.68, 0.64, 0.35)));
		float slope = smoothstep(0.32, 0.86, dune_lit);

		vec3 sand_shadow = vec3(0.41, 0.29, 0.27);
		vec3 sand_mid = mix(vec3(0.55, 0.38, 0.24), vec3(0.70, 0.51, 0.32), smoothstep(0.22, 0.78, clump));
		vec3 sand_crest = vec3(0.77, 0.59, 0.38);
		c = mix(sand_shadow, sand_mid, slope);
		c = mix(c, sand_crest, ripple * 0.28 * slope);
		c += (floor(grain * 5.0) - 2.0) * 0.022;

		// 交锋踩踏带微暗压实，使双方脚底保持清晰锚定。
		float arena = (1.0 - smoothstep(2.2, 5.0, abs(p.x))) * (1.0 - smoothstep(0.7, 3.6, abs(p.y)));
		c = mix(c, vec3(0.57, 0.41, 0.27) + (floor(grain * 4.0) - 1.5) * 0.018, arena * 0.48);

		if (local_scene) {
			float wet = ground_cover.x;
			c *= 1.0 - wet * 0.26;
			float damp_pool = smoothstep(0.76, 0.82, clump + grain * 0.08) * smoothstep(2.4, 5.2, abs(p.x)) * wet;
			c = mix(c, vec3(0.40, 0.54, 0.58), damp_pool * 0.52);
		}
	} else if (kind == 9.0) {
		// 风蚀层状砂岩（Yardang）：水平沉积岩纹 + 基部风沙埋覆。
		float strata = 0.5 + 0.5 * sin(world.y * 7.8 + fleck * 3.2);
		float grain = noise_at((world.xy + world.zy * 0.45) * 0.92);
		float slope = up + (grain - 0.5) * 0.36 + (fleck - 0.5) * 0.52;
		vec3 rock_cool = vec3(0.32, 0.26, 0.30);
		vec3 rock_warm = mix(c, vec3(0.70, 0.50, 0.34), strata * 0.45);
		c = mix(rock_cool, rock_warm, smoothstep(-0.26, 0.88, slope));
		float sand_drift = smoothstep(0.85, 0.08, world.y) * smoothstep(0.25, 0.80, up + 0.3);
		c = mix(c, vec3(0.64, 0.47, 0.31), sand_drift * 0.65);
	} else if (kind == 6.0) {
		// 古迹残柱：竖向凹槽与风沙侵蚀。
		float courses = floor(world.y * 2.0);
		float seam = 1.0 - smoothstep(0.0, 0.09, abs(fract(world.y * 2.0) - 0.5) * 2.0);
		c *= 0.88 + 0.16 * fleck + 0.06 * sin(courses * 1.9);
		c = mix(c, c * 0.72, seam * 0.42);
		float sand_base = smoothstep(0.65, 0.05, world.y);
		c = mix(c, vec3(0.63, 0.46, 0.31), sand_base * 0.58);
	} else if (kind == 8.0 || kind == 4.0) {
		c *= 0.86 + 0.24 * fleck;
		self_lit = kind == 4.0 ? 0.32 : 0.05;
	} else if (kind == 5.0) {
		// 远景沙丘斜坡柔和雾化与轻度热气波动，避免死白。
		float dune_band = 0.5 + 0.5 * sin(world.x * 0.25 + world.z * 0.12 + fleck * 2.0);
		c *= 0.90 + 0.14 * dune_band;
		self_lit = 0.42;
	} else {
		c += (floor(fleck * 4.0) - 1.5) * 0.03;
	}

	// 热雾默认用低饱和暖杏棕，控制沙海亮部不超过角色高光。
	vec3 fog_color = mix(vec3(0.79, 0.66, 0.52), vec3(0.95, 0.63, 0.45), amber);
	if (local_scene) {
		float overcast = clamp(climate.z * 0.8 + snow * 0.45 + climate.w * 0.4, 0.0, 1.0);
		float dusting = smoothstep(0.32, 0.72, up + (fleck - 0.5) * 0.75);
		if (kind == 2.0) {
			dusting = smoothstep(0.24, 0.60, fleck + 0.18) * 0.65;
		}
		c = mix(c, vec3(0.84, 0.90, 0.97), dusting * ground_cover.y * 0.78);
		c = mix(c, c * vec3(0.70, 0.76, 0.84) + vec3(0.025, 0.038, 0.060), overcast);
		fog_color = mix(fog_color, vec3(0.66, 0.70, 0.74), overcast);
		mist = min(0.92, mist + climate.w * 0.46 * smoothstep(1.0, 20.0, far));
		c = mix(c, c * vec3(0.37, 0.46, 0.71) + vec3(0.018, 0.026, 0.092), climate.y);
		fog_color = mix(fog_color, vec3(0.10, 0.15, 0.31), climate.y);
	}

	float cloud_shadow = mix(0.78, 1.0, smoothstep(0.24, 0.56, patches));
	c *= mix(vec3(1.0), vec3(1.05, 0.76, 0.65), amber);
	c = mix(c, fog_color, mist);
	c *= 1.0 - 0.28 * smoothstep(1.0, 4.8, world.z);
	c = floor(clamp(c, vec3(0.0), vec3(1.0)) * 36.0 + 0.5) / 36.0;
	ALBEDO = pow(c, vec3(2.2));
	key_light = (1.0 - mist) * (1.0 - self_lit);
	EMISSION = ALBEDO * mix(vec3(0.99), vec3(0.34, 0.47, 0.66), key_light);
	key_light *= cloud_shadow;
}

void light() {
	float facing = abs(dot(NORMAL, LIGHT));
	float band = floor(facing * 4.0 + 0.5) / 4.0;
	if (kind >= 8.0 || kind == 2.0) {
		band = max(0.0, dot(NORMAL, LIGHT));
	}
	DIFFUSE_LIGHT += key_light * (0.21 + 0.73 * band) * ATTENUATION * LIGHT_COLOR / PI;
}
