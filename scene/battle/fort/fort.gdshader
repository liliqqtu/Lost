shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled;

// 城堡外庭地表着色器：石板砌缝、城墙块面风化、雨天石面反光、雪线与夜间火把窗灯。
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

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	kind = round(COLOR.a * 255.0);
	up = NORMAL.y;
	if (local_scene) {
		vec4 biome = VERTEX.x < 0.0 ? west : east;
		if (kind == 8.0 || kind == 4.0) {
			VERTEX.y *= 0.85 + biome.x * 0.42;
		} else if (kind == 5.0 && VERTEX.z < -26.0) {
			VERTEX.y *= 0.92 + biome.w * 0.16;
		}
	}
	if (kind == 1.0 || kind == 4.0 || kind == 8.0) {
		float wave = sin(clock * 1.9 + VERTEX.x * 0.9 + VERTEX.z * 0.7);
		VERTEX.x += wave * (kind == 1.0 ? 0.12 : 0.05) * (kind == 4.0 ? min(1.0, VERTEX.y * 3.5) : 0.7);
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
	float mist = clamp(1.0 - exp(-max(0.0, far - 3.5) * 0.017 * haze), 0.0, 0.88);
	float patches = noise_at(p / 16.0 + vec2(clock * 0.008, 0.0));
	float fleck = noise_at(world.xy * 0.23 + p * 0.29);
	float self_lit = 0.0;

	if (kind == 2.0) {
		// 庭院错缝石板道与外缘苔草接壤。
		float clump = noise_at(p / 4.2);
		float grain = noise_at(p * vec2(0.78, 0.96));
		vec2 tile_uv = vec2(p.x * 0.68, p.y * 0.95);
		float row = floor(tile_uv.y);
		vec2 staggered = vec2(tile_uv.x + 0.5 * mod(row, 2.0), tile_uv.y);
		vec2 cell_id = floor(staggered);
		vec2 cell_f = fract(staggered);
		float mortar = 1.0 - smoothstep(0.0, 0.08, min(cell_f.x, 1.0 - cell_f.x)) * smoothstep(0.0, 0.09, min(cell_f.y, 1.0 - cell_f.y));
		float slab_tone = hash21(cell_id);

		float walk = 1.0 - smoothstep(1.5, 3.2, abs(p.y)) * smoothstep(2.4, 4.8, abs(p.x));
		vec3 stone_light = mix(vec3(0.49, 0.48, 0.47), vec3(0.67, 0.62, 0.54), slab_tone * 0.7 + clump * 0.3);
		vec3 stone_dark = vec3(0.32, 0.33, 0.38);
		c = mix(stone_light, stone_dark, mortar * 0.68) + (floor(grain * 5.0) - 2.0) * 0.024;
		// 两侧墙角长出稀疏青苔与草斑，中轴保持整洁石板。
		float edge_moss = smoothstep(3.8, 6.6, abs(p.x)) * smoothstep(0.45, 0.75, clump + (1.0 - walk) * 0.22);
		c = mix(c, mix(vec3(0.27, 0.44, 0.25), vec3(0.43, 0.58, 0.28), grain), edge_moss * 0.65);

		float pools = 0.0;
		if (local_scene) {
			float wet = ground_cover.x;
			c *= 1.0 - wet * 0.24;
			pools = smoothstep(0.70, 0.77, noise_at(p * vec2(0.12, 0.18)) + mortar * 0.14) * wet * 0.72;
			float sheen = smoothstep(0.55, 0.80, slab_tone) * wet * 0.18 * (1.0 - mortar);
			c += vec3(0.14, 0.19, 0.24) * sheen;
		}
		float glint = step(0.68, noise_at(p * vec2(0.11, 1.7) + clock * 0.025));
		c = mix(c, vec3(0.46, 0.68, 0.74) + glint * 0.24, pools);
	} else if (kind == 0.0) {
		// 城堡外墙与垛口：水平石层砖缝 + 墙根潮湿青苔。
		float wall_x = world.x + world.z * 0.55;
		float w_row = floor(world.y * 1.45);
		vec2 b_uv = vec2(wall_x * 0.78 + 0.5 * mod(w_row, 2.0), world.y * 1.45);
		vec2 b_f = fract(b_uv);
		float b_joint = 1.0 - smoothstep(0.0, 0.09, min(b_f.x, 1.0 - b_f.x)) * smoothstep(0.0, 0.11, min(b_f.y, 1.0 - b_f.y));
		float b_var = hash21(floor(b_uv));
		c *= 0.88 + 0.22 * b_var + (floor(fleck * 4.0) - 1.5) * 0.03;
		c = mix(c, c * 0.68, b_joint * 0.58);
		float base_damp = smoothstep(1.2, 0.0, world.y);
		c = mix(c, c * vec3(0.72, 0.78, 0.72), base_damp * 0.42);
		if (local_scene && up > 0.3) {
			c += vec3(0.12, 0.15, 0.19) * ground_cover.x * smoothstep(0.45, 0.85, fleck);
		}
	} else if (kind == 6.0) {
		// 深色塔窗与火盆在夜晚/黄昏亮起暖黄火光，尖顶保持石板瓦质感。
		c += (floor(fleck * 4.0) - 1.5) * 0.03;
		bool is_ember = COLOR.r > 0.65 && COLOR.b < 0.30;
		bool is_window = COLOR.r < 0.28 && COLOR.b < 0.36;
		if (is_ember) {
			float flicker = 0.85 + 0.15 * sin(clock * 8.0 + world.x * 3.0);
			c = mix(c, vec3(1.0, 0.78, 0.28) * flicker, clamp(climate.y + amber * 0.7, 0.35, 1.0));
			self_lit = 1.0;
		} else if (is_window) {
			float glow = clamp(climate.y + amber * 0.45, 0.0, 1.0);
			c = mix(c, vec3(1.0, 0.80, 0.34), glow);
			self_lit = glow * 0.95;
		}
	} else if (kind == 8.0) {
		vec2 leaf_uv = world.xy + world.z * vec2(0.55, 0.28);
		float leaves = noise_at(leaf_uv * vec2(0.90, 1.25));
		float canopy = up + (fleck - 0.5) * 0.88 + (leaves - 0.5) * 0.65;
		c = mix(vec3(0.11, 0.26, 0.25), c, smoothstep(-0.55, 0.34, canopy));
		c = mix(c, c + vec3(0.20, 0.15, 0.02), smoothstep(0.18, 0.95, canopy));
	} else if (kind == 1.0 || kind == 4.0) {
		c *= 0.88 + 0.22 * fleck;
		self_lit = kind == 4.0 ? 0.36 : 0.08;
	} else if (kind == 5.0) {
		c += (floor(fleck * 4.0) - 1.5) * 0.025;
		self_lit = 0.44;
	} else {
		c += (floor(fleck * 4.0) - 1.5) * 0.032;
	}

	vec3 fog_color = mix(vec3(0.62, 0.78, 0.88), vec3(0.97, 0.68, 0.51), amber);
	if (local_scene) {
		float overcast = clamp(climate.z * 0.8 + snow * 0.45 + climate.w * 0.4, 0.0, 1.0);
		float dusting = smoothstep(0.24, 0.66, up + (fleck - 0.5) * 0.75);
		if (kind == 2.0) {
			float snow_edge = 0.45 + 0.55 * smoothstep(2.2, 5.8, abs(p.x));
			dusting = smoothstep(0.18, 0.56, fleck + 0.22) * snow_edge;
		}
		if (kind != 6.0 || self_lit < 0.2) {
			c = mix(c, vec3(0.86, 0.92, 0.99), dusting * ground_cover.y * 0.85);
		}
		c = mix(c, c * vec3(0.68, 0.77, 0.86) + vec3(0.024, 0.042, 0.068), overcast * (1.0 - self_lit));
		fog_color = mix(fog_color, vec3(0.64, 0.72, 0.79), overcast);
		mist = min(0.92, mist + climate.w * 0.46 * smoothstep(1.0, 22.0, far));
		c = mix(c, c * vec3(0.38, 0.47, 0.72) + vec3(0.018, 0.026, 0.092), climate.y * (1.0 - self_lit));
		fog_color = mix(fog_color, vec3(0.095, 0.15, 0.32), climate.y);
	}

	float cloud_shadow = mix(0.76, 1.0, smoothstep(0.22, 0.55, patches));
	c *= mix(vec3(1.0), vec3(1.04, 0.78, 0.69), amber * (1.0 - self_lit * 0.7));
	c = mix(c, fog_color, mist * (1.0 - self_lit * 0.85));
	c *= 1.0 - 0.28 * smoothstep(1.0, 4.8, world.z);
	c = floor(clamp(c, vec3(0.0), vec3(1.0)) * 36.0 + 0.5) / 36.0;
	ALBEDO = pow(c, vec3(2.2));
	key_light = (1.0 - mist) * (1.0 - self_lit);
	EMISSION = ALBEDO * mix(vec3(0.99), vec3(0.35, 0.48, 0.67), key_light);
	key_light *= cloud_shadow;
}

void light() {
	float facing = abs(dot(NORMAL, LIGHT));
	float band = floor(facing * 4.0 + 0.5) / 4.0;
	if (kind >= 8.0) {
		band = max(0.0, dot(NORMAL, LIGHT));
	}
	DIFFUSE_LIGHT += key_light * (0.20 + 0.74 * band) * ATTENUATION * LIGHT_COLOR / PI;
}
