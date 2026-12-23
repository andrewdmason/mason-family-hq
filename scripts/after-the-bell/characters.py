"""Procedurally rebuild the original cast, overwriting characters.blend.

To export artist edits without resetting them, run characters_export.py.
Requires Python with bpy 4.5.
"""
from pathlib import Path
import bpy, random, sys
from math import sin, cos, pi, radians
from mathutils import Euler

here = Path(__file__).resolve().parent
sys.path.insert(0, str(here))
from characters_export import export
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.fps = 30
bpy.context.preferences.filepaths.save_version = 0
# Design space is metres, upright Y, facing +Z. Blender is upright Z.
def blender(p):
    x,y,z=p
    return (x,-z,y)

bones = [('hips', -1,(0,.502,0)),('chest',0,(0,.59,0)),('head',1,(0,.823,.005))]
for s,side in ((1,'L'),(-1,'R')):
    k=len(bones)
    bones.extend([
      ('upperArm.'+side,1,(s*.111,.761,0)),('forearm.'+side,k,(s*.134,.594,.002)),
      ('hand.'+side,k+1,(s*.143,.45,.018)),('thigh.'+side,0,(s*.049,.502,0)),
      ('shin.'+side,k+3,(s*.052,.277,.009)),('shoe.'+side,k+4,(s*.054,.064,0))])
arm=bpy.data.armatures.new('School rig')
rig=bpy.data.objects.new('School rig',arm)
scene.collection.objects.link(rig)
rig['jointNames'] = [b[0] for b in bones]
bpy.context.view_layer.objects.active=rig
bpy.ops.object.mode_set(mode='EDIT')
for name,parent,origin in bones:
    b=arm.edit_bones.new(name)
    b.head=blender(origin)
    b.tail=(b.head.x,b.head.y,b.head.z+.05)
    if parent>=0: b.parent=arm.edit_bones[parent]
bpy.ops.object.mode_set(mode='OBJECT')
roles=['Hair','Skin','Jersey','Trousers','Sneaker','Carbon','Cotton','Brass','Lip','Eye']
mats=[]
for name,hex in zip(roles,['91452d','f0b987','304562','b9a47a','e9e6d8','1e2125','e4e2d5','ca974b','934b37','3b2116']):
    m=bpy.data.materials.new(name)
    m.diffuse_color=tuple((int(hex[i:i+2],16)/255)**2.2 for i in (0,2,4))+(1,)
    mats.append(m)

# Each contour adds radius in X and Z, with offsets for anatomy and folds.
def loft(role,bone,rows,n=12,wrinkle=0,jersey=False):
    base=len(verts)
    stride=n+int(jersey)
    for j,row in enumerate(rows):
        y,x,z,w,d,*extra=row
        shade=extra[0] if extra else 1
        for i in range(stride):
            a=i*2*pi/n
            delta=wrinkle*(sin(7*a+y*29)+.4*sin(4*a-y*50))
            p=(x+sin(a)*(w+delta),y+delta*.4,z+cos(a)*(d+delta))
            verts.append(blender(p))
            influence=bone(y) if callable(bone) else (bone,bone,1)
            weights.append(influence)
            colors.append((role,shade*(1+delta*28)))
            if jersey:
                jersey_uv[len(verts)-1]=(.625+.375*(i+.5)/(n+1),.1+.8*(.80-y)/.30)
            if j and i<n:
                l=base+(j-1)*stride+i
                r=base+(j-1)*stride+(i+1)%stride
                faces.append((l,r,r+stride,l+stride))
    faces.extend([tuple(range(base+n-1,base-1,-1)),tuple(range(len(verts)-stride,len(verts)-stride+n))])
def ball(role,bone,x,y,z,w,h,d,shade=1,n=10):
    loft(role,bone,[(y+h*t,x,z,w*q,d*q,shade*(.89+.1*t)) for t,q in
                    [(-.98,.2),(-.72,.7),(-.3,.96),(.18,1),(.7,.72),(.98,.2)]],n)
def joint(upper,lower,center,width):
    return lambda y:(upper,lower,max(0,min(1,.5+(y-center)/width)))
def tube(role,bone,p,q,r,shade=1):
    from mathutils import Vector
    start=Vector(p)
    u=(Vector(q)-start).normalized()
    v=u.orthogonal().normalized()
    w=u.cross(v)
    base=len(verts)
    for i,center in enumerate([start, Vector(q)]):
        for j in range(6):
            a=2*pi*j/6
            verts.append(blender(center+r*(cos(a)*v+sin(a)*w)))
            colors.append((role,shade))
            weights.append((bone,bone,1))
            if i:
                l=base+j
                k=base+(j+1)%6
                faces.append((l,k,k+6,l+6))

def body(adult,detail):
    n=28 if detail else 10
    # Seamed trousers, shoulders, polo hem, collar, ribbed sleeve bands.
    loft(3,0,[(.458,0,.003,.069,.036,.65),(.474,0,.002,.092,.056),
              (.513,0,.002,.093,.059),(.556,0,0,.077,.055)],n)
    torso=joint(1,0,.578,.13)
    loft(2,torso,[(.497,0,0,.112,.09,.48),(.503,0,0,.109,.087,.78),(.509,0,0,.107,.082),(.519,0,0,.104,.078),
              (.533,0,0,.101,.076,.86),(.558,.003,0,.097,.074,.72),
              (.57,-.002,.004,.10,.074),(.59,-.003,0,.093,.071,.83),
              (.611,.002,-.002,.093,.068,.94),(.622,0,-.003,.098,.067,1.12),
              (.632,.002,0,.094,.068,.8),(.653,.002,.002,.098,.067,.99),
              (.687,0,.003,.105,.073),(.704,0,.004,.111,.075),
              (.723,0,.003,.115,.074,.94),(.747,0,.002,.116,.07),(.758,0,.001,.116,.068),
              (.78,0,0,.099,.061),(.799,0,0,.047,.05,.7)],n,.0019 if detail else 0,jersey=detail and not adult)
    loft(1,joint(2,1,.822,.05),[(.785,0,0,.042,.042,.5),(.824,0,.002,.034,.034,.6),(.885,0,.007,.039,.039)],n)
    loft(6 if adult else 2,1,[(.786,0,0,.059,.054,.8),(.804,0,0,.05,.046,1.2),(.808,0,0,.043,.042)],n)
    if detail:
        if not adult:
            loft(6,1,[(.798,0,0,.054,.051,.8),(.802,0,0,.052,.048,.9)],n)
        # Reinforced back yoke, collegiate twin piping and ribbed welt.
        for s in (-1,1):
            seams=[(0,.744,-.071),(s*.032,.747,-.068),(s*.063,.751,-.061),
                  (s*.086,.756,-.05),(s*.104,.76,-.037)]
            for a,b in zip(seams,seams[1:]):
                tube(2,1,a,b,.002,.48)
            for edge in (0,.008):
                tube(6 if not adult else 2,1,(s*.042,.8,-.026+edge),
                     (s*.104,.786,-.019+edge),.003,.86)
            tube(6 if adult else 2,1,(s*.041,.796,.036),(s*.023,.754,.074),.008,1.35)
            tube(2,1,(s*.057,.787,-.043),(s*.106,.76,-.034),.0023,.62)
        for y in [.742,.758,.774]: ball(6,1,0,y,.077,.004,.004,.002,n=6)
        if adult:
            loft(5,1,[(.578,0,.08,.004,.003),(.6,0,.08,.021,.004),(.755,0,.082,.009,.004),(.78,0,.067,.015,.005)],8)
    for s,k in ((1,3),(-1,9)):
        # Pressed creases and shaped knee, calf and ankle.
        def leg(y):
            if y>.425: return joint(0,k+3,.477,.083)(y)
            return joint(k+3,k+4,.275,.104)(y)
        loft(3,leg,[(y,x*s,z,w,d,a) for y,x,z,w,d,a in [
          (.068,.054,-.003,.035,.039,.54),(.079,.054,0,.037,.044,.92),
          (.09,.054,-.003,.034,.041,.76),(.105,.054,.004,.035,.044,1.12),
          (.12,.054,.001,.032,.042,.85),(.195,.053,-.005,.039,.05,1),
          (.251,.052,.005,.038,.047,.86),(.273,.052,.009,.04,.047,.96),
          (.293,.052,.01,.041,.05,1),(.334,.051,.003,.044,.055,.92),
          (.412,.05,0,.048,.064,1),(.445,.048,-.002,.05,.067,.90),(.47,.047,-.003,.052,.069,.86),(.518,.049,0,.044,.06,.66)]],
          14 if detail else 8,.0015 if detail else 0)
        shoe=k+5
        for role,rows in [(5,[(0,.038,.076),(.009,.04,.081)]),(6,[(.008,.041,.082),(.022,.041,.08)]),
                          (4,[(.021,.04,.079),(.04,.038,.075),(.054,.035,.056),(.08,.033,.041)])]:
            loft(role,shoe,[(y,.054*s,min(.032,d-.043),w,d) for y,w,d in rows],12 if detail else 7)
        if detail:
            # Raised herringbone tread and offset rubber heel.
            for j in range(9):
                z=-.025+j*.014
                for side in (-1,1):
                    tube(5,shoe,(.054*s,-.001,z),(.054*s+side*.026,-.001,z+.007),.002,1.45)
            # Double-stitched outseam, trainer heel counter and stacked outsole.
            for h,w,t in [(.079,.035,.09),(.09,.033,.105),(.105,.034,.195),
                          (.195,.039,.25),(.25,.038,.29),(.29,.04,.34),
                          (.34,.044,.41),(.41,.048,.475)]:
                a,b,f=leg((h+t)/2)
                if h not in (.25,.29):
                    tube(3,a if f>.5 else b,(s*(.052+w),h,.004),
                         (s*(.052+w+.001),t,.002),.0017,.65)
            for edge in (0,.011):
                tube(5,shoe,(s*.028,.027+edge,-.034),
                     (s*.079,.027+edge,-.035),.0025,1)
            for y in [.043,.050,.057]:
                tube(6,shoe,(s*.033,y,.094-y*.77),(s*.075,y,.094-y*.77),.002)
            tube(6,shoe,(s*.054,.032,-.043),(s*.054,.073,-.044),.006)
        elbow=joint(k,k+1,.594,.073)
        loft(1,elbow,[(y,s*x,z,w,w) for y,x,z,w in [
          (.44,.143,.019,.016),(.48,.141,.013,.018),(.55,.137,.007,.025),
          (.586,.134,.002,.022),(.61,.132,.002,.024),(.713,.12,0,.032)]],12 if detail else 7)
        shoulder=joint(1,k,.77,.084)
        loft(2,shoulder,[(y,x*s,0,w,w*1.2,a) for y,x,w,a in
             [(.656,.128,.036,.6),(.668,.127,.038,1),(.741,.116,.043,.92),
              (.764,.106,.041,1),(.781,.101,.029,1),(.787,.097,.014,.96)]],12 if detail else 7)
        if adult:
            loft(2,elbow,[(.451,s*.143,.018,.023,.028),(.548,s*.137,0,.032,.036),(.62,s*.13,0,.035,.038),(.695,s*.12,0,.03,.04)])
        if detail:
            for y in [.661,.671]:
                loft(2 if adult else 6,k,[(y,s*.128,0,.039,.047,.64),(y+.003,s*.128,0,.039,.047,1.45)])
        hand=k+2
        ball(1,hand,s*.145,.423,.02,.019,.04,.026,n=9 if detail else 6)
        if detail:
            ball(1,hand,s*.131,.418,.04,.009,.02,.012,n=7)
            for i in range(4):
                ball(1,hand,s*.143,.391+(.002*i),.003+.012*i,.012,.015,.007,.88,6)

def head(style,detail):
    # Front planes, chin, orbital sockets, ears, brow, hairline.
    n=20 if detail else 10
    loft(1,2,[(y,0,z,w,d,c) for y,z,w,d,c in [
        (.83,.042,.023,.029,.69),(.839,.029,.043,.047,.93),(.855,.018,.055,.061,1),
        (.88,.01,.064,.071,1),(.895,.01,.065,.069,.9),(.911,.006,.064,.076,1),
        (.949,0,.066,.074,1),(.974,-.004,.052,.058,.78),(.982,0,.02,.03,.5)]],n)
    for s in (-1,1):
        ball(1,2,s*.064,.884,0,.012,.02,.015,.91,n=8 if detail else 5)
        if detail:
            ball(8,2,s*.071,.886,.003,.006,.012,.008,.66,6)
            ball(6,2,s*.026,.894,.072,.014,.005,.006,.92,8)
            ball(9,2,s*.026,.894,.077,.005,.005,.003,.65,8)
            tube(0,2,(s*.014,.906,.08),(s*.041,.905,.067),.003,.68)
        else:
            ball(9,2,s*.025,.895,.075,.009,.005,.006,.82,5)
            tube(0,2,(s*.014,.906,.08),(s*.041,.905,.067),.003,.68)
    if not detail:
        tube(8,2,(-.015,.857,.077),(.015,.857,.077),.002,.75)
        ball(1,2,0,.875,.078,.008,.01,.01,.94,5)
    if detail:
        loft(1,2,[(.867,0,.078,.009,.007,.6),(.873,0,.084,.009,.011),(.902,0,.074,.005,.006)],8)
        ball(8,2,0,.857,.078,.018,.0027,.003,.82,n=8)
    long=style in (6,7,8,9,11)
    rng=random.Random(917+style)
    thick=[.004,.008,.012,.006,.016,.001,.006,.015,.009,.009,.003,.014][style]
    def taper(y):
        return min(1.,max(.54,.54+7.2*(y-.849)))
    # Cap, tapered sideburns and combed locks. Fitted tightly to the nape.
    for j in range(7):
        t=j/6
        base=len(verts)
        for i in range(n):
            a=i*2*pi/n
            low=.861+.081*max(0,cos(a))+.044*abs(sin(a))
            low+=.006*sin(4*a+style)
            y=low+(1+thick-low)*t
            r=max(.03,1-max(0,(y-.927)/(.073+thick))**2)**.5
            w=taper(y)*r
            x=sin(a)*(.069+thick)*w
            z=cos(a)*(.082+thick)*w-.003
            verts.append(blender((x,y,z)))
            colors.append((0,(.46+.54*t)*(.87+.22*sin(9*a+style))))
            weights.append((2,2,1))
            if j:
                l=base-n+i
                k=base-n+(i+1)%n
                faces.append((l,k,k+n,l+n))
    faces.append(tuple(range(base,base+n)))
    if detail and style!=5:
        # Follow the crown in overlapping layers with a displaced part.
        # The outer locks taper into irregular edges at the nape and ears.
        curl = style in (1,4,7,11)
        sweep = -.27 if style in (2,3,8) else .28
        for i in range(108):
            a=i*2*pi/108+rng.uniform(-.04,.04)
            b=a+sweep+rng.uniform(-.24,.24)
            y=.862+.073*max(0,cos(a))+.042*abs(sin(a))+rng.uniform(-.014,.016)
            if style in (0,2): y+=.007*sin(2*a+.9)
            d=rng.uniform(.001,.013)
            shade=rng.uniform(.35,1.42)
            # Break up the contour with a windswept part and shorter flyaways.
            tail=rng.uniform(-.24,.13)
            tuft=rng.uniform(.003,.021) if i%6==1 else 0
            sweep_x=(-.016 if style in (0,2,3,10) else .008)
            under=cos(a)<0
            if i%3==2 and under:
                y+=rng.uniform(.032,.057)
            middle=a+.22*(b-a)
            apex=b+.06
            if curl:
                ball(0,2,(.072+thick)*sin(a),y+.023,(.08+thick)*cos(a),.012,.015,.014,shade,6)
            y=min(y,.923)
            q=taper(y)
            lock=[(y,(.065+d+tuft)*sin(a+tail)*q,(.079+d+tuft)*cos(a+tail)*q-.008,.0005,.001,.38),
              (y+.014,(.065+d+tuft*.45)*sin(a+tail*.75)*taper(y+.022),(.082+d+tuft*.45)*cos(a+tail*.75)*taper(y+.022)-.004,.006,.005,shade*.73),
              ((y+.96)/2,(.066+d+thick)*sin(middle),(.079+d+thick)*cos(middle)-.003,.009,.008,shade),
              (.954+thick,(.058+d)*sin(b),(.071+d)*cos(b),.011,.011,shade*1.23),
              (.982+thick,.04*sin(apex)+sweep_x*.4,.044*cos(apex),.014,.013,shade),
              (.995+thick+d*.56,.022*sin(apex)+sweep_x,.019*cos(apex)-.004,.007,.008,shade*.74)]
            loft(0,2,lock,6)
    if style == 9 and detail:
        for s in (-1,1):
            ring=[(.026*s+.023*cos(a*pi/8),.894+.014*sin(a*pi/8),.083) for a in range(16)]
            for p,q in zip(ring,ring[1:]+ring[:1]):tube(5,2,p,q,.0024)
            tube(5,2,(.049*s,.894,.083),(.067*s,.901,.005),.002)
        tube(5,2,(-.005,.896,.084),(.005,.896,.084),.002)
    if long:
        if style in (6,9):
            ball(0,2,0,.934,-.084,.042,.041,.04)
            if style==6: ball(0,2,0,.858,-.096,.028,.078,.03)
        else:
            ball(0,2,0,.884,-.064,.073,.075,.04)
            for s in (-1,1):ball(0,2,s*.064,.878,-.003,.024,.067,.05)

def publish(name,show=False):
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata(verts,[],faces)
    mesh.update()
    obj=bpy.data.objects.new(name,mesh)
    scene.collection.objects.link(obj)
    obj.parent=rig
    uv = mesh.uv_layers.new(name='School atlas')
    for loop in mesh.loops:
        i=loop.vertex_index
        role,shade=colors[i]
        u,v=jersey_uv.get(i,((role+.5)/16,1-max(.03,min(.97,shade*.68))))
        uv.data[loop.index].uv=(u,1-v)
    for m in mats: mesh.materials.append(m)
    for p in mesh.polygons:
        p.material_index=colors[p.vertices[0]][0]
        p.use_smooth=True
    for bone,_,_ in bones: obj.vertex_groups.new(name=bone)
    for i,(a,b,f) in enumerate(weights):
        if f>0: obj.vertex_groups[a].add([i],f,'REPLACE')
        if f<1: obj.vertex_groups[b].add([i],1-f,'REPLACE')
    obj.modifiers.new('Skin','ARMATURE').object=rig
    obj.hide_set(not show)
    obj.hide_render=not show
    mesh.calc_loop_triangles()
    return obj

def reset():
    global verts,faces,weights,colors,jersey_uv
    jersey_uv={}
    verts,faces,weights,colors=[],[],[],[]

for detail in [True,False]:
    prefix='hero' if detail else 'crowd'
    for adult in [False,True]:
        reset()
        body(adult,detail)
        name=prefix+('Adult' if adult else 'Student')
        publish(name,name=='heroStudent')
    for style in range(12):
        reset()
        head(style,detail)
        name=prefix+str(style)
        publish(name,name=='hero0')
# Author in degrees. Retain editable Blender action strips and export their
# sampled quaternion keys in the same joint order as the mesh weights.
def frame(clip,i,n):
    a=2*pi*i/n
    h=.002*sin(a)
    r=[(0,0,0)]*len(bones)
    r[1]=(2+sin(a),0,0)
    r[2]=(-2,3*sin(a),0)
    for j,k in enumerate((3,9)):
        s=1-2*j
        r[k]=(6,0,6*s)
        r[k+1]=(-14,0,0)
        r[k+3]=(0,0,2*s)
        r[k+4]=(3,0,0)
        if clip in ('sprint','attack-melee-right'):
            t=(i+j*4)%8
            h=[-.021,-.027,-.002,.014][i%4]
            r[0]=(0,6*cos(a),2*sin(a))
            r[1]=(14-2*cos(2*a),-18*cos(a),-4*sin(a))
            r[2]=(-11,8*cos(a),0)
            r[k]=([44,12,-19,-49,-53,-27,11,39][t],0,s*10)
            r[k+1]=([-80,-72,-63,-66,-71,-87,-101,-90][t],s*9,0)
            r[k+3]=([-29,0,27,28,0,-45,-66,-57][t],0,-2*s)
            r[k+4]=([23,22,26,69,122,104,77,31][t],0,0)
            r[k+5]=([-1,-22,-21,-30,-27,-17,0,16][t],0,0)
            if clip=='attack-melee-right':
                r[1]=(14,[-22,-34,-21,18,25][i],0)
                r[9]=([78,119,139,214,261][i],0,-26)
                r[10]=([-91,-116,-60,-6,-14][i],0,0)
        if clip in ('sit','die','crouch'):
            t=1 if clip!='die' else i/n
            tuck=clip=='crouch'
            h=-.224*t
            r[k+3]=((-128 if tuck else -91)*t,0,6*s)
            r[k+4]=((131 if tuck else 96)*t,0,0)
            r[k]=((-21 if tuck else -9)*t,0,7*s)
            r[k+1]=(-61*t,0,0)
            r[1]=((69 if tuck else 9)*t,0,0)
            r[2]=((27 if tuck else 5)*t,0,0)
        if clip in ('jump','fall'):
            rise=clip=='jump'
            r[1]=(12 if rise else -4,0,0)
            r[k]=((42 if j else -63) if rise else 8,0,s*(18 if rise else 62))
            r[k+1]=(-52 if rise else -27,0,0)
            r[k+3]=((-74 if j else 21) if rise else (-39 if j else -11),0,0)
            r[k+4]=((68 if j else 87) if rise else 32,0,0)
            r[k+5]=(-22,0,0)
    if clip in ('static','sit'):h=0 if clip=='static' else -.224
    if clip=='emote-yes':r[2]=(13*sin(a),0,0)
    if clip=='emote-no':r[2]=(0,26*sin(a),0)
    if clip=='holding-both':r[3]=r[9]=(-46,0,0);r[4]=r[10]=(-44,0,0)
    if clip=='interact-right':r[9]=(-38+12*sin(a),0,0);r[10]=(-42,0,0)
    if clip=='pick-up':r[1]=(27+27*cos(a),0,0)
    return h,r

rig.animation_data_create()
for clip,n,length in [('idle',6,2.3),('static',1,1),('sit',1,1),('sprint',8,.69),('jump',1,.29),
    ('fall',1,.34),('crouch',1,.28),('die',4,.32),('attack-melee-right',4,.41),
    ('holding-both',1,.5),('emote-yes',6,1.35),('emote-no',6,1.4),('interact-right',5,2),('pick-up',6,2.1)]:
    action=bpy.data.actions.new(clip)
    action.use_fake_user=True
    rig.animation_data.action=action
    action['samples']=n
    for i in range(n+1):
        h,rot=frame(clip,i,n)
        tick=1+length*30*i/n
        for j,(name,_,_) in enumerate(bones):
            b=rig.pose.bones[name]
            b.rotation_quaternion=Euler(tuple(map(radians,rot[j])),'XYZ').to_quaternion()
            b.keyframe_insert(data_path='rotation_quaternion',frame=tick)
            if j==0:
                b.location=(0,h,0)
                b.keyframe_insert(data_path='location',frame=tick)
rig.animation_data.action=bpy.data.actions['sprint']
scene.frame_end=22
scene.frame_set(1)
bpy.ops.wm.save_as_mainfile(filepath=str(here/'characters.blend'),compress=True)
export()
