shader_type canvas_item;
render_mode unshaded;
uniform sampler2D wave_tex : filter_linear, repeat_disable;
uniform float dissolve = 0.0;
varying vec4 tint;
void vertex() { tint=COLOR; }
void fragment() {
    vec4 raw=texture(wave_tex,vec2(clamp(UV.x,0.0,1.0),clamp(UV.y,0.0,1.0)));
    float gray=dot(raw.rgb,vec3(0.2126,0.7152,0.0722));
    vec2 p=clamp(UV,vec2(0.0),vec2(1.0));
    float spread=max(texture(wave_tex,clamp(p+vec2(0.003,0.005),vec2(0.0),vec2(1.0))).a,texture(wave_tex,clamp(p-vec2(0.003,0.005),vec2(0.0),vec2(1.0))).a);
    float coverage=pow(max(raw.a,spread*0.66),0.68);
    float pigment=pow(clamp(gray,0.0,1.0),1.45)*0.48;
    float frontier=dissolve*1.20-0.10;
    float remaining=smoothstep(frontier-0.045,frontier+0.045,UV.x+(raw.a-0.5)*0.10);
    COLOR=vec4(vec3(pigment),coverage*tint.a*remaining);
}
