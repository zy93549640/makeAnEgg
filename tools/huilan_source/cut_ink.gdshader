shader_type canvas_item;
render_mode unshaded;
uniform sampler2D brush_tex : filter_linear, repeat_enable;
uniform vec4 brush_rect;
varying vec4 ink;
void vertex(){ ink=COLOR; }
void fragment(){
    float grain=texture(brush_tex,brush_rect.xy+vec2(fract(UV.x*1.31+0.14),UV.y)*brush_rect.zw).a;
    float feather=smoothstep(0.0,0.14,UV.y)*smoothstep(1.0,0.86,UV.y);
    float dry=0.68+0.32*grain;
    float hairline=1.0-0.72*(1.0-smoothstep(0.025,0.08,abs(UV.y-0.43-0.08*sin(UV.x*8.0))));
    COLOR=vec4(ink.rgb,ink.a*feather*dry*hairline);
}
