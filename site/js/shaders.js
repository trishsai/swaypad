// Light, frost and glass. Every colour comes from one gradient: indigo, plum, magenta, lilac, coral.
export const NOISE = /* glsl */`
float hash(vec2 p){ vec3 q=fract(vec3(p.xyx)*.1031); q+=dot(q,q.yzx+33.33); return fract((q.x+q.y)*q.z); }
float noise(vec2 p){ vec2 i=floor(p),f=fract(p); f=f*f*(3.-2.*f); return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y); }
vec3 lin(vec3 c){ return pow(c,vec3(2.2)); }`;

// A fold rises slowly out of the dark, catches the light along its crest, and drops away sharply.
export const SILK = /* glsl */`
uniform vec3 uDeep,uMid,uHot,uCrest,uWarm;
float ridge(float x,float crest){ float f=fract(x); return smoothstep(0.,crest,f)*smoothstep(1.,crest+.02,f); }
vec3 silk(vec2 p,float t){
  float c=cos(-.27),s=sin(-.27); p=mat2(c,-s,s,c)*p;
  float w=.30*sin(p.x*1.05+t*.09)+.13*sin(p.x*2.3-t*.13+p.y*1.7)+.05*sin(p.x*5.1+t*.07);
  float y=p.y*.92+w, a=ridge(y*.86+.22,.80), b=ridge(y*1.73+.41+.16*sin(p.x*.8+t*.05),.86), d=ridge(y*.43+.7,.7);
  float across=smoothstep(-1.5,1.6,p.x+.35*sin(t*.06));
  vec3 body=mix(mix(uWarm,uHot,smoothstep(.0,.36,across)),mix(uMid,uCrest,smoothstep(.62,1.,across)),smoothstep(.26,.70,across));
  vec3 dark=mix(uDeep,uDeep*.5+uMid*vec3(.10,.10,.24),smoothstep(.3,1.,across));
  vec3 col=dark*(.42+.5*d); col=mix(col,body,a*a*a*.92); col=mix(col,mix(body,uCrest,.35),b*b*b*.26);
  float f=fract(y*.86+.22), crest=exp(-pow((f-.80)/.05,2.)); col+=mix(uWarm*.5,uCrest,across)*crest*.38*(.25+.75*across);
  return col; }`;

export const BACKDROP = {
  vertexShader: `varying vec2 v; void main(){ v=uv; gl_Position=vec4(position.xy,1.,1.); }`,
  fragmentShader: /* glsl */`varying vec2 v; uniform float uTime,uAspect,uPower,uDrift; uniform vec2 uPointer; ${NOISE}${SILK}
  void main(){ vec2 p=(v-.5)*vec2(uAspect,1.)*2.; vec2 m=(uPointer-.5)*vec2(uAspect,1.)*2.; float d=length(p-m); p.y+=.10*exp(-d*d*1.4)*(1.-smoothstep(0.,2.4,d)); p.y+=uDrift;
    vec3 c=silk(p*.92,uTime); float vig=smoothstep(2.3,.35,length((v-.5)*vec2(uAspect,1.)*1.55)); c*=mix(.34,1.,vig)*uPower; c+=uMid*.10*exp(-d*d*3.); gl_FragColor=vec4(lin(c),1.); }`,
};

export const FINAL = {
  vertexShader: `varying vec2 v; void main(){ v=uv; gl_Position=vec4(position.xy,0.,1.); }`,
  // One pane of fluted glass can cross the picture. Each flute is a lens that flips what is behind it.
  fragmentShader: /* glsl */`varying vec2 v; uniform sampler2D tScene; uniform float uTime,uPane,uAspect,uFade; uniform vec4 uScrim; ${NOISE}
  void main(){ vec2 q=v; float add=0.;
    if(uPane>0. && uPane<1.){ float n=uAspect*22., half_=.34, x=q.x+(q.y-.5)*.10, mid=mix(1.+half_+.06,-half_-.06,uPane), in_=step(abs(x-mid),half_);
      if(in_>.5){ float s=x*n, k=fract(s)-.5; float bend=.6+.4*cos((x-mid)/half_*1.5708); q.x+=(-k*2.6*bend)/n; q.y+=k*.006; float e=abs(k)*2.; add=pow(e,9.)*.16+(1.-smoothstep(0.,.35,e))*.035; float rim=smoothstep(.006,0.,half_-abs(x-mid)); add+=rim*.5; } }
    vec3 c=texture2D(tScene,clamp(q,.001,.999)).rgb; c+=lin(vec3(.85,.70,1.))*add; 
    // Words need a quiet place to sit: shade grows in from the side they are on. x left, y right, z bottom, w top.
    float sh=min(.97,max(max(uScrim.x*smoothstep(.60,.10,v.x),uScrim.y*smoothstep(.40,.90,v.x)),max(uScrim.z*smoothstep(.50,.16,v.y),uScrim.w*smoothstep(.46,.92,v.y)))); c=mix(c,c*.10+lin(vec3(.055,.008,.095))*.5,sh);
    c*=uFade; gl_FragColor=vec4(c,1.);
    #include <tonemapping_fragment>
    #include <colorspace_fragment>
    gl_FragColor.rgb+=(hash(v*vec2(1920.,1080.)+fract(uTime)*91.)-.5)*.042; }`,
};

/** The trackpad's glass. Frosted and dark at rest; silk light fills it from the key, and a finger clears the frost. */
export const PAD_HEAD = /* glsl */`
varying vec2 vPad; uniform sampler2D uLabels; uniform float uTime,uHold,uLabel,uRound; uniform vec3 uTrail[12]; uniform vec4 uArea; ${NOISE}${SILK}
float rr(vec2 p,vec2 b,float r){ vec2 q=abs(p)-b+r; return length(max(q,0.))+min(max(q.x,q.y),0.)-r; }`;
export const PAD_GLOW = /* glsl */`
  { vec2 u=vec2(vPad.x,1.-vPad.y), size=vec2(13.2,8.1), P=(u-.5)*size; float r=distance(u*vec2(1.63,1.),vec2(1.63*.86,1.12)); float on=smoothstep(r-.45,r+.05,uHold*2.6);
    float light=0.; for(int i=0;i<12;i++){ vec2 d=(u-uTrail[i].xy)*vec2(1.63,1.); light+=uTrail[i].z*exp(-dot(d,d)*34.); } light=min(light,1.6);
    float frost=noise(P*34.)*.5+noise(P*88.)*.5, clear=smoothstep(.05,.7,light);
    vec3 s=silk((u-.5)*vec2(2.5,1.7)+vec2(.2,.1),uTime*1.6); vec3 g=s*mix(.40+.16*frost,1.12,clear)+uCrest*light*.34;
    float edge=rr(P,size*.5-.03,.55), rim=exp(-abs(edge+.05)*9.)*.55; g+=uCrest*rim*.6;
    vec2 a=abs(u-uArea.xy)-uArea.zw; float inArea=smoothstep(.05,-.06,max(a.x,a.y)); g*=mix(1.,mix(.55,1.32,inArea),step(.001,uArea.z));
    totalEmissiveRadiance+=lin(g)*on*1.25+vec3(.02,.012,.03)*frost*(1.-on);
    vec4 L=texture2D(uLabels,vec2(vPad.x,vPad.y)); totalEmissiveRadiance=mix(totalEmissiveRadiance,L.rgb*1.15,L.a*uLabel*on); }`;

/** Two screens and the fold of light that turns one into the other. */
export const SCREEN = {
  vertexShader: `varying vec2 v; void main(){ v=uv; gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.); }`,
  fragmentShader: /* glsl */`varying vec2 v; uniform sampler2D tA,tB; uniform float uMix,uOn; uniform vec3 uCrest,uHot; ${NOISE}
  void main(){ float x=v.x+(v.y-.5)*.22, m=mix(-.35,1.35,uMix), d=x-m; float near=exp(-d*d*42.); vec2 b=vec2(near*.055*sign(d),near*.012); vec3 a=texture2D(tA,v+b).rgb, c=texture2D(tB,v+b).rgb; vec3 o=mix(c,a,smoothstep(-.02,.02,d)); o=mix(o,lin(mix(uHot,uCrest,v.y)),near*.85*step(.001,uMix)*step(uMix,.999)); gl_FragColor=vec4(o*uOn*1.08,1.); }`,
};
