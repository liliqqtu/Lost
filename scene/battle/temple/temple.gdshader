shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled;

// 半露天神殿地表着色器：青灰古石地砖、残柱刻纹与苔痕、圣池倒影水波、半遮蔽积水雪痕与祈祷火盆余光。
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
			VERTEX.y *= 0.85 + biome.x * 0.40;
		} else if (kind == 5.0 && VERTEX.z < -26.0) {
			VERTEX.y *= 0.90 + biome.y * 0.28;
		}
	}
	if (kind == 4.0 || kind == 8.0) {
		float wave = sin(clock * 1.6 + VERTEX.x * 0.95 + VERTEX.z * 0.72);
		VERTEX.x += wave * (kind == 8.0 ? 0.05 : 0.04) * (kind == 4.0 ? min(1.0, VERTEX.y * 3.5) : 0.7);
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
	float mist = clamp(1.0 - exp(-max(0.0, far - 4.0) * 0.016 * haze), 0.0, 0.88);
	float patches = noise_at(p / 17.0 + vec2(clock * 0.007, 0.0));
	float fleck = noise_at(world.xy * 0.21 + p * 0.27);
	float self_lit = 0.0;

	if (kind == 2.0) {
		// 神殿大块石板地面与中轴仪轨嵌边，接缝带斑驳绿苔。
		float clump = noise_at(p / 4.4);
		float grain = noise_at(p * vec2(0.75, 0.92));
		vec2 tile_uv = vec2(p.x * 0.56, p.y * 0.74);
		float row = floor(tile_uv.y);
		vec2 staggered = vec2(tile_uv.x + 0.5 * mod(row, 2.0), tile_uv.y);
		vec2 cell_id = floor(staggered);
		vec2 cell_f = fract(staggered);
		float seam = 1.0 - smoothstep(0.0, 0.075, min(cell_f.x, 1.0 - cell_f.x)) * smoothstep(0.0, 0.085, min(cell_f.y, 1.0 - cell_f.y));
		float slab = hash21(cell_id);

		float walk = 1.0 - smoothstep(1.6, 3.2, abs(p.y)) * smoothstep(2.6, 5.2, abs(p.x));
		vec3 slate_cool = vec3(0.45, 0.49, 0.54);
		vec3 lime_warm = vec3(0.62, 0.63, 0.59);
		c = mix(slate_cool, lime_warm, slab * 0.65 + clump * 0.35 + walk * 0.16);
		c = mix(c, vec3(0.28, 0.31, 0.36), seam * 0.72) + (floor(grain * 5.0) - 2.0) * 0.022;
		// 神殿中轴浅色仪式镶边线，帮助对齐交锋脚底高度。
		float strip_edge = smoothstep(0.09, 0.0, abs(abs(p.y) - 1.55)) * (1.0 - smoothstep(4.2, 6.2, abs(p.x)));
		c = mix(c, vec3(0.70, 0.69, 0.63), strip_edge * 0.42);
		float moss = smoothstep(3.4, 6.8, abs(p.x)) * smoothstep(0.42, 0.76, clump + seam * 0.15);
		c = mix(c, mix(vec3(0.26, 0.44, 0.32), vec3(0.42, 0.56, 0.34), grain), moss * 0.68);

		float pools = 0.0;
		if (local_scene) {
			float wet = ground_cover.x * 0.85;
			c *= 1.0 - wet * 0.20;
			pools = smoothstep(0.71, 0.78, noise_at(p * vec2(0.11, 0.17)) + seam * 0.12) * wet * 0.58;
			float sheen = smoothstep(0.55, 0.82, slab) * wet * 0.16 * (1.0 - seam);
			c += vec3(0.13, 0.18, 0.23) * sheen;
		}
		float glint = step(0.69, noise_at(p * vec2(0.10, 1.65) + clock * 0.022));
		c = mix(c, vec3(0.44, 0.66, 0.72) + glint * 0.20, pools);
	} else if (kind == 0.0 || kind == 9.0) {
		// 神殿灰岩墙体与多棱柱身：石层灰泥接缝、顶部青苔斑点。
		float wall_x = world.x + world.z * 0.52;
		float w_row = floor(world.y * 1.35);
		vec2 b_uv = vec2(wall_x * 0.72 + 0.5 * mod(w_row, 2.0), world.y * 1.35);
		vec2 b_f = fract(b_uv);
		float b_joint = 1.0 - smoothstep(0.0, 0.085, min(b_f.x, 1.0 - b_f.x)) * smoothstep(0.0, 0.10, min(b_f.y, 1.0 - b_f.y));
		float b_var = hash21(floor(b_uv));
		c *= 0.88 + 0.20 * b_var + (floor(fleck * 4.0) - 1.5) * 0.028;
		if (kind == 0.0) {
			c = mix(c, c * 0.68, b_joint * 0.55);
		}
		float moss_cap = smoothstep(0.45, 0.88, up + (fleck - 0.5) * 0.45) * smoothstep(0.48, 0.80, noise_at(p * 0.35));
		c = mix(c, vec3(0.32, 0.48, 0.33), moss_cap * 0.52);
		float base_damp = smoothstep(1.3, 0.0, world.y);
		c = mix(c, c * vec3(0.72, 0.78, 0.76), base_damp * 0.40);
	} else if (kind == 3.0) {
		// 远景圣殿水池：克制的静谧青灰水面与细碎天光倒影，避免抢过前景兵刃轮廓。
		float wave = noise_at(p * vec2(0.06, 0.35) + vec2(clock * 0.018, -clock * 0.008));
		float shimmer = smoothstep(0.66, 0.78, wave);
		c = mix(vec3(0.20, 0.34, 0.40), vec3(0.32, 0.48, 0.52), smoothstep(0.25, 0.75, patches));
		c += shimmer * vec3(0.16, 0.20, 0.18);
		self_lit = 0.48;
	} else if (kind == 6.0) {
		c += (floor(fleck * 4.0) - 1.5) * 0.03;
		if (COLOR.r > 0.65 && COLOR.b < 0.30) {
			float flicker = 0.84 + 0.16 * sin(clock * 7.5 + world.x * 2.8);
			c = mix(c, vec3(1.0, 0.78, 0.30) * flicker, clamp(climate.y + amber * 0.65, 0.40, 1.0));
			self_lit = 1.0;
		}
	} else if (kind == 8.0) {
		vec2 leaf_uv = world.xy + world.z * vec2(0.55, 0.28);
		float canopy = up + (fleck - 0.5) * 0.8 + (noise_at(leaf_uv * vec2(0.9, 1.2)) - 0.5) * 0.6;
		c = mix(vec3(0.14, 0.28, 0.26), c, smoothstep(-0.55, 0.35, canopy));
	} else if (kind == 4.0) {
		c *= 0.88 + 0.22 * fleck;
		self_lit = 0.32;
	} else if (kind == 5.0) {
		c += (floor(fleck * 4.0) - 1.5) * 0.024;
		self_lit = 0.46;
	}

	vec3 fog_color = mix(vec3(0.64, 0.78, 0.87), vec3(0.95, 0.68, 0.52), amber);
	if (local_scene) {
		float overcast = clamp(climate.z * 0.75 + snow * 0.42 + climate.w * 0.45, 0.0, 1.0);
		float dusting = smoothstep(0.24, 0.68, up + (fleck - 0.5) * 0.72);
		if (kind == 2.0) {
			dusting = smoothstep(0.20, 0.58, fleck + 0.18) * (0.38 + 0.62 * smoothstep(2.6, 6.4, abs(p.x)));
		}
		if (kind != 3.0 && (kind != 6.0 || self_lit < 0.2)) {
			c = mix(c, vec3(0.84, 0.90, 0.97), dusting * ground_cover.y * 0.58);
		}
		c = mix(c, c * vec3(0.70, 0.78, 0.86) + vec3(0.024, 0.040, 0.064), overcast * (1.0 - self_lit));
		fog_color = mix(fog_color, vec3(0.64, 0.72, 0.79), overcast);
		mist = min(0.92, mist + climate.w * 0.46 * smoothstep(1.0, 22.0, far));
		c = mix(c, c * vec3(0.40, 0.49, 0.74) + vec3(0.018, 0.026, 0.088), climate.y * (1.0 - self_lit));
		fog_color = mix(fog_color, vec3(0.095, 0.15, 0.32), climate.y);
	}

	float cloud_shadow = mix(0.78, 1.0, smoothstep(0.22, 0.54, patches));
	c *= mix(vec3(1.0), vec3(1.04, 0.79, 0.69), amber * (1.0 - self_lit * 0.7));
	c = mix(c, fog_color, mist * (1.0 - self_lit * 0.85));
	c *= 1.0 - 0.26 * smoothstep(1.0, 4.8, world.z);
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
