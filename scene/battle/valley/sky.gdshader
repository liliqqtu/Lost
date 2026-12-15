shader_type canvas_item;
render_mode unshaded;
uniform sampler2D clouds : repeat_enable, filter_linear;
uniform float clock;
uniform float amber;
uniform float yaw;

void fragment() {
	vec2 p = floor(UV * vec2(240.0,160.0)) + 0.5;
	p.x += yaw;
	float height = smoothstep(-12.0,52.0,p.y);
	vec3 sky = mix(vec3(0.18,0.52,0.82), vec3(0.98,0.98,0.87),height);
	sky = mix(sky,mix(vec3(0.39,0.36,0.66),vec3(1.0,0.75,0.46),height),amber);
	float n = texture(clouds,(p*vec2(0.71,1.9)+vec2(clock*1.8,0.0))/256.0).r;
	n += 0.22 * texture(clouds,(p*vec2(2.0,4.1)+vec2(clock*3.4,0.0))/256.0).r;
	vec3 vapor = mix(vec3(0.98,1.0,0.97),vec3(1.0,0.83,0.62),amber);
	sky = mix(sky,vapor,smoothstep(0.58,0.68,n)*0.83);
	float d = distance(p,vec2(151.0,14.0 + amber*13.0));
	sky += vec3(1.0,0.78,0.41) * (0.41*exp(-d*0.072)+0.4*(1.0-smoothstep(4.4,5.4,d)));
	COLOR = vec4(floor(sky*42.0)/42.0,1.0);
}
