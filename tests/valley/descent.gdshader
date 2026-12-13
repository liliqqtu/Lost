// 战棋地图向立体山谷下沉过渡着色器（Godot 4.7 / 240x160 像素风）
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest, repeat_disable; // 底层2D战棋地图
uniform float reveal : hint_range(0.0, 1.0) = 0.0; // 过渡进度 0..1
uniform vec2 pivot = vec2(0.5, 0.5); // 透视倾斜与融合中心（默认人物脚下附近）
uniform vec4 climate = vec4(0.0); // 混合天气强度（日光, 夜晚, 雨, 雾 0..1.5）
uniform float snow : hint_range(0.0, 1.5) = 0.0; // 降雪强度 0..1.5
uniform float clock = 0.0; // 全局动态时钟

// 二维网格坐标伪随机哈希，返回 0..1 标量
float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// 只在过渡时折叠远端地图，视点围绕实际交锋位置。山谷侧使用实时三维镜头。
void fragment() {
	vec4 stage = texture(TEXTURE, UV);
	if (reveal >= 1.0) {
		COLOR = stage;
	} else {
		float pulse = 4.0 * reveal * (1.0 - reveal);
		vec2 p = floor(UV * vec2(240.0,160.0));
		vec2 delta = SCREEN_UV - pivot;
		vec2 map_uv = pivot + delta / (1.0 + pulse * (0.43 + delta.y * 0.66));
		vec3 ground = texture(screen_tex, map_uv).rgb;
		float front = reveal * 1.55 - 0.24 - UV.y*0.46;
		float bank = sin(p.x*0.043+clock*1.5)*sin(p.y*0.16-p.x*0.055+clock);
		front += bank * climate.w * 0.065;
		float a = smoothstep(-0.20,0.20,front);
		vec3 color = mix(ground, stage.rgb, a);
		float edge = pulse * (1.0 - smoothstep(0.0,0.31,abs(front)));
		float slash = p.x + 0.57*p.y - 280.0*reveal;
		float ray = exp(-abs(slash)*0.061) + 0.32 * exp(-abs(slash-25.0)*0.18);
		float rain = step(0.92,hash21(floor(vec2((p.x+p.y*0.24)*0.57,(p.y-clock*162.0)*0.07))));
		float dust = step(0.989,hash21(floor((p+vec2(clock*7.0,-clock*21.0))/2.0)));
		color += edge*vec3(1.0,0.86,0.56)*ray*0.23*climate.x;
		color += edge*vec3(0.58,0.85,1.0)*(dust*climate.y + rain*climate.z*0.28);
		color = mix(color,vec3(0.82,0.90,0.98),clamp(edge*((0.21+0.11*bank)*climate.w + (dust+0.12)*snow),0.0,0.88));
		COLOR = vec4(color,1.0);
	}
}
