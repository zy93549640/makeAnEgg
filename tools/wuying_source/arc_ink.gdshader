shader_type canvas_item;
render_mode unshaded;
uniform sampler2D brush_tex : filter_linear, repeat_enable;
uniform vec4 brush_rect = vec4(0.0,0.0,1.0,1.0);
varying vec4 pigment;
void vertex() { pigment=COLOR; }
void fragment() {
    float along=UV.x;
    float across=UV.y;
    vec2 grain_uv=vec2(fract(along*1.15+0.13),clamp(across,0.0,1.0));
    float grain=texture(brush_tex,brush_rect.xy+grain_uv*brush_rect.zw).a;
    float fleck=texture(brush_tex,brush_rect.xy+vec2(fract(along*2.1+0.41),fract(across*0.73+0.13))*brush_rect.zw).a;
    float edge=smoothstep(0.0,0.07,across)*smoothstep(1.0,0.97,across);
    float dry=pow(clamp(grain*0.80+fleck*0.45,0.0,1.0),0.65);
    float spine=smoothstep(0.64,0.88,across)*(0.44+0.56*dry);
    float wash=(0.10+0.90*dry)*smoothstep(0.0,0.40,across);
    float alpha=pigment.a*edge*max(spine,wash);
    float gray=0.025+0.055*(1.0-dry);
    COLOR=vec4(vec3(gray),alpha);
}
