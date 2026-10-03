"""Draws the Swaypad mark: a rounded trackpad split by the S a finger leaves on it. Prints the two paths."""
import numpy as np
P=np.array([(50,-60),(-86,-28),(86,28),(-50,60)],float); W,H,r,g=76,52,31,6.5
def B(t):return (1-t)**3*P[0]+3*(1-t)**2*t*P[1]+3*(1-t)*t*t*P[2]+t**3*P[3]
def D(t):return 3*(1-t)**2*(P[1]-P[0])+6*(1-t)*t*(P[2]-P[1])+3*t*t*(P[3]-P[2])
def O(t,g):d=D(t);return B(t)+np.array([-d[1],d[0]])/np.hypot(*d)*g
def root(f,a,b):
    fa=f(a)
    for _ in range(60):
        m=(a+b)/2
        if (f(m)>0)==(fa>0):a=m
        else:b=m
    return a
def curve(g,rev):
    y=lambda t:O(t,g)[1]; ts=np.linspace(0,1,800); ys=[y(t) for t in ts]
    i=max(k for k in range(400) if ys[k]<-H); j=min(k for k in range(400,800) if ys[k]>H)
    a=root(lambda t:y(t)+H,ts[i],ts[i+1]); b=root(lambda t:y(t)-H,ts[j-1],ts[j]); n=10; q=np.linspace(a,b,n+1); h=(b-a)/n; e=1e-5
    if rev:q=q[::-1];h=-h
    d=lambda t:(O(t+e,g)-O(t-e,g))/(2*e); f=lambda p:f'{p[0]:.1f} {p[1]:.1f}'
    return O(q[0],g),''.join(f'C{f(O(s,g)+d(s)*h/3)} {f(O(u,g)-d(u)*h/3)} {f(O(u,g))}' for s,u in zip(q,q[1:])),O(q[-1],g)
a0,ac,a1=curve(g,False);b0,bc,b1=curve(-g,True)
if a0[0]>b1[0]: a0,ac,a1=curve(-g,False);b0,bc,b1=curve(g,True)
L=f'M{-W+r} {-H}H{a0[0]:.1f}{ac}H{-W+r}A{r} {r} 0 0 1 {-W} {H-r}V{-H+r}A{r} {r} 0 0 1 {-W+r} {-H}Z'
R=f'M{b1[0]:.1f} {-H}H{W-r}A{r} {r} 0 0 1 {W} {-H+r}V{H-r}A{r} {r} 0 0 1 {W-r} {H}H{b0[0]:.1f}{bc}Z'
print(L);print(R)

