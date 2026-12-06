shader_type canvas_item;
render_mode unshaded;

varying float opacity;

void vertex() {
	opacity = COLOR.a;
}

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	float light = dot(source.rgb, vec3(0.30, 0.53, 0.17)) / max(source.a, 0.01);
	vec3 ink = mix(vec3(0.17, 0.22, 0.22), vec3(0.63, 0.65, 0.55), clamp(light, 0.0, 1.0));
	COLOR = vec4(ink, source.a * opacity * 0.90);
}
