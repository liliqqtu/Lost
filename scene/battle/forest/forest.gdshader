shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled;

// 森林林间空地地表着色器：沿用山谷天气与像素量化管线，单独处理林荫斑驳光影、苔藓树根与雪湿遮蔽。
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
	// 周边林地权重控制树冠高度与蕨草疏密，内侧保持天窗边界避免俯视遮挡角色。
	if (local_scene) {
		vec4 biome = VERTEX.x < 0.0 ? west : east;
		if (kind == 8.0 || kind == 10.0 || kind == 11.0) {
			VERTEX.y *= 0.94 + biome.x * 0.16;
			if (abs(VERTEX.x) > 5.2) {
				VERTEX.x *= 1.04 - biome.x * 0.07;
			}
		} else if (kind == 9.0) {
			VERTEX.y *= 0.90 + biome.y * 0.35;
		} else if (kind == 4.0) {
			VERTEX.y *= 0.88 + biome.x * 0.26;
		}
	}
	// 林下风速较空旷山谷更柔和，保持蕨叶与树冠的微风摇曳。
	if (kind == 1.0 || kind == 4.0 || kind == 8.0 || kind == 11.0) {
		float wave = sin(clock * 1.48 + VERTEX.x * 0.92 + VERTEX.z * 0.78);
		float ripple = sin(clock * 2.8 + VERTEX.x * 2.4);
		VERTEX.x += (wave * 0.064 + ripple * 0.022) * (kind == 4.0 ? min(1.0, VERTEX.y * 3.4) : 0.65);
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
	float mist = clamp(1.0 - exp(-max(0.0, far - 2.6) * 0.022 * haze), 0.0, 0.91);
	float patches = noise_at(p / 14.0 + vec2(clock * 0.008, 0.0));
	float fleck = noise_at(world.xy * 0.22 + p * 0.31);
	float self_lit = 0.0;

	if (kind == 2.0) {
		// 林间空地土径与苔草地表：中央交锋区承接天窗柔光，两侧翼林荫压暗。
		float clump = noise_at(p / 3.8);
		float grain = noise_at(p * vec2(0.74, 0.98));
		float dapple = noise_at(p * vec2(0.19, 0.23) + vec2(clock * 0.011, 0.0));
		float margin = abs(p.y - 0.22 * sin(p.x * 0.55)) + (clump - 0.5) * 1.18;
		float grass = smoothstep(0.84, 1.44, margin);
		vec3 moss_turf = mix(vec3(0.20, 0.43, 0.22), vec3(0.55, 0.70, 0.27), smoothstep(0.25, 0.76, clump));
		vec3 dirt_path = mix(vec3(0.45, 0.33, 0.22), vec3(0.75, 0.60, 0.38), smoothstep(0.22, 0.72, clump));
		c = mix(dirt_path, moss_turf, grass) + (floor(grain * 6.0) - 2.7) * 0.028;

		// 天窗光斑与中央站位可读区。
		float clearing = (1.0 - smoothstep(2.2, 5.4, abs(p.x))) * (1.0 - smoothstep(0.8, 4.6, abs(p.y)));
		float shade_wing = smoothstep(2.8, 6.8, abs(p.x));
		float sun_dapple = smoothstep(0.36, 0.68, dapple);
		c = mix(c, mix(vec3(0.74, 0.59, 0.38), vec3(0.48, 0.65, 0.29), grass), clearing * 0.56);
		c *= 1.0 - shade_wing * (0.14 + 0.16 * (1.0 - sun_dapple));
		c += vec3(0.07, 0.08, 0.02) * sun_dapple * (1.0 - shade_wing * 0.5) * clearing;

		float pools = 0.0;
		if (local_scene) {
			float wet = ground_cover.x;
			c *= 1.0 - wet * 0.23;
			pools = smoothstep(0.68, 0.74, noise_at(p * vec2(0.11, 0.18)) + grain * 0.07);
			pools *= smoothstep(2.6, 4.8, abs(p.x)) * (1.0 - grass) * wet;
			pools = max(pools, smoothstep(0.71, 0.77, clump + wet * 0.13) * wet * (1.0 - grass));
		}
		float glint = step(0.66, noise_at(p * vec2(0.10, 1.65) + clock * 0.022));
		c = mix(c, vec3(0.40, 0.70, 0.73) + glint * 0.28, pools * 0.88);
	} else if (kind == 8.0 || kind == 11.0) {
		// 近景树冠与针叶簇：深林冷青阴影 + 阳光透射暖绿高光。
		vec2 leaf_uv = world.xy + world.z * vec2(0.55, 0.28);
		float leaves = noise_at(leaf_uv * vec2(0.90, 1.28));
		leaves = mix(leaves, noise_at(world.xz * 1.60 - world.y * 0.66), 0.36);
		float canopy = up + (fleck - 0.5) * 0.90 + (leaves - 0.5) * 0.68;
		vec3 shade = kind == 8.0 ? vec3(0.085, 0.23, 0.23) : vec3(0.075, 0.20, 0.22);
		vec3 tips = c + (kind == 8.0 ? vec3(0.24, 0.18, 0.02) : vec3(0.09, 0.12, 0.045));
		c = mix(shade, c, smoothstep(-0.55, 0.32, canopy));
		c = mix(c, tips, smoothstep(0.16, 0.96, canopy));
		c += vec3(0.13, 0.135, 0.04) * smoothstep(0.58, 0.72, leaves);
	} else if (kind == 9.0) {
		// 苔石：冷灰石基与上坡厚苔。
		float grain = noise_at((world.xy + world.zy * 0.48) * 0.88);
		float slope = up + (grain - 0.5) * 0.38 + (fleck - 0.5) * 0.56;
		c = mix(vec3(0.24, 0.27, 0.34), c * 0.52 + vec3(0.32, 0.34, 0.30), smoothstep(-0.24, 0.90, slope));
		c = mix(c, vec3(0.38, 0.58, 0.23), smoothstep(0.45, 0.92, slope) * 0.90);
	} else if (kind == 10.0) {
		// 古树树皮纵向纹路与根部青苔攀附。
		float grooves = noise_at(vec2(world.x + world.z * 0.58, world.y * 0.18) * 1.32);
		c *= 0.55 + 0.54 * grooves + 0.12 * fleck;
		float root_moss = smoothstep(1.65, 0.18, world.y) * smoothstep(0.36, 0.72, fleck + 0.15 * grooves);
		c = mix(c, vec3(0.26, 0.44, 0.20), root_moss * 0.74);
	} else if (kind == 1.0) {
		float speck = noise_at((world.xy - world.zy * 0.35) * 0.48);
		c += vec3(0.16, 0.18, 0.03) * smoothstep(0.55, 0.73, speck);
		c *= 0.84 + floor(fleck * 5.0) * 0.062;
	} else if (kind == 4.0) {
		c *= 0.90 + 0.22 * fleck;
		self_lit = 0.35;
	} else if (kind == 5.0) {
		c += (floor(fleck * 4.0) - 1.5) * 0.025;
		self_lit = 0.44;
	} else {
		c += (floor(fleck * 4.0) - 1.5) * 0.036;
	}

	// 森林远景薄雾偏清润青碧，雨雾/夜色/黄昏与山谷同源同步。
	vec3 fog_color = mix(vec3(0.56, 0.79, 0.78), vec3(0.95, 0.67, 0.50), amber);
	if (local_scene) {
		float overcast = clamp(climate.z * 0.8 + snow * 0.45 + climate.w * 0.4, 0.0, 1.0);
		float skylight_open = 1.0 - smoothstep(3.6, 7.6, abs(p.x));
		float dusting = smoothstep(0.20, 0.64, up + (fleck - 0.5) * 0.8);
		if (kind == 2.0) {
			dusting = smoothstep(0.14, 0.52, fleck + 0.28) * (0.46 + 0.54 * skylight_open);
		}
		c = mix(c, vec3(0.84, 0.91, 0.98), dusting * ground_cover.y * 0.88);
		c = mix(c, c * vec3(0.65, 0.76, 0.85) + vec3(0.024, 0.044, 0.068), overcast);
		fog_color = mix(fog_color, vec3(0.62, 0.72, 0.76), overcast);
		mist = min(0.94, mist + climate.w * 0.48 * smoothstep(1.0, 19.0, far));
		c = mix(c, c * vec3(0.36, 0.46, 0.70) + vec3(0.016, 0.025, 0.092), climate.y);
		fog_color = mix(fog_color, vec3(0.09, 0.15, 0.30), climate.y);
	}

	float cloud_shadow = mix(0.75, 1.0, smoothstep(0.24, 0.56, patches));
	c *= mix(vec3(1.0), vec3(1.04, 0.77, 0.68), amber);
	c = mix(c, fog_color, mist);
	c *= 1.0 - 0.32 * smoothstep(1.0, 4.8, world.z);
	c = floor(clamp(c, vec3(0.0), vec3(1.0)) * 36.0 + 0.5) / 36.0;
	ALBEDO = pow(c, vec3(2.2));
	key_light = (1.0 - mist) * (1.0 - self_lit);
	EMISSION = ALBEDO * mix(vec3(0.99), vec3(0.33, 0.46, 0.64), key_light);
	key_light *= cloud_shadow;
}

void light() {
	float facing = abs(dot(NORMAL, LIGHT));
	float band = floor(facing * 4.0 + 0.5) / 4.0;
	if (kind >= 8.0) {
		band = max(0.0, dot(NORMAL, LIGHT));
	}
	DIFFUSE_LIGHT += key_light * (0.19 + 0.74 * band) * ATTENUATION * LIGHT_COLOR / PI;
}
