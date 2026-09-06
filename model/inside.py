"""Builds what is under the laptop's keyboard, the switch under a key, a memory chip that opens, and a hub with a plug.
Writes inside.glb and inside-light.png to ~/Library/Caches/Swaypad-build/model.

usage: Blender -b --factory-startup --python-exit-code 1 -P inside.py -- [preview|bake] [samples]
An invented machine: nothing here copies a real computer's board.
"""
import os, sys, random
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *
rnd = random.Random(7)
BOARD = mat('Board', (0.06, 0.02, 0.10), 0.4, 0.2); CELL = mat('Cell', (0.05, 0.03, 0.07), 0.42); CAN = mat('Can', (0.36, 0.33, 0.42), 0.34, 1.0); MOLD = mat('Mold', (0.014, 0.012, 0.018), 0.5); DIE = mat('Die', (0.25, 0.10, 0.35), 0.18, 0.8)
SUB = mat('Substrate', (0.10, 0.03, 0.16), 0.4); PLAS = mat('Plastic', (0.7, 0.62, 0.82), 0.4); DOME = mat('Dome', (0.75, 0.45, 0.7), 0.35); BLADE = mat('Blade', (0.03, 0.025, 0.04), 0.4); PORTM = mat('Port', (0.02, 0.018, 0.025), 0.4); HUBG = mat('HubGlass', (0.05, 0.03, 0.08), 0.3); LINER = mat('Liner', (0.10, 0.08, 0.13), 0.4, 1.0); TIN = mat('Tin', (0.55, 0.52, 0.6), 0.25, 1.0)
big, small = [], []                                    # big flat parts get a baked picture of their light; small ones carry it on their vertices
B = lambda o: (big.append(o), o)[1]
S_ = lambda o: (small.append(o), o)[1]
FZ = 0.16                                               # floor of the tray

# ---------------------------------------------------------------- tray
CR = 1.35; rings = []
for i in range(7): a = i/6*math.pi/2; q = 1.5*(1-math.sin(a)); rings.append((rrect(W-0.06-2*q, D-0.06-2*q, CR, 14), 0.02+0.6*(1-math.cos(a))))
rings += [(rrect(W-0.06, D-0.06, CR, 14), 0.80), (rrect(W-0.12, D-0.12, CR-0.03, 14), 0.83), (rrect(W-0.34, D-0.34, CR-0.14, 14), 0.83), (rrect(W-0.40, D-0.40, CR-0.17, 14), 0.80), (rrect(W-0.46, D-0.46, CR-0.2, 14), 0.42), (rrect(W-0.9, D-0.9, CR-0.4, 14), FZ+0.04), (rrect(W-1.0, D-1.0, CR-0.45, 14), FZ)]
tray = B(loft('Tray', rings, LINER)); tray.data.polygons.foreach_set('use_smooth', [True]*len(tray.data.polygons)); micro(tray, 0.02, 1)
for x in range(-14, 15, 2): B(slab('rib', 0.10, 10.6, 0.07, 0.03, LINER, None, (x+0.0, -5.0, FZ), b=0.015, n=2, seg=1))
for x, y in [(sx*14.6, sy) for sx in (-1, 1) for sy in (-9.8, -3.4, 3.6, 10.0)]+[(-5.6, 10.2), (5.6, 10.2), (-6.95, -9.9), (6.95, -9.9), (-7.2, 1.35), (7.2, 1.35)]:
    S_(cyl('post', 0.30, 0.5, LINER, None, (x, y, FZ), n=28, b=0.03)); h = cyl('head', 0.22, 0.09, STEEL, None, (x, y, FZ+0.5), n=24, b=0.025); k = cyl('k', 0.10, 0.3, None, None, (x, y, FZ+0.54), n=6); bake_xform(h); bake_xform(k); cut(h, k); S_(h)

# ---------------------------------------------------------------- battery: six cells around and under the trackpad
cells = [(-11.1, -5.55, 7.0, 9.7, 0.52), (11.1, -5.55, 7.0, 9.7, 0.52), (-3.35, -7.55, 6.4, 5.7, 0.30), (3.35, -7.55, 6.4, 5.7, 0.30), (-3.6, -1.75, 6.6, 5.3, 0.52), (3.6, -1.75, 6.6, 5.3, 0.52)]
for i, (x, y, w, h, t) in enumerate(cells):
    o = slab(f'Cell{i}', w, h, t, 0.42, CELL, None, (0, 0, 0), b=0.13, n=8, seg=4); planar(o, -w/2, w/2, -h/2, h/2); o.location = (x, y, FZ+0.03)
    S_(slab('tab', 0.5, 0.35, 0.06, 0.05, STEEL, None, (x-1.2 if i % 2 else x+1.2, y+h/2+0.12, FZ+0.08), b=0.01, n=2, seg=1)); S_(slab('tab', 0.5, 0.35, 0.06, 0.05, COPPER, None, (x-0.4 if i % 2 else x+0.4, y+h/2+0.12, FZ+0.08), b=0.01, n=2, seg=1))
for sx in (-1, 1): S_(sweep('lead', curve((sx*7.9, -0.55, 0.32), (sx*7.35, 0.4, 0.42), (sx*6.7, 1.2, 0.50), (sx*5.6, 1.75, 0.52)), 0.62, 0.03, FLEX, k=6, n=8))

# ---------------------------------------------------------------- logic board: one polygon with room for the fans
def poly(name, pts, z0, z1, m, r=0.35):
    out = []                                            # round every corner a little
    for i, p in enumerate(pts):
        a, b = Vector(pts[i-1]), Vector(pts[(i+1) % len(pts)]); p = Vector(p); u, v = (a-p), (b-p); q = min(r, u.length/2.1, v.length/2.1); u.normalize(); v.normalize(); s, e = p+u*q, p+v*q
        for j in range(5): t = j/4; out.append(tuple((1-t)**2*s+2*t*(1-t)*p+t*t*e))
    o = loft(name, [(out, z0), (out, z1)], m); o.data.shade_flat(); return o
def arc(cx, cy, r, a0, a1, n=18): return [(cx+r*math.cos(math.radians(a0+(a1-a0)*i/n)), cy+r*math.sin(math.radians(a0+(a1-a0)*i/n))) for i in range(n+1)]
FX, FY, FR = 10.1, 5.2, 3.05; BZ = 0.44
board = B(poly('Board', [(-6.6, 1.25), (6.6, 1.25)]+[(6.6, 3.2)]+arc(FX, FY, FR+0.18, 210, 128)[1:-1]+[(8.6, 8.3), (8.6, 9.9), (-8.6, 9.9), (-8.6, 8.3)]+arc(-FX, FY, FR+0.18, 52, -30)[1:-1]+[(-6.6, 3.2)], BZ-0.09, BZ, BOARD, 0.18))
for sx in (-1, 1):
    B(poly('IO', [(sx*13.35, 3.9), (sx*15.0, 3.9), (sx*15.0, 8.6), (sx*13.35, 8.6)][::sx], BZ-0.09, BZ, BOARD, 0.2))
    for y in (7.4, 5.7) if sx < 0 else (7.4, 5.4): o = slab('usb', 1.15, 0.72, 0.36, 0.16, TIN, None, (0, 0, 0), b=0.03, n=4, seg=1); c = slab('c', 1.4, 0.56, 0.22, 0.10, None, None, (sx*0.35, 0, 0.07), b=0.001, n=4, seg=1); bake_xform(c); cut(o, c); o.location = (sx*14.75, y, BZ); S_(o)
    S_(sweep('ioflex', curve((sx*8.3, 9.1, BZ+0.05), (sx*10.4, 9.25, BZ+0.16), (sx*12.6, 8.9, BZ+0.16), (sx*13.9, 8.1, BZ+0.05)), 0.7, 0.025, FLEX, k=6, n=8))

# ---------------------------------------------------------------- the chip in the middle, and how its heat gets out
S_(slab('socsub', 3.5, 3.5, 0.08, 0.16, SUB, None, (0, 5.2, BZ), b=0.015, n=4, seg=1)); soc = slab('Soc', 2.5, 2.5, 0.09, 0.10, DIE, None, (0, 0, 0), b=0.02, n=4, seg=2); planar(soc, -1.25, 1.25, -1.25, 1.25); soc.location = (0, 5.2, BZ+0.08)
frame_ = slab('bracket', 4.5, 4.5, 0.13, 0.3, COPPER, None, (0, 0, 0), b=0.03, n=5, seg=2); hole = slab('c', 2.9, 2.9, 1, 0.22, None, None, (0, 0, -0.4), b=0.001, n=5, seg=1); bake_xform(hole); cut(frame_, hole); micro(frame_, 0.02, 1); frame_.location = (0, 5.2, BZ+0.19); S_(frame_)
for x in (-1.85, 1.85):
    for y in (-1.85, 1.85):
        for q in range(4): S_(cyl('coil', 0.19-q*0.006, 0.035, STEEL, None, (x, 5.2+y, BZ+0.33+q*0.05), n=18, b=0.012))
        S_(cyl('cap', 0.23, 0.05, TIN, None, (x, 5.2+y, BZ+0.54), n=24, b=0.015))
for sx in (-1, 1):
    for dy, w in ((0.95, 0.62), (-0.05, 0.62)): S_(sweep('pipe', curve((sx*1.72, 5.2+dy*0.9, BZ+0.40), (sx*3.6, 5.9+dy, BZ+0.42), (sx*5.4, 7.7+dy*0.8, BZ+0.40), (sx*7.6, 9.05+dy*0.42, BZ+0.22), (sx*12.4, 9.2+dy*0.42, BZ+0.22)), w, 0.17, COPPER, n=16, k=2.6))
    for i in range(46): S_(slab('fin', 0.035, 1.05, 0.40, 0.01, COPPER if i % 23 == 0 else TIN, None, (sx*(8.75+i*0.088), 9.75, FZ+0.06), b=0.004, n=1, seg=1))

# ---------------------------------------------------------------- fans
for sx, nm in ((-1, 'FanL'), (1, 'FanR')):
    fl = poly('volute', [(FX-FR, FY), *arc(FX, FY, FR, 180, 360, 40)[1:], (FX+FR, 9.1), (FX-1.35, 9.1), (FX-1.75, 8.1), *arc(FX, FY, FR, 118, 172, 14)], 0, 0.06, PORTM, 0.05); wall = poly('wall', [(FX-FR, FY), *arc(FX, FY, FR, 180, 360, 40)[1:], (FX+FR, 9.1), (FX-1.35, 9.1), (FX-1.75, 8.1), *arc(FX, FY, FR, 118, 172, 14)], 0, 0.46, PORTM, 0.05); inn = poly('c', [(FX-FR+0.09, FY), *arc(FX, FY, FR-0.09, 180, 360, 40)[1:], (FX+FR-0.09, 9.6), (FX-1.25, 9.6), (FX-1.66, 8.1), *arc(FX, FY, FR-0.09, 118, 172, 14)], 0.06, 1, None, 0.05); cut(wall, inn)
    lid = poly('fanlid', [(FX-FR, FY), *arc(FX, FY, FR, 180, 360, 40)[1:], (FX+FR, 9.1), (FX-1.35, 9.1), (FX-1.75, 8.1), *arc(FX, FY, FR, 118, 172, 14)], 0.46, 0.50, LINER, 0.05); eye = cyl('c', 2.28, 1, None, None, (FX, FY, 0.2), n=72); bake_xform(eye); cut(lid, eye); micro(lid, 0.014, 1)
    for o in (fl, wall, lid):
        if sx < 0: o.data.transform(Matrix.Scale(-1, 4, (1, 0, 0))); o.data.flip_normals()
        o.location.z = FZ+0.04; B(o)
    bl = []
    for i in range(53):
        a0 = math.tau*i/53*sx; bm = bmesh.new(); lo, hi = [], []
        for j in range(8): t = j/7; r = 0.98+t*1.58; a = a0+sx*(0.52*t*t+0.10*t); lo.append((r*math.cos(a), r*math.sin(a))); 
        for z in (0.0, 0.33):
            for sgn in (1, -1): hi.append([bm.verts.new((x+sgn*0.014*math.sin(a0), y-sgn*0.014*math.cos(a0), z+0.02)) for x, y in lo])
        for A, C in ((hi[0], hi[2]), (hi[3], hi[1]), (hi[2], hi[3]), (hi[1], hi[0])):
            for j in range(7): bm.faces.new((A[j], A[j+1], C[j+1], C[j]))
        bm.faces.new((hi[0][-1], hi[1][-1], hi[3][-1], hi[2][-1])); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bl.append(obj('blade', bm, BLADE, smooth=False))
    prof = [(0.98, 0.0), (0.98, 0.30), (0.94, 0.355), (0.60, 0.375), (0.56, 0.36), (0.30, 0.36), (0.26, 0.385), (0.05, 0.39)]; bl.append(loft('hub', [([(r*math.cos(math.tau*i/64), r*math.sin(math.tau*i/64)) for i in range(64)], z) for r, z in prof], BLADE)); bl.append(loft('ring', [([(r*math.cos(math.tau*i/64), r*math.sin(math.tau*i/64)) for i in range(64)], z) for r, z in ((0.58, 0.350), (0.55, 0.382), (0.33, 0.382), (0.30, 0.350))], COPPER))
    for i in range(3): bl.append(cyl('dot', 0.05, 0.02, COPPER, None, (0.78*math.cos(i*2.094), 0.78*math.sin(i*2.094), 0.36), n=14))
    for o in bl: bake_xform(o)
    fan = join(nm, bl); fan.location = (sx*FX, FY, FZ+0.11)

# ---------------------------------------------------------------- memory. One of the four is the one that opens.
RW, RD = 2.5, 1.75
def package(x, y, parent=None, name=None):
    b = slab('Ram_Base' if name else 'rambase', RW, RD, 0.07, 0.06, SUB, parent, (x, y, 0.05), b=0.012, n=3, seg=1); m = slab('Ram_Mold' if name else 'rammold', RW-0.16, RD-0.16, 0.20, 0.05, MOLD, parent, (x, y, 0.12), b=0.022, n=3, seg=2); return b, m
RAMS = [(-4.35, 3.0), (-4.35, 5.05), (4.35, 5.05)]
for x, y in RAMS:
    for o in package(x, y): o.location.z += BZ; S_(o)
ram = empty('Ram', (4.35, 3.0, BZ)); rb, rm = package(0, 0, ram, 'Ram'); planar(rm, -RW/2+0.08, RW/2-0.08, -RD/2+0.08, RD/2-0.08); balls = []
for i in range(15):
    for j in range(10):
        if 5 <= i <= 9 and 3 <= j <= 6: continue
        bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.047); balls.append(obj('b', bm, GOLD, None, (-1.10+i*0.157, -0.72+j*0.16, 0.03)))
for o in balls: bake_xform(o)
bo = join('Ram_Balls', balls); bo.parent = ram
for i in range(4):
    d = slab(f'Ram_Die{i}', 1.95, 1.24, 0.030, 0.015, DIE, ram, (0, 0, 0), b=0.004, n=2, seg=1); planar(d, -0.975, 0.975, -0.62, 0.62); d.location = (-0.09+i*0.06, 0, 0.125+i*0.036)
wires = []
for s in range(4):
    for j in range(17):
        y = -0.54+j*0.0675; x0 = -0.09+s*0.06-0.955; z0 = 0.155+s*0.036; wires.append(sweep('w', curve((x0, y, z0), (x0-0.05, y, z0+0.045), (-1.13-(s % 2)*0.03, y, 0.13), n=5), 0.010, 0.010, GOLD, n=4))
wo = join('Ram_Wires', wires); wo.parent = ram

# ---------------------------------------------------------------- everything else on the board
taken = [(0, 5.2, 4.7, 4.7), (-7.4, 9.2, 3.4, 1.4), (7.4, 9.2, 3.4, 1.4), (-4.4, 7.55, 3.2, 1.3), (4.4, 7.55, 3.2, 1.3)]+[(x, y, RW+0.3, RD+0.3) for x, y in RAMS+[(4.35, 3.0)]]
def free(x, y, w, h, pad=0.05): return all(abs(x-a) > (w+c)/2+pad or abs(y-b) > (h+d)/2+pad for a, b, c, d in taken) and all(math.hypot(x-s*FX, y-FY) > FR+0.3+max(w, h)/2 for s in (-1, 1)) and abs(x)+w/2 < (6.5 if y < 8 else 8.3) and 1.35+h/2 < y < 9.8-h/2
def put(x, y, w, h, t, m, r=0.04, force=False):
    if not force and not free(x, y, w, h): return None
    taken.append((x, y, w, h)); return S_(slab('part', w, h, t, r, m, None, (x, y, BZ), b=min(0.014, t/4), n=2, seg=1))
for x, y, w, h in ((-1.4, 2.0, 1.7, 1.15), (0.5, 2.0, 1.7, 1.15)): put(x, y, w, h, 0.12, MOLD, force=True)              # storage
for x, y, w, h in ((2.15, 1.95, 1.0, 1.0), (-2.95, 1.75, 0.8, 0.6), (5.95, 6.6, 0.7, 0.7), (-5.9, 6.55, 0.8, 0.6), (1.9, 8.75, 1.3, 0.9), (-2.1, 8.8, 0.9, 0.9), (4.6, 9.2, 0.7, 0.6), (-4.4, 9.2, 1.0, 0.6)): put(x, y, w, h, 0.09, CHIP, force=True)
for x, y, w, h in ((-5.8, 1.9, 1.3, 0.95),): o = put(x, y, w, h, 0.17, CAN, 0.08, True)
for i, x in enumerate((-0.9, -0.45, 0.0, 0.45, 0.9)): put(x, 9.35 if i % 2 else 8.9, 0.36, 0.36, 0.24, CAN, 0.05)
for k in range(9): put(-2.2+k*0.55, 2.86, 0.42, 0.24, 0.16, CAN, 0.05)
for sx, x in ((1, 3.30), (1, 4.62)):                                                                                     # connectors with gold teeth
    put(x, 1.62, 1.15, 0.30, 0.12, PORTM, 0.04, True)
    for j in range(14): S_(slab('pin', 0.035, 0.34, 0.03, 0.005, GOLD, None, (x-0.49+j*0.075, 1.62, BZ+0.105), b=0.004, n=1, seg=1))
def part(x, y, r):
    w, h = ((0.17, 0.085), (0.12, 0.06), (0.24, 0.13))[r]; 
    if rnd.random() < 0.5: w, h = h, w
    if not free(x, y, w, h, 0.03): return
    taken.append((x, y, w, h)); m = CHIP if rnd.random() < 0.45 else (COPPER if rnd.random() < 0.25 else CAN); S_(slab('smd', w, h, 0.05+0.03*r, 0.008, m, None, (x, y, BZ), b=0.008, n=1, seg=1))
    if w > h: S_(slab('t', w*0.24, h*1.02, 0.052+0.03*r, 0.004, TIN, None, (x-w*0.40, y, BZ), b=0.004, n=1, seg=1)); S_(slab('t', w*0.24, h*1.02, 0.052+0.03*r, 0.004, TIN, None, (x+w*0.40, y, BZ), b=0.004, n=1, seg=1))
for cx, cy, nx, ny, gx, gy, r in ((-2.85, 5.2, 2, 22, 0.17, 0.15, 1), (2.85, 5.2, 2, 22, 0.17, 0.15, 1), (0, 7.95, 24, 2, 0.2, 0.17, 0), (-4.35, 4.03, 13, 1, 0.19, 0.2, 0), (4.35, 4.03, 13, 1, 0.19, 0.2, 0), (0, 1.32+0.1, 10, 1, 0.3, 0.2, 0)):
    for i in range(nx):
        for j in range(ny): part(cx+(i-(nx-1)/2)*gx, cy+(j-(ny-1)/2)*gy, r)
for _ in range(2600): part(rnd.uniform(-6.4, 6.4), rnd.uniform(1.4, 9.7), rnd.choice((0, 0, 1, 2)))

# ---------------------------------------------------------------- speakers, antenna, cables to the parts that lift away
for sx in (-1, 1):
    sp = slab('speaker', 1.35, 3.2, 0.42, 0.4, PORTM, None, (0, 0, 0), b=0.06, n=6, seg=2); holes = [cyl('c', 0.055, 0.3, None, None, (x*0.17, y*0.17, 0.3), n=6) for x in range(-2, 3) for y in range(-7, 8) if abs(x*0.17) < 0.4]
    for h in holes: bake_xform(h)
    cut(sp, join('holes', holes)); sp.location = (sx*14.3, 0.9, FZ+0.02); S_(sp)
S_(slab('antenna', 21.0, 0.55, 0.30, 0.12, PORTM, None, (0, 10.65, FZ+0.02), b=0.04, n=4, seg=2))
for x, w in ((-0.9, 1.1), (3.30, 0.98), (4.62, 0.98)): S_(sweep('ribbon', curve((x, 1.7, BZ+0.15), (x, 1.15, BZ+0.24), (x, 0.55, BZ+0.33), (x, -0.5, BZ+0.35), (x, -1.15, BZ+0.42), (x, -1.45, BZ+0.62)), w, 0.02, FLEX, k=6, n=8))

# ---------------------------------------------------------------- under one key: a plate, a switch, a dome, and two frames that cross like scissors
OX, OY = -KW/2+11*U, KY1-5.5*U; sw = empty('Switch', (OX, OY, H-0.17))
pl = slab('c', 1.52, 1.52, 0.035, 0.16, STEEL, None, (0, 0, 0), b=0.008, n=4, seg=1); hs = [slab('c', 0.34, 0.12, 0.2, 0.05, None, None, (x, y, -0.1), b=0.001, n=3, seg=1) for x in (-0.48, 0.48) for y in (-0.55, 0.55)]+[cyl('c', 0.05, 0.3, None, None, (0.0, 0.62, -0.1), n=16)]
for h in hs: bake_xform(h)
cut(pl, *hs); pl.name = 'Sw_Plate'; pl.parent = sw
mb = [slab('Sw_Film', 1.42, 1.42, 0.02, 0.14, SUB, None, (0, 0, 0), b=0.004, n=4, seg=1)]
for q in range(3): mb.append(loft('ring', [([(r*math.cos(math.tau*i/40), r*math.sin(math.tau*i/40)) for i in range(40)], z) for r, z in ((0.10+q*0.10, 0.021), (0.10+q*0.10, 0.026), (0.055+q*0.10, 0.026), (0.055+q*0.10, 0.021))], GOLD, cap=(False, False) if q else (True, True)))
mb.append(slab('tr', 0.05, 0.42, 0.006, 0.01, GOLD, None, (0, -0.5, 0.02), b=0.001, n=1, seg=1)); mb.append(slab('led', 0.16, 0.10, 0.06, 0.02, PLAS, None, (0, 0.60, 0.02), b=0.01, n=2, seg=1))
for o in mb: bake_xform(o)
fm = join('Sw_Film', mb); fm.parent = sw
do = loft('Sw_Dome', [([(r*math.cos(math.tau*i/48), r*math.sin(math.tau*i/48)) for i in range(48)], z) for r, z in ((0.46, 0), (0.46, 0.02), (0.40, 0.03), (0.36, 0.06), (0.28, 0.12), (0.22, 0.15), (0.21, 0.19), (0.19, 0.20), (0.13, 0.20), (0.11, 0.17), (0.04, 0.165))], DOME, sw)
def frame(nm, w, h, t, bar, tilt):
    o = slab(nm, w, h, t, 0.12, PLAS, None, (0, 0, -t/2), b=0.012, n=4, seg=1); c = slab('c', w-2*bar, h-2*bar, 1, 0.08, None, None, (0, 0, -0.5), b=0.001, n=4, seg=1); bake_xform(o); bake_xform(c); cut(o, c); ps = []
    for sx in (-1, 1):
        for y in (0, h/2-0.05): p = cyl('p', 0.032, 0.12, PLAS, None, (sx*w/2-(0.12 if sx < 0 else 0), y, 0), axis='X', n=14); bake_xform(p); ps.append(p)
    micro(o, 0.012, 1); j = join(nm, [o]+ps); j.parent = sw; return j
frame('Sw_Outer', 1.30, 1.22, 0.055, 0.11, 1); frame('Sw_Inner', 1.02, 1.22, 0.055, 0.10, -1)

# ---------------------------------------------------------------- a hub shaped like the trackpad, and a plug
hub = empty('Hub'); HW, HD = PW+2.0, PD+2.0
hb = loft('Hub_Body', [(rrect(HW-0.7, HD-0.7, 1.5, 14), 0), (rrect(HW-0.28, HD-0.28, 1.65, 14), 0.10), (rrect(HW-0.06, HD-0.06, 1.72, 14), 0.30), (rrect(HW, HD, 1.75, 14), 0.52), (rrect(HW, HD, 1.75, 14), 1.42), (rrect(HW-0.03, HD-0.03, 1.74, 14), 1.47), (rrect(HW-0.12, HD-0.12, 1.70, 14), 1.50)], ALU, hub)
sockets = [(-HW/2, y, 90) for y in (-2.7, 0, 2.7)]+[(x, HD/2, 0) for x in (-4.4, 0, 4.4)]+[(HW/2, y, -90) for y in (-2.7, 0, 2.7)]; cs = [slab('c', PW+0.08, PD+0.08, 1, 0.62, None, None, (0, 0, 1.36), b=0.001, n=10, seg=1)]
for x, y, a in sockets: c = slab('c', 1.02, 0.42, 2.4, 0.20, None, None, b=0.001, n=7, seg=1); c.rotation_euler = (math.pi/2, 0, math.radians(a)); d = Vector((math.sin(math.radians(-a)), math.cos(math.radians(a)), 0)); c.location = Vector((x, y, 0.78))+d*1.2; cs.append(c)
cut(hb, *cs); micro(hb, 0.03, 2)
hg = slab('Hub_Glass', PW, PD, 0.10, 0.58, HUBG, hub, (0, 0, 1.37), b=0.02, n=14, seg=2); planar(hg, -PW/2, PW/2, -PD/2, PD/2)
json.dump(dict(sockets=[dict(x=x, y=y, a=a) for x, y, a in sockets], cells=[dict(x=x, y=y, w=w, d=h, t=t) for x, y, w, h, t in cells], switch=[OX, OY], ram=[4.35, 3.0, BZ, RW, RD], die=[1.95, 1.24]), open(f'{OUT}/inside.json', 'w'))
plug = empty('Plug'); st = cut_ = slab('Plug_Shell', 0.90, 0.33, 0.74, 0.155, TIN, plug, (0, 0, -0.74), b=0.02, n=8, seg=2); c = slab('c', 0.80, 0.23, 1, 0.105, None, None, (0, 0, -1.1), b=0.001, n=8, seg=1); bake_xform(st); bake_xform(c); cut(st, c); st.parent = plug
pb = [loft('Plug_Body', [(rrect(1.22-2*i, 0.68-2*i, 0.27-i*0.5, 8), z) for i, z in ((0.10, 0), (0.03, 0.03), (0, 0.10), (0, 1.75), (0.03, 1.86), (0.10, 1.92), (0.24, 1.95))], CAPM)]
for q in range(7): f = 1-q*0.055; pb.append(loft('relief', [(rrect((0.70-2*i)*f, (0.46-2*i)*f, (0.20-i)*f, 6), 1.94+q*0.13+z) for i, z in ((0.04, 0), (0, 0.02), (0, 0.07), (0.04, 0.09))], CAPM))
pb.append(cyl('core', 0.17, 1.0, CAPM, None, (0, 0, 1.93), n=20)); pb.append(slab('light', 0.34, 0.03, 0.09, 0.012, PLAS, None, (0, -0.335, 0.35), b=0.004, n=2, seg=1))
for o in pb: bake_xform(o)
po = join('Plug_Body', pb); po.parent = plug

# ---------------------------------------------------------------- finish
for o in big+small: bake_xform(o)
inner = join('Inner', big); parts = join('Parts', small)
solo = [inner, parts]+[o for o in col.objects if o.type == 'MESH' and o.name not in ('Inner', 'Parts')]
tris = {o.name: sum(len(p.vertices)-2 for p in o.data.polygons) for o in solo}; print('RESULT tris', sum(tris.values()), {k: v for k, v in tris.items() if v > 3000}, flush=True)
bg = lights_off(); cycles(SPP); away = [hub, plug]+[o for o in col.objects if o.parent in (hub, plug)]
if MODE == 'preview':
    bg.inputs[0].default_value = (0.45, 0.22, 0.7, 1); bg.inputs[1].default_value = 0.35; area((-30, 10, 40), (0, 0, 0), 25, 60000, (0.8, 0.6, 1)); area((35, -10, 25), (0, 0, 0), 12, 26000, (1, 0.45, 0.45))
    cd = bpy.data.cameras.new('c'); co = bpy.data.objects.new('c', cd); col.objects.link(co); sc.camera = co; sc.render.resolution_x, sc.render.resolution_y = 1500, 1000; sc.view_settings.view_transform = 'AgX'
    def shot(n, loc, tgt, lens): co.location = loc; co.rotation_euler = (Vector(tgt)-Vector(loc)).to_track_quat('-Z', 'Y').to_euler(); cd.lens = lens; sc.render.filepath = f'{OUT}/in{n}.png'; bpy.ops.render.render(write_still=True)
    for o in away: o.hide_render = True
    for o in col.objects:
        if o.parent == sw: o.hide_render = True
    shot(0, (0, -26, 40), (0, -0.3, 0), 50); shot(1, (-3, -5, 9), (1, 5, 0.4), 45); shot(2, (8, -4, 6), (4.35, 3.0, 0.5), 60)
    for n, z in (('Ram_Mold', 2.2), ('Ram_Die3', 1.7), ('Ram_Die2', 1.3), ('Ram_Die1', 0.9), ('Ram_Die0', 0.5)): bpy.data.objects[n].location.z += z
    shot(3, (7, -2, 5.5), (4.35, 3.0, 1.6), 75)
    for o in col.objects: o.hide_render = o.type == 'MESH' and o.parent != sw
    for n, z in (('Sw_Film', 0.35), ('Sw_Dome', 0.8), ('Sw_Outer', 1.45), ('Sw_Inner', 1.45)): bpy.data.objects[n].location.z += z
    bpy.data.objects['Sw_Outer'].rotation_euler.x = 0.3; bpy.data.objects['Sw_Inner'].rotation_euler.x = -0.3; shot(4, (OX-3, OY-5, 4.5), (OX, OY, 1.8), 75)
    for o in col.objects: o.hide_render = o.type == 'MESH' and o not in away
    plug.location = (0, HD/2+1.6, 0.78); plug.rotation_euler = (-math.pi/2, 0, 0); shot(5, (-13, 21, 14), (0, 1, 0.5), 55)
if MODE == 'bake':
    import numpy as np
    for o in (hub, plug): o.location.y += 60
    activate(inner); uv = inner.data.uv_layers; [uv.remove(u) for u in list(uv)]; inner.data.uv_layers.active = uv.new(name='UVMap')
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.002, scale_to_bounds=False); bpy.ops.object.mode_set(mode='OBJECT')
    white = mat('white', (0.8, 0.8, 0.8), 1); tex = white.node_tree.nodes.new('ShaderNodeTexImage'); white.node_tree.nodes.active = tex; sc.world.light_settings.distance = 4
    RES = 2048; im = bpy.data.images.new('ao', RES, RES, float_buffer=True, is_data=True); tex.image = im; keep = {o.name: [m for m in o.data.materials] for o in solo}; idx = {o.name: [p.material_index for p in o.data.polygons] for o in solo}
    for o in solo:
        for i in range(len(o.data.materials)): o.data.materials[i] = white
    inside_ = [o for o in col.objects if o.parent == sw]
    for o in inside_: o.hide_render = True
    sc.render.bake.margin = 8; activate(inner); sc.render.bake.target = 'IMAGE_TEXTURES'; bpy.ops.object.bake(type='AO', use_clear=True)
    im.filepath_raw = f'{OUT}/inside-light.png'; im.file_format = 'PNG'; im.save()
    for o in solo[1:]:
        o.hide_render = False; ca = o.data.color_attributes.new(name='Light', type='FLOAT_COLOR', domain='POINT'); o.data.color_attributes.active_color = ca; activate(o); sc.render.bake.target = 'VERTEX_COLORS'; bpy.ops.object.bake(type='AO', use_clear=True); print('RESULT ao', o.name, flush=True)
    for o in solo:
        for i, m in enumerate(keep[o.name]): o.data.materials[i] = m
    for o in (hub, plug): o.location.y -= 60
    bpy.ops.export_scene.gltf(filepath=f'{OUT}/inside.glb', export_format='GLB', export_yup=True, export_apply=True, export_materials='EXPORT', export_vertex_color='ACTIVE', export_all_vertex_colors=False, export_image_format='NONE', export_cameras=False, export_lights=False, export_animations=False)
print('RESULT ok', MODE, flush=True)
