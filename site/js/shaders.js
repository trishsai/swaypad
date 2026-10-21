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
  col=mix(uDeep,body,.20+.34*d); col=mix(col,body,a*a*.92); col=mix(col,mix(body,uCrest,.5),b*b*b*.35);
  float f=fract(y*.86+.22), crest=exp(-pow((f-.80)/.05,2.)); col+=mix(uWarm*.5,uCrest,across)*crest*.38*(.25+.75*across);
  return col; }`;

export const BACKDROP = {
  vertexShader: `varying vec2 v; void main(){ v=uv; gl_Position=vec4(position.xy,1.,1.); }`,
  fragmentShader: /* glsl */`varying vec2 v; uniform float uTime,uAspect,uPower,uDrift,uTiles; uniform vec4 uScrim; uniform vec2 uPointer,uView; uniform vec4 uFrame; ${NOISE}${SILK}
  void main(){ vec2 v_=v*uFrame.xy-uFrame.zw; float vy=(v.y-uView.x)*uView.y; vec2 p=(v_-.5)*vec2(uAspect,1.)*2.; vec2 m=(uPointer-.5)*vec2(uAspect,1.)*2.; float d=length(p-m); p.y+=.10*exp(-d*d*1.4)*(1.-smoothstep(0.,2.4,d)); p.y+=uDrift;
    // The sky of the opening never quite leaves. Where the light folds, the gradient breaks into flat squares of three sizes, each one a single tone.
    float S=.17, pick=0., tone=0., words=min(1.,max(max(uScrim.x*smoothstep(.58,.34,v.x),uScrim.y*smoothstep(.42,.64,v.x)),max(uScrim.z*smoothstep(.46,.20,vy),min(uScrim.w,1.)*smoothstep(.50,.72,vy)))); vec2 q0=(v_-.5)*vec2(uAspect,1.)*2., C=q0, E=vec2(1.); { vec2 a=floor(q0/S); float h0=hash(a+3.7), f=noise(a*S*1.25+vec2(uTime*.05,-uTime*.035)); float z=S; vec2 b=a; if(h0>.38){ z=S*.5; b=floor(q0/z); if(hash(b+1.9)>.42){ z=S*.25; b=floor(q0/z); } }
      float h=hash(b+z*91.), near=exp(-dot(a*S+S*.5-m,a*S+S*.5-m)*7.); f-=words*.26; float field=smoothstep(1.02-uTiles,1.42-uTiles,f+h*.24+near*.22); pick=step(.5,field); tone=(h-.5)*.22+step(.93,hash(b+5.1))*.16; C=(b+.5)*z; E=(q0/z-b)*z; E=min(E,z-E); } p=mix(p,C+vec2(0.,uDrift),pick);
    vec3 c=silk(p*.92,uTime); c=mix(c,mix(uDeep,uMid,.30)*.92,words*.74); c*=1.+tone*pick*(1.-words*.6); c*=mix(1.,.90,pick*step(min(E.x,E.y),.0024)); float vig=smoothstep(2.3,.35,length((v_-.5)*vec2(uAspect,1.)*1.55)); c*=mix(.62,1.,vig)*uPower; c+=uMid*.10*exp(-d*d*3.)*min(uPower,1.); gl_FragColor=vec4(lin(c),0.); }`,
};

/** The night the page opens with, before it is broken into squares: violet overhead, and the warm end of the day along the bottom. x runs from -aspect to aspect, y from 0 to 1. */
export const NIGHT = /* glsl */`
float b2(vec2 a){ a=floor(a); return fract(a.x/2.+a.y*a.y*.75); } float b4(vec2 a){ return b2(.5*a)*.25+b2(a); } float bayer(vec2 a){ return b4(.5*a)*.25+b2(a); }
vec3 night(vec2 p,float t){
  float w=.10*sin(p.x*1.15+t*.30+.6)+.05*sin(p.x*2.7-t*.42)+.10*(noise(p*vec2(1.3,2.2)+vec2(t*.16,-t*.05))-.5), y=p.y+w-p.x*.10, g=1.-smoothstep(-.12,.92,y), far=exp(-pow((y-.98-.22*sin(p.x*.9-1.1))/.17,2.))*smoothstep(1.2,-1.4,p.x);
  vec3 q=mix(vec3(.60,.49,.98),vec3(.82,.70,1.),smoothstep(.05,.45,g)); q=mix(q,vec3(.98,.80,.95),smoothstep(.42,.66,g)); q=mix(q,vec3(1.,.70,.62),smoothstep(.66,.88,g)); q=mix(q,vec3(1.,.90,.82),smoothstep(.88,1.,g)); return q+vec3(.30,.32,.10)*far*.6; }`;

export const FINAL = {
  vertexShader: `varying vec2 v; void main(){ v=uv; gl_Position=vec4(position.xy,0.,1.); }`,
  // One pane of fluted glass can cross the picture. Each flute is a lens that flips what is behind it.
  fragmentShader: /* glsl */`varying vec2 v; uniform sampler2D tScene; uniform sampler2D tGlow; uniform float uTime,uPane,uAspect,uFade,uFlash,uRush,uGlow; uniform vec4 uScrim; uniform vec4 uDots,uBody,uHit,uStar; uniform vec2 uWake,uView; ${NOISE}${NIGHT}
  #ifndef SIZE
  #define SIZE vec2(textureSize(tScene,0))
  #endif
  void main(){ vec2 q=v; float add=0.;
    if(uPane>0. && uPane<1.){ float n=uAspect*22., half_=.34, x=q.x+(q.y-.5)*.10, mid=mix(1.+half_+.06,-half_-.06,uPane), in_=step(abs(x-mid),half_);
      if(in_>.5){ float s=x*n, k=fract(s)-.5; float bend=.6+.4*cos((x-mid)/half_*1.5708); q.x+=(-k*2.6*bend)/n; q.y+=k*.006; float e=abs(k)*2.; add=pow(e,9.)*.16+(1.-smoothstep(0.,.35,e))*.035; float rim=smoothstep(.006,0.,half_-abs(x-mid)); add+=rim*.5; } }
    vec3 c=texture2D(tScene,clamp(q,.001,.999)).rgb;
    // Going fast pulls the picture toward the middle, and its colours part a little.
    if(uRush>.002){ vec2 d=(q-.5)*uRush; float j=hash(v*917.+uTime); c=vec3(0.); for(int i=0;i<9;i++){ float k=(float(i)+j)/9.; c.r+=texture2D(tScene,q-d*k*1.12).r; c.g+=texture2D(tScene,q-d*k).g; c.b+=texture2D(tScene,q-d*k*.88).b; } c/=9.; }
    c+=texture2D(tGlow,q).rgb*uGlow; c+=lin(vec3(.85,.70,1.))*add;
    // The opening: the picture as a grid of squares, each one a flat colour. uDots: size, how much of the sky, how much of the laptop, how much has lit up.
    // The logo marks itself with an alpha of 2, so its two colours are never taken for metal.
    if(uDots.y+uDots.z>.001){ vec2 res=SIZE, cell=floor(gl_FragCoord.xy/uDots.x), m=(cell+.5)*uDots.x/res, wide=vec2(uAspect,1.); float th=bayer(cell), h=hash(cell+7.), D=length((m-uHit.xy)*wide), a=min(texture2D(tScene,v).a,1.);
      vec2 lump=floor(cell/uBody.x), s=(lump+.5)*uBody.x*uDots.x/res+(vec2(hash(lump+3.1),hash(lump+9.7))-.5)*uBody.y/wide; vec4 B=texture2D(tScene,s); float logo=step(1.3,B.a), own=step(1.-mix(uDots.z,uBody.z,logo),th*.98+.001), body=step(.5,B.a)*own;
      float ring=exp(-pow((D-uHit.z)/.045,2.))*uHit.w; vec2 P=(m-uHit.xy)*wide; P=(m+normalize(P+1e-4)/wide*ring*.05-vec2(.5,0.))*wide*vec2(2.,1.);
      vec2 lot=floor(cell/4.); float slab=step(.90,noise(lot*.11+vec2(uTime*.12,-uTime*.05))+hash(lot+2.)*.34)*step(uHit.w*exp(-D*2.6),.22); vec2 half2=floor(cell/2.); float four=step(.5,hash(lot+8.)); if(slab>.5){ vec2 mid=mix((half2+.5)*2.,(lot+.5)*4.,four)*uDots.x/res; P+=(mid-m)*wide*vec2(2.,1.); th=mix(th,.5,.75); }
      vec3 n=night(P,uTime); n*=1.+slab*(hash(mix(half2,lot,four)+4.)-.5)*.075;
      // Evening, until the star bursts. Then day runs outward from it.
      float dusk=uBody.w*smoothstep(-.10,.16,D-uWake.y+(h-.5)*.10); n=mix(n,n*mix(vec3(.50,.40,.74),vec3(.90,.62,.80),smoothstep(-.22,.24,n.r-n.b)),dusk);
      vec2 off=(m-uHit.xy)*wide; if(dot(off,off)<.62&&(a<.5||own>.5)){ float sh=0.; for(int i=0;i<6;i++){ float f=(float(i)+h)/6., A=f*25.1+h*6.28; sh+=min(texture2D(tScene,m+(vec2(cos(A),sin(A))*.085*sqrt(f)+vec2(-.012,.062))/wide).a,1.); } n=mix(n,n*vec3(.50,.36,.74),smoothstep(.05,1.,sh/6.)*.62); }
      vec2 st=floor(cell/2.); float k=hash(st+.5), one=step(.55,hash(cell+1.3)); n+=vec3(.80,.72,1.)*step(.9962-.003*dusk,k)*max(one,step(.9988,k))*(.35+.65*sin(uTime*(1.+k*2.)+hash(st)*60.)*.5+.3)*smoothstep(.28,.6,m.y);
      n+=mix(vec3(.75,.38,.86),vec3(1.,.72,.72),ring)*ring*.95+vec3(.45,.18,.55)*uHit.w*exp(-D*3.2)*.5;
      // The star: a hot head, a tail that cools from white through peach and pink to violet, and crumbs that drop out of it and go dark.
      if(uWake.x<.9&&uStar.z>0.){ vec2 to=uHit.xy*wide-uStar.xy, dir=normalize(to), r=m*wide-uStar.xy; float len=length(to), u=dot(r,dir)/len, x=dot(r,vec2(-dir.y,dir.x)), q=clamp((u-uStar.w)/max(uStar.z-uStar.w,.001),0.,1.), in_=step(uStar.w,u)*step(u,uStar.z+.004), H=length(r-dir*len*uStar.z), live=1.-smoothstep(.0,.34,uWake.x);
        float w=.0025+.013*pow(q,1.6), core=in_*smoothstep(w*1.25,w*.45,abs(x))*smoothstep(0.,.25,q), halo=in_*exp(-abs(x)/(.008+.040*q))*q*q; vec3 heat=mix(vec3(.62,.34,1.),vec3(1.,.52,.80),smoothstep(.15,.5,q)); heat=mix(heat,vec3(1.,.74,.62),smoothstep(.45,.75,q)); heat=mix(heat,vec3(1.,.98,.95),smoothstep(.72,.95,q));
        n=mix(n,heat,core*live)+heat*halo*.55*live+vec3(1.,.90,.96)*(exp(-H*46.)*1.5+exp(-H*9.)*.42)*live;
        float age=(uStar.z-u)*1.25+max(uWake.x,0.)*1.6, fall_=x+age*age*.05, c2=hash(half2+21.), crumb=step(0.,u)*step(u,uStar.z)*step(abs(fall_+(hash(half2+5.)-.5)*.03),.006+.045*age)*step(.80+age*.17,c2)*smoothstep(1.05,.2,age); n+=mix(vec3(1.,.80,.72),vec3(.80,.50,1.),clamp(age,0.,1.))*crumb*.75; }
      // The burst.
      if(uWake.x>0.&&uWake.x<.8){ float b=exp(-uWake.x*7.), A=atan(off.y,off.x); n+=vec3(1.,.93,.98)*(b*1.35*exp(-D*(5.+uWake.x*10.))+exp(-uWake.x*5.)*.6*pow(max(0.,cos(A*4.)),40.)*exp(-D*4.5)); }
      vec3 bq=pow(max(B.rgb,0.),vec3(.4545))*1.05; float metal=body*step(bq.r-bq.b,.12)*step(dot(bq,vec3(.3,.5,.2)),.68)*(1.-logo); vec3 d=mix(n,bq,body); if(slab<.5||body>.5) d=floor(clamp(d,0.,1.)*7.+mix(.06,.94,th))/7.;
      vec3 mir=night(vec2(P.x*.8,1.08-P.y),uTime); float ll=floor(clamp(dot(bq,vec3(.3,.5,.2))*1.5+.30*smoothstep(.1,.9,m.y),0.,1.)*6.+mix(.06,.94,th))/6.; d=mix(d,mix(vec3(.17,.075,.33),mir,ll*.85),metal);
      vec2 e=fract(gl_FragCoord.xy/uDots.x)*uDots.x; d*=mix(.955,1.,step(1.,min(e.x,e.y))); d=mix(vec3(.42,.30,.74),d,step(th*.92+.04,uDots.w));
      if(a>.01&&uDots.y>.56){ vec2 R=vec2((v.x-.5)*wide.x*1.6,.30+(v.x-.5)*wide.x*.55+.35*(v.y-.5)); vec3 mir2=night(R,uTime); float across=(v.x-.5)*wide.x*.72+v.y-1.05+.52*smoothstep(.0,1.5,uHit.z), sheen=smoothstep(.30,.0,abs(across)); sheen*=sheen; float lum=dot(c,vec3(.3,.5,.2)); float dimmer=(1.-smoothstep(.10,.55,lum))*a*smoothstep(.56,.95,uDots.y); mir2=mix(vec3(dot(mir2,vec3(.3,.5,.2))),mir2,1.7); c+=lin(max(mir2,0.))*dimmer*(.026+.27*sheen);
        float lip=a*(1.-min(texture2D(tScene,v+vec2(-.0012,.0042)).a,1.)), low=a*(1.-min(texture2D(tScene,v-vec2(0.,.0036)).a,1.)); c+=(lin(vec3(.93,.86,1.))*lip*.95+lin(vec3(1.,.66,.56))*low*.55)*smoothstep(.56,.9,uDots.y); }
      // Squares give way to the real picture from the laptop outward.
      float sky=step((1.-uDots.y)*2.1-D*.85,th*.55+.001); vec3 L=lin(d); c=mix(c,L,sky*(1.-smoothstep(.0,1.,a))); c=mix(c,L,max(own*max(step(.5,a),body),0.)); }

    // Words need a quiet place to sit: shade grows in from the side they are on. x left, y right, z bottom, w top.
    float vy=(v.y-uView.x)*uView.y, sh=min(.97,max(max(uScrim.x*smoothstep(.58,.26,v.x),uScrim.y*smoothstep(.43,.68,v.x)),max(uScrim.z*smoothstep(.50,.16,vy),min(uScrim.w,1.)*smoothstep(.46-max(uScrim.w-1.,0.),.92-max(uScrim.w-1.,0.)*1.4,vy)))); c=mix(c,lin(vec3(.30,.18,.56)),sh*mix(.80,.92,min(uScrim.w,1.)));
    { vec2 f=(v-.5)*vec2(uAspect,1.); float r=length(f); c=mix(c,lin(mix(vec3(1.,.97,1.),vec3(.84,.74,.98),smoothstep(.0,.8,r))),uFlash*uFlash*smoothstep(1.3,.0,r-uFlash*.9)); }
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

/** A gate: any flat face in the world that shows another place. It opens as an iris with a lit rim. Up close it lines up with the screen, so walking through it has no seam. */
export const GATE = {
  vertexShader: `varying vec2 v; void main(){ v=uv; gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.); }`,
  fragmentShader: /* glsl */`varying vec2 v; uniform sampler2D tPic; uniform vec2 uRes,uSize; uniform vec4 uFrame; uniform float uOpen,uK,uRound,uTime; uniform vec3 uCrest,uHot; ${NOISE}
  float rr(vec2 p,vec2 b,float r){ vec2 q=abs(p)-b+r; return length(max(q,0.))+min(max(q.x,q.y),0.)-r; }
  void main(){ vec2 P=(v-.5)*uSize; float H=length(uSize)*.5, d=rr(P,uSize*.5,uRound), aa=fwidth(d)+1e-5; if(d>aa) discard;
    vec2 n=normalize(P+1e-5); float q=length(P)/H+.05*(noise(n*2.3+uTime*.4)-.5)*(1.-uOpen), m=uOpen*1.14-.06-q, near=exp(-m*m*160.)*(1.-smoothstep(.9,1.,uOpen));
    vec2 s=(gl_FragCoord.xy/uRes+uFrame.zw)/uFrame.xy, u=mix(v,s,uK)-n*near*.05; vec3 c=texture2D(tPic,clamp(u,.002,.998)).rgb; float rim=exp(-m*m*2600.)*(1.-smoothstep(.92,1.,uOpen))*step(.002,uOpen);
    c+=lin(mix(uHot,uCrest,.7))*(rim*3.2+near*.35); float a=max(smoothstep(-.004,.006,m),rim)*(1.-smoothstep(-aa,aa,d)); gl_FragColor=vec4(c,a); }`,
};

/** Light running along the circuit board. The picture holds, for every trace: how strong, how far along, and when its pulse starts. */
export const TRACES_HEAD = /* glsl */`varying vec3 vW; uniform sampler2D uTraces; uniform float uTime,uLive; uniform vec3 uCrest,uHot,uWarm; vec3 lin(vec3 c){ return pow(c,vec3(2.2)); }`;
export const TRACES = /* glsl */`
  { vec2 u=vec2((vW.x+9.)/18.,(-vW.z-1.)/9.2); vec4 t=texture2D(uTraces,u); float on=t.r*step(0.,u.x)*step(u.x,1.)*step(0.,u.y)*step(u.y,1.)*smoothstep(.40,.43,vW.y), far=t.g/max(t.r,.02), ph=t.b/max(t.r,.02), w=fract(far*.9-uTime*.24+ph*3.);
    float pulse=smoothstep(.80,.985,w)*(1.-smoothstep(.985,1.,w)); vec3 c=lin(mix(uHot,mix(uWarm,uCrest,step(.35,ph)),.8)); totalEmissiveRadiance+=c*on*(.13+pulse*3.4*uLive); }`;

/** A cable that carries a pulse of light toward the plug. */
export const CABLE = /* glsl */`{ float k=vUv.x, w=fract(k*1.6+uTime*.55+uSeed); totalEmissiveRadiance+=pow(uTint,vec3(2.2))*(exp(-(w-.5)*(w-.5)*400.)*2.6+.05)*uLit*smoothstep(1.,.75,k); }`;

/** Clear glass you mostly see at its edges. */
export const CLEAR = {
  vertexShader: 'varying vec3 n,e; varying float y; void main(){ vec4 p=modelViewMatrix*vec4(position,1.); n=normalMatrix*normal; e=-p.xyz; y=position.y; gl_Position=projectionMatrix*p; }',
  fragmentShader: `varying vec3 n,e; varying float y; uniform vec3 uCrest,uWarm; uniform float uA,uBase; void main(){ vec3 N=normalize(n), E=normalize(e); float f=pow(1.-abs(dot(N,E)),2.2), s=pow(max(dot(reflect(-E,N),normalize(vec3(-.55,.8,.12))),0.),160.); gl_FragColor=vec4(pow(mix(uCrest,uWarm,smoothstep(.2,-.7,N.x)*.5),vec3(2.2))*1.3+s*1.1,(uBase+f*.62+s*.35)*uA); }`,
};
