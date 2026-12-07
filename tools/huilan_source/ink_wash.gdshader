shader_type canvas_item;
render_mode unshaded;
uniform sampler2D brush_tex : filter_linear, repeat_enable;
uniform vec4 brush_rect = vec4(0,0,1,1);
varying vec4 ink_color;
void vertex() { ink_color = COLOR; }
void fragment() {
    vec2 p=vec2(fract(UV.x*0.73+0.11),clamp(UV.y,0.0,1.0));
    float grain=texture(brush_tex,brush_rect.xy+p*brush_rect.zw).a;
    float dry=smoothstep(0.08,0.70,grain);
    float feather=smoothstep(0.0,0.065,p.y)*smoothstep(1.0,0.92,p.y);
    float coverage=(0.65+0.35*dry)*feather;
    float paper=smoothstep(0.028,0.009,abs(p.y-0.77-0.045*sin(UV.x*8.0)));
    coverage*=1.0-paper*0.84;
    COLOR=vec4(ink_color.rgb,ink_color.a*coverage);
}

