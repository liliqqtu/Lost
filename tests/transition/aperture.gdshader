shader_type canvas_item;
render_mode unshaded;

// 从双方脚下展开战场，边缘有一条短暂的暖色亮线。直接采样实时战场，不做屏幕回读。
uniform float reveal : hint_range(0.0, 1.0) = 0.0;
uniform float fade : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec2 p = floor(UV * vec2(240.0, 160.0)) + 0.5;
	float skew = (p.x - 120.0) * 0.085 * (1.0 - reveal);
	float d = abs(p.y - 84.0 + skew);
	float edge = reveal * 112.0 - 8.0;
	float alpha = smoothstep(-5.0, 5.0, edge - d);
	float line = 1.0 - smoothstep(0.0, 2.0, abs(d - edge));
	vec4 frame = texture(TEXTURE, UV);
	COLOR = vec4(mix(frame.rgb, vec3(1.0, 0.91, 0.68), line * 0.73), fade * alpha * frame.a);
}
