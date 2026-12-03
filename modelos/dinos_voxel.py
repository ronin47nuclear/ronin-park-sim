# Ronin Park Sim - dinosaurios voxel originales (Blender 5.3, por script).
# Uso (rutas ABSOLUTAS):
#   blender --background --python dinos_voxel.py -- <carpeta_glb> <carpeta_renders> [ids...]
# ids: trex raptor triceratops braquiosaurio pteranodon (sin ids = todos)
# Cada especie se arma en una grilla de voxels (x = adelante, y = lado, z = arriba),
# se mallan solo las caras visibles con fusion "greedy" por color y se exporta a GLB
# (mira hacia +Z de glTF = frente de modelo en Godot). Origen: centro de la base.
import bpy, sys, math, os

argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
OUT = argv[0] if len(argv) > 0 else os.path.dirname(os.path.abspath(__file__))
REN = argv[1] if len(argv) > 1 else os.path.join(OUT, 'renders')
IDS = argv[2:]
os.makedirs(OUT, exist_ok=True); os.makedirs(REN, exist_ok=True)

# ---------------------------------------------------------------- grilla
class Dino:
    def __init__(s, voxel, pal, period=4):
        s.v = {}; s.voxel = voxel; s.pal = pal; s.period = period
    def put(s, p, c, over=False):
        if over or p not in s.v: s.v[p] = c
    def skin(s, p, cz, r, mode):
        x, y, z = p
        h = ((x * 73856093) ^ (y * 19349663) ^ (z * 83492791)) & 1023
        if mode == 'body':
            rel = (z - cz) / max(r, 0.5)
            if rel < -0.4: return 'belly'
            if rel > -0.1 and math.floor((x + 0.5 * z) / s.period) % 3 == 0: return 'stripe'
        elif mode != 'plain':
            return mode
        return 'light' if h < 110 else 'dark' if h < 180 else 'base'
    def caps(s, a, b, ra, rb, mode='body', ry=1.0, rz=1.0, over=False):
        r = max(ra, rb)
        lo = [math.floor(min(a[i], b[i]) - r) - 1 for i in range(3)]
        hi = [math.ceil(max(a[i], b[i]) + r) + 1 for i in range(3)]
        d = [b[i] - a[i] for i in range(3)]; L2 = sum(k * k for k in d) or 1e-9
        for x in range(lo[0], hi[0] + 1):
            for y in range(lo[1], hi[1] + 1):
                for z in range(lo[2], hi[2] + 1):
                    q = (x - a[0], y - a[1], z - a[2])
                    t = max(0.0, min(1.0, sum(q[i] * d[i] for i in range(3)) / L2))
                    c = [a[i] + d[i] * t for i in range(3)]
                    rr = ra + (rb - ra) * t
                    dy = (y - c[1]) / ry; dz = (z - c[2]) / rz; dx = x - c[0]
                    if dx * dx + dy * dy + dz * dz <= rr * rr + 0.25:
                        s.put((x, y, z), s.skin((x, y, z), c[2], rr, mode), over)
    def chain(s, pts, mode='body', ry=1.0, rz=1.0, over=False):
        for (a, ra), (b, rb) in zip(pts, pts[1:]): s.caps(a, b, ra, rb, mode, ry, rz, over)
    def box(s, x0, x1, y0, y1, z0, z1, mode='plain', over=False):
        for x in range(x0, x1 + 1):
            for y in range(y0, y1 + 1):
                for z in range(z0, z1 + 1):
                    s.put((x, y, z), s.skin((x, y, z), 0, 1, mode), over)
    def mirror(s, fn):  # aplica fn(lado) con lado = +1 y -1
        for k in (1, -1): fn(k)
    def eye(s, x, y, z, big=False):
        k = 1 if y > 0 else -1
        s.put((x, y, z), 'eye', True); s.put((x + 1, y, z), 'pupil', True)
        if big: s.put((x, y, z + 1), 'eye', True); s.put((x + 1, y, z + 1), 'pupil', True)
        for dx in range(-1, 3): s.put((x + dx, y - k, z + (2 if big else 1)), 'stripe', True)

# ---------------------------------------------------------------- especies (diseño original)
def trex():
    d = Dino(0.18, dict(base=(0.30, 0.50, 0.20), light=(0.40, 0.60, 0.26), dark=(0.24, 0.42, 0.16),
                        stripe=(0.16, 0.30, 0.12), belly=(0.80, 0.73, 0.48), eye=(0.98, 0.78, 0.15),
                        pupil=(0.05, 0.05, 0.05), tooth=(0.96, 0.94, 0.86), mouth=(0.55, 0.12, 0.12),
                        claw=(0.25, 0.22, 0.18)), period=4)
    d.chain([((-4, 0, 26), 8), ((6, 0, 27), 9.5), ((12, 0, 29), 8)], ry=0.85)
    d.chain([((12, 0, 29), 7), ((18, 0, 33), 6)], ry=0.85)
    d.chain([((-4, 0, 27), 7.5), ((-18, 0, 26), 5), ((-30, 0, 24), 3), ((-40, 0, 22), 1.2)], ry=0.9)
    d.box(17, 29, -5, 5, 32, 39, 'plain')          # craneo
    d.box(26, 32, -4, 4, 32, 37, 'plain')          # hocico
    d.box(18, 30, -4, 4, 28, 30, 'belly')          # mandibula
    d.box(20, 31, -3, 3, 31, 31, 'mouth', True)    # boca
    for x in range(21, 32, 2):
        for y in (-3, 3): d.put((x, y, 31), 'tooth', True); d.put((x, y * 4 // 3, 31), 'tooth', True)
    d.eye(23, 6, 36, True); d.eye(23, -6, 36, True)
    d.put((31, 2, 37), 'stripe', True); d.put((31, -2, 37), 'stripe', True)  # narinas
    def pata(k):
        d.chain([((2, 6 * k, 25), 6), ((5, 7 * k, 14), 4.2)], 'plain')
        d.chain([((5, 7 * k, 14), 3.6), ((1, 7 * k, 4), 2.4)], 'plain')
        d.box(-2, 6, 7 * k - 3, 7 * k + 3, 0, 2, 'dark')
        for y in (-2, 0, 2): d.put((7, 7 * k + y, 0), 'claw', True); d.put((7, 7 * k + y, 1), 'claw', True)
        d.chain([((14, 5 * k, 24), 1.6), ((18, 6 * k, 20), 1.3)], 'plain')
        d.put((19, 6 * k, 19), 'claw', True); d.put((19, 6 * k, 18), 'claw', True)
    d.mirror(pata)
    return d

def raptor():
    d = Dino(0.075, dict(base=(0.82, 0.46, 0.15), light=(0.90, 0.56, 0.22), dark=(0.72, 0.38, 0.12),
                         stripe=(0.38, 0.19, 0.08), belly=(0.94, 0.84, 0.62), eye=(0.98, 0.85, 0.20),
                         pupil=(0.05, 0.05, 0.05), tooth=(0.96, 0.94, 0.86), claw=(0.22, 0.18, 0.15),
                         crest=(0.20, 0.45, 0.62)), period=2)
    d.chain([((-2, 0, 14), 4), ((8, 0, 16), 3.5)], ry=0.85)
    d.chain([((8, 0, 16), 2.6), ((12, 0, 21), 2.1)], ry=0.85)
    d.chain([((-2, 0, 14), 3.6), ((-12, 0, 15), 2), ((-24, 0, 16), 0.8)], ry=0.9)
    d.box(11, 18, -2, 2, 21, 24, 'plain'); d.box(17, 20, -1, 1, 21, 23, 'plain')
    d.box(12, 19, -1, 1, 20, 20, 'belly')
    for x in (14, 16, 18): d.put((x, 1, 20), 'tooth', True); d.put((x, -1, 20), 'tooth', True)
    d.eye(15, 3, 23); d.eye(15, -3, 23)
    def pata(k):
        d.chain([((1, 3 * k, 13), 2.6), ((3, 3 * k, 7), 1.8)], 'plain')
        d.chain([((3, 3 * k, 7), 1.4), ((-1, 3 * k, 2), 1.0), ((0, 3 * k, 0), 1.0)], 'plain')
        d.box(0, 4, 3 * k, 3 * k, 0, 0, 'dark')
        d.put((5, 3 * k, 0), 'claw', True); d.put((1, 3 * k, 1), 'claw', True); d.put((1, 3 * k, 2), 'claw', True)
        d.chain([((9, 2 * k, 14), 1.1), ((12, 3 * k, 11), 0.9)], 'plain')
        d.put((13, 3 * k, 10), 'claw', True)
    d.mirror(pata)
    return d

def triceratops():
    d = Dino(0.14, dict(base=(0.52, 0.38, 0.26), light=(0.60, 0.45, 0.31), dark=(0.45, 0.32, 0.22),
                        stripe=(0.35, 0.24, 0.16), belly=(0.72, 0.60, 0.44), eye=(0.95, 0.80, 0.30),
                        pupil=(0.05, 0.05, 0.05), horn=(0.93, 0.89, 0.76), beak=(0.30, 0.27, 0.24),
                        spot=(0.88, 0.74, 0.46), frill=(0.66, 0.42, 0.28)), period=4)
    d.chain([((-10, 0, 18), 10), ((10, 0, 19), 11)], ry=0.9)
    d.chain([((-14, 0, 18), 7), ((-28, 0, 13), 2.5), ((-34, 0, 11), 1)], ry=0.9)
    d.box(15, 27, -6, 6, 11, 21, 'plain'); d.box(26, 30, -4, 4, 11, 18, 'plain')
    d.box(30, 32, -2, 2, 11, 16, 'beak', True); d.box(27, 31, -3, 3, 10, 11, 'beak')
    for y in range(-13, 14):
        for z in range(12, 37):
            r = math.hypot(y, (z - 23) * 1.05)
            if r <= 12.5:
                col = 'spot' if r > 10.8 and (y + z) % 3 == 0 else 'stripe' if r > 10.8 else 'frill'
                for x in (15, 16): d.put((x - (1 if r > 8 else 0), y, z), col, True)
    d.eye(23, 7, 18); d.eye(23, -7, 18)
    d.mirror(lambda k: d.caps((24, 4 * k, 21), (34, 5 * k, 28), 1.7, 0.6, 'horn', over=True))
    d.caps((30, 0, 18), (32, 0, 22), 1.3, 0.5, 'horn', over=True)
    def pata(k):
        d.caps((10, 8 * k, 14), (12, 8 * k, 1), 4.2, 3.6, 'plain')
        d.caps((-8, 8 * k, 14), (-8, 8 * k, 1), 5, 4, 'plain')
        d.box(9, 15, 8 * k - 3, 8 * k + 3, 0, 1, 'beak'); d.box(-11, -5, 8 * k - 3, 8 * k + 3, 0, 1, 'beak')
    d.mirror(pata)
    return d

def braquiosaurio():
    d = Dino(0.25, dict(base=(0.60, 0.72, 0.50), light=(0.68, 0.79, 0.57), dark=(0.54, 0.65, 0.45),
                        stripe=(0.45, 0.57, 0.38), belly=(0.88, 0.84, 0.66), eye=(0.20, 0.16, 0.10),
                        pupil=(0.04, 0.04, 0.04), nail=(0.42, 0.40, 0.34)), period=5)
    d.chain([((-6, 0, 22), 9), ((8, 0, 25), 10)], ry=0.85)
    d.chain([((10, 0, 28), 6), ((16, 0, 42), 4.2), ((20, 0, 58), 3)], ry=0.9)
    d.chain([((-12, 0, 22), 6.5), ((-26, 0, 17), 3.2), ((-42, 0, 11), 1)], ry=0.9)
    d.box(18, 26, -2, 2, 57, 60, 'plain'); d.box(19, 25, -2, 2, 56, 56, 'belly')
    d.box(20, 23, -2, 2, 61, 62, 'stripe')            # domo nasal
    d.eye(22, 3, 59); d.eye(22, -3, 59)
    def pata(k):
        d.caps((8, 6 * k, 20), (9, 6 * k, 1), 4.2, 3.4, 'plain')
        d.caps((-6, 6 * k, 18), (-6, 6 * k, 1), 4.6, 3.8, 'plain')
        for x0 in (9, -6):
            d.box(x0 - 3, x0 + 3, 6 * k - 3, 6 * k + 3, 0, 1, 'plain')
            for y in (-2, 0, 2): d.put((x0 + 4, 6 * k + y, 0), 'nail', True)
    d.mirror(pata)
    return d

def pteranodon():
    d = Dino(0.1, dict(base=(0.46, 0.44, 0.43), light=(0.54, 0.52, 0.50), dark=(0.38, 0.36, 0.35),
                       stripe=(0.30, 0.29, 0.28), belly=(0.70, 0.67, 0.62), eye=(0.98, 0.82, 0.20),
                       pupil=(0.05, 0.05, 0.05), wing=(0.88, 0.47, 0.16), vein=(0.70, 0.33, 0.10),
                       beak=(0.92, 0.66, 0.22), crest=(0.80, 0.28, 0.14), bone=(0.36, 0.33, 0.31)), period=3)
    d.chain([((-5, 0, 10), 2.6), ((4, 0, 10.5), 2.6)], ry=0.9)
    d.chain([((4, 0, 11), 1.8), ((7, 0, 12.5), 1.6)], 'plain')
    d.caps((6, 0, 13), (17, 0, 11.5), 1.7, 0.4, 'beak', over=True)
    d.caps((7, 0, 14), (-1, 0, 18), 1.3, 0.3, 'crest', over=True)
    d.eye(7, 2, 14); d.eye(7, -2, 14)
    def ala(k):
        for ay in range(2, 31):
            fx = 3 - (ay - 2) * 0.16
            bx = -9 + (ay - 2) * 0.25 - 3 * math.sin(math.pi * (ay - 2) / 28)
            z = 10 + round((ay - 2) * 0.12)
            for x in range(math.floor(bx), math.ceil(fx) + 1):
                col = 'bone' if x >= math.ceil(fx) else 'vein' if (ay % 7 == 0 or x == math.floor(bx)) else 'wing'
                d.put((x, ay * k, z), col, True)
        d.chain([((-4, 2 * k, 9), 0.9), ((-9, 3 * k, 8), 0.7)], 'plain')
    d.mirror(ala)
    return d

ESPECIES = dict(trex=trex, raptor=raptor, triceratops=triceratops, braquiosaurio=braquiosaurio, pteranodon=pteranodon)

# ---------------------------------------------------------------- malla greedy
DIRS = [(0, 1), (0, -1), (1, 1), (1, -1), (2, 1), (2, -1)]
def mallar(d, nombre):
    caras = {}
    for p, c in d.v.items():
        for a, sg in DIRS:
            n = list(p); n[a] += sg
            if tuple(n) in d.v: continue
            u, w = [i for i in range(3) if i != a]
            caras.setdefault((a, sg, p[a] + (1 if sg > 0 else 0)), {})[(p[u], p[w])] = c
    verts, faces, mats = [], [], []
    colores = sorted(set(d.v.values())); idx = {c: i for i, c in enumerate(colores)}
    for (a, sg, layer), cel in caras.items():
        u, w = [i for i in range(3) if i != a]
        hecho = set()
        for (cu, cw) in sorted(cel):
            if (cu, cw) in hecho: continue
            col = cel[(cu, cw)]; W = 1
            while (cu + W, cw) in cel and cel[(cu + W, cw)] == col and (cu + W, cw) not in hecho: W += 1
            H = 1
            while all((cu + i, cw + H) in cel and cel[(cu + i, cw + H)] == col and (cu + i, cw + H) not in hecho for i in range(W)): H += 1
            for i in range(W):
                for j in range(H): hecho.add((cu + i, cw + j))
            q = []
            for du, dw in ((0, 0), (W, 0), (W, H), (0, H)):
                v = [0, 0, 0]; v[a] = layer; v[u] = cu + du; v[w] = cw + dw; q.append(v)
            e1 = [q[1][i] - q[0][i] for i in range(3)]; e2 = [q[3][i] - q[0][i] for i in range(3)]
            nrm = [e1[1] * e2[2] - e1[2] * e2[1], e1[2] * e2[0] - e1[0] * e2[2], e1[0] * e2[1] - e1[1] * e2[0]]
            if nrm[a] * sg < 0: q.reverse()
            b = len(verts); verts += q; faces.append((b, b + 1, b + 2, b + 3)); mats.append(idx[col])
    xs = [v[0] for v in verts]; ys = [v[1] for v in verts]; zs = [v[2] for v in verts]
    cx, cy, z0 = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2, min(zs)
    s = d.voxel
    # local (x adelante, y izq) -> Blender: adelante = -Y  (glTF +Z, frente de modelo en Godot)
    bv = [((v[1] - cy) * s, -(v[0] - cx) * s, (v[2] - z0) * s) for v in verts]
    me = bpy.data.meshes.new(nombre); me.from_pydata(bv, [], faces); me.update()
    for c in colores:
        m = bpy.data.materials.new(f'{nombre}_{c}')
        m.use_nodes = True
        bs = m.node_tree.nodes.get('Principled BSDF')
        r, g, b_ = d.pal[c]
        bs.inputs['Base Color'].default_value = (r ** 2.2, g ** 2.2, b_ ** 2.2, 1)
        bs.inputs['Roughness'].default_value = 0.85
        m.diffuse_color = (r ** 2.2, g ** 2.2, b_ ** 2.2, 1)
        me.materials.append(m)
    for poly, mi in zip(me.polygons, mats): poly.material_index = mi
    ob = bpy.data.objects.new(nombre, me); bpy.context.scene.collection.objects.link(ob)
    return ob, len(faces) * 2

# ---------------------------------------------------------------- escena y render
def limpiar():
    for o in list(bpy.data.objects): bpy.data.objects.remove(o, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.materials, bpy.data.lights, bpy.data.cameras):
        for x in list(coll): coll.remove(x)

def render(ob, ruta):
    esc = bpy.context.scene
    esc.render.engine = 'CYCLES'; esc.cycles.device = 'CPU'; esc.cycles.samples = 24
    esc.render.resolution_x, esc.render.resolution_y = 900, 700
    esc.view_settings.view_transform = 'Standard'
    w = bpy.data.worlds.get('fondo') or bpy.data.worlds.new('fondo'); w.use_nodes = True; esc.world = w
    bg = w.node_tree.nodes.get('Background'); bg.inputs[0].default_value = (0.62, 0.78, 0.92, 1); bg.inputs[1].default_value = 0.9
    dims = ob.dimensions; R = max(dims) * 0.62
    pm = bpy.data.meshes.new('piso'); pm.from_pydata([(-R*2, -R*2, 0), (R*2, -R*2, 0), (R*2, R*2, 0), (-R*2, R*2, 0)], [], [(0, 1, 2, 3)])
    piso = bpy.data.objects.new('piso', pm); esc.collection.objects.link(piso)
    mp = bpy.data.materials.new('pasto'); mp.use_nodes = True
    mp.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (0.20, 0.42, 0.10, 1); pm.materials.append(mp)
    if ob.name.startswith('pteranodon'): piso.location.z = -dims.z * 1.2
    sl = bpy.data.lights.new('sol', 'SUN'); sl.energy = 3.2; sl.angle = 0.2
    so = bpy.data.objects.new('sol', sl); esc.collection.objects.link(so); so.rotation_euler = (math.radians(50), 0, math.radians(-35))
    cd = bpy.data.cameras.new('cam'); cd.type = 'ORTHO'; cd.ortho_scale = max(dims.x, dims.y, dims.z) * 1.35
    cam = bpy.data.objects.new('cam', cd); esc.collection.objects.link(cam); esc.camera = cam
    # vista 3/4 desde adelante-izquierda, como en las laminas
    ang, el, dist = math.radians(-50), math.radians(30), max(dims) * 4
    cz = dims.z * 0.45
    cam.location = (dist * math.cos(el) * math.sin(ang) * -1, -dist * math.cos(el) * math.cos(ang), cz + dist * math.sin(el))
    dx, dy, dz = -cam.location.x, -cam.location.y, cz - cam.location.z
    cam.rotation_euler = (math.atan2(math.hypot(dx, dy), -dz), 0, math.atan2(dy, dx) - math.pi / 2)
    esc.render.filepath = ruta; bpy.ops.render.render(write_still=True)

info = []
for nid, fn in ESPECIES.items():
    if IDS and nid not in IDS: continue
    limpiar()
    ob, tris = mallar(fn(), nid)
    bpy.ops.object.select_all(action='DESELECT'); ob.select_set(True); bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, nid + '.glb'), export_format='GLB', use_selection=True, export_apply=True, export_yup=True)
    render(ob, os.path.join(REN, nid + '.png'))
    info.append(f'{nid}: {tris} tris, {ob.dimensions.x:.1f} x {ob.dimensions.y:.1f} x {ob.dimensions.z:.1f} m')
print('\n'.join(['DINOS'] + info))
