"""Shop art for Crumble Cup. v/bin/python art.py <name> [draft]
Cups copy the default sprite's camera (rim 266x76 px at 270,82 in 681x486), so the game needs one set of numbers."""
import bpy, math, random, sys, os
from mathutils import Vector
HERE = os.path.dirname(os.path.abspath(__file__))
NAME = sys.argv[1]; DRAFT = 'draft' in sys.argv
random.seed(7)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'
sc.render.threads_mode = 'FIXED'; sc.render.threads = 8
sc.cycles.samples = 40 if DRAFT else 100
sc.cycles.use_denoising = True; sc.cycles.denoiser = 'OPENIMAGEDENOISE'
sc.view_settings.view_transform = 'AgX'; sc.view_settings.look = 'AgX - Punchy'; sc.view_settings.exposure = 0 if NAME.startswith('room') else .75
sc.render.image_settings.file_format = 'PNG'; sc.render.image_settings.color_mode = 'RGBA'

def rgb(h):
    h = h.lstrip('#'); c = [int(h[i:i+2], 16)/255 for i in (0, 2, 4)]
    return tuple(v/12.92 if v <= .04045 else ((v+.055)/1.055)**2.4 for v in c)+(1,)

def mat(color='#ffffff', rough=.4, metal=0, sss=0, coat=0, trans=0, ior=1.45, bump=None, mix=None, tex=None, emit=0, sheen=0):
    """bump=(scale, strength[, 'noise'|'voronoi']); mix=(color2, scale, lo, hi)"""
    m = bpy.data.materials.new('m'); m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links; b = n['Principled BSDF']
    b.inputs['Base Color'].default_value = rgb(color); b.inputs['Roughness'].default_value = rough
    b.inputs['Metallic'].default_value = metal; b.inputs['Coat Weight'].default_value = coat; b.inputs['Coat Roughness'].default_value = .06
    b.inputs['Transmission Weight'].default_value = trans; b.inputs['IOR'].default_value = ior
    b.inputs['Sheen Weight'].default_value = sheen
    if sss: b.inputs['Subsurface Weight'].default_value = sss; b.inputs['Subsurface Radius'].default_value = (.12, .06, .03)
    if emit: b.inputs['Emission Color'].default_value = rgb(color); b.inputs['Emission Strength'].default_value = emit
    co = n.new('ShaderNodeTexCoord')
    if mix:
        t = n.new('ShaderNodeTexNoise'); t.inputs['Scale'].default_value = mix[1]; t.inputs['Detail'].default_value = 8
        r = n.new('ShaderNodeValToRGB'); r.color_ramp.elements[0].position = mix[2]; r.color_ramp.elements[1].position = mix[3]
        r.color_ramp.elements[0].color = rgb(color); r.color_ramp.elements[1].color = rgb(mix[0])
        l.new(co.outputs['Object'], t.inputs['Vector']); l.new(t.outputs[0], r.inputs[0]); l.new(r.outputs[0], b.inputs['Base Color'])
    if tex:
        i = n.new('ShaderNodeTexImage'); i.image = bpy.data.images.load(tex); l.new(co.outputs['UV'], i.inputs['Vector']); l.new(i.outputs[0], b.inputs['Base Color'])
    if bump:
        kind = bump[2] if len(bump) > 2 else 'noise'
        t = n.new('ShaderNodeTexNoise' if kind == 'noise' else 'ShaderNodeTexVoronoi'); t.inputs['Scale'].default_value = bump[0]
        if kind == 'noise': t.inputs['Detail'].default_value = 6
        u = n.new('ShaderNodeBump'); u.inputs['Strength'].default_value = bump[1]; u.inputs['Distance'].default_value = .02
        l.new(co.outputs['Object'], t.inputs['Vector']); l.new(t.outputs[0], u.inputs['Height']); l.new(u.outputs[0], b.inputs['Normal'])
    m['b'] = b.name
    return m

def mesh(verts, faces, m, smooth=True, uvs=None):
    me = bpy.data.meshes.new('o'); me.from_pydata(verts, [], faces); me.update()
    if uvs:
        lay = me.uv_layers.new()
        for li, lp in enumerate(me.loops): lay.data[li].uv = uvs[lp.vertex_index]
    if smooth: me.polygons.foreach_set('use_smooth', [True]*len(me.polygons))
    o = bpy.data.objects.new('o', me); sc.collection.objects.link(o); o.data.materials.append(m); return o

def smooth_profile(p, n=10):
    """Catmull-Rom through (r,z) points."""
    q = [p[0]]+list(p)+[p[-1]]; out = []
    for i in range(1, len(q)-2):
        for k in range(n):
            t = k/n; a, b, c, d = q[i-1:i+3]
            out.append(tuple(.5*(2*b[j]+(c[j]-a[j])*t+(2*a[j]-5*b[j]+4*c[j]-d[j])*t*t+(3*b[j]-a[j]-3*c[j]+d[j])*t**3) for j in (0, 1)))
    return out+[p[-1]]

def lathe(prof, m, seg=160, wob=None, urep=1, closed=False):
    """Seam column is doubled so UVs wrap cleanly."""
    v, f, uv = [], [], []; L = [0]
    for i in range(1, len(prof)): L.append(L[-1]+math.dist(prof[i], prof[i-1]))
    for i, (r, z) in enumerate(prof):
        for s in range(seg+1):
            a = 2*math.pi*s/seg; k, dz = wob(a, i/len(prof), r, z) if wob else (1, 0)
            v.append((max(r, 1e-4)*k*math.cos(a), max(r, 1e-4)*k*math.sin(a), z+dz)); uv.append((s/seg*urep, L[i]/L[-1]))
    n = seg+1
    for i in range(len(prof)-1):
        for s in range(seg): f.append((i*n+s, i*n+s+1, (i+1)*n+s+1, (i+1)*n+s))
    o = mesh(v, f, m, uvs=uv); w = o.modifiers.new('w', 'WELD'); w.merge_threshold = 1e-5; return o

def tube(pts, r, m, closed=False, res=12, radii=None, flat=1):
    c = bpy.data.curves.new('c', 'CURVE'); c.dimensions = '3D'; c.bevel_depth = r; c.bevel_resolution = 8; c.resolution_u = res; c.use_fill_caps = True
    s = c.splines.new('NURBS'); s.points.add(len(pts)-1); s.use_cyclic_u = closed; s.use_endpoint_u = not closed; s.order_u = 4
    for i, p in enumerate(pts): s.points[i].co = (*p, 1); s.points[i].radius = radii[i] if radii else 1
    o = bpy.data.objects.new('t', c); sc.collection.objects.link(o); c.materials.append(m); o.scale.z = flat; return o

def ball(p, r, m, scale=(1, 1, 1), rot=None, seg=24):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=seg//2, radius=r, location=p); o = bpy.context.object
    o.scale = scale; o.rotation_euler = rot or (0, 0, 0); bpy.ops.object.shade_smooth(); o.data.materials.append(m); return o

def displace(o, scale, strength, sub=2, kind='CLOUDS'):
    if sub: s = o.modifiers.new('s', 'SUBSURF'); s.levels = s.render_levels = sub
    t = bpy.data.textures.new('t', kind)
    if kind == 'CLOUDS': t.noise_scale = scale; t.noise_depth = 4
    else: t.noise_scale = scale
    d = o.modifiers.new('d', 'DISPLACE'); d.texture = t; d.strength = strength; d.mid_level = .5; d.texture_coords = 'GLOBAL'; return o

def nugget(p, r, m, sq=(1, .8, .6)):
    """An irregular chopped piece."""
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=r, location=p); o = bpy.context.object
    for v in o.data.vertices: v.co *= random.uniform(.78, 1.12)
    o.scale = sq; o.rotation_euler = [random.uniform(0, 6) for _ in 'xyz']; o.data.materials.append(m)
    b = o.modifiers.new('b', 'BEVEL'); b.width = r*.12; b.segments = 2; return o

def leaf(center, size, m, zf, n=1):
    """Crumpled foil patches lying on the surface zf(x,y)."""
    for _ in range(n):
        cx = center[0]+random.uniform(-.1, .1); cy = center[1]+random.uniform(-.1, .1); N = 22; v, f = [], []
        ph = [random.uniform(0, 6) for _ in range(6)]
        for i in range(N+1):
            for j in range(N+1):
                u, w = i/N*2-1, j/N*2-1; a = math.atan2(w, u); edge = .8+.16*math.sin(2*a+ph[0])+.1*math.sin(5*a+ph[1])+.04*math.sin(11*a+ph[2])
                k = max(abs(u), abs(w)); rr = math.hypot(u, w) or 1; x, y = cx+u*k/rr*size*edge, cy+w*k/rr*size*edge
                z = zf(x, y)
                v.append((x, y, z+.01+.011*abs(math.sin(5*u+3*w+ph[3]))+.008*abs(math.sin(-4*u+7*w+ph[4]))+.004*abs(math.sin(15*u-9*w+ph[5]))))
        for i in range(N):
            for j in range(N): f.append((i*(N+1)+j, (i+1)*(N+1)+j, (i+1)*(N+1)+j+1, i*(N+1)+j+1))
        o = mesh(v, f, m); o.modifiers.new('s', 'SOLIDIFY').thickness = .004

def world(path, strength=1, rot=0):
    w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True; n, l = w.node_tree.nodes, w.node_tree.links
    e = n.new('ShaderNodeTexEnvironment'); e.image = bpy.data.images.load(path)
    co, mp = n.new('ShaderNodeTexCoord'), n.new('ShaderNodeMapping'); mp.inputs['Rotation'].default_value[2] = math.radians(rot)
    l.new(co.outputs['Generated'], mp.inputs[0]); l.new(mp.outputs[0], e.inputs[0]); l.new(e.outputs[0], n['Background'].inputs[0]); n['Background'].inputs[1].default_value = strength

def area(loc, target, size, power, color='#ffffff'):
    d = bpy.data.lights.new('a', 'AREA'); d.size = size; d.energy = power; d.color = rgb(color)[:3]
    o = bpy.data.objects.new('a', d); sc.collection.objects.link(o); o.location = loc; o.rotation_euler = (Vector(target)-Vector(loc)).to_track_quat('-Z', 'Y').to_euler(); return o

def camera(loc, target, ortho=None, lens=50):
    d = bpy.data.cameras.new('c'); o = bpy.data.objects.new('c', d); sc.collection.objects.link(o); sc.camera = o
    o.location = loc; o.rotation_euler = (Vector(target)-Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    if ortho: d.type = 'ORTHO'; d.ortho_scale = ortho
    else: d.lens = lens
    return o

def render(w, h):
    sc.render.resolution_x, sc.render.resolution_y = w, h; sc.render.resolution_percentage = 50 if DRAFT else 100
    sc.render.filepath = f'{HERE}/out/{NAME}.png'; bpy.ops.render.render(write_still=True)

GOLD = lambda: mat('#ffc445', .36, 1, bump=(9, .22))
SILVER = lambda: mat('#f6f8fa', .5, 1, bump=(8, .22))

# ---------------------------------------------------------------- cups
E = math.asin(76/266)
def cup_scene():
    sc.render.film_transparent = True; sc.cycles.film_transparent_glass = True
    world(HERE+'/hdri/studio.hdr', .7, 206)
    area((-5, -3, 4), (0, 0, -.6), 2.6, 420, '#fff0da'); area((4, -5, 2), (0, 0, -.6), 3, 90, '#ffe2bd'); 
    k = area((1, 6, 2), (0, 0, -.6), 3, 120); k.visible_glossy = False
    for o in sc.collection.objects:
        if o.type == 'LIGHT': o.data.energy *= .8
    # rim centre is world origin; image centre is (340.5,243) and the rim centre sits at (270,82), 1 unit = 266 px
    d = Vector((0, -math.cos(E), math.sin(E))); right = Vector((1, 0, 0)); up = Vector((0, math.sin(E), math.cos(E)))
    t = right*((340.5-270)/266)-up*((243-82)/266)
    camera(t+d*12, t, ortho=681/266)

def coffee(z=-.12, r=.97, a='#b5773c', b='#e6bd86', milk=True):
    m = bpy.data.materials.new('coffee'); m.use_nodes = True; n, l = m.node_tree.nodes, m.node_tree.links; p = n['Principled BSDF']
    p.inputs['Roughness'].default_value = .34; p.inputs['Specular IOR Level'].default_value = .25; p.inputs['Subsurface Weight'].default_value = .2; p.inputs['Subsurface Radius'].default_value = (.08, .05, .02)
    co = n.new('ShaderNodeTexCoord'); w = n.new('ShaderNodeTexWave'); w.wave_type = 'RINGS'; w.rings_direction = 'Z'; w.inputs['Scale'].default_value = 1.5; w.inputs['Distortion'].default_value = 11; w.inputs['Detail'].default_value = 3; w.inputs['Detail Scale'].default_value = .9
    r_ = n.new('ShaderNodeValToRGB'); r_.color_ramp.elements[0].color = rgb(a); r_.color_ramp.elements[1].color = rgb(b if milk else a); r_.color_ramp.elements[0].position = .25; r_.color_ramp.elements[1].position = 1
    l.new(co.outputs['Object'], w.inputs['Vector']); l.new(w.outputs[0], r_.inputs[0]); l.new(r_.outputs[0], p.inputs['Base Color'])
    lathe([(0, z), (r*.5, z), (r*.97, z), (r, z+.03)], m)
    foam = mat(b, .5, sss=.3)
    for _ in range(46):
        k = random.uniform(0, 6.28); ball((math.cos(k)*r*random.uniform(.9, .965), math.sin(k)*r*random.uniform(.9, .965), z+.004), random.uniform(.006, .018), foam, seg=10)

def handle(m, w=.105, flat=1.0, trim=None):
    pts = [(.93, 0, -.2), (1.06, 0, -.12), (1.25, 0, -.06), (1.40, 0, -.2), (1.41, 0, -.46), (1.29, 0, -.74), (1.08, 0, -.93), (.82, 0, -1.02), (.72, 0, -1.03)]
    return tube(pts, w, m, radii=[1.25, 1.05, .95, .92, .92, .92, .95, 1.1, 1.3])

BODY = [(.0, -1.40), (.38, -1.40), (.47, -1.43), (.5, -1.41), (.51, -1.36), (.66, -1.22), (.83, -.96), (.93, -.66), (.975, -.34), (.99, -.06), (.995, 0)]
INNER = [(.995, 0), (.985, .015), (.955, .008), (.945, -.05), (.93, -.34), (.88, -.7), (.7, -1.05), (0, -1.25)]

def cup_jade():
    cup_scene(); m = mat('#4d8f78', .13, coat=.8, mix=('#a9d3b8', 1.6, .3, .72))
    n, l = m.node_tree.nodes, m.node_tree.links; b = n['Principled BSDF']      # crackle lines in the glaze
    co = n.new('ShaderNodeTexCoord'); v = n.new('ShaderNodeTexVoronoi'); v.feature = 'DISTANCE_TO_EDGE'; v.inputs['Scale'].default_value = 7
    r = n.new('ShaderNodeValToRGB'); r.color_ramp.elements[0].color = rgb('#23483b'); r.color_ramp.elements[1].color = (1, 1, 1, 1); r.color_ramp.elements[1].position = .022
    old = b.inputs['Base Color'].links[0].from_socket; x = n.new('ShaderNodeMix'); x.data_type = 'RGBA'; x.blend_type = 'MULTIPLY'; x.inputs[0].default_value = .8
    l.new(co.outputs['Object'], v.inputs['Vector']); l.new(v.outputs[0], r.inputs[0]); l.new(old, x.inputs[6]); l.new(r.outputs[0], x.inputs[7]); l.new(x.outputs[2], b.inputs['Base Color'])
    lathe(smooth_profile(BODY), m); lathe(smooth_profile(INNER), m); handle(m); coffee()
    lathe([(1.0*math.cos(a)*.0+.972+.024*math.cos(a), .004+.018*math.sin(a)) for a in [i*math.pi/8 for i in range(17)]], mat('#6d4a2c', .4))

def cup_copper():
    cup_scene(); m = mat('#e98a55', .36, 1, mix=('#f6b184', 2.2, .3, .8), bump=(7.5, .6, 'voronoi')); sc.world.node_tree.nodes['Mapping'].inputs['Rotation'].default_value[2] = 3.6; sc.world.node_tree.nodes['Background'].inputs[1].default_value = 1
    p = [(0, -1.35), (.62, -1.35), (.7, -1.33), (.74, -1.24), (.82, -1.0), (.9, -.6), (.965, -.2), (.99, 0)]
    lathe(smooth_profile(p), m); lathe(smooth_profile(INNER), mat('#e8b48c', .18, 1))
    tube([(math.cos(a)*.985, math.sin(a)*.985, 0) for a in [i*math.pi/12 for i in range(24)]], .026, mat('#f0a070', .12, 1), closed=True)
    br = mat('#e7b04e', .16, 1); pts = [(.9, 0, -.24), (1.12, 0, -.16), (1.3, 0, -.2), (1.42, 0, -.42), (1.39, 0, -.7), (1.22, 0, -.95), (.98, 0, -1.06), (.8, 0, -1.08)]
    tube(pts, .085, br, radii=[1.3, 1, 1, 1, 1, 1, 1, 1.3]); coffee(a='#5c3015', b='#c98b4d')

def cup_kulhad():
    cup_scene(); m = mat('#a8542e', .82, bump=(26, .5), mix=('#cc7a4a', 3.2, .3, .75))
    p = [(0, -1.38), (.55, -1.38), (.6, -1.35), (.66, -1.12), (.76, -.8), (.87, -.42), (.93, -.24), (.92, -.17), (.985, -.06), (.995, 0)]
    w = lambda a, t, r, z: (1+.008*math.sin(3*a+1)+.007*math.sin(z*42), .008*math.sin(2*a))
    lathe(smooth_profile(p, 26), m, wob=w); lathe(smooth_profile(INNER), m)
    coffee(a='#b06a34', b='#dca56a')

def cup_glass():
    cup_scene(); sc.cycles.transmission_bounces = 16; sc.cycles.max_bounces = 20
    g = mat('#f4fbf8', .02, trans=1, ior=1.47)
    p = [(0, -1.37), (.6, -1.37), (.66, -1.35), (.68, -1.27), (.73, -.95), (.82, -.55), (.93, -.2), (.985, -.03), (.985, .012), (.955, .012), (.93, -.05), (.86, -.25), (.75, -.58), (.66, -.98), (.6, -1.18), (0, -1.2)]
    def rib(a, t, r, z):
        k = max(0, min(1, (-.3-z)/.12)) if t < .5 and z > -1.33 else 0
        return (1+.05*k*(abs(math.cos(6*a+.26))-.5), 0)
    lathe(smooth_profile(p, 12), g, seg=288, wob=rib)
    tea = mat('#b8692f', .3, sss=.5, mix=('#c9803f', 2, .2, .9))
    lathe(smooth_profile([(0, -1.185), (.585, -1.165), (.65, -.98), (.74, -.58), (.85, -.25), (.915, -.1)], 8), tea)
    coffee(z=-.1, r=.915, a='#b87038', b='#e2b27a')

def cup_chintz():
    cup_scene(); m = mat('#ffffff', .1, coat=1, tex=HERE+'/tex/chintz.jpg')
    lathe(smooth_profile(BODY), m, urep=2); w = mat('#f7f2e6', .1, coat=1); lathe(smooth_profile(INNER), w); handle(w); coffee()
    g = mat('#e8b24a', .15, 1)
    for r, z, k in ((.975, .004, .024), (.508, -1.385, .02)): tube([(math.cos(a)*r, math.sin(a)*r, z) for a in [i*math.pi/12 for i in range(24)]], k, g, closed=True)

# ---------------------------------------------------------------- sweets, unit radius, seen from above
def sweet_scene(tilt=0, scale=2.08, z=0):
    sc.render.film_transparent = True; world(HERE+'/hdri/studio.hdr', .75, 20)
    area((-3.5, 3, 5), (0, 0, 0), 2, 420, '#fff3e0'); area((4, -3, 4), (0, 0, 0), 3, 110, '#ffe7cc')
    t = math.radians(tilt); camera((0, -10*math.sin(t), z+10*math.cos(t)), (0, 0, z), ortho=scale)

def macaron(c, dark, cream, top=None):
    sweet_scene(38, 2.06); sh = mat(c, .46, sss=.25, bump=(34, .28), mix=None); ft = mat(dark, .75, sss=.3, bump=(22, .9))
    def shell(s):
        p = [(0, .56), (.4, .545), (.7, .47), (.88, .34), (.93, .22), (.9, .16)]
        lathe([(r, z*s) for r, z in smooth_profile(p)], sh)
        o = lathe([(r, z*s) for r, z in smooth_profile([(.86, .2), (.95, .19), (.985, .14), (.95, .09), (.8, .085)], 6)], ft, seg=220,
                  wob=lambda a, t, r, z: (1+.007*math.sin(31*a)+.008*math.sin(47*a+1)+random.uniform(-.009, .009), random.uniform(-.012, .012)))
    shell(1); shell(-1)
    lathe(smooth_profile([(0, .09), (.8, .09), (.9, .05), (.92, 0), (.9, -.05), (.8, -.09), (0, -.09)]), mat(cream, .35, sss=.4, bump=(8, .3)))
    zf = lambda x, y: .56-.2*max(0, math.hypot(x, y)-.2)**2-.02
    if top: top(zf)

def crumbs(cols, n, r, s):
    def f(zf):
        ms = [mat(c, .55, sss=.2) for c in cols]
        for _ in range(n):
            a, d = random.uniform(0, 6.28), r*math.sqrt(random.random()); x, y = d*math.cos(a), d*math.sin(a); nugget((x, y, zf(x, y)+s*.4), s*random.uniform(.6, 1.2), random.choice(ms))
    return f
def stripes(c):
    def f(zf):
        m = mat(c, .2, coat=.4)
        for k in range(5):
            y0 = -.5+k*.25; tube([(x/10*.72, y0+.12*x/10*(1 if k % 2 else -1), zf(x/10*.72, y0)+.012) for x in range(-9, 10, 3)], .028, m)
    return f

def donut(glaze, top, rough=.16, dough='#c98a45'):
    sweet_scene(14, 2.1, .1); R, r = .62, .36
    d = [(R+r*math.cos(a)*(1.02), r*.86*math.sin(a)) for a in [i*2*math.pi/48 for i in range(49)]]
    m = mat(dough, .62, sss=.25, bump=(30, .35), mix=('#e9bf80', 1.3, .42, .62)); o = lathe(d, m, seg=140, wob=lambda a, t, q, z: (1+.012*math.sin(3*a)+.01*math.sin(5*a+2), .012*math.sin(2*a+1)))
    ph = [random.uniform(0, 6) for _ in range(4)]
    v, f = [], []; S, T = 240, 40; rr = r+.035
    for i in range(S):
        a = 2*math.pi*i/S; lip = -.5+.13*math.sin(5*a+ph[0])+.09*math.sin(9*a+ph[1])+.05*math.sin(14*a+ph[2]); lip2 = -.45+.1*math.sin(4*a+ph[3])
        for j in range(T+1):
            t = -lip+(math.pi+lip+lip2)*j/T; e = min(j, T-j)/T; q = rr*(1 if e > .05 else .97+.6*e)+.016*math.sin(3*a+ph[1])*math.sin(t)
            v.append(((R+q*math.cos(t))*math.cos(a), (R+q*math.cos(t))*math.sin(a), q*.88*math.sin(t)))
    for i in range(S):
        for j in range(T): n = T+1; k = (i+1) % S; f.append((i*n+j, k*n+j, k*n+j+1, i*n+j+1))
    o = mesh(v, f, mat(glaze, rough, sss=.18, coat=.7, bump=(3, .06))); s = o.modifiers.new('s', 'SOLIDIFY'); s.thickness = .035; s.offset = -1
    zf = lambda x, y: math.sqrt(max(0, rr**2-(math.hypot(x, y)-R)**2))*.88
    top(zf, R)
def on_ring(R, w=.24): a = random.uniform(0, 6.28); d = R+random.uniform(-w, w); return d*math.cos(a), d*math.sin(a)
def sprinkles(cols, n=80):
    def f(zf, R):
        ms = [mat(c, .3, coat=.4) for c in cols]
        for _ in range(n):
            x, y = on_ring(R); t = random.uniform(0, 3.14); L = .05; z = zf(x, y)+.02
            tube([(x+math.cos(t)*L*k, y+math.sin(t)*L*k, z) for k in (-1, -.4, .4, 1)], .019, random.choice(ms), res=4)
    return f
def nuts(cols, n=60, s=.05):
    def f(zf, R):
        ms = [mat(c, .55, sss=.2) for c in cols]
        for _ in range(n): x, y = on_ring(R, .23); nugget((x, y, zf(x, y)+s*.35), s*random.uniform(.6, 1.25), random.choice(ms))
    return f
def drizzle(c):
    def f(zf, R):
        pts = []
        for i in range(400): a = i/400*2*math.pi; q = R+.26*math.asin(math.sin(17*a))/1.571; x, y = q*math.cos(a), q*math.sin(a); pts.append((x, y, zf(x, y)+.012))
        tube(pts, .024, mat(c, .2, coat=.5), closed=True)
    return f
def foil(m, spots, s):
    def f(zf, R=0):
        g = m()
        for a in range(spots): k = a/spots*6.28+.4; q = R or .3; leaf((q*math.cos(k), q*math.sin(k)), s, g, zf)
    return f

def ladoo(c1, c2, extra=None):
    sweet_scene(0, 2.1); ms = [mat(c, .3, sss=.4, coat=.5) for c in (c1, c2, c1)]; N = 620 if not DRAFT else 420
    ball((0, 0, 0), .86, mat(c1, .5))
    for i in range(N):
        z = 1-2*(i+.5)/N
        if z < -.25: continue
        q = math.sqrt(1-z*z); a = i*2.39996; k = .885+random.uniform(-.02, .03); ball((q*math.cos(a)*k, q*math.sin(a)*k, z*k), .068*random.uniform(.85, 1.2), random.choice(ms), seg=12)
    zf = lambda x, y: math.sqrt(max(0, .955**2-x*x-y*y))
    if extra: extra(zf)
def ladoo_top(zf):
    p = mat('#7fa03a', .5, sss=.2); al = mat('#f3e2c0', .5, sss=.2)
    for _ in range(15): x, y = random.uniform(-.32, .32), random.uniform(-.32, .32); nugget((x, y, zf(x, y)+.03), random.uniform(.045, .085), random.choice((p, p, al)), (1.3, .7, .5))
def gulab():
    sweet_scene(0, 2.1); o = ball((0, 0, 0), .97, mat('#5a2410', .14, sss=.15, coat=1, mix=('#8f4318', 2.4, .35, .7), bump=(9, .12)), seg=96); displace(o, .5, .05, 1)
    zf = lambda x, y: math.sqrt(max(0, .97**2-x*x-y*y)); p = mat('#86a83c', .5, sss=.2); r = mat('#c9355a', .45, sss=.3)
    for _ in range(16): x, y = random.gauss(0, .16), random.gauss(0, .16); nugget((x, y, zf(x, y)+.03), random.uniform(.045, .08), p, (1.4, .7, .5))
    for k in range(3): x, y = random.uniform(-.25, .25), random.uniform(-.25, .25); nugget((x, y, zf(x, y)+.05), .1, r, (1, .8, .12))
def slab(pts, h, m, bev=.05):
    n = len(pts); o = mesh([(x, y, 0) for x, y in pts]+[(x, y, h) for x, y in pts], [tuple(range(n))[::-1], tuple(range(n, 2*n))]+[(i, (i+1) % n, (i+1) % n+n, i+n) for i in range(n)], m, smooth=False)
    b = o.modifiers.new('b', 'BEVEL'); b.width = bev; b.segments = 5; bpy.context.view_layer.objects.active = o; return o
def katli():
    sweet_scene(16, 2.0, .1); o = slab([(0, -.8), (.97, 0), (0, .8), (-.97, 0)], .26, mat('#ead9b4', .55, sss=.4, bump=(16, .25)), .05)
    g = SILVER(); random.seed(3)
    for x, y, s in ((-.3, .05, .36), (.24, .12, .4), (.05, -.3, .34), (.5, -.03, .26), (-.02, .38, .22)): leaf((x, y), s, g, lambda a, b: .255)
def barfi():
    sweet_scene(24, 2.1, .1); s = .7; o = slab([(-s, -s), (s, -s), (s, s), (-s, s)], .42, mat('#9dbb62', .7, sss=.4, bump=(24, .7), mix=('#c3d58d', 5, .35, .7)), .07); o.rotation_euler.z = .12
    crumbs(['#6f8f2c', '#93ad45', '#7a4a52', '#f2e4c6'], 46, .52, .075)(lambda x, y: .42)
def jalebi():
    sweet_scene(0, 2.1); m = mat('#ec7410', .1, sss=.5, coat=1, mix=('#f9a62b', 3, .35, .7), bump=(16, .25)); pts = []
    for i in range(260):
        a = i/260*2*math.pi; q = .43+.03*math.sin(2.3*a); e = .44+.03*math.sin(1.7*a+1)
        pts.append((q*math.cos(a)+e*math.cos(7.2*a), q*math.sin(a)+e*math.sin(7.2*a), .09*math.sin(12.6*a)+.04*a/6))
    tube(pts, .078, m, res=3)
    for p in (pts[0], pts[-1]): ball(p, .078, m)

SWEETS = {
    'mac_rose': lambda: macaron('#e87a98', '#d9607f', '#fbe3e6', crumbs(['#b01d45', '#d13a62'], 26, .34, .045)),
    'mac_pista': lambda: macaron('#a9c574', '#8fae57', '#f4f0d6', crumbs(['#6f8f2c', '#93ad45', '#7a4a52'], 26, .34, .05)),
    'mac_lemon': lambda: macaron('#f6d551', '#e6bd35', '#fff6d8', stripes('#fffaf0')),
    'mac_cocoa': lambda: macaron('#7a4326', '#64331b', '#3c1c0e', stripes('#f2dcc0')),
    'mac_berry': lambda: macaron('#8f86d6', '#766bc2', '#4c2f78', crumbs(['#473079', '#ffffff'], 24, .34, .042)),
    'mac_gold': lambda: macaron('#fbf1dc', '#eeddb7', '#e9b949', foil(GOLD, 3, .3)),
    'don_pink': lambda: donut('#f2799f', sprinkles(['#ffffff', '#ffd84a', '#5bc2e7', '#8bd17c', '#ff5b5b'])),
    'don_choc': lambda: donut('#3f1d0f', drizzle('#fff3dc')),
    'don_blue': lambda: donut('#5f7fd8', nuts(['#ffffff', '#f3f6ff'], 90, .034)),
    'don_matcha': lambda: donut('#9cbd5a', nuts(['#6f8f2c', '#f2e4c6', '#7a4a52'], 60)),
    'don_mango': lambda: donut('#ffae2b', drizzle('#d8480f')),
    'don_gold': lambda: donut('#fff3da', foil(GOLD, 6, .27)),
    'mit_ladoo': lambda: ladoo('#f08a12', '#f7a92c', ladoo_top),
    'mit_gulab': gulab, 'mit_katli': katli, 'mit_barfi': barfi, 'mit_jalebi': jalebi,
    'mit_gold': lambda: ladoo('#f2c14e', '#f8d67c', foil(GOLD, 4, .34)),
}

# ---------------------------------------------------------------- rooms: an arched window, a counter, a real place outside
def model(name, loc, size, rot=0):
    """Drops a Poly Haven model on the counter, scaled so its widest side is `size`."""
    before = set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=f'{HERE}/m/{name}/{name}.gltf'); new = [o for o in bpy.data.objects if o not in before]
    bpy.context.view_layer.update(); pts = [o.matrix_world @ Vector(c) for o in new if o.type == 'MESH' for c in o.bound_box]
    lo = Vector([min(p[i] for p in pts) for i in range(3)]); hi = Vector([max(p[i] for p in pts) for i in range(3)]); k = size/max(hi.x-lo.x, hi.y-lo.y, (hi.z-lo.z)*.8)
    e = bpy.data.objects.new('e', None); sc.collection.objects.link(e)
    for o in new:
        if o.parent is None: o.parent = e
    e.scale = (k, k, k); e.rotation_euler.z = math.radians(rot); mid = (lo+hi)/2; c, s = math.cos(math.radians(rot)), math.sin(math.radians(rot))
    e.location = (loc[0]-k*(mid.x*c-mid.y*s), loc[1]-k*(mid.x*s+mid.y*c), loc[2]-k*lo.z)

def room(hdri, rot, wall, trim, tex, strength=1, props=(), sat=1.35, lamp=True, lampk=1, sun=None, pitch=0, warm='#ffcf94'):
    world(f'{HERE}/hdri/{hdri}.hdr', strength, rot)
    W, HW, SP = 7.4, 2.3, 3.05   # wall at y=6; opening half-width, spring line of the arch
    pts = [(-HW, .55)]+[(-HW*math.cos(a), SP+HW*math.sin(a)) for a in [i*math.pi/40 for i in range(41)]]+[(HW, .55)]
    wm = mat(wall, .75, bump=(4, .08)); tm = mat(trim, .4)
    outer = [(-W, -4), (-W, 9), (W, 9), (W, -4)]
    v = []; f = []; Y = 6
    def quad(a, b, c, d): k = len(v); v.extend([(p[0], Y, p[1]) for p in (a, b, c, d)]); f.append((k, k+1, k+2, k+3))
    quad((-W, -4), (-W, 9), (-HW, 9), (-HW, -4)); quad((HW, -4), (HW, 9), (W, 9), (W, -4)); quad((-HW, -4), (-HW, .55), (HW, .55), (HW, -4))
    for i in range(1, len(pts)-2): a, b = pts[i], pts[i+1]; quad(a, (a[0], 9), (b[0], 9), b)
    o = mesh(v, f, wm, smooth=False); s = o.modifiers.new('s', 'SOLIDIFY'); s.thickness = .5; s.offset = 1; o.modifiers.new('w', 'WELD')
    fr = [(x, 5.95, z) for x, z in pts];
    c = bpy.data.curves.new('f', 'CURVE'); c.dimensions = '3D'; c.bevel_depth = .07; sp = c.splines.new('POLY'); sp.points.add(len(fr)-1); sp.use_cyclic_u = True
    for i, p in enumerate(fr): sp.points[i].co = (*p, 1)
    oo = bpy.data.objects.new('f', c); sc.collection.objects.link(oo); c.materials.append(tm)
    def bar(a, b, r=.035):
        c = bpy.data.curves.new('b', 'CURVE'); c.dimensions = '3D'; c.bevel_depth = r; s = c.splines.new('POLY'); s.points.add(1); s.points[0].co = (*a, 1); s.points[1].co = (*b, 1); o = bpy.data.objects.new('b', c); sc.collection.objects.link(o); c.materials.append(tm)
    bar((0, 6.05, .55), (0, 6.05, SP+HW)); bar((-HW, 6.05, SP), (HW, 6.05, SP))
    for p in props: model(*p)
    nt = sc.world.node_tree; h = nt.nodes.new('ShaderNodeHueSaturation'); h.inputs['Saturation'].default_value = sat; e = next(q for q in nt.nodes if q.type == 'TEX_ENVIRONMENT'); nt.links.new(e.outputs[0], h.inputs['Color']); nt.links.new(h.outputs[0], nt.nodes['Background'].inputs[0])
    # counter
    m = bpy.data.materials.new('t'); m.use_nodes = True; n, l = m.node_tree.nodes, m.node_tree.links; b = n['Principled BSDF']; co = n.new('ShaderNodeTexCoord'); mp = n.new('ShaderNodeMapping'); mp.inputs['Scale'].default_value = (.42, .42, .42); mp.inputs['Rotation'].default_value[2] = 1.45; l.new(co.outputs['Object'], mp.inputs[0])
    for k, s in (('diff', 'Base Color'), ('rough', 'Roughness')):
        i = n.new('ShaderNodeTexImage'); i.image = bpy.data.images.load(f'{HERE}/tex/{tex}_{k}.jpg'); l.new(mp.outputs[0], i.inputs[0]); l.new(i.outputs[0], b.inputs[s])
        if k == 'rough': i.image.colorspace_settings.name = 'Non-Color'
    b.inputs['Coat Weight'].default_value = .55; b.inputs['Coat Roughness'].default_value = .16
    t = slab([(-6, -4), (6, -4), (6, 1.5), (-6, 1.5)], .16, m, .05); t.location.z = -.16
    # wall below and beside gets warmth from pendant lamps
    if lamp:
        br = mat('#d9a441', .25, 1); gl = mat(warm, .3, emit=9*lampk)
        for x, y, z in ((-.95, 3.4, 2.95), (1.0, 3.0, 3.3)):
            bar((x, y, z+.2), (x, y, 9), .014); ball((x, y, z), .13, gl); lathe_o = lathe([(.05, .26), (.1, .22), (.24, .06), (.27, -.02)], br); lathe_o.location = (x, y, z)
            d = bpy.data.lights.new('p', 'POINT'); d.energy = 90*lampk; d.color = rgb(warm)[:3]; d.shadow_soft_size = .2; q = bpy.data.objects.new('p', d); q.location = (x, y, z-.35); sc.collection.objects.link(q)
    area((-3, -3, 4.5), (0, 1, 0), 3, 70*lampk, warm)
    cam = camera((0, -4.3, 1.62), (0, 2, 1.36+pitch), lens=39); cam.data.sensor_fit = 'VERTICAL'; cam.data.sensor_height = 24*1.6
    cam.data.dof.use_dof = True; cam.data.dof.focus_distance = 3.6; cam.data.dof.aperture_fstop = .5

ROOMS = {
    'room_sea': lambda: room('venice_sunset', 0, '#a65f3c', '#4a2c1c', 'oak_veneer_01', 1.15, [('croissant', (-1.0, .9, 0), .75, 30), ('potted_plant_04', (1.2, 1.0, 0), .8, 0)], 1.9, lampk=1.0),
    'room_snow': lambda: room('snowy_park_01', 0, '#54707c', '#f2efe8', 'wood_table_worn', .9, [('strawberry_chocolate_cake', (.92, .8, 0), .8, 20), ('potted_plant_02', (-1.2, 1.0, 0), .8, 0)], 1.3, lampk=.9),
    'room_city': lambda: room('shanghai_bund', 0, '#141b38', '#b98c42', 'wood_table_worn', 2.0, [('strawberry_chocolate_cake', (-.92, .8, 0), .8, 60), ('potted_plant_04', (1.2, 1.0, 0), .8, 90)], 1.5, lampk=.6),
    'room_garden': lambda: room('chinese_garden', 0, '#7c2c1f', '#26352a', 'marble_01', 2.6, [('food_pomegranate_01', (-1.0, .9, 0), .36, 20), ('food_pomegranate_01', (-.62, 1.15, 0), .34, 140), ('potted_plant_02', (1.2, 1.0, 0), .85, 0)], 1.15, lampk=.9),
}
ROT = {'room_sea': 270, 'room_snow': 270, 'room_city': 270, 'room_garden': 270}

if NAME in SWEETS: SWEETS[NAME](); render(400, 400)
elif NAME in ROOMS:
    if len(sys.argv) > 2 and sys.argv[-1].lstrip('-').isdigit(): ROT[NAME] = int(sys.argv[-1])
    ROOMS[NAME](); sc.world.node_tree.nodes['Mapping'].inputs['Rotation'].default_value[2] = math.radians(ROT[NAME]); sc.cycles.samples = 32 if DRAFT else 80; render(864, 1536)
else: globals()[NAME](); render(1022, 729)
