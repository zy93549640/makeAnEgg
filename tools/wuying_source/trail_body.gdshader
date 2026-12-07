shader_type canvas_item;
render_mode unshaded;
uniform sampler2D brush_tex : filter_linear, repeat_enable;
uniform vec4 brush_rect;
uniform float dissolve = 0.0;
varying vec4 ink;
void vertex(){ink=COLOR;}
void fragment(){
    vec2 p=vec2(fract(UV.x*0.87+0.11),clamp(UV.y,0.0,1.0));
    float grain=texture(brush_tex,brush_rect.xy+p*brush_rect.zw).a;
    float core=pow(max(0.0,1.0-abs(UV.y*2.0-1.0)),0.55);
    float ragged=0.70+0.30*grain;
    float frontier=dissolve*1.20-0.10;
    float remaining=smoothstep(frontier-0.045,frontier+0.045,UV.x+(grain-0.5)*0.10);
    COLOR=vec4(ink.rgb,ink.a*core*ragged*remaining);
}
