(()=>{var S=`(()=>{var u=\`
float hash(vec2 p){ vec3 q=fract(vec3(p.xyx)*.1031); q+=dot(q,q.yzx+33.33); return fract((q.x+q.y)*q.z); }
float noise(vec2 p){ vec2 i=floor(p),f=fract(p); f=f*f*(3.-2.*f); return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y); }
vec3 lin(vec3 c){ return pow(c,vec3(2.2)); }\`,d=\`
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
  return col; }\`,z={vertexShader:"varying vec2 v; void main(){ v=uv; gl_Position=vec4(position.xy,1.,1.); }",fragmentShader:\`varying vec2 v; uniform float uTime,uAspect,uPower,uDrift,uTiles; uniform vec4 uScrim; uniform vec2 uPointer,uView; uniform vec4 uFrame; \${u}\${d}
  void main(){ vec2 v_=v*uFrame.xy-uFrame.zw; float vy=(v.y-uView.x)*uView.y; vec2 p=(v_-.5)*vec2(uAspect,1.)*2.; vec2 m=(uPointer-.5)*vec2(uAspect,1.)*2.; float d=length(p-m); p.y+=.10*exp(-d*d*1.4)*(1.-smoothstep(0.,2.4,d)); p.y+=uDrift;
    // The sky of the opening never quite leaves. Where the light folds, the gradient breaks into flat squares of three sizes, each one a single tone.
    float S=.17, pick=0., tone=0., words=min(1.,max(max(uScrim.x*smoothstep(.58,.34,v.x),uScrim.y*smoothstep(.42,.64,v.x)),max(uScrim.z*smoothstep(.46,.20,vy),min(uScrim.w,1.)*smoothstep(.50,.72,vy)))); vec2 q0=(v_-.5)*vec2(uAspect,1.)*2., C=q0, E=vec2(1.); { vec2 a=floor(q0/S); float h0=hash(a+3.7), f=noise(a*S*1.25+vec2(uTime*.05,-uTime*.035)); float z=S; vec2 b=a; if(h0>.38){ z=S*.5; b=floor(q0/z); if(hash(b+1.9)>.42){ z=S*.25; b=floor(q0/z); } }
      float h=hash(b+z*91.), near=exp(-dot(a*S+S*.5-m,a*S+S*.5-m)*7.); f-=words*.26; float field=smoothstep(1.02-uTiles,1.42-uTiles,f+h*.24+near*.22); pick=step(.5,field); tone=(h-.5)*.22+step(.93,hash(b+5.1))*.16; C=(b+.5)*z; E=(q0/z-b)*z; E=min(E,z-E); } p=mix(p,C+vec2(0.,uDrift),pick);
    vec3 c=silk(p*.92,uTime); c=mix(c,mix(uDeep,uMid,.30)*.92,words*.74); c*=1.+tone*pick*(1.-words*.6); c*=mix(1.,.90,pick*step(min(E.x,E.y),.0024)); float vig=smoothstep(2.3,.35,length((v_-.5)*vec2(uAspect,1.)*1.55)); c*=mix(.62,1.,vig)*uPower; c+=uMid*.10*exp(-d*d*3.)*min(uPower,1.); gl_FragColor=vec4(lin(c),0.); }\`},_=\`
float b2(vec2 a){ a=floor(a); return fract(a.x/2.+a.y*a.y*.75); } float b4(vec2 a){ return b2(.5*a)*.25+b2(a); } float bayer(vec2 a){ return b4(.5*a)*.25+b2(a); }
vec3 night(vec2 p,float t){
  float w=.10*sin(p.x*1.15+t*.30+.6)+.05*sin(p.x*2.7-t*.42)+.10*(noise(p*vec2(1.3,2.2)+vec2(t*.16,-t*.05))-.5), y=p.y+w-p.x*.10, g=1.-smoothstep(-.12,.92,y), far=exp(-pow((y-.98-.22*sin(p.x*.9-1.1))/.17,2.))*smoothstep(1.2,-1.4,p.x);
  vec3 q=mix(vec3(.60,.49,.98),vec3(.82,.70,1.),smoothstep(.05,.45,g)); q=mix(q,vec3(.98,.80,.95),smoothstep(.42,.66,g)); q=mix(q,vec3(1.,.70,.62),smoothstep(.66,.88,g)); q=mix(q,vec3(1.,.90,.82),smoothstep(.88,1.,g)); return q+vec3(.30,.32,.10)*far*.6; }\`,g={vertexShader:"varying vec2 v; void main(){ v=uv; gl_Position=vec4(position.xy,0.,1.); }",fragmentShader:\`varying vec2 v; uniform sampler2D tScene; uniform sampler2D tGlow; uniform float uTime,uPane,uAspect,uFade,uFlash,uRush,uGlow; uniform vec4 uScrim; uniform vec4 uDots,uBody,uHit,uStar; uniform vec2 uWake,uView; \${u}\${_}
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
    gl_FragColor.rgb+=(hash(v*vec2(1920.,1080.)+fract(uTime)*91.)-.5)*.042; }\`},P=\`
varying vec2 vPad; uniform sampler2D uLabels; uniform float uTime,uHold,uLabel,uRound; uniform vec3 uTrail[12]; uniform vec4 uArea; \${u}\${d}
float rr(vec2 p,vec2 b,float r){ vec2 q=abs(p)-b+r; return length(max(q,0.))+min(max(q.x,q.y),0.)-r; }\`;var C={vertexShader:"varying vec2 v; void main(){ v=uv; gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.); }",fragmentShader:\`varying vec2 v; uniform sampler2D tA,tB; uniform float uMix,uOn; uniform vec3 uCrest,uHot; \${u}
  void main(){ float x=v.x+(v.y-.5)*.22, m=mix(-.35,1.35,uMix), d=x-m; float near=exp(-d*d*42.); vec2 b=vec2(near*.055*sign(d),near*.012); vec3 a=texture2D(tA,v+b).rgb, c=texture2D(tB,v+b).rgb; vec3 o=mix(c,a,smoothstep(-.02,.02,d)); o=mix(o,lin(mix(uHot,uCrest,v.y)),near*.85*step(.001,uMix)*step(uMix,.999)); gl_FragColor=vec4(o*uOn*1.08,1.); }\`},R={vertexShader:"varying vec2 v; void main(){ v=uv; gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.); }",fragmentShader:\`varying vec2 v; uniform sampler2D tPic; uniform vec2 uRes,uSize; uniform vec4 uFrame; uniform float uOpen,uK,uRound,uTime; uniform vec3 uCrest,uHot; \${u}
  float rr(vec2 p,vec2 b,float r){ vec2 q=abs(p)-b+r; return length(max(q,0.))+min(max(q.x,q.y),0.)-r; }
  void main(){ vec2 P=(v-.5)*uSize; float H=length(uSize)*.5, d=rr(P,uSize*.5,uRound), aa=fwidth(d)+1e-5; if(d>aa) discard;
    vec2 n=normalize(P+1e-5); float q=length(P)/H+.05*(noise(n*2.3+uTime*.4)-.5)*(1.-uOpen), m=uOpen*1.14-.06-q, near=exp(-m*m*160.)*(1.-smoothstep(.9,1.,uOpen));
    vec2 s=(gl_FragCoord.xy/uRes+uFrame.zw)/uFrame.xy, u=mix(v,s,uK)-n*near*.05; vec3 c=texture2D(tPic,clamp(u,.002,.998)).rgb; float rim=exp(-m*m*2600.)*(1.-smoothstep(.92,1.,uOpen))*step(.002,uOpen);
    c+=lin(mix(uHot,uCrest,.7))*(rim*3.2+near*.35); float a=max(smoothstep(-.004,.006,m),rim)*(1.-smoothstep(-aa,aa,d)); gl_FragColor=vec4(c,a); }\`};var c=[.28,.98],y=t=>Math.min(1,Math.max(0,(t-c[0])/(c[1]-c[0])))**1.12,w=(t,e)=>({from:e?[.52,.92]:[1.12,.62],at:y(t),tail:y(t-.3),since:t-c[1]}),b=t=>t?.03:.075,S=(t,e)=>Math.max(2,Math.round((t?4:5.5)*e));var E=\`#version 300 es
precision highp float; precision highp sampler2D;
#define varying in
#define texture2D texture
#define SIZE uSize
uniform vec2 uSize; out highp vec4 ink;
#define gl_FragColor ink
vec3 curve(vec3 c){ c*=1.05; float x=min(c.r,min(c.g,c.b)), o=x<.08?x-6.25*x*x:.04; c-=o; float p=max(c.r,max(c.g,c.b)); if(p<.76) return c; float d=.24, n=1.-d*d/(p+d-.76); c*=n/p; return mix(c,vec3(n),1.-1./(.15*(p-n)+1.)); }
vec3 screen(vec3 c){ return mix(pow(c,vec3(.41666))*1.055-.055,c*12.92,vec3(lessThanEqual(c,vec3(.0031308)))); }
\`;function D(t){let e=t.getContext("webgl2",{alpha:!1,antialias:!1,depth:!1,stencil:!1,powerPreference:"high-performance"});if(!e)return null;let s=(o,i)=>{let n=e.createShader(o);return e.shaderSource(n,i),e.compileShader(n),n},r=e.createProgram();if(e.attachShader(r,s(e.VERTEX_SHADER,\`#version 300 es
out vec2 v; void main(){ v=vec2(gl_VertexID==1?2.:0.,gl_VertexID==2?2.:0.); gl_Position=vec4(v*2.-1.,0.,1.); }\`)),e.attachShader(r,s(e.FRAGMENT_SHADER,E+g.fragmentShader.replace("#include <tonemapping_fragment>","gl_FragColor.rgb=curve(gl_FragColor.rgb);").replace("#include <colorspace_fragment>","gl_FragColor.rgb=screen(gl_FragColor.rgb);"))),e.linkProgram(r),!e.getProgramParameter(r,e.LINK_STATUS))return console.warn("The sky did not compile",e.getProgramInfoLog(r)),null;e.useProgram(r),e.bindTexture(e.TEXTURE_2D,e.createTexture()),e.texImage2D(e.TEXTURE_2D,0,e.RGBA,1,1,0,e.RGBA,e.UNSIGNED_BYTE,new Uint8Array(4));for(let o of[e.TEXTURE_MIN_FILTER,e.TEXTURE_MAG_FILTER])e.texParameteri(e.TEXTURE_2D,o,e.NEAREST);let l={},a=(o,...i)=>e[\`uniform\${i.length}f\`](l[o]??=e.getUniformLocation(r,o),...i);return(o,i,n,T)=>{let v=Math.round(o.w*o.dpr),p=Math.round(o.h*o.dpr);(t.width!==v||t.height!==p)&&(t.width=v,t.height=p),e.viewport(0,0,v,p);let x=o.w/o.h,h=1-(o.top+o.view*(.5+b(o.tall)))/o.h,m=w(n,o.tall);a("uSize",v,p),a("uTime",i),a("uAspect",x),a("uFade",1),a("uDots",S(o.small,o.dpr),1,1,T),a("uBody",1,.05,1,1),a("uHit",.5,h,0,0),a("uStar",.5*x+m.from[0],h+m.from[1],m.at,m.tail),a("uWake",m.since,-1),e.drawArrays(e.TRIANGLES,0,3)}}var k=()=>performance.timeOrigin+performance.now(),A=(t,e,s=k())=>({time:(s-t)/1e3,t:e?c[0]+Math.max(0,s-e)/1e3:.2});function q(t,{size:e,t0:s,still:r}){let l=0,a=!0,o=()=>{if(!a)return;let i=A(s,l);t(e,r?0:i.time,Math.min(i.t,c[1]-.015),r?1:Math.min(1,i.time/.7)),r||requestAnimationFrame(o)};return o(),{go:i=>{l=i},stop:()=>{a=!1}}}var f;onmessage=({data:t})=>{if(t.canvas){let e=D(t.canvas);if(!e)return postMessage("none");f=q(e,t)}t.go&&f?.go(t.go),t.stop&&(f?.stop(),close())};})();
`;var d=`
float hash(vec2 p){ vec3 q=fract(vec3(p.xyx)*.1031); q+=dot(q,q.yzx+33.33); return fract((q.x+q.y)*q.z); }
float noise(vec2 p){ vec2 i=floor(p),f=fract(p); f=f*f*(3.-2.*f); return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y); }
vec3 lin(vec3 c){ return pow(c,vec3(2.2)); }`,q=`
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
  return col; }`,W={vertexShader:"varying vec2 v; void main(){ v=uv; gl_Position=vec4(position.xy,1.,1.); }",fragmentShader:`varying vec2 v; uniform float uTime,uAspect,uPower,uDrift,uTiles; uniform vec4 uScrim; uniform vec2 uPointer,uView; uniform vec4 uFrame; ${d}${q}
  void main(){ vec2 v_=v*uFrame.xy-uFrame.zw; float vy=(v.y-uView.x)*uView.y; vec2 p=(v_-.5)*vec2(uAspect,1.)*2.; vec2 m=(uPointer-.5)*vec2(uAspect,1.)*2.; float d=length(p-m); p.y+=.10*exp(-d*d*1.4)*(1.-smoothstep(0.,2.4,d)); p.y+=uDrift;
    // The sky of the opening never quite leaves. Where the light folds, the gradient breaks into flat squares of three sizes, each one a single tone.
    float S=.17, pick=0., tone=0., words=min(1.,max(max(uScrim.x*smoothstep(.58,.34,v.x),uScrim.y*smoothstep(.42,.64,v.x)),max(uScrim.z*smoothstep(.46,.20,vy),min(uScrim.w,1.)*smoothstep(.50,.72,vy)))); vec2 q0=(v_-.5)*vec2(uAspect,1.)*2., C=q0, E=vec2(1.); { vec2 a=floor(q0/S); float h0=hash(a+3.7), f=noise(a*S*1.25+vec2(uTime*.05,-uTime*.035)); float z=S; vec2 b=a; if(h0>.38){ z=S*.5; b=floor(q0/z); if(hash(b+1.9)>.42){ z=S*.25; b=floor(q0/z); } }
      float h=hash(b+z*91.), near=exp(-dot(a*S+S*.5-m,a*S+S*.5-m)*7.); f-=words*.26; float field=smoothstep(1.02-uTiles,1.42-uTiles,f+h*.24+near*.22); pick=step(.5,field); tone=(h-.5)*.22+step(.93,hash(b+5.1))*.16; C=(b+.5)*z; E=(q0/z-b)*z; E=min(E,z-E); } p=mix(p,C+vec2(0.,uDrift),pick);
    vec3 c=silk(p*.92,uTime); c=mix(c,mix(uDeep,uMid,.30)*.92,words*.74); c*=1.+tone*pick*(1.-words*.6); c*=mix(1.,.90,pick*step(min(E.x,E.y),.0024)); float vig=smoothstep(2.3,.35,length((v_-.5)*vec2(uAspect,1.)*1.55)); c*=mix(.62,1.,vig)*uPower; c+=uMid*.10*exp(-d*d*3.)*min(uPower,1.); gl_FragColor=vec4(lin(c),0.); }`},C=`
float b2(vec2 a){ a=floor(a); return fract(a.x/2.+a.y*a.y*.75); } float b4(vec2 a){ return b2(.5*a)*.25+b2(a); } float bayer(vec2 a){ return b4(.5*a)*.25+b2(a); }
vec3 night(vec2 p,float t){
  float w=.10*sin(p.x*1.15+t*.30+.6)+.05*sin(p.x*2.7-t*.42)+.10*(noise(p*vec2(1.3,2.2)+vec2(t*.16,-t*.05))-.5), y=p.y+w-p.x*.10, g=1.-smoothstep(-.12,.92,y), far=exp(-pow((y-.98-.22*sin(p.x*.9-1.1))/.17,2.))*smoothstep(1.2,-1.4,p.x);
  vec3 q=mix(vec3(.60,.49,.98),vec3(.82,.70,1.),smoothstep(.05,.45,g)); q=mix(q,vec3(.98,.80,.95),smoothstep(.42,.66,g)); q=mix(q,vec3(1.,.70,.62),smoothstep(.66,.88,g)); q=mix(q,vec3(1.,.90,.82),smoothstep(.88,1.,g)); return q+vec3(.30,.32,.10)*far*.6; }`,D={vertexShader:"varying vec2 v; void main(){ v=uv; gl_Position=vec4(position.xy,0.,1.); }",fragmentShader:`varying vec2 v; uniform sampler2D tScene; uniform sampler2D tGlow; uniform float uTime,uPane,uAspect,uFade,uFlash,uRush,uGlow; uniform vec4 uScrim; uniform vec4 uDots,uBody,uHit,uStar; uniform vec2 uWake,uView; ${d}${C}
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
    gl_FragColor.rgb+=(hash(v*vec2(1920.,1080.)+fract(uTime)*91.)-.5)*.042; }`},L=`
varying vec2 vPad; uniform sampler2D uLabels; uniform float uTime,uHold,uLabel,uRound; uniform vec3 uTrail[12]; uniform vec4 uArea; ${d}${q}
float rr(vec2 p,vec2 b,float r){ vec2 q=abs(p)-b+r; return length(max(q,0.))+min(max(q.x,q.y),0.)-r; }`;var B={vertexShader:"varying vec2 v; void main(){ v=uv; gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.); }",fragmentShader:`varying vec2 v; uniform sampler2D tA,tB; uniform float uMix,uOn; uniform vec3 uCrest,uHot; ${d}
  void main(){ float x=v.x+(v.y-.5)*.22, m=mix(-.35,1.35,uMix), d=x-m; float near=exp(-d*d*42.); vec2 b=vec2(near*.055*sign(d),near*.012); vec3 a=texture2D(tA,v+b).rgb, c=texture2D(tB,v+b).rgb; vec3 o=mix(c,a,smoothstep(-.02,.02,d)); o=mix(o,lin(mix(uHot,uCrest,v.y)),near*.85*step(.001,uMix)*step(uMix,.999)); gl_FragColor=vec4(o*uOn*1.08,1.); }`},I={vertexShader:"varying vec2 v; void main(){ v=uv; gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.); }",fragmentShader:`varying vec2 v; uniform sampler2D tPic; uniform vec2 uRes,uSize; uniform vec4 uFrame; uniform float uOpen,uK,uRound,uTime; uniform vec3 uCrest,uHot; ${d}
  float rr(vec2 p,vec2 b,float r){ vec2 q=abs(p)-b+r; return length(max(q,0.))+min(max(q.x,q.y),0.)-r; }
  void main(){ vec2 P=(v-.5)*uSize; float H=length(uSize)*.5, d=rr(P,uSize*.5,uRound), aa=fwidth(d)+1e-5; if(d>aa) discard;
    vec2 n=normalize(P+1e-5); float q=length(P)/H+.05*(noise(n*2.3+uTime*.4)-.5)*(1.-uOpen), m=uOpen*1.14-.06-q, near=exp(-m*m*160.)*(1.-smoothstep(.9,1.,uOpen));
    vec2 s=(gl_FragCoord.xy/uRes+uFrame.zw)/uFrame.xy, u=mix(v,s,uK)-n*near*.05; vec3 c=texture2D(tPic,clamp(u,.002,.998)).rgb; float rim=exp(-m*m*2600.)*(1.-smoothstep(.92,1.,uOpen))*step(.002,uOpen);
    c+=lin(mix(uHot,uCrest,.7))*(rim*3.2+near*.35); float a=max(smoothstep(-.004,.006,m),rim)*(1.-smoothstep(-aa,aa,d)); gl_FragColor=vec4(c,a); }`};var f=[.28,.98],T=o=>Math.min(1,Math.max(0,(o-f[0])/(f[1]-f[0])))**1.12,k=(o,e)=>({from:e?[.52,.92]:[1.12,.62],at:T(o),tail:T(o-.3),since:o-f[1]}),_=o=>o?.03:.075,z=(o,e)=>Math.max(2,Math.round((o?4:5.5)*e));var F=`#version 300 es
precision highp float; precision highp sampler2D;
#define varying in
#define texture2D texture
#define SIZE uSize
uniform vec2 uSize; out highp vec4 ink;
#define gl_FragColor ink
vec3 curve(vec3 c){ c*=1.05; float x=min(c.r,min(c.g,c.b)), o=x<.08?x-6.25*x*x:.04; c-=o; float p=max(c.r,max(c.g,c.b)); if(p<.76) return c; float d=.24, n=1.-d*d/(p+d-.76); c*=n/p; return mix(c,vec3(n),1.-1./(.15*(p-n)+1.)); }
vec3 screen(vec3 c){ return mix(pow(c,vec3(.41666))*1.055-.055,c*12.92,vec3(lessThanEqual(c,vec3(.0031308)))); }
`;function E(o){let e=o.getContext("webgl2",{alpha:!1,antialias:!1,depth:!1,stencil:!1,powerPreference:"high-performance"});if(!e)return null;let n=(t,a)=>{let v=e.createShader(t);return e.shaderSource(v,a),e.compileShader(v),v},r=e.createProgram();if(e.attachShader(r,n(e.VERTEX_SHADER,`#version 300 es
out vec2 v; void main(){ v=vec2(gl_VertexID==1?2.:0.,gl_VertexID==2?2.:0.); gl_Position=vec4(v*2.-1.,0.,1.); }`)),e.attachShader(r,n(e.FRAGMENT_SHADER,F+D.fragmentShader.replace("#include <tonemapping_fragment>","gl_FragColor.rgb=curve(gl_FragColor.rgb);").replace("#include <colorspace_fragment>","gl_FragColor.rgb=screen(gl_FragColor.rgb);"))),e.linkProgram(r),!e.getProgramParameter(r,e.LINK_STATUS))return console.warn("The sky did not compile",e.getProgramInfoLog(r)),null;e.useProgram(r),e.bindTexture(e.TEXTURE_2D,e.createTexture()),e.texImage2D(e.TEXTURE_2D,0,e.RGBA,1,1,0,e.RGBA,e.UNSIGNED_BYTE,new Uint8Array(4));for(let t of[e.TEXTURE_MIN_FILTER,e.TEXTURE_MAG_FILTER])e.texParameteri(e.TEXTURE_2D,t,e.NEAREST);let m={},i=(t,...a)=>e[`uniform${a.length}f`](m[t]??=e.getUniformLocation(r,t),...a);return(t,a,v,x)=>{let p=Math.round(t.w*t.dpr),u=Math.round(t.h*t.dpr);(o.width!==p||o.height!==u)&&(o.width=p,o.height=u),e.viewport(0,0,p,u);let s=t.w/t.h,l=1-(t.top+t.view*(.5+_(t.tall)))/t.h,c=k(v,t.tall);i("uSize",p,u),i("uTime",a),i("uAspect",s),i("uFade",1),i("uDots",z(t.small,t.dpr),1,1,x),i("uBody",1,.05,1,1),i("uHit",.5,l,0,0),i("uStar",.5*s+c.from[0],l+c.from[1],c.at,c.tail),i("uWake",c.since,-1),e.drawArrays(e.TRIANGLES,0,3)}}var g=()=>performance.timeOrigin+performance.now(),w=(o,e,n=g())=>({time:(n-o)/1e3,t:e?f[0]+Math.max(0,n-e)/1e3:.2});function P(o,{size:e,t0:n,still:r}){let m=0,i=!0,t=()=>{if(!i)return;let a=w(n,m);o(e,r?0:a.time,Math.min(a.t,f[1]-.015),r?1:Math.min(1,a.time/.7)),r||requestAnimationFrame(t)};return t(),{go:a=>{m=a},stop:()=>{i=!1}}}var y=document.documentElement,h=document.querySelector("#sky"),M=h.parentElement,A=matchMedia("(prefers-reduced-motion: reduce)").matches,b=o=>{y.classList.remove("live"),y.classList.add("flat"),h.remove(),console.info("Showing the still version:",o)};if(new URLSearchParams(location.search).has("flat"))b("asked for");else{y.classList.add("live");let o=h.getBoundingClientRect(),e=M.getBoundingClientRect(),n=matchMedia("(pointer: coarse)").matches,r=innerWidth<820||n&&innerWidth<1e3,m=g(),i={w:o.width,h:o.height,top:e.top-o.top,view:e.height,small:r,tall:e.width/e.height<.95,dpr:Math.min(devicePixelRatio||1,r?1.5:1.75)},t=0,a=()=>{},v=()=>{let s=E(h);if(s){let l=P(s,{size:i,t0:m,still:A});a=l.stop,x=c=>c.go&&l.go(c.go)}},x=()=>{};try{let s=new Worker(URL.createObjectURL(new Blob([S],{type:"text/javascript"}))),l=h.transferControlToOffscreen();s.postMessage({canvas:l,size:i,t0:m,still:A},[l]),x=c=>s.postMessage(c),a=()=>s.postMessage({stop:1})}catch{v()}window.sky={flat:b,clock:()=>w(m,t),go:()=>{t=g(),x({go:t}),clearTimeout(u),u=setTimeout(p,5e3)},end:(s=0)=>{clearTimeout(u),s&&h.animate({opacity:[1,0]},{duration:s,fill:"forwards"}),setTimeout(()=>{a(),h.remove()},s)}};let p=()=>{y.dataset.slow=""},u=setTimeout(p,3200);document.querySelector("#app").addEventListener("error",()=>b("the scene did not load"))}})();
