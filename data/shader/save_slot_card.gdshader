shader_type canvas_item;

// 困难卡面改用暗绯色。保留金色焦点框和高光，独立文字层不受着色影响。
uniform bool classic_tint = true;
uniform bool is_hard = false;

void fragment() {
	if (classic_tint && is_hard && COLOR.b - COLOR.r > 0.04) {
		COLOR.rgb = COLOR.bgr * vec3(1.25, 0.76, 0.96) + vec3(0.02, 0.0, 0.09);
	}
}
