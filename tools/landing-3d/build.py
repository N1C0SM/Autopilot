# Pipeline profesional: malla humana base de MakeHuman (CC0) + esqueleto y pesos (CC0),
# rig con IK en Blender (bpy), animación de press de banca y render en Cycles.
import bpy, json, math, sys, os
from mathutils import Vector, Matrix
D = '/home/claude/makehumancommunity/makehuman/makehuman/data/'
OUT = sys.argv[sys.argv.index('--')+1] if '--' in sys.argv else '/home/claude/r3d/test'
FRAMES = [int(x) for x in os.environ.get('FRAMES','0').split(',')]
RES = [int(x) for x in os.environ.get('RES','480x320').split('x')]
SAMPLES = int(os.environ.get('SAMPLES','16'))
N = 36  # fotogramas por repetición

# ---------- malla ----------
verts, faces, grp = [], [], None
for line in open(D+'3dobjs/base.obj'):
    if line.startswith('v '):
        x,y,z = map(float,line.split()[1:4]); verts.append([x,y,z])
    elif line.startswith('g '): grp = line.split()[1]
    elif line.startswith('f ') and grp == 'body':
        faces.append([int(t.split('/')[0])-1 for t in line.split()[1:]])
def target(name, w):
    for line in open(D+'targets/'+name):
        if line[0] == '#' or not line.strip(): continue
        p = line.split(); i = int(p[0])
        for k in range(3): verts[i][k] += w*float(p[k+1])
target('macrodetails/caucasian-male-young.target', 1.0)
target('macrodetails/universal-male-young-maxmuscle-minweight.target', 0.85)
target('macrodetails/universal-male-young-averagemuscle-averageweight.target', 0.15)
# MakeHuman: decímetros, Y arriba → Blender: metros, Z arriba
V = [Vector((x*.1, -z*.1, y*.1)) for x,y,z in verts]

for o in list(bpy.data.objects): bpy.data.objects.remove(o)
me = bpy.data.meshes.new('body'); me.from_pydata([tuple(v) for v in V], [], faces); me.update()
body = bpy.data.objects.new('body', me); bpy.context.scene.collection.objects.link(body)
for p in me.polygons: p.use_smooth = True

# ---------- esqueleto ----------
sk = json.load(open(D+'rigs/default.mhskel'))
def jpos(n):
    ids = sk['joints'][n]; s = Vector()
    for i in ids: s += V[i]
    return s/len(ids)
arm = bpy.data.armatures.new('rig'); rig = bpy.data.objects.new('rig', arm)
bpy.context.scene.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode='EDIT')
for n,b in sk['bones'].items():
    eb = arm.edit_bones.new(n); eb.head = jpos(b['head']); eb.tail = jpos(b['tail'])
    if (eb.tail-eb.head).length < 1e-4: eb.tail = eb.head+Vector((0,0,.01))
for n,b in sk['bones'].items():
    if b['parent']: arm.edit_bones[n].parent = arm.edit_bones[b['parent']]
bpy.ops.object.mode_set(mode='OBJECT')

w = json.load(open(D+'rigs/default_weights.mhw'))['weights']
for bn, lst in w.items():
    vg = body.vertex_groups.new(name=bn)
    for vi, wt in lst:
        if vi < len(V): vg.add([vi], wt, 'REPLACE')
mod = body.modifiers.new('arm','ARMATURE'); mod.object = rig
body.parent = rig
sub = body.modifiers.new('sub','SUBSURF'); sub.levels = 1; sub.render_levels = 1

# ---------- máscara dorada: pectoral, deltoides anterior y tríceps ----------
# zonas definidas a partir de los huesos en reposo (de pie, mirando a -Y)
import numpy as np
G=np.load('/home/claude/r3d/gold.npy')
gold = me.color_attributes.new('gold','FLOAT_COLOR','POINT')
for i in range(len(V)):
    g=float(min(1,G[i]*1.6)); gold.data[i].color=(g,g,g,1)

# ---------- tumbarlo: cabeza hacia +Y, cara hacia arriba ----------
# la espalda queda apoyada a la altura del banco
rig.rotation_euler = (math.radians(-90),0,0)
bpy.context.view_layer.update()
bpy.context.view_layer.update()
# altura: la escápula (spine04 detrás) toca el banco
BENCH_TOP = .44
shz0 = arm.bones['upperarm01.L'].head_local.z; hipz0 = arm.bones['upperleg01.L'].head_local.z
backY = max(v.y for v in V if hipz0+.05 < v.z < shz0)  # punto más trasero de la espalda (antes de girar)
# tras rotar -90 en X: (x,y,z)->(x, z, -y) ... la profundidad +y pasa a -z
rig.location = (0, .3 - shz0, BENCH_TOP + backY - .01)
bpy.context.view_layer.update()
def W(p): return rig.matrix_world @ p

# ---------- banco, barra, suelo ----------
def mat(name, col, rough, metal=0., spec=.5):
    m = bpy.data.materials.new(name); m.use_nodes = True
    bs = m.node_tree.nodes['Principled BSDF']
    bs.inputs['Base Color'].default_value = (*col,1); bs.inputs['Roughness'].default_value = rough
    bs.inputs['Metallic'].default_value = metal; return m
M_PAD = mat('pad',(.02,.02,.022),.55); M_STEEL = mat('steel',(.55,.56,.6),.28,1.); M_PLATE = mat('plate',(.012,.012,.013),.6)
def add(obj, m): obj.data.materials.append(m); return obj
def cube(loc, size, m, bevel=.01):
    bpy.ops.mesh.primitive_cube_add(location=loc); o = bpy.context.object; o.scale = (size[0]/2,size[1]/2,size[2]/2)
    bpy.ops.object.transform_apply(scale=True)
    b = o.modifiers.new('b','BEVEL'); b.width = bevel; b.segments = 4
    bpy.ops.object.shade_smooth(); return add(o,m)
def cyl(loc, r, depth, rot, m, v=48):
    bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=depth, location=loc, rotation=rot, vertices=v); o = bpy.context.object
    bpy.ops.object.shade_smooth(); b = o.modifiers.new('b','BEVEL'); b.width = min(.004,r*.2); b.segments = 3
    return add(o,m)
cube((0,0,BENCH_TOP-.04),(.30,1.22,.08),M_PAD,.025)
cube((0,0,BENCH_TOP-.1),(.12,1.1,.04),M_STEEL,.006)
for y in (-.5,.5):
    cube((0,y,(BENCH_TOP-.1)/2),(.06,.06,BENCH_TOP-.1),M_STEEL,.006)
    cube((0,y,.02),(.42,.07,.04),M_STEEL,.008)

bar = bpy.data.objects.new('bar', None); bpy.context.scene.collection.objects.link(bar)
parts = [cyl((0,0,0),.014,2.0,(0,math.radians(90),0),M_STEEL)]
for s in (-1,1):
    parts.append(cyl((s*.66,0,0),.225,.045,(0,math.radians(90),0),M_PLATE,96))
    parts.append(cyl((s*.715,0,0),.16,.035,(0,math.radians(90),0),M_PLATE,96))
    parts.append(cyl((s*.6,0,0),.028,.05,(0,math.radians(90),0),M_STEEL))
for p in parts: p.parent = bar

bpy.ops.mesh.primitive_plane_add(size=30, location=(0,0,0)); floor = bpy.context.object
floor.is_shadow_catcher = True

# ---------- IK ----------
pb = rig.pose.bones
def empty(name, loc, parent=None):
    e = bpy.data.objects.new(name, None); bpy.context.scene.collection.objects.link(e); e.location = loc
    if parent: e.parent = parent
    return e
sh = {s: W(arm.bones['upperarm01.'+s].head_local) for s in 'LR'}
hip = {s: W(arm.bones['upperleg01.'+s].head_local) for s in 'LR'}
def ik(bone, target, pole, chain, pole_angle=0):
    c = pb[bone].constraints.new('IK'); c.target = target; c.pole_target = pole
    c.chain_count = chain; c.pole_angle = math.radians(pole_angle); c.use_tail = True
    return c
for s,sg in (('L',1),('R',-1)):
    gx = sh[s].x + sg*.2
    h = empty('hand'+s,(gx,0,-.075),bar)
    pole = empty('elbow'+s,(sh[s].x+sg*.6, sh[s].y-.15, sh[s].z-.35))
    ik('lowerarm02.'+s, h, pole, 4, 90)
    foot = empty('foot'+s,(hip[s].x+sg*.13, hip[s].y-.45, .09))
    knee = empty('knee'+s,(hip[s].x+sg*.15, hip[s].y-.4, 1.2))
    ik('lowerleg02.'+s, foot, knee, 4, -90)
    # manos agarrando: dedos flexionados
    for f in range(1,6):
        for k in (1,2,3):
            n = f'finger{f}-{k}.{s}'
            if n in pb: pb[n].rotation_mode='XYZ'; pb[n].rotation_euler = (0,0,math.radians((70 if f>1 else 55)*sg))

# trayectoria de la barra: de brazos extendidos al pecho (bucle)
chest = W(arm.bones['breast.L'].head_local); chest = Vector((0, chest.y-.02, 0))
shy = (sh['L'].y+sh['R'].y)/2; shz = (sh['L'].z+sh['R'].z)/2
TOP = Vector((0, shy, shz + .56)); BOT = Vector((0, chest.y-.03, BENCH_TOP+.30))
def ease(x): return 4*x*x*x if x<.5 else 1-(-2*x+2)**3/2
def bar_at(f):
    t = (f % N)/N; ph = ease(t/.5) if t<.5 else 1-ease((t-.5)/.5)
    return TOP.lerp(BOT, ph)

# ---------- luz, cámara, render ----------
sc = bpy.context.scene
sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = SAMPLES
sc.cycles.use_denoising = True; sc.cycles.denoiser = 'OPENIMAGEDENOISE'
sc.render.resolution_x, sc.render.resolution_y = RES; sc.render.film_transparent = False
sc.view_settings.view_transform = 'Standard'; sc.view_settings.look = 'Medium High Contrast'; sc.view_settings.exposure = -.35
world = bpy.data.worlds.new('w'); sc.world = world; world.use_nodes = True
world.node_tree.nodes['Background'].inputs['Color'].default_value = (0,0,0,1)
def light(name, loc, energy, size, col, rot_to=(0,0,.6)):
    l = bpy.data.lights.new(name,'AREA'); l.energy = energy; l.size = size; l.color = col
    o = bpy.data.objects.new(name,l); sc.collection.objects.link(o); o.location = loc
    d = Vector(rot_to)-Vector(loc); o.rotation_euler = d.to_track_quat('-Z','Y').to_euler()
light('key',(1.6,-1.2,2.6),130,1.6,(1,.97,.93))
light('fill',(-2.2,-.8,1.4),25,2.5,(.85,.9,1))
light('rimgold',(-1.0,2.4,1.9),150,1.2,(1,.72,.35))
light('rimgold2',(1.4,2.2,1.2),70,1.0,(1,.75,.4))

cam_d = bpy.data.cameras.new('cam'); cam_d.lens = 56
cam = bpy.data.objects.new('cam',cam_d); sc.collection.objects.link(cam); sc.camera = cam
look = Vector((0,.0,.62))
def place_cam(f):
    a = math.radians(-48 + 4*math.sin(2*math.pi*f/N))
    r = 3.3; cam.location = look + Vector((math.sin(-a)*r*-1, -math.cos(a)*r, 2.3))
    cam.rotation_euler = (look-cam.location).to_track_quat('-Z','Y').to_euler()

# materiales del cuerpo: porcelana blanca satinada + dorado de marca en los músculos que trabajan
mb = bpy.data.materials.new('skin'); mb.use_nodes = True; nt = mb.node_tree
bs = nt.nodes['Principled BSDF']
attr = nt.nodes.new('ShaderNodeAttribute'); attr.attribute_name = 'gold'
ramp = nt.nodes.new('ShaderNodeValToRGB'); ramp.color_ramp.elements[0].position=.15; ramp.color_ramp.elements[1].position=.6
nt.links.new(attr.outputs['Fac'], ramp.inputs['Fac'])
mixc = nt.nodes.new('ShaderNodeMix'); mixc.data_type='RGBA'
mixc.inputs[6].default_value = (.88,.885,.9,1); mixc.inputs[7].default_value = (.8,.5,.13,1)
nt.links.new(ramp.outputs['Color'], mixc.inputs['Factor']); nt.links.new(mixc.outputs[2], bs.inputs['Base Color'])
mr = nt.nodes.new('ShaderNodeMapRange'); mr.inputs[3].default_value=.32; mr.inputs[4].default_value=.22
nt.links.new(ramp.outputs['Color'], mr.inputs['Value']); nt.links.new(mr.outputs['Result'], bs.inputs['Roughness'])
mm = nt.nodes.new('ShaderNodeMapRange'); mm.inputs[3].default_value=0; mm.inputs[4].default_value=.55
nt.links.new(ramp.outputs['Color'], mm.inputs['Value']); nt.links.new(mm.outputs['Result'], bs.inputs['Metallic'])
bs.inputs['Subsurface Weight'].default_value = .08; em=nt.nodes.new('ShaderNodeMath'); em.operation='MULTIPLY'; em.inputs[1].default_value=.35; nt.links.new(ramp.outputs['Color'], em.inputs[0]); nt.links.new(em.outputs[0], bs.inputs['Emission Strength']); bs.inputs['Emission Color'].default_value=(.85,.55,.18,1); bs.inputs['Coat Weight'].default_value = .25
body.data.materials.append(mb)

sc.frame_start, sc.frame_end = 0, N-1
for f in FRAMES:
    bar.location = bar_at(f); place_cam(f)
    bpy.context.view_layer.update()
    sc.render.filepath = f'{OUT}/{f:03d}.png'
    bpy.ops.render.render(write_still=True)
if os.environ.get('SAVE'): bpy.ops.wm.save_as_mainfile(filepath='/home/claude/r3d/bench.blend')
