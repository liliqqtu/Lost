shader_type canvas_item;
render_mode blend_add;

/** 章节标题石碑之上的流光云雾层：粉紫与青白双层噪波斜向飘移并伴随呼吸闪烁 */
uniform sampler2D noise_texture : repeat_enable, filter_nearest;
uniform vec4 pink_tint : source_color = vec4(0.95, 0.58, 0.82, 1.0);
uniform vec4 cyan_tint : source_color = vec4(0.62, 0.92, 0.94, 1.0);
uniform float drift_speed = 0.08;
uniform float breathe_speed = 2.6;
uniform float intensity : hint_range(0.0, 1.5) = 0.52;
uniform float custom_time = 0.0;

void fragment() {
	float t = custom_time > 0.0 ? custom_time : TIME;
	t = mod(t, 3600.0);

	vec2 p_uv = floor(UV * vec2(240.0, 160.0)) / vec2(240.0, 160.0);
	vec2 uv1 = p_uv * vec2(1.4, 1.1) + vec2(-t * drift_speed, -t * drift_speed * 0.45);
	vec2 uv2 = p_uv * vec2(2.1, 1.6) + vec2(t * drift_speed * 0.65, -t * drift_speed * 0.75);

	float n1 = texture(noise_texture, uv1).r;
	float n2 = texture(noise_texture, uv2).r;
	float cloud = smoothstep(0.32, 0.76, mix(n1, n2, 0.48));

	// 呼吸闪烁与斜向扫光波纹
	float wave = 0.68 + 0.32 * sin(t * breathe_speed + p_uv.x * 3.2 - p_uv.y * 2.0);
	vec3 tint = mix(cyan_tint.rgb, pink_tint.rgb, smoothstep(0.25, 0.75, n1));

	// 上下略微柔和，避免硬切，同时让中央带更有云雾浮光感
	float edge_soft = mix(0.65, 1.0, sin(p_uv.y * 3.14159));
	float alpha = clamp(cloud * wave * intensity * edge_soft, 0.0, 0.85);
	COLOR = vec4(tint * alpha, alpha);
}
