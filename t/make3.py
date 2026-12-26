import http.server
h=open('site/index.html').read()
S='<script>addEventListener("load",()=>setTimeout(async()=>{const go=(to,ms)=>new Promise(r=>{const a=scrollY,t0=performance.now();(function f(){const p=Math.min(1,(performance.now()-t0)/ms);scrollTo({top:a+(to-a)*(1-(1-p)**3),behavior:"instant"});p<1?requestAnimationFrame(f):setTimeout(r,700)})()});for(const [d,ms] of [[2400,1100],[2400,1100],[-1800,900],[4000,1300],[-3000,1200],[5000,1500],[9000,4000],[9000,4000],[-6000,2500],[14000,4000]])await go(Math.max(0,scrollY+d),ms)},8000))</script>'
V={'a':'','s':S}
for k,x in V.items(): open(f'site/v-{k}.html','w').write(h.replace('</head>',x+'</head>'))
class H(http.server.SimpleHTTPRequestHandler):
    def end_headers(self): self.send_header('Cache-Control','no-store'); super().end_headers()
    def log_message(self,*a): pass
http.server.ThreadingHTTPServer(('',8000),H).serve_forever()
