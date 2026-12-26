shader_type canvas_item;

uniform bool is_active = true;
uniform float pulse_speed : hint_range(0.5, 12.0) = 6.0;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	if (tex.a <= 0.01) {
		COLOR = vec4(0.0);
	} else {
		float luma = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
		float wave = 0.5 + 0.5 * sin(TIME * pulse_speed);
		vec3 rgb = tex.rgb;
		if (luma > 0.35) {
			if (is_active) {
				rgb = mix(tex.rgb, vec3(1.0, 0.96, 0.72), 0.25 + 0.35 * wave);
				rgb *= mix(1.0, 1.24, wave);
			} else {
				rgb = mix(tex.rgb, vec3(0.55, 0.82, 0.95), 0.25) * mix(0.76, 0.9, wave);
			}
		}
		COLOR = vec4(clamp(rgb, 0.0, 1.0), tex.a);
	}
}
