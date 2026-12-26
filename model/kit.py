"""Sizes, materials and shape tools shared by the models on the website. 1 unit = 1 cm. Blender's -Y is the front of the machine."""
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
def sweep(name, pts, w, h, m, parent=None, loc=(0, 0, 0), n=12, k=2.0):
    """A bar with an oval or boxy section following points in space. w is across, h is up."""
    bm = bmesh.new(); vs = []
    for i, p in enumerate(pts):
        a, b = pts[max(i-1, 0)], pts[min(i+1, len(pts)-1)]; tx, ty = b[0]-a[0], b[1]-a[1]; L = math.hypot(tx, ty) or 1; nx, ny = ty/L, -tx/L; ring = []
        for j in range(n):
            t = math.tau*j/n; c, s = math.cos(t), math.sin(t); u = math.copysign(abs(c)**(2/k), c)*w/2; v = math.copysign(abs(s)**(2/k), s)*h/2; ring.append(bm.verts.new((p[0]+nx*u, p[1]+ny*u, p[2]+v)))
        vs.append(ring)
    for a, b in zip(vs, vs[1:]):
        for j in range(n): bm.faces.new((a[j], a[(j+1) % n], b[(j+1) % n], b[j]))
    bm.faces.new(list(reversed(vs[0]))); bm.faces.new(vs[-1]); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); return obj(name, bm, m, parent, loc)
def curve(*p, n=24):
    """Points along a smooth line through p (Catmull-Rom)."""
    p = [Vector(q) for q in p]; p = [2*p[0]-p[1]]+p+[2*p[-1]-p[-2]]; out = []
    for i in range(1, len(p)-2):
        a, b, c, d = p[i-1:i+3]
        for j in range(n): t = j/n; out.append(tuple(0.5*(2*b+(c-a)*t+(2*a-5*b+4*c-d)*t*t+(3*b-a-3*c+d)*t**3)))
    return out+[tuple(p[-2])]
def planar(o, x0, x1, y0, y1, name='UVMap'):
    """Flat UVs seen from above, for faces the page draws on."""
    me = o.data; uvl = me.uv_layers.get(name) or me.uv_layers.new(name=name)
    for p in me.polygons:
        for li in p.loop_indices:
            c = o.matrix_basis @ me.vertices[me.loops[li].vertex_index].co; uvl.data[li].uv = ((c.x-x0)/(x1-x0), (c.y-y0)/(y1-y0))

# ---------------------------------------------------------------- light
def lights_off():
    sc.world.use_nodes = True; bg = sc.world.node_tree.nodes['Background']; bg.inputs[1].default_value = 0; return bg
def cycles(spp):
    sc.render.engine = 'CYCLES'; p = bpy.context.preferences.addons['cycles'].preferences; p.compute_device_type = 'METAL'; p.get_devices()
    for d in p.devices: d.use = d.type == 'METAL'
    sc.cycles.device = 'GPU'; sc.cycles.samples = spp; sc.cycles.use_denoising = True
def area(loc, tgt, size, power, c):
    l = bpy.data.lights.new('a', 'AREA'); l.size = size; l.energy = power; l.color = c; o = bpy.data.objects.new('a', l); o.location = loc; o.rotation_euler = (Vector(tgt)-Vector(loc)).to_track_quat('-Z', 'Y').to_euler(); col.objects.link(o)
