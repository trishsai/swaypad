import http.server,sys
h=open('site/index.html').read()
C='#film{overflow:visible!important}'; T='#top{position:absolute!important}'; X='#edges,#readout,#meter,.skip{display:none!important}'; F='#top{backdrop-filter:none!important}'
V={'a':'','b':X,'c':X+C,'d':X+C+T,'e':T,'f':X+'#world{pointer-events:none}.stage{pointer-events:none}','g':X+C+T+'.stage>*:not(#world):not(#sky){display:none!important}'}
for k,css in V.items():
    p=h.replace('</head>','<style>'+css+'</style></head>')
    if k in 'dg': p=p.replace('<meta name="theme-color" content="#4a2c8c">','')
    open(f'site/v-{k}.html','w').write(p)
class H(http.server.SimpleHTTPRequestHandler):
    def end_headers(self): self.send_header('Cache-Control','no-store'); super().end_headers()
    def log_message(self,*a): pass
http.server.ThreadingHTTPServer(('',8000),H).serve_forever()
