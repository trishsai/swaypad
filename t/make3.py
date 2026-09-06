import http.server
h=open('site/index.html').read()
S='<script>addEventListener("load",()=>setTimeout(()=>{const m=document.documentElement.scrollHeight-innerHeight,t0=performance.now();(function f(){const p=Math.min(1,(performance.now()-t0)/45000);scrollTo({top:m*p,behavior:"instant"});p<1&&requestAnimationFrame(f)})()},9000))</script>'
V={'a':'','k':'<style>.skip{display:none!important}</style>','s':S}
for k,x in V.items(): open(f'site/v-{k}.html','w').write(h.replace('</head>',x+'</head>'))
class H(http.server.SimpleHTTPRequestHandler):
    def end_headers(self): self.send_header('Cache-Control','no-store'); super().end_headers()
    def log_message(self,*a): pass
http.server.ThreadingHTTPServer(('',8000),H).serve_forever()
