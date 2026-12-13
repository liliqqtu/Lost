shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled;

// 顶点色的第四通道对应 Blender 材质类别。8–11 为近景树冠、岩石、树干、松枝。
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
	// 地图决定两岸林线、山脊和河岸宽度，树干和叶团使用同一套变换。
	if (local_scene) {
		vec4 biome = VERTEX.x < 0.0 ? west : east;
		if (kind == 8.0 || kind == 10.0 || kind == 11.0) {
			VERTEX.x *= 1.13 - biome.x*0.25;
			VERTEX.y *= 0.90 + biome.x*0.32;
		} else if (kind == 9.0) {
			VERTEX.y *= 0.85 + biome.y*1.24;
		} else if (kind == 5.0 && VERTEX.z < -40.0) {
			VERTEX.y *= 0.88 + biome.y*0.52;
		} else if (kind == 2.0 && VERTEX.z < -5.0) {
			VERTEX.z += biome.z*2.35;
		} else if (kind == 4.0 && VERTEX.z < -3.5) {
			VERTEX.z += (-3.5-VERTEX.z)*biome.z;
		}
	}
	if (kind == 1.0 || kind == 4.0 || kind == 8.0 || kind == 11.0) {
		float wave = sin(clock * 1.76 + VERTEX.x * 0.98 + VERTEX.z * 0.74);
		float ripple = sin(clock * 3.2 + VERTEX.x * 2.8);
		VERTEX.x += (wave * 0.085 + ripple * 0.03) * (kind == 4.0 ? min(1.0, VERTEX.y * 3.8) : 0.7);
	}
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// 分层低频明暗叠加碎色，变化锁在世界坐标中。
float noise_at(vec2 p) {
	return texture(clouds, p).r;
}

void fragment() {
	vec3 c = COLOR.rgb;
	vec2 p = world.xz;
	float far = max(0.0, -world.z);
	float mist = clamp(1.0 - exp(-max(0.0, far - 3.0) * 0.018 * haze), 0.0, 0.9);
	float patches = noise_at(p / 15.0 + vec2(clock * 0.009, 0.0));
	float fleck = noise_at((world.xy * 0.21 + p * 0.30));
	float self_lit = 0.0;
	if (kind == 2.0) {
		// 草地和道路共用连续表面，暖色中段留给角色脚下。
		float clump = noise_at(p / 4.0);
		float grain = noise_at(p * vec2(0.71, 0.95));
		float margin = abs(p.y - 0.19 * sin(p.x * 0.72)) + (clump - 0.5) * 1.33;
		float grass = smoothstep(0.91, 1.49, margin);
		vec3 turf = mix(vec3(0.37,0.61,0.23), vec3(0.84,0.86,0.35), smoothstep(0.26,0.74,clump));
		vec3 path = mix(vec3(0.69,0.48,0.30), vec3(1.0,0.85,0.52), smoothstep(0.22,0.71,clump));
		c = mix(path, turf, grass) + (floor(grain * 6.0) - 2.7) * 0.031;
		float arena = (1.0 - smoothstep(2.0,5.0,abs(p.x))) * (1.0 - smoothstep(0.5,4.3,abs(p.y)));
		c = mix(c, mix(vec3(0.87,0.69,0.43),vec3(0.60,0.71,0.31),grass), arena * 0.62);
		float pools = smoothstep(0.66, 0.71, noise_at(p * vec2(0.096, 0.17)) + grain * 0.08);
		pools *= smoothstep(2.6, 4.6, abs(p.x)) * (1.0 - grass);
		if (local_scene) {
			float wet = ground_cover.x;
			float stream = mix(west.z,east.z,smoothstep(-3.0,3.0,p.x));
			c *= 1.0 - wet*0.21;
			pools = max(pools*wet, smoothstep(0.70,0.76,clump+wet*0.13)*wet*(1.0-grass));
			pools = max(pools,stream*smoothstep(0.54,0.74,grain)*0.64);
		}
		float glint = step(0.65, noise_at(p * vec2(0.10, 1.7) + clock * 0.025));
		c = mix(c, vec3(0.44,0.76,0.79) + glint * 0.32, pools);
	} else if (kind == 3.0) {
		float eddy = noise_at(p * 0.04);
		float wave = noise_at(p * vec2(0.055,0.48) + vec2(clock * 0.026, -clock * 0.014));
		float crest = smoothstep(0.63, 0.75, wave + 0.08 * eddy);
		c = mix(vec3(0.095,0.46,0.62), vec3(0.40,0.87,0.81), smoothstep(0.2,0.76,eddy));
		c += crest * vec3(0.53,0.45,0.32);
		c += (1.0 - smoothstep(0.0,1.6,length((p - vec2(5.0,-10.3))*vec2(0.7,1.35)))) * 0.53;
		self_lit = 0.77;
	} else if (kind == 7.0) {
		float streak = noise_at(world.xy * vec2(0.42,0.038) + vec2(0.0,clock * 0.28));
		c = mix(vec3(0.4,0.75,0.85), vec3(1.0,1.0,0.93), smoothstep(0.28,0.69,streak));
		self_lit = 1.0;
	} else if (kind == 8.0 || kind == 11.0) {
		// 依曲面朝向和叶簇纹理上色，避免同一圈三角形形成水平切面。
		vec2 leaf_uv = world.xy + world.z*vec2(0.57,0.29);
		float leaves = noise_at(leaf_uv * vec2(0.87,1.25));
		leaves = mix(leaves,noise_at(world.xz*1.64-world.y*0.69),0.36);
		float canopy = up + (fleck-0.5)*0.94 + (leaves-0.5)*0.67;
		vec3 shade = vec3(0.105,0.265,0.265);
		vec3 tips = c + (kind == 8.0 ? vec3(0.27,0.19,0.015) : vec3(0.085,0.11,0.04));
		c = mix(shade,c,smoothstep(-0.56,0.34,canopy));
		c = mix(c,tips,smoothstep(0.14,0.97,canopy));
		c += vec3(0.145,0.14,0.045)*smoothstep(0.58,0.71,leaves);
	} else if (kind == 9.0) {
		// 石头的斜面混入斑驳苔色，阴影面保持冷灰。
		float grain = noise_at((world.xy + world.zy*0.46)*0.85);
		float slope = up + (grain-0.5)*0.39 + (fleck-0.5)*0.58;
		c = mix(vec3(0.29,0.29,0.39),c*0.52+vec3(0.39,0.36,0.30),smoothstep(-0.23,0.93,slope));
		c = mix(c,vec3(0.46,0.61,0.24),smoothstep(0.62,0.99,slope)*0.86);
	} else if (kind == 10.0) {
		float grooves = noise_at(vec2(world.x+world.z*0.59,world.y*0.17)*1.26);
		c *= 0.57 + 0.52*grooves + 0.14*fleck;
	} else if (kind == 1.0) {
		float speck = noise_at((world.xy - world.zy * 0.35) * 0.47);
		c += vec3(0.20,0.20,0.035) * smoothstep(0.55,0.73,speck);
		c *= 0.84 + floor(fleck * 5.0) * 0.064;
	} else if (kind == 4.0) {
		self_lit = 0.39;
	} else if (kind == 5.0) {
		self_lit = 0.44;
	} else {
		c += (floor(fleck * 4.0) - 1.5) * 0.038;
	}
	// 远景低对比、近景压暗。保留通透的冷色阴影和暖色高光。
	vec3 fog_color = mix(vec3(0.58,0.81,0.91), vec3(0.98,0.68,0.52), amber);
	if (local_scene) {
		float overcast = clamp(climate.z*0.8+snow*0.45+climate.w*0.4,0.0,1.0);
		float dusting = smoothstep(0.19,0.64,up+(fleck-0.5)*0.8);
		if (kind == 2.0) { dusting = smoothstep(0.13,0.5,fleck+0.31); }
		if (kind != 3.0 && kind != 7.0) {
			c = mix(c,vec3(0.85,0.92,0.99),dusting * ground_cover.y * 0.92);
		}
		c = mix(c, c*vec3(0.66,0.76,0.87)+vec3(0.025,0.045,0.071),overcast);
		fog_color = mix(fog_color, vec3(0.64,0.72,0.79),overcast);
		mist = min(0.94,mist + climate.w*0.48*smoothstep(1.0,20.0,far));
		c = mix(c, c*vec3(0.38,0.47,0.72)+vec3(0.018,0.026,0.095), climate.y);
		fog_color = mix(fog_color,vec3(0.095,0.15,0.32),climate.y);
		float village = mix(west.w,east.w,smoothstep(-3.0,3.0,p.x));
		if (kind == 6.0) {
			c += vec3(0.23,0.14,0.025)*village;
			if (COLOR.r < 0.28 && COLOR.b < 0.35) {
				c = mix(c,vec3(1.0,0.81,0.35),climate.y);
			}
		}
	}
	float cloud_shadow = mix(0.73,1.0,smoothstep(0.22,0.54,patches));
	c *= mix(vec3(1.0),vec3(1.04,0.76,0.68),amber);
	c = mix(c, fog_color, mist);
	c *= 1.0 - 0.30 * smoothstep(1.0,4.8,world.z);
	c = floor(clamp(c,vec3(0.0),vec3(1.0)) * 36.0 + 0.5) / 36.0;
	ALBEDO = pow(c,vec3(2.2));
	key_light = (1.0 - mist) * (1.0 - self_lit);
	EMISSION = ALBEDO * mix(vec3(0.99),vec3(0.34,0.47,0.66),key_light);
	key_light *= cloud_shadow;
}

// 使用真实平行光阴影，限制明暗阶数以对齐像素画的块面。
void light() {
	float facing = abs(dot(NORMAL, LIGHT));
	float band = floor(facing * 4.0 + 0.5) / 4.0;
	if (kind >= 8.0) {
		band = max(0.0,dot(NORMAL,LIGHT));
	}
	DIFFUSE_LIGHT += key_light * (0.19 + 0.74 * band) * ATTENUATION * LIGHT_COLOR / PI;
}
