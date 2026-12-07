shader_type canvas_item;
render_mode unshaded;
uniform int part; // 0 body, 1 clothing, 2 hair, 3 eye, 4 face
uniform bool apply_dye = false;
uniform bool use_mask = false;
uniform sampler2D dye_mask : filter_linear, repeat_disable;
uniform sampler2D gray_base : filter_linear, repeat_disable;
uniform vec4 pigment : source_color = vec4(1.0);
uniform vec4 original_tone : source_color = vec4(1.0);

void fragment() {
	vec4 raw = texture(TEXTURE, UV);
	vec3 t = pigment.rgb;
	vec3 n = original_tone.rgb;
	vec3 dyed = raw.rgb;
	float l = dot(raw.rgb, vec3(0.2126, 0.7152, 0.0722)) * 255.0;
	float w = use_mask ? texture(dye_mask, UV).r : 1.0;
	if (apply_dye) {
		if (part == 0 || (part == 1 && !use_mask)) {
			w = clamp(part == 0 ? (l-48.0)/90.0 : (l-65.0)/100.0, 0.0, 1.0);
		}
		if (part == 0) {
			// Transfer paper shading as one brightness ratio to preserve the chosen hue.
			// The existing dark-pixel weight keeps ink lines and edge texture intact.
			float base_l = dot(n, vec3(0.2126, 0.7152, 0.0722)) * 255.0;
			// Keep fine paper grain visible in dark pigments after 8-bit quantization.
			float pigment_l = dot(t, vec3(0.2126, 0.7152, 0.0722)) * 255.0;
			float grain_gain = clamp(base_l / max(pigment_l, 1.0), 1.0, 3.0);
			dyed = t * pow(l / max(base_l, 1.0), grain_gain);
		} else if (part == 1) {
			dyed = l <= 222.0 ? t * pow(l/222.0,1.35) : t + (1.0-t)*0.40*pow((l-222.0)/33.0,1.25);
		} else if (part == 2) {
			float g = texture(gray_base, UV).r * 255.0;
			dyed = g < 121.0 ? t*(0.14+0.86*pow(g/121.0,1.45)) : t+(1.0-t)*0.8*pow((g-121.0)/134.0,1.5);
		} else if (part == 3) {
			dyed = t + 0.6*(raw.rgb-n);
		} else {
			dyed = mix(t*raw.rgb/max(n,vec3(1.0/255.0)), t+(1.0-t)*(raw.rgb-n)/max(1.0-n,vec3(1.0/255.0)),step(n,raw.rgb));
		}
		vec3 delta = abs(t-n);
		w *= min(1.0,max(delta.r,max(delta.g,delta.b))*255.0/20.0);
		raw.rgb = clamp(mix(raw.rgb,dyed,w),vec3(0.0),vec3(1.0));
	}
	COLOR = raw;
}
