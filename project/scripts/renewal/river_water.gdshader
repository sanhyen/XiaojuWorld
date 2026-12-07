shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;
varying vec4 detail;
varying vec2 flow;
varying vec2 pos;
void vertex(){
 detail=COLOR; flow=UV2; pos=UV;
 VERTEX.y+=(sin(dot(UV,UV2)*2.1-TIME*1.7)+cos(UV.x*1.7+UV.y*.8-TIME*.7))*.009*COLOR.a;
}
void fragment(){
 float ripple=sin(dot(pos,flow)*4.0-TIME*1.8+sin(pos.y*1.6))*.5+.5;
 float edge=(1.0-smoothstep(.03,.24,detail.r))*detail.a;
 float d_norm=clamp(detail.r,0.0,1.0);
 vec3 shallow=vec3(.28,.65,.58);
 vec3 mid=vec3(.11,.42,.47);
 vec3 deep=vec3(.05,.21,.31);
 vec3 base_col=mix(shallow,mid,smoothstep(.06,.52,d_norm));
 ALBEDO=mix(base_col,deep,smoothstep(.48,.96,d_norm));
 ALBEDO=mix(ALBEDO,vec3(.78,.89,.82),edge*.26*ripple);
 ALBEDO+=vec3(.06,.11,.13)*pow(ripple,3.0)*smoothstep(.35,.95,d_norm);
 ROUGHNESS=.28;SPECULAR=.34;
 ALPHA=clamp(mix(.24,.80,pow(d_norm,.72))*detail.a,0.0,.82);
 NORMAL_MAP=vec3(.5+sin(dot(pos,flow)*3.0-TIME*1.8)*.022,.5+cos(pos.y*2.7+TIME)*.022,1.0);
}
