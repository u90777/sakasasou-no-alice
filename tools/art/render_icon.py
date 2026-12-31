# アプリのアイコンを立体で描く(Blenderのbpy 5.3が要る)。使い方: python render_icon.py lamp 出力.png 1024 48 1
# 丸い枠用(Androidの前景)は、最後の数を1.5にする。描いた後に icon_glow.py の post() で、明かりをにじませる
import bpy, math, sys, random
from mathutils import Vector
kind, out, res, samples, wide = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4]), float(sys.argv[5])
bpy.ops.wm.read_factory_settings(use_empty=True)
S=bpy.context.scene; D=bpy.data
def link(o): S.collection.objects.link(o); return o
def mat(name, col, rough=.5, metal=0, emis=None, es=0, **k):
    m=D.materials.new(name); m.use_nodes=True; b=m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value=(*col,1); b.inputs['Roughness'].default_value=rough; b.inputs['Metallic'].default_value=metal
    if emis: b.inputs['Emission Color'].default_value=(*emis,1); b.inputs['Emission Strength'].default_value=es
    for n,v in k.items(): b.inputs[n.replace('_',' ')].default_value=v
    return m
def mesh(name, v, f, m, smooth=True, sub=0, solid=0):
    me=D.meshes.new(name); me.from_pydata(v,[],f); me.update()
    for p in me.polygons: p.use_smooth=smooth
    o=link(D.objects.new(name,me)); me.materials.append(m)
    if solid: x=o.modifiers.new('s','SOLIDIFY'); x.thickness=solid; x.offset=0
    if sub: x=o.modifiers.new('b','SUBSURF'); x.levels=sub; x.render_levels=sub
    return o
def lathe(name, prof, m, n=160, pleat=0, pn=36, sub=0, solid=0):
    v=[];f=[]
    for r,z in prof:
        for i in range(n):
            a=2*math.pi*i/n; q=r*(1+pleat*math.cos(pn*a)); v.append((q*math.cos(a),q*math.sin(a),z))
    for j in range(len(prof)-1):
        for i in range(n): k=(i+1)%n; f.append((j*n+i,j*n+k,(j+1)*n+k,(j+1)*n+i))
    return mesh(name,v,f,m,True,sub,solid)
def torus(R,r,z,m):
    bpy.ops.mesh.primitive_torus_add(major_radius=R,minor_radius=r,location=(0,0,z),major_segments=128,minor_segments=20)
    o=bpy.context.object; o.data.materials.append(m); bpy.ops.object.shade_smooth(); return o
def ball(p,r,m,sc=(1,1,1),rot=(0,0,0)):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r,location=p,segments=48,ring_count=24,rotation=rot); o=bpy.context.object; o.scale=sc; o.data.materials.append(m); bpy.ops.object.shade_smooth(); return o
def light(t,p,e,col,size=1,look=(0,0,0)):
    l=D.lights.new('l',t); l.energy=e; l.color=col
    if t=='AREA': l.size=size
    else: l.shadow_soft_size=size
    o=link(D.objects.new('l',l)); o.location=p; o.rotation_euler=(Vector(look)-Vector(p)).to_track_quat('-Z','Y').to_euler(); return o
def tube(pts,r,m):
    c=D.curves.new('c','CURVE'); c.dimensions='3D'; c.bevel_depth=r; c.bevel_resolution=6; s=c.splines.new('BEZIER'); s.bezier_points.add(len(pts)-1)
    for b,p in zip(s.bezier_points,pts): b.co=p; b.handle_left_type=b.handle_right_type='AUTO'
    c.materials.append(m); return link(D.objects.new('c',c))
gold=mat('gold',(.95,.62,.22),.22,1); 
def cloth(name,col,es,ec):   # 光を通す布
    m=D.materials.new(name); m.use_nodes=True; t=m.node_tree; t.nodes.clear()
    o=t.nodes.new('ShaderNodeOutputMaterial'); a=t.nodes.new('ShaderNodeBsdfTranslucent'); d=t.nodes.new('ShaderNodeBsdfDiffuse'); x=t.nodes.new('ShaderNodeMixShader'); e=t.nodes.new('ShaderNodeEmission'); ad=t.nodes.new('ShaderNodeAddShader')
    a.inputs[0].default_value=(*col,1); d.inputs[0].default_value=(*col,1); x.inputs[0].default_value=.4; e.inputs[0].default_value=(*ec,1); e.inputs[1].default_value=es
    t.links.new(a.outputs[0],x.inputs[1]); t.links.new(d.outputs[0],x.inputs[2]); t.links.new(x.outputs[0],ad.inputs[0]); t.links.new(e.outputs[0],ad.inputs[1]); t.links.new(ad.outputs[0],o.inputs[0]); return m
# 背景: 夜の青と、明かりのにじみ
def backdrop(cz, warm, r):
    bpy.ops.mesh.primitive_plane_add(size=30,location=(0,5,0),rotation=(math.pi/2,0,0)); o=bpy.context.object
    m=D.materials.new('bg'); m.use_nodes=True; t=m.node_tree; t.nodes.clear(); N=t.nodes.new
    out_=N('ShaderNodeOutputMaterial'); em=N('ShaderNodeEmission'); g=N('ShaderNodeNewGeometry'); vd=N('ShaderNodeVectorMath'); vd.operation='DISTANCE'; vd.inputs[1].default_value=(0,5,cz)
    mr=N('ShaderNodeMapRange'); mr.inputs[1].default_value=0; mr.inputs[2].default_value=r; cr=N('ShaderNodeValToRGB'); e=cr.color_ramp; e.interpolation='EASE'
    e.elements[0].color=(*warm,1); e.elements[1].position=1; e.elements[1].color=(.006,.008,.045,1)
    a=e.elements.new(.33); a.color=(.13,.05,.16,1); b=e.elements.new(.62); b.color=(.028,.026,.125,1)
    t.links.new(g.outputs['Position'],vd.inputs[0]); t.links.new(vd.outputs['Value'],mr.inputs[0]); t.links.new(mr.outputs[0],cr.inputs[0]); t.links.new(cr.outputs[0],em.inputs[0]); t.links.new(em.outputs[0],out_.inputs[0]); o.data.materials.append(m)
def snowdrop(x,z0,ln,k,tilt,glow=0,y=0):
    green=mat('g',(.10,.26,.10),.45); white=cloth('w',(.93,.93,1) if not glow else (1,.80,.56),.05+glow*4,(1,.62,.28) if glow else (.8,.85,1)) 
    tube([(x,y,z0),(x+tilt*.3,y,z0-ln*.6),(x+tilt,y-.05,z0-ln)],.045*k,green)
    p=Vector((x+tilt,y-.05,z0-ln)); ball(p-Vector((0,0,.06*k)),.13*k,green,(1,1,1.25))
    for layer,(n,L,W,op,cen) in enumerate([(3,1.25,.44,.46,0),(3,.72,.34,.20,.5)]):
        for i in range(n):
            a=2*math.pi*(i+cen)/n - math.pi/2 + .0
            v=[];f=[];nu,nw=14,9
            for u in range(nu+1):
                s=u/nu; w=W*math.sin(math.pi*min(1,.06+s*.94)**.8)**.8 if 0<s<1 else .03
                r=.08+op*math.sin(s*math.pi*.62); zz=-L*s
                for q in range(nw):
                    c=(q/(nw-1)-.5)*2; lx=c*w; rr=r-.20*w*c*c*1.6
                    v.append(((rr*math.cos(a)-lx*math.sin(a))*k+p.x,(rr*math.sin(a)+lx*math.cos(a))*k+p.y,(zz-.12)*k+p.z))
            for u in range(nu):
                for q in range(nw-1): j=u*nw+q; f.append((j,j+1,j+nw+1,j+nw))
            mesh('petal',v,f,white,True,1,.025*k)
    return p
if kind=='lamp':
    backdrop(-.7,(.9,.30,.08),5.4)
    # 逆さの傘(広い口が上)
    top,bot=.62,-1.86; R,r=1.62,.92
    sh=cloth('shade',(1,.60,.24),.10,(1,.40,.08))
    lathe('shade',[(R+(r-R)*(i/24)+.05*math.sin(math.pi*i/24)*-1,top+(bot-top)*i/24) for i in range(25)],sh,n=720,pleat=.016,pn=44)
    for z,q in((top,R),(bot,r)): torus(q+.015,.062,z,gold)
    ball((0,0,-.55),.34,mat('bulb',(1,.9,.7),.3,0,(1,.80,.48),26))
    light('POINT',(0,0,-.55),250,(1,.66,.28),.22)
    # 首と、逆さの上着
    lathe('neck',[(.15,-.3),(.15,.55),(.26,.62),(.26,.74),(.17,.80),(.17,1.0)],gold,n=96)
    blue=mat('coat',(.02,.09,.36),.62,0,Sheen_Weight=.7,Sheen_Roughness=.4)
    lathe('coat',[(.24,.98),(.62,1.02),(.92,1.16),(1.04,1.45),(1.06,1.9),(1.16,2.5),(1.36,3.3),(1.7,4.6)],blue,n=160,sub=1)
    lathe('collar',[(.30,.86),(.52,.90),(.66,1.02),(.60,1.14)],mat('col',(.93,.86,.72),.6),n=128,solid=.05,sub=1)
    for z in(1.5,2.02,2.54): ball((0,-1.06-(z-1.5)*.10,z),.115,gold,(1,.55,1))
    snowdrop(-2.02,4,1.98,.88,.05,0,-.1); snowdrop(2.02,4,1.62,.80,-.05,0,.2)
    look=(0,0,.02); size=5.2
elif kind=='flower':
    backdrop(-.5,(.9,.30,.08),5.2)
    p=snowdrop(-.0,4.2,2.55,2.02,.0,.04)
    ball((0,-.05,.1),.20,mat('bulb',(1,.9,.7),.3,0,(1,.78,.42),40))
    light('POINT',(0,-.05,.0),260,(1,.62,.26),.2)
    lathe('ring',[(.30,1.50),(.36,1.54),(.36,1.64),(.28,1.68)],gold,n=96)
    for x,z,k in((-1.9,-1.2,.05),(1.7,.9,.04),(-1.5,1.4,.035),(2.0,-1.7,.04),(1.35,-2.1,.03),(-2.1,.3,.03)): ball((x,.4,z),k,mat('d',(1,.8,.4),.3,0,(1,.7,.3),12))
    look=(0,0,-.05); size=5.0
elif kind=='figure':
    backdrop(-1.0,(.85,.28,.08),5.4)
    cream=mat('floor',(.86,.78,.62),.7)
    bpy.ops.mesh.primitive_cube_add(size=1,location=(0,1,3.05)); o=bpy.context.object; o.scale=(14,8,1.3); o.data.materials.append(cream)
    boot=mat('boot',(.03,.025,.05),.35); blue=mat('coat',(.02,.09,.36),.62,0,Sheen_Weight=.7)
    for s in(-1,1): 
        ball((s*.34,-.22,2.28),.25,boot,(.9,1.5,.72)); tube([(s*.32,0,2.25),(s*.29,0,1.5)],.15,boot)
        tube([(s*.66,-.05,.42),(s*1.02,-.1,.82),(s*1.12,-.22,1.24)],.155,blue); ball((s*1.12,-.24,1.32),.17,mat('glove',(.93,.86,.72),.6))
    lathe('coat',[(.2,.14),(.52,.18),(.68,.34),(.68,.8),(.80,1.3),(1.02,1.78),(.98,1.80)],blue,n=160,sub=1)
    torus(.70,.055,.86,gold)
    for z in(.42,.66,1.12): ball((0,-.70-(z-.4)*.14,z),.075,gold,(1,.55,1))
    lathe('neck',[(.12,-.6),(.12,-.1),(.2,-.04),(.2,.06),(.13,.12),(.13,.2)],gold,n=96)
    top,bot,R,r=-.12,-1.98,1.24,.70; sh=cloth('shade',(1,.60,.24),.10,(1,.40,.08))
    lathe('shade',[(R+(r-R)*(i/24),top+(bot-top)*i/24) for i in range(25)],sh,n=640,pleat=.018,pn=40)
    for z,q in((top,R),(bot,r)): torus(q+.012,.05,z,gold)
    ball((0,0,-1.0),.26,mat('bulb',(1,.9,.7),.3,0,(1,.80,.48),26)); light('POINT',(0,0,-1.0),150,(1,.66,.28),.2)
    snowdrop(-1.92,2.45,1.25,.80,.05); snowdrop(1.92,2.45,1.02,.74,-.05)
    look=(0,0,.12); size=5.1
light('AREA',(-4,-6,4),170,(.75,.84,1),4); light('AREA',(5,-1.5,2.5),420,(.35,.50,1),3); light('AREA',(-5,1.5,-1),260,(.50,.42,1),3)
W=D.worlds.new('w'); S.world=W; W.use_nodes=True; W.node_tree.nodes['Background'].inputs[0].default_value=(.10,.13,.28,1); W.node_tree.nodes['Background'].inputs[1].default_value=.35
c=D.cameras.new('c'); co=link(D.objects.new('c',c)); c.type='PERSP'; c.lens=85; dist=size*wide*85/36; h=.10
co.location=(look[0],look[1]-dist*math.cos(h),look[2]+dist*math.sin(h)); co.rotation_euler=(Vector(look)-co.location).to_track_quat('-Z','Y').to_euler(); S.camera=co; c.clip_end=200
S.render.engine='CYCLES'; S.cycles.device='CPU'; S.cycles.samples=samples; S.cycles.use_denoising=True; S.cycles.max_bounces=8; S.cycles.sample_clamp_indirect=6
S.render.resolution_x=S.render.resolution_y=res; S.view_settings.view_transform='Khronos PBR Neutral'; S.view_settings.exposure=-.1
S.render.filepath=out; S.render.image_settings.file_format='PNG'; bpy.ops.render.render(write_still=True)
