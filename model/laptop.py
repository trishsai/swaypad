"""Builds the laptop the website uses, bakes its light, and writes laptop.glb, light.png and keys.json to ~/Library/Caches/Swaypad-build/model.

usage: Blender -b --factory-startup --python-exit-code 1 -P laptop.py -- [preview|bake] [samples]
1 unit = 1 cm. Blender's -Y is the front of the machine. Everything is generated here: no downloaded parts, no logo.
"""
import bpy, bmesh, math, os, sys, json
from mathutils import Vector, Matrix
HERE = os.path.dirname(os.path.abspath(__file__)); OUT = os.path.expanduser('~/Library/Caches/Swaypad-build/model'); os.makedirs(OUT, exist_ok=True)
argv = sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []; MODE = argv[0] if argv else 'preview'; SPP = int(argv[1]) if len(argv) > 1 else 64

W, D, H = 31.4, 22.4, 1.12            # base
LH, LD = 0.40, 21.7                   # lid thickness, depth
U = 1.9; CAP = 1.63; KW = 14.5*U      # key pitch, cap size, keyboard width
KY1 = D/2-1.75; KY0 = KY1-6*U         # keyboard back and front
PW, PD = 13.2, 8.1; PY = -D/2+0.55+PD/2  # trackpad
HY, HZ = D/2-0.42, H+0.10             # hinge axis

bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene; sc.world = bpy.data.worlds.new('W')
col = sc.collection

# ---------------------------------------------------------------- helpers
def mat(name, base=(0.1, 0.1, 0.1), rough=0.4, metal=0.0, emit=None):
    m = bpy.data.materials.get(name)
    if m: return m
    m = bpy.data.materials.new(name); m.use_nodes = True; b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (*base, 1); b.inputs['Roughness'].default_value = rough; b.inputs['Metallic'].default_value = metal
    if emit: b.inputs['Emission Color'].default_value = (*emit, 1); b.inputs['Emission Strength'].default_value = 1
    return m
ALU = mat('Alu', (0.16, 0.13, 0.20), 0.36, 1.0); DARK = mat('Dark', (0.012, 0.010, 0.016), 0.6); CAPM = mat('Cap', (0.02, 0.017, 0.026), 0.55); RUB = mat('Rubber', (0.015, 0.014, 0.018), 0.85)
GLASS = mat('PadGlass', (0.10, 0.07, 0.14), 0.45); BEZ = mat('Bezel', (0.006, 0.005, 0.008), 0.18); SCR = mat('Screen', (0, 0, 0), 0.2); FILM = mat('PadFilm', (0.4, 0.3, 0.5), 0.4)
PCB = mat('Pcb', (0.05, 0.02, 0.09), 0.45); STEEL = mat('Steel', (0.42, 0.40, 0.46), 0.3, 1.0); COPPER = mat('Copper', (0.80, 0.36, 0.22), 0.3, 1.0); CHIP = mat('Chip', (0.012, 0.012, 0.015), 0.45); GOLD = mat('Gold', (0.86, 0.60, 0.30), 0.28, 1.0); FLEX = mat('Flex', (0.32, 0.12, 0.05), 0.5); LENS = mat('Lens', (0.01, 0.01, 0.02), 0.08)

def rrect(w, h, r, n=10, k=2.35):
    """Rounded rectangle with a softened (squircle-like) corner."""
    pts = []
    for cx, cy, a0 in ((w/2-r, h/2-r, 0), (-w/2+r, h/2-r, 1), (-w/2+r, -h/2+r, 2), (w/2-r, -h/2+r, 3)):
        for i in range(n+1):
            a = (a0+i/n)*math.pi/2; c, s = math.cos(a), math.sin(a)
            pts.append((cx+math.copysign(abs(c)**(2/k), c)*r, cy+math.copysign(abs(s)**(2/k), s)*r))
    return pts
def obj(name, bm, m, parent=None, loc=(0, 0, 0), smooth=True):
    me = bpy.data.meshes.new(name); bm.normal_update(); bm.to_mesh(me); bm.free(); o = bpy.data.objects.new(name, me); col.objects.link(o)
    if m: me.materials.append(m)
    if smooth: me.shade_smooth()
    o.location = loc
    if parent: o.parent = parent
    return o
def loft(name, rings, m, parent=None, loc=(0, 0, 0), cap=(True, True)):
    """rings: list of (outline, z) with equal point counts."""
    bm = bmesh.new(); vs = [[bm.verts.new((x, y, z)) for x, y in o] for o, z in rings]; n = len(vs[0])
    for a, b in zip(vs, vs[1:]):
        for i in range(n): bm.faces.new((a[i], a[(i+1) % n], b[(i+1) % n], b[i]))
    if cap[0]: bm.faces.new(list(reversed(vs[0])))
    if cap[1]: bm.faces.new(vs[-1])
    return obj(name, bm, m, parent, loc)
def slab(name, w, h, t, r, m, parent=None, loc=(0, 0, 0), b=0.03, n=10, seg=3):
    """Rounded slab with rounded top and bottom edges. loc is the centre of its bottom."""
    rings = []
    for i in range(seg+1):
        a = i/seg*math.pi/2; rings.append((rrect(w-2*b*(1-math.sin(a)), h-2*b*(1-math.sin(a)), max(r-b*(1-math.sin(a)), 0.01), n), b*(1-math.cos(a))))
    for i in range(seg+1):
        a = i/seg*math.pi/2; rings.append((rrect(w-2*b*(1-math.cos(a)), h-2*b*(1-math.cos(a)), max(r-b*(1-math.cos(a)), 0.01), n), t-b*(1-math.sin(a))))
    return loft(name, rings, m, parent, loc)
def cyl(name, r, t, m, parent=None, loc=(0, 0, 0), axis='Z', n=32, b=0.0):
    prof = [(r-b, 0), (r, b), (r, t-b), (r-b, t)] if b else [(r, 0), (r, t)]
    o = loft(name, [([(rr*math.cos(math.tau*i/n), rr*math.sin(math.tau*i/n)) for i in range(n)], z) for rr, z in prof], m, parent, loc)
    if axis == 'X': o.rotation_euler = (0, math.pi/2, 0)
    if axis == 'Y': o.rotation_euler = (-math.pi/2, 0, 0)
    return o
def empty(name, loc=(0, 0, 0), parent=None):
    o = bpy.data.objects.new(name, None); o.location = loc; col.objects.link(o); o.parent = parent; return o
def activate(o): bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active = o
def apply_mods(o):
    activate(o)
    for m in list(o.modifiers): bpy.ops.object.modifier_apply(modifier=m.name)
def cut(o, *cs):
    for c in cs:
        m = o.modifiers.new('cut', 'BOOLEAN'); m.object = c; m.operation = 'DIFFERENCE'; m.solver = 'EXACT'
    apply_mods(o)
    for c in cs: bpy.data.objects.remove(c)
def micro(o, w=0.03, seg=2, angle=32):
    b = o.modifiers.new('bev', 'BEVEL'); b.width = w; b.segments = seg; b.limit_method = 'ANGLE'; b.angle_limit = math.radians(angle); b.harden_normals = True; b.miter_outer = 'MITER_ARC'
    n = o.modifiers.new('wn', 'WEIGHTED_NORMAL'); n.keep_sharp = True; apply_mods(o)
def join(name, os_):
    os_ = [o for o in os_ if o]; bpy.ops.object.select_all(action='DESELECT')
    for o in os_: o.select_set(True)
    bpy.context.view_layer.objects.active = os_[0]; bpy.ops.object.join(); o = bpy.context.view_layer.objects.active; o.name = name; o.data.name = name; return o
def bake_xform(o): activate(o); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

# ---------------------------------------------------------------- base
base = empty('Base')
CR = 1.35
rings = []
for i in range(9):                                     # belly: a soft quarter turn from the feet up to the side
    a = i/8*math.pi/2; rings.append((rrect(W-2*1.5*(1-math.sin(a)), D-2*1.5*(1-math.sin(a)), CR, 14), 0.62*(1-math.cos(a))))
rings += [(rrect(W, D, CR, 14), H-0.05), (rrect(W-0.03, D-0.03, CR-0.015, 14), H-0.015), (rrect(W-0.10, D-0.10, CR-0.05, 14), H)]
body = loft('Body', rings, ALU, base)
kc = slab('c1', KW+0.10, 6*U+0.10, 1.0, 0.42, None, loc=(0, (KY0+KY1)/2, H-0.20), b=0.001, n=8, seg=1)
pc = slab('c2', PW+0.09, PD+0.09, 1.0, 0.62, None, loc=(0, PY, H-0.60), b=0.001, n=10, seg=1)
hc = slab('c3', W-5.6, 1.1, 1.2, 0.2, None, loc=(0, D/2-0.05, H-0.52), b=0.001, n=5, seg=1)
nt = slab('c4', 5.2, 1.1, 1.2, 0.5, None, loc=(0, -D/2-0.28, H-0.16), b=0.001, n=8, seg=1)   # the notch your finger lifts the lid from
ports = []
for x, y, w, h in ((-W/2, 7.4, 0.94, 0.33), (-W/2, 5.7, 0.94, 0.33), (W/2, 7.4, 0.94, 0.33), (W/2, 5.4, 1.5, 0.40)):
    c = slab('p', w, h, 2.0, h/2-0.01, None, b=0.001, n=6, seg=1); c.rotation_euler = (math.pi/2, 0, math.pi/2); c.location = (x-1.0 if x < 0 else x-1.0, y, 0.68); ports.append(c)
jk = cyl('p', 0.185, 2.0, None, loc=(-W/2-1.0, 3.9, 0.68), axis='X', n=24); ports.append(jk)
cut(body, kc, pc, hc, nt, *ports); micro(body, 0.026, 2)
for x, y, w in ((-W/2, 7.4, 0.62), (-W/2, 5.7, 0.62), (W/2, 7.4, 0.62)):   # tongues inside the USB-C ports
    t = slab('Tongue', 0.7, w, 0.07, 0.03, DARK, base, (x+(0.5 if x < 0 else -0.5), y, 0.645), b=0.01, n=3, seg=1); t.name = 'Tongue'
feet = [cyl('Foot', 0.75, 0.10, RUB, base, (sx*(W/2-2.6), sy*(D/2-2.6), -0.09), n=40, b=0.03) for sx in (-1, 1) for sy in (-1, 1)]
hinge = cyl('Hinge', 0.36, W-6.0, DARK, base, (-(W-6.0)/2, HY, H-0.02), axis='X', n=36, b=0.04)
well = slab('Well', KW+0.02, 6*U+0.02, 0.02, 0.40, DARK, base, (0, (KY0+KY1)/2, H-0.195), b=0.004, n=8, seg=1)

# ---------------------------------------------------------------- keys
ROWS = [
    [('esc', 1.5)]+[(f'F{i}', 1) for i in range(1, 13)]+[('touch', 1)],
    [(c, 1) for c in '`1234567890-=']+[('delete', 1.5)],
    [('tab', 1.5)]+[(c, 1) for c in 'QWERTYUIOP[]\\'],
    [('caps', 1.75)]+[(c, 1) for c in "ASDFGHJKL;'"]+[('return', 1.75)],
    [('shiftL', 2.25)]+[(c, 1) for c in 'ZXCVBNM,./']+[('shiftR', 2.25)],
    [('fn', 1), ('ctrl', 1), ('optL', 1), ('cmdL', 1.25), ('space', 5), ('cmdR', 1.25), ('optR', 1), ('left', 1), ('updown', 1), ('right', 1)],
]
keyinfo = []; GAP = U-CAP; Z0 = H-0.17; KH = 0.27
def keycap(name, w, d, x, y):
    """Shallow dished cap: skirt, rolled edge, and a top that dips toward the middle."""
    R = 0.24; n = 5; rs = [(0.055, 0.0), (0.015, 0.06), (0.0, 0.15), (0.0, KH-0.07), (0.022, KH-0.025), (0.07, KH-0.004), (0.13, KH)]
    rings = [(rrect(w-2*i, d-2*i, max(R-i*0.6, 0.05), n), z) for i, z in rs]
    for f, dz in ((0.72, 0.012), (0.42, 0.020), (0.14, 0.023)): rings.append(([(px*f, py*f) for px, py in rrect(w-0.26, d-0.26, 0.16, n)], KH-dz))
    o = loft(name, rings, CAPM, None, (x, y, Z0), cap=(False, True)); return o
keys = []
for r, row in enumerate(ROWS):
    x = -KW/2; y = KY1-(r+0.5)*U
    for name, u in row:
        w = u*U-GAP; cx = x+u*U/2
        parts = [(name, w, CAP, y)] if name not in ('left', 'right', 'updown') else ([(name, w, CAP/2-0.05, y-CAP/4-0.02)] if name != 'updown' else [('up', w, CAP/2-0.05, y+CAP/4+0.02), ('down', w, CAP/2-0.05, y-CAP/4-0.02)])
        for nm, kw, kd, ky in parts:
            keys.append(keycap('K_'+nm, kw, kd, cx, ky)); keyinfo.append(dict(id=nm, x=round(cx, 4), y=round(ky, 4), w=round(kw, 4), d=round(kd, 4)))
        x += u*U
tid = cyl('TouchRing', 0.52, 0.02, BEZ, base, (KW/2-U/2, KY1-U/2, Z0+KH-0.022), n=40, b=0.006)

# ---------------------------------------------------------------- trackpad, as a stack that can come apart
pad = empty('Pad', (0, PY, H-0.012))                    # origin: middle of the glass surface
pg = slab('Pad_Glass', PW, PD, 0.12, 0.58, GLASS, pad, (0, 0, -0.12), b=0.022, n=14, seg=3)
pf = slab('Pad_Film', PW-0.16, PD-0.16, 0.012, 0.52, FILM, pad, (0, 0, -0.142), b=0.002, n=12, seg=1)
ps = slab('Pad_Sensor', PW-0.20, PD-0.20, 0.06, 0.50, PCB, pad, (0, 0, -0.215), b=0.008, n=10, seg=2)
sx = []
for i, (x, y, w, h, t) in enumerate(((-2.2, -1.2, 1.3, 1.3, 0.09), (0.1, -1.0, 0.8, 0.8, 0.07), (1.6, -1.35, 0.5, 0.9, 0.07), (-4.2, 1.6, 0.6, 0.4, 0.05), (4.3, 1.4, 0.6, 0.4, 0.05), (2.9, 0.4, 0.42, 0.42, 0.06))):
    sx.append(slab('chip', w, h, t, 0.04, CHIP, pad, (x, y, -0.215-t), b=0.012, n=3, seg=1))
for i in range(26): sx.append(slab('smd', 0.16, 0.08, 0.05, 0.01, GOLD if i % 3 else CHIP, pad, (-3.6+(i % 13)*0.62, -2.35 if i < 13 else 0.62, -0.215-0.05), b=0.008, n=2, seg=1))
bm = bmesh.new(); prev = None                            # the ribbon cable, curling under
for i in range(25):
    t = i/24; yy = 2.0+t*2.6; zz = -0.24-0.55*(t*t*(3-2*t)); a = bm.verts.new((3.2, yy, zz)); b = bm.verts.new((5.0, yy, zz))
    if prev: bm.faces.new((prev[0], prev[1], b, a))
    prev = (a, b)
fx = obj('flex', bm, FLEX, pad); so = fx.modifiers.new('s', 'SOLIDIFY'); so.thickness = 0.02; apply_mods(fx)
fr = slab('Pad_Frame', PW-0.9, PD-1.0, 0.09, 0.5, STEEL, pad, (0, 0, -0.33), b=0.012, n=8, seg=1)
cs = [slab('c', 2.7, 1.9, 1, 0.3, None, pad, (x, y, -0.8), b=0.001, n=6, seg=1) for x, y in ((-3.9, 1.5), (-3.9, -1.5), (3.9, 1.5), (3.9, -1.5))]
for c in cs: bake_xform(c)
bake_xform_f = fr; cut(fr, *cs); micro(fr, 0.012, 1)
screws = []
for x in (-5.75, -1.9, 1.9, 5.75):
    for y in (-3.2, 3.2):
        s = cyl('screw', 0.19, 0.09, STEEL, pad, (x, y, -0.25), n=24, b=0.02); h = cyl('sl', 0.085, 0.2, None, pad, (x, y, -0.20), n=6)
        bake_xform(s); bake_xform(h); cut(s, h); screws.append(s)
springs = [slab('spring', 1.0, 0.34, 0.05, 0.16, GOLD, pad, (sx_*(PW/2-0.75), sy_*(PD/2-1.3), -0.38), b=0.012, n=5, seg=1) for sx_ in (-1, 1) for sy_ in (-1, 1)]
hx = [slab('Pad_Haptic', 4.6, 2.5, 0.20, 0.25, STEEL, pad, (0, 0, -0.60), b=0.03, n=6, seg=2)]
for x in (-1.45, 0, 1.45):                              # three wound copper coils
    for turn in range(5):
        rr = 0.18+turn*0.075; o = rrect(1.20-0.75+turn*0.15, 2.0-0.75+turn*0.15, rr, 8, 2.0); bm = bmesh.new(); ring = []
        for i, (px, py) in enumerate(o):
            q = o[(i+1) % len(o)]; p = o[i-1]; tx, ty = q[0]-p[0], q[1]-p[1]; L = math.hypot(tx, ty) or 1; nx, ny = ty/L, -tx/L
            ring.append([bm.verts.new((px+nx*0.033*math.cos(a), py+ny*0.033*math.cos(a), 0.05*math.sin(a))) for a in (0, math.pi/3, 2*math.pi/3, math.pi, 4*math.pi/3, 5*math.pi/3)])
        for i in range(len(ring)):
            A, B = ring[i], ring[(i+1) % len(ring)]
            for k in range(6): bm.faces.new((A[k], A[(k+1) % 6], B[(k+1) % 6], B[k]))
        hx.append(obj('coil', bm, COPPER, pad, (x, 0, -0.36)))
    hx.append(slab('mag', 0.26, 1.05, 0.07, 0.05, CHIP, pad, (x, 0, -0.41), b=0.012, n=3, seg=1))
for o in list(col.objects):
    if o.parent == pad and o.type == 'MESH':            # keep parts in pad space, no leftover transforms
        o.data.transform(Matrix.Translation(o.location)); o.location = (0, 0, 0)
ps = join('Pad_Sensor', [ps]+sx+[fx]); fr = join('Pad_Frame', [fr]+screws+springs); hx = join('Pad_Haptic', hx)
floor = slab('PadFloor', PW, PD, 0.02, 0.55, DARK, base, (0, PY, H-0.595), b=0.002, n=8, seg=1)

# ---------------------------------------------------------------- lid, built closed (screen down), origin on the hinge
lid = empty('Lid', (0, HY, HZ))
def L(x, y, z): return (x, y-HY, z-HZ)
ly = -D/2+LD/2+0.02
rings = []
for ins, z in ((0.05, 0.0), (0.012, 0.012), (0, 0.045), (0, LH-0.20), (0.02, LH-0.115), (0.075, LH-0.05), (0.17, LH-0.012), (0.30, LH)): rings.append((rrect(W-2*ins, LD-2*ins, CR-ins*0.6, 14), z))
shell = loft('Shell', rings, ALU, lid, L(0, ly, H+0.045))
rc = slab('c', W-0.36, LD-0.36, 0.5, CR-0.18, None, loc=(0, 0, 0), b=0.001, n=12, seg=1); rc.parent = lid; rc.location = L(0, ly, H+0.045-0.5+0.05); cut(shell, rc)
SW, SH = 29.9, 18.69; sy = ly+0.42
bez = slab('Bezel', W-0.40, LD-0.40, 0.045, CR-0.2, BEZ, lid, L(0, ly, H+0.052), b=0.008, n=12, seg=1)
gas = slab('Gasket', W-0.20, LD-0.20, 0.03, CR-0.1, RUB, lid, L(0, ly, H+0.066), b=0.006, n=12, seg=1)
o = rrect(SW, SH, 0.42, 8); bm = bmesh.new(); uv = bm.loops.layers.uv.new('UVMap'); f = bm.faces.new([bm.verts.new((x, y, 0)) for x, y in reversed(o)])
for l in f.loops: l[uv].uv = (l.vert.co.x/SW+0.5, 0.5-l.vert.co.y/SH)
screen = obj('Screen', bm, SCR, lid, L(0, ly-0.18, H+0.0495), smooth=False)
cam = cyl('Camera', 0.10, 0.004, LENS, lid, L(0, -D/2+0.50, H+0.0475), n=24)
bar = slab('LidBar', W-6.4, 0.62, 0.34, 0.16, DARK, lid, L(0, D/2-0.42, H+0.0), b=0.05, n=4, seg=2)
mk = slab('MarkPlate', 3.6, 3.6, 0.002, 0.9, BEZ, lid, L(0, ly, H+0.045+LH), b=0.0005, n=10, seg=1)

# ---------------------------------------------------------------- planar UVs the page draws on
def planar(o, x0, x1, y0, y1, name='UVMap'):
    me = o.data; uvl = me.uv_layers.get(name) or me.uv_layers.new(name=name)
    for p in me.polygons:
        for li in p.loop_indices:
            c = o.matrix_basis @ me.vertices[me.loops[li].vertex_index].co; uvl.data[li].uv = ((c.x-x0)/(x1-x0), (c.y-y0)/(y1-y0))
for k in keys: planar(k, -KW/2, KW/2, KY0, KY1)
planar(pg, -PW/2, PW/2, -PD/2, PD/2); planar(pf, -PW/2, PW/2, -PD/2, PD/2); planar(ps, -PW/2, PW/2, -PD/2, PD/2); planar(mk, -1.8, 1.8, ly-HY-1.8, ly-HY+1.8)

movers = {'K_optR', 'K_shiftR'}                         # these two press on their own
rest = join('Keys', [k for k in keys if k.name not in movers]); rest.parent = base
for k in keys_left if (keys_left := [o for o in col.objects if o.name in movers]) else []: k.parent = base
bake_xform(rest)

# ---------------------------------------------------------------- light
OPEN = math.radians(112)
def lights_off():
    sc.world.use_nodes = True; bg = sc.world.node_tree.nodes['Background']; bg.inputs[1].default_value = 0; return bg
def cycles(spp):
    sc.render.engine = 'CYCLES'; p = bpy.context.preferences.addons['cycles'].preferences; p.compute_device_type = 'METAL'; p.get_devices()
    for d in p.devices: d.use = d.type == 'METAL'
    sc.cycles.device = 'GPU'; sc.cycles.samples = spp; sc.cycles.use_denoising = True
bg = lights_off(); cycles(SPP)

if MODE == 'preview':
    lid.rotation_euler = (-OPEN, 0, 0); bg.inputs[0].default_value = (0.45, 0.22, 0.7, 1); bg.inputs[1].default_value = 0.25
    def area(loc, tgt, size, power, c):
        l = bpy.data.lights.new('a', 'AREA'); l.size = size; l.energy = power; l.color = c; o = bpy.data.objects.new('a', l); o.location = loc; o.rotation_euler = (Vector(tgt)-Vector(loc)).to_track_quat('-Z', 'Y').to_euler(); col.objects.link(o)
    area((-30, 10, 40), (0, 0, 0), 25, 60000, (0.8, 0.6, 1)); area((35, -10, 25), (0, 0, 0), 12, 22000, (1, 0.45, 0.45))
    cd = bpy.data.cameras.new('c'); co = bpy.data.objects.new('c', cd); col.objects.link(co); sc.camera = co; sc.render.resolution_x, sc.render.resolution_y = 1200, 800; sc.view_settings.view_transform = 'AgX'
    for i, (loc, tgt, lens) in enumerate((((-26, -44, 34), (0, 0, 4), 45), ((13, -19, 9), (6, -5, 1), 45), ((-30, -8, 4), (-10, 2, 1), 45))):
        co.location = loc; co.rotation_euler = (Vector(tgt)-Vector(loc)).to_track_quat('-Z', 'Y').to_euler(); cd.lens = lens; sc.render.filepath = f'{OUT}/prev{i}.png'; bpy.ops.render.render(write_still=True)
    lid.hide_render = True
    for o in col.objects:
        if o.parent == base or o.parent == lid: o.hide_render = True
    for n, z in (('Pad_Glass', 6), ('Pad_Film', 4), ('Pad_Sensor', 2), ('Pad_Frame', 0), ('Pad_Haptic', -2)): bpy.data.objects[n].location.z = z
    co.location = (-12, -26, 14); co.rotation_euler = (Vector((0, PY, 3))-co.location).to_track_quat('-Z', 'Y').to_euler(); cd.lens = 45; sc.render.filepath = f'{OUT}/prev3.png'; bpy.ops.render.render(write_still=True)
    for n in ('Pad_Glass', 'Pad_Film'): bpy.data.objects[n].hide_render = True
    co.location = (-7, -20, -9); co.rotation_euler = (Vector((0, PY, 1))-co.location).to_track_quat('-Z', 'Y').to_euler(); sc.render.filepath = f'{OUT}/prev4.png'; bpy.ops.render.render(write_still=True)

if MODE == 'bake':
    import numpy as np
    # Body gets its own unwrapped map; caps, which are small, carry the same light on their vertices.
    activate(body); bl = body.data.uv_layers.new(name='UVMap'); body.data.uv_layers.active = bl
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004, scale_to_bounds=False); bpy.ops.object.mode_set(mode='OBJECT')
    RES = 2048; imgs = {}
    white = bpy.data.materials.new('white'); white.use_nodes = True; nt = white.node_tree; nt.nodes['Principled BSDF'].inputs['Base Color'].default_value = (0.8, 0.8, 0.8, 1); nt.nodes['Principled BSDF'].inputs['Roughness'].default_value = 1; nt.nodes['Principled BSDF'].inputs['Specular IOR Level'].default_value = 0
    tex = nt.nodes.new('ShaderNodeTexImage'); nt.nodes.active = tex
    targets = [body, rest]+[bpy.data.objects[n] for n in movers]; keep = {o.name: list(o.data.materials) for o in targets}
    for o in targets: o.data.materials.clear(); o.data.materials.append(white)
    sc.render.bake.margin = 12; sc.render.bake.use_pass_direct = sc.render.bake.use_pass_indirect = True; sc.render.bake.use_pass_color = False
    lid.rotation_euler = (-OPEN, 0, 0); bpy.context.view_layer.update()
    def emit(m, on): b = m.node_tree.nodes['Principled BSDF']; b.inputs['Emission Color'].default_value = (1, 1, 1, 1); b.inputs['Emission Strength'].default_value = on
    vert = {o.name: {} for o in targets}
    for ch, kind in (('ao', 'AO'), ('screen', 'DIFFUSE'), ('pad', 'DIFFUSE')):
        emit(SCR, 3.0 if ch == 'screen' else 0); emit(GLASS, 4.0 if ch == 'pad' else 0)
        im = bpy.data.images.new(ch, RES, RES, float_buffer=True, is_data=True); tex.image = im
        lid.hide_render = False
        for o in lid.children: o.hide_render = (ch != 'screen')
        kw = dict(type=kind, use_clear=True); 
        activate(body); sc.render.bake.target = 'IMAGE_TEXTURES'; bpy.ops.object.bake(**kw)
        a = np.empty(RES*RES*4, np.float32); im.pixels.foreach_get(a); imgs[ch] = a.reshape(RES, RES, 4)[..., 0].copy()
        for o in targets[1:]:
            ca = o.data.color_attributes.new(name=ch, type='FLOAT_COLOR', domain='POINT'); o.data.color_attributes.active_color = ca; activate(o); sc.render.bake.target = 'VERTEX_COLORS'; bpy.ops.object.bake(**kw)
            v = np.empty(len(o.data.vertices)*4, np.float32); ca.data.foreach_get('color', v); vert[o.name][ch] = v.reshape(-1, 4)[:, 0].copy(); o.data.color_attributes.remove(o.data.color_attributes[ch])
        print('RESULT baked', ch, float(imgs[ch].max()), float(np.percentile(imgs[ch], 99)), flush=True)
    sc_ = {c: float(np.percentile(imgs[c][imgs[c] > 0.001], 99.5)) if c != 'ao' else 1.0 for c in imgs}
    out = np.zeros((RES, RES, 4), np.float32); out[..., 3] = 1
    for i, c in enumerate(('ao', 'screen', 'pad')): out[..., i] = np.clip(imgs[c]/sc_[c], 0, 1)**(1/2.2 if i else 1)   # stored with a 2.2 curve so dim light keeps its steps
    im = bpy.data.images.new('light', RES, RES, is_data=True); im.pixels.foreach_set(out.ravel()); im.filepath_raw = f'{OUT}/light.png'; im.file_format = 'PNG'; im.save()
    for o in targets:
        o.data.materials.clear(); [o.data.materials.append(m) for m in keep[o.name]]
        if o is not body:
            ca = o.data.color_attributes.new(name='Light', type='FLOAT_COLOR', domain='POINT'); n = len(o.data.vertices); q = np.ones((n, 4), np.float32)
            for i, c in enumerate(('ao', 'screen', 'pad')): q[:, i] = np.clip(vert[o.name][c]/sc_[c], 0, 1)
            ca.data.foreach_set('color', q.ravel()); o.data.color_attributes.active_color = ca
    lid.rotation_euler = (0, 0, 0)
    for o in lid.children: o.hide_render = False
    json.dump(dict(W=W, D=D, H=H, pad=dict(w=PW, d=PD, y=PY, z=H-0.012), keyboard=dict(x0=-KW/2, x1=KW/2, y0=KY0, y1=KY1), screen=dict(w=SW, h=SH), hinge=[HY, HZ], keys=keyinfo), open(f'{OUT}/keys.json', 'w'))
    for m in (SCR, GLASS): emit(m, 0)
    bpy.ops.wm.save_as_mainfile(filepath=f'{OUT}/laptop.blend')
    bpy.ops.export_scene.gltf(filepath=f'{OUT}/laptop.glb', export_format='GLB', export_yup=True, export_apply=True, export_materials='EXPORT', export_vertex_color='ACTIVE', export_all_vertex_colors=False, export_image_format='NONE', export_cameras=False, export_lights=False, export_animations=False)
tris = sum(sum(len(p.vertices)-2 for p in o.data.polygons) for o in col.objects if o.type == 'MESH')
print('RESULT ok', MODE, 'objects', len(col.objects), 'tris', tris, {o.name: len(o.data.polygons) for o in col.objects if o.type == 'MESH'}, flush=True)
