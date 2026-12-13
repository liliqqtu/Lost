shader_type canvas_item;

/** 像素化扩散冲击波遮罩：从黑屏中心向外炸开粉白光环并揭示底层章节界面 */
uniform float progress : hint_range(0.0, 1.2) = 0.0;
uniform float center_flash : hint_range(0.0, 1.5) = 0.0;
uniform float ring_width : hint_range(0.02, 0.35) = 0.14;
uniform vec2 pixel_resolution = vec2(240.0, 160.0);
uniform vec4 ring_color : source_color = vec4(1.0, 0.84, 0.94, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.97, 0.93, 1.0);

void fragment() {
	// 量化到 240x160 像素网格，复刻 GBA 圆形扩散的阶梯像素感
	vec2 px_uv = (floor(UV * pixel_resolution) + 0.5) / pixel_resolution;
	vec2 delta = px_uv - vec2(0.5, 0.5);
	delta.x *= pixel_resolution.x / pixel_resolution.y;
	float dist = length(delta);

	float max_r = 0.98;
	float radius = progress * max_r;
	float active = step(0.001, progress);

	// 圆外未展开区保持纯黑遮罩，圆内透明揭示底图
	float outside = step(radius, dist);
	// 冲击波亮环：在扩散前沿及内缘形成多阶像素感辉光
	float band = smoothstep(ring_width, 0.0, abs(dist - radius)) * active;
	float inner_glow = smoothstep(radius, max(radius - ring_width * 2.2, 0.0), dist) * step(dist, radius) * 0.65;

	// 中心过曝白闪（碰撞瞬间最亮，随后 0.35s 内快速消退）
	float core = exp(-dist * 3.4) * center_flash * active;

	vec3 glow_rgb = mix(ring_color.rgb, core_color.rgb, clamp(core + band * 0.5, 0.0, 1.0));
	float glow_alpha = clamp((band * 0.95 + inner_glow * center_flash + core) * active, 0.0, 1.0);

	// 混合黑幕与冲击波辉光
	vec3 final_rgb = mix(glow_rgb, vec3(0.0), outside * (1.0 - band * 0.85));
	float final_alpha = clamp(max(outside, glow_alpha), 0.0, 1.0);
	COLOR = vec4(final_rgb, final_alpha);
}
