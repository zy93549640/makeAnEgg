shader_type canvas_item;
render_mode unshaded;
uniform sampler2D brush_tex : filter_linear, repeat_enable;
uniform float dissolve = 0.0;
varying float opacity;
void vertex(){ opacity=COLOR.a; }
void fragment(){
    vec4 source=texture(TEXTURE,UV);
    float light=dot(source.rgb,vec3(0.299,0.587,0.114));
    float grain=texture(brush_tex,UV*vec2(0.83,0.77)+vec2(0.13,0.09)).a;
    float gray=0.025+0.43*pow(clamp(light,0.0,1.0),1.18);
    float wet=0.82+0.18*grain;
    float remaining=smoothstep(dissolve*1.25-0.14,dissolve*1.25+0.05,UV.x+(grain-0.5)*0.19);
    COLOR=vec4(vec3(gray),source.a*opacity*wet*remaining);
}
