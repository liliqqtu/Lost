shader_type canvas_item;

// 存档槽位卡片难度着色器：
// 正常难度保持原版蓝青卡面；困难难度仅将卡面蓝青色系像素重映射为赤红色，完整保留边框与暗部阴影。
uniform bool is_hard = false;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	vec3 c = tex.rgb;
	if (is_hard && tex.a > 0.01) {
		// 仅对蓝青卡面像素着色（save_slot_active.png 中蓝青色像素均满足 b - r > 0.04）
		if (c.b - c.r > 0.04) {
			float lum = clamp((c.b - 0.12) / 0.72, 0.0, 1.0);
			vec3 dark_red = vec3(0.38, 0.09, 0.11);
			vec3 mid_red = vec3(0.68, 0.16, 0.18);
			vec3 bright_red = vec3(0.90, 0.30, 0.28);
			c = lum < 0.5
				? mix(dark_red, mid_red, lum * 2.0)
				: mix(mid_red, bright_red, (lum - 0.5) * 2.0);
		}
	}
	COLOR = vec4(c, tex.a);
}
