"""Iconos de la app en 3D (Ajustes › Apariencia), desde la geometría de la marca (brand-mark.tsx).
Uso: pip install bpy svgpathtools shapely && python3 scripts/render-app-icons.py <carpeta> 1024 72 [nombres]"""
import bpy,sys,math
from svgpathtools import parse_path
from shapely.geometry import Polygon
A="M35 520L382 50Q396 34 411 52L680 515H548L390 235L203 510Q197 520 185 520Z"
P="M460 45H775A166.5 166.5 0 0 1 775 378H655L600 272H770A62 62 0 0 0 770 148H520Z"
def h(c):
    c=[int(c[i:i+2],16)/255 for i in(0,2,4)]
    return tuple(x/12.92 if x<=.04045 else((x+.055)/1.055)**2.4 for x in c)+(1,)
# fondo, letras, barra, brillo
V={'amarillo':('FFC400','101012','FFFFFF','ap'),'noche':('101012','FFC400','FFFFFF','ap'),
'barra':('FFC400','101012','FFFFFF','a'),'barranoche':('101012','FFC400','FFFFFF','a'),
'blanco':('F2F2F4','101012','FFFFFF','ap'),'sol':('F2F2F4','FFC400','161618','a'),
'hielo':('17181C','F4F4F6','FFC400','a'),'sigilo':('121214','26262B','FFC400','a')}
def mat(n,c,m,r,coat=0,spec=.5):
    x=bpy.data.materials.new(n);x.use_nodes=True;b=x.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value=h(c);b.inputs['Metallic'].default_value=m;b.inputs['Roughness'].default_value=r
    b.inputs['Coat Weight'].default_value=coat;b.inputs['Specular IOR Level'].default_value=spec;b.inputs['Coat Roughness'].default_value=.12;return x
def pts(d,ins=0):
    o=[]
    for s in parse_path(d):
        n=1 if type(s).__name__=='Line' else 40
        o+=[s.point(i/n) for i in range(n)]
    g=Polygon([(p.real,p.imag) for p in o])
    g=g.buffer(-9,quad_segs=16).buffer(9,quad_segs=16).buffer(9,quad_segs=16).buffer(-9,quad_segs=16)
    g=g.buffer(-ins,quad_segs=16)
    return list(g.exterior.coords)[:-1]
def light(loc,size,e,col=(1,1,1)):
    l=bpy.data.lights.new('l','AREA');l.size=size;l.energy=e;l.color=col;o=bpy.data.objects.new('l',l);o.location=loc
    from mathutils import Vector
    o.rotation_euler=(Vector((0,0,0))-Vector(loc)).to_track_quat('-Z','Y').to_euler();bpy.context.collection.objects.link(o)
def go(name,size,samples):
    bpy.ops.wm.read_factory_settings(use_empty=True);S=bpy.context.scene
    bg,fg,bar,kind=V[name];k=1;M=mat('f',fg,0,.42,.35,.35);B=mat('b',bg,0,.75,0,.1);W=mat('w',bar,0,.4,.3,.4)
    K=1.0;ox=488;oy=280
    if kind=='a':K=1.32;ox=357;oy=282
    def X(x):return (x-ox)/200*K
    def Y(y):return (oy-y)/200*K
    for d in((A,) if kind=='a' else (A,P)):
        c=bpy.data.curves.new('c','CURVE');c.dimensions='2D';c.fill_mode='BOTH';c.extrude=.24;c.bevel_depth=.13;c.bevel_resolution=10;c.offset=0
        q=pts(d,.13*200/K);s=c.splines.new('POLY');s.points.add(len(q)-1)
        for i,(x,y) in enumerate(q): s.points[i].co=(X(x),Y(y),0,1)
        s.use_cyclic_u=True;o=bpy.data.objects.new('o',c);o.location.z=.38;c.materials.append(M);bpy.context.collection.objects.link(o)
    def cyl(x,y,z,rad,dep):
        bpy.ops.mesh.primitive_cylinder_add(radius=rad,depth=dep,location=(x,y,z),rotation=(0,math.pi/2,0),vertices=96)
        o=bpy.context.object;o.data.materials.append(W);m=o.modifiers.new('b','BEVEL');m.width=min(.07,dep*.4,rad*.4);m.segments=6;bpy.ops.object.shade_smooth()
    if kind=='db':
        y=Y(405);z=.86;cx=X(372)
        cyl(cx,y,z,.09,2.75)
        for sg in(-1,1):
            cyl(cx+sg*1.08,y,z,.42,.22);cyl(cx+sg*1.3,y,z,.28,.18)
    if kind=='a':
        y=Y(385);z=.95
        cyl(X(357),y,z,.11,4.9)
        for sg in(-1,1):
            cyl(X(357)+sg*1.86,y,z,.72,.3);cyl(X(357)+sg*2.18,y,z,.5,.24)
    bpy.ops.mesh.primitive_plane_add(size=60);bpy.context.object.data.materials.append(B)
    light((-3.5,5.5,6.5),4.5,430*k);light((5,-1,4.5),3,90*k,(1,.93,.82));light((0,-6,3),4,50*k);light((0,0,9),7,160)
    w=bpy.data.worlds.new('w');S.world=w;w.use_nodes=True;w.node_tree.nodes['Background'].inputs[0].default_value=(1,1,1,1);w.node_tree.nodes['Background'].inputs[1].default_value=.35
    cam=bpy.data.cameras.new('c');cam.lens=80;co=bpy.data.objects.new('c',cam);bpy.context.collection.objects.link(co);S.camera=co
    from mathutils import Vector
    L=Vector((-2.6,-4.6,12.3));t=Vector((.0,.03,.2));L.x+=.12;L.y-=.02;co.location=L;co.rotation_euler=(t-L).to_track_quat('-Z','Y').to_euler()
    # sin giro: la base del logo horizontal
    e=co.rotation_euler;co.rotation_euler=(math.atan2(math.hypot(4.6,0),12.1)*1.0,math.atan2(-2.6,12.9),0)
    S.render.engine='CYCLES';S.cycles.samples=samples;S.cycles.use_denoising=True;S.view_settings.view_transform='Standard'
    S.render.resolution_x=S.render.resolution_y=size;S.render.image_settings.color_mode='RGB';S.render.filepath=f'{OUT}/{name}.png';bpy.ops.render.render(write_still=True)
a=sys.argv;OUT=a[1]
for n in(a[4:] or V): go(n,int(a[2]),int(a[3]))
