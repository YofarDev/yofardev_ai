# /// script
# dependencies=["pillow","numpy"]
# ///
"""Writes rig/scenes/main.yaml (JSON is valid YAML) from boxes.json. Artboard unit = canvas px / 2."""
import json, math, random
import os; O=os.path.dirname(os.path.abspath(__file__))+'/'; B=json.load(open(O+'boxes.json'))
W,H=832,1248
PX,PY=422,780                      # neck pivot in artboard units
FX,FY,CX=.16175,.1648,1021.5       # face px -> units
HX=lambda p:(p-CX)*FX
HY=lambda p:(1070+(p-177)*.3296-1560)/2
A0,C,D=68,72,86
ss=lambda a,b,x:(lambda t:t*t*(3-2*t))(min(1,max(0,(x-a)/(b-a))))
def lerp(pts,y):
    if y<=pts[0][0]: return pts[0][1]
    for (a,u),(b,v) in zip(pts,pts[1:]):
        if y<=b: return u+(v-u)*(y-a)/(b-a)
    return pts[-1][1]
def img(name,ox=0,oy=0,mesh=None,**k):       # layer placed on the canvas
    x0,y0,x1,y1=[v/2 for v in B[name]['box']]
    n=dict(image=name.replace('-','_'),src=f'assets/{name}.webp',position=[round((x0+x1)/2-ox,2),round((y0+y1)/2-oy,2)],size=[round(x1-x0,2),round(y1-y0,2)],**k)
    if mesh: n['mesh']=mesh
    return n
def fimg(name,mesh=None):                    # layer of the face close-up
    x0,y0,x1,y1=B[name]['box']; a,b,c,d=HX(x0),HY(y0),HX(x1),HY(y1)
    n=dict(image=name.replace('-','_'),src=f'assets/{name}.webp',position=[round((a+c)/2,2),round((b+d)/2,2)],size=[round(c-a,2),round(d-b,2)])
    if mesh: n['mesh']=mesh
    return n,(a,b,c,d)
def weights(box,mesh,fn):
    a,b,c,d=box; out=[]
    for j in range(mesh[1]+1):
        for i in range(mesh[0]+1):
            z,e,j_=fn(a+(c-a)*i/mesh[0],b+(d-b)*j/mesh[1])
            t=max(-1,min(1,z/D)); w={}
            m=(1-abs(t))*(1-e); w['turn_mid']=m*(1-j_); w['jaw']=m*j_; w['turn_front' if t>=0 else 'turn_back']=abs(t)*(1-e); w['turn_edge']=e
            w={k:round(v,3) for k,v in w.items() if v>.004}; out.append(w)
    return out
SK=[(-45,68),(-15,48),(10,30),(24,22)]
def zface(x,y):
    A=lerp(SK,y); r=abs(x)/A
    chin=ss(-60,10,y)
    z=C*math.sqrt(max(0,1-min(r,1)**2)); z=max(z,46*chin); z=min(z,72-14*chin)
    z+=14*math.exp(-((x/13)**2+((y+78)/22)**2))        # nose
    return z,(1-chin)*ss(.72,1,r),ss(-42,4,y)
def zhair(x,y):
    r2=(x/99)**2+((y+135)/112)**2
    z=C*1.02*math.sqrt(max(0,1-r2)); e=ss(.7,1,math.sqrt(r2))*.9; k=ss(-128,-100,y); q=ss(.72,1,abs(x)/76)
    return z*(1-k)+C*math.sqrt(max(0,1-min(1,abs(x)/80)**2))*k, e*(1-k)+q*k,0
def zglass(x,y): return 74*math.sqrt(max(0,1-(abs(x)/84)**2.4))+2,0,0
BN=['turn_mid','turn_front','turn_back','turn_edge','jaw']
def skinned(name,mesh,fn):
    n,box=fimg(name,mesh); n['skin']=dict(bones=BN,weights=weights(box,mesh,fn)); return n
def facemesh():
    # rows follow the drawn outline, so the ink line keeps one weight all the way round
    from PIL import Image; import numpy as np
    n,(a,b,c,d)=fimg('face-base'); im=np.array(Image.open(O+'rig/assets/face-base.webp').convert('RGBA'))[...,3]; h,w=im.shape
    ux,uy=(c-a)/w,(d-b)/h; V,Wt=[],[]
    rows=[0,.06,.14,.24,.34,.44,.52,.60,.66,.72,.77,.82,.865,.905,.94,.965,.985,1]
    cols=[-1.06,-.955,-.82,-.62,-.4,-.2,0,.2,.4,.62,.82,.955,1.06]
    ys_=[min(h-3,max(2,round(r*(h-1)))) for r in rows]
    ex=[(np.where(im[y]>128)[0].min(),np.where(im[y]>128)[0].max()) for y in ys_]
    for r,(l,g) in zip(rows,ex):
        y=b+(d-b)*r; mid=(l+g)/2; hw=max((g-l)/2,9); chin=ss(-46,8,y)
        for t in cols:
            px=min(w,max(0,mid+hw*t)); x=a+px*ux; q=min(1,abs(t)/1.0)
            z=C*math.sqrt(max(0,1-q*q)); z=z*(1-chin)+46*chin; z+=14*math.exp(-((x/13)**2+((y+78)/22)**2))
            e=(1-chin)*ss(.5,.93,q); j_=ss(-46,0,y); k=min(1,max(0,z/D)); m=(1-k)*(1-e)
            wt=dict(turn_mid=m*(1-j_),jaw=m*j_,turn_front=k*(1-e)*(1-j_),jaw_f=k*(1-e)*j_,turn_edge=e)
            V.append([round(px-w/2,2),round(r*h-h/2,2)]); top=sorted(wt.items(),key=lambda q_:-q_[1])[:4]; tot=sum(v for _,v in top); Wt.append({k_:round(v/tot,3) for k_,v in top if v/tot>.004})
    nc=len(cols); T=[]
    for j in range(len(rows)-1):
        for i in range(nc-1): p=j*nc+i; T+=[[p,p+1,p+nc],[p+1,p+nc+1,p+nc]]
    n['mesh']=dict(vertices=V,triangles=T); n['skin']=dict(bones=['turn_mid','turn_front','turn_edge','jaw','jaw_f'],weights=Wt); return n
# ---- eyes, in face px, left drawn, right mirrored
def P(cmds,m=False):
    f=(lambda x:2*CX-x) if m else (lambda x:x)
    return ' '.join(c if isinstance(c,str) else f'{f(c[0]):g} {c[1]:g}' for c in cmds)
WO=['M',(722,1052),'C',(735,1002),(770,975),(805,975),'C',(845,976),(872,1008),(876,1032),'C',(878,1072),(865,1100),(835,1108),'C',(800,1113),(745,1097),(722,1052),'Z']
WC=['M',(722,1070),'C',(745,1092),(775,1098),(805,1098),'C',(833,1098),(860,1088),(876,1068),'C',(866,1086),(850,1096),(835,1099),'C',(800,1101),(745,1094),(722,1070),'Z']
LO=['M',(713,1062),'C',(711,1010),(750,965),(805,965),'C',(850,965),(875,1000),(881,1032),'C',(879,1034),(876,1033),(874,1031),'C',(862,1002),(840,979),(805,979),'C',(765,979),(730,1010),(722,1064),'C',(719,1066),(715,1065),(713,1062),'Z']
LC=['M',(711,1064),'C',(738,1090),(770,1096),(805,1096),'C',(838,1096),(862,1086),(884,1064),'C',(886,1066),(885,1070),(883,1072),'C',(862,1096),(838,1109),(805,1109),'C',(770,1109),(735,1098),(712,1070),'C',(710,1068),(710,1066),(711,1064),'Z']
SH=['M',(715,1060),'C',(735,1000),(770,970),(805,970),'C',(845,970),(872,1000),(880,1036),'C',(850,998),(785,985),(715,1066),'Z']
def eye(s,m):
    f=(lambda x:2*CX-x) if m else (lambda x:x)
    return dict(group='eye_'+s,children=[
        dict(path='white_'+s,d=P(WO,m),morph=dict(shut=P(WC,m)),fill='#E3DCD4'),
        dict(group='inner_'+s,clip='white_'+s,children=[
            dict(group='pupil_'+s,position=[f(807),1053],bind=dict(x={'from':'gazeX','map':[-1,1,f(807)-34,f(807)+34]},y={'from':'gazeY','map':[-1,1,1053-26,1053+26]}),children=[
                dict(ellipse='iris_'+s,size=[80,107],fill='#15120E'),dict(ellipse='glint_'+s,position=[17,-4],size=[18,25],rotation=8,fill='#EDE7E0')]),
            dict(path='shade_'+s,d=P(SH,m),fill='#AFA9A8B0')]),
        dict(path='lash_'+s,d=P(LO,m),morph=dict(shut=P(LC,m)),fill='#120D0B')])
# ---- mouth
MX,MY=1030,1480
def mouth(hw,c,t,b):
    yc,yt,yb=MY+c,MY+t,MY+b
    q=lambda x,y:f'{x:g} {y:g}'
    def seg(s,y): return [q(MX+s*hw*.72,yc+(y-yc)*.72),q(MX+s*hw*.36,y),q(MX,y)]
    a=seg(-1,yt); d=seg(1,yt)[::-1]; e=seg(1,yb); g=seg(-1,yb)[::-1]
    return f"M{q(MX-hw,yc)} C{a[0]} {a[1]} {a[2]} C{d[1]} {d[2]} {q(MX+hw,yc)} C{e[0]} {e[1]} {e[2]} C{g[1]} {g[2]} {q(MX-hw,yc)} Z"
#          hw   corner top bottom teeth tongue
V=dict(sil=(200,-36,0,3,0,0), pp=(158,-14,2,6,0,0), ff=(150,-14,-8,26,1,0), th=(165,-20,-14,44,1,1), dd=(168,-20,-16,52,1,1),
  kk=(160,-18,-18,64,1,1), ch=(112,-4,-26,52,1,0), ss=(182,-26,-14,30,1,0), nn=(165,-20,-14,46,1,1), rr=(124,-8,-22,56,1,1),
  aa=(166,-26,-34,136,1,1), e=(192,-32,-24,82,1,1), ih=(186,-32,-20,56,1,1), oh=(104,0,-40,104,0,1), ou=(66,4,-26,52,0,0))
names=list(V)
mshapes={k:mouth(*v[:4]) for k,v in V.items()}
features=lambda kids:dict(group='fs',position=[round(-CX*FX,3),round(HY(0),3)],scale=[FX,FY],children=kids)
def named(g,n): g=dict(g); g['group']=n; return g
# The corners bend live (moods), on top of any speech shape: a wide still bone in
# the middle and a short one past each corner. The automatic weights let the curve
# handles follow only partly: weights by hand make the ends of a sad mouth wavy.
MSKIN=dict(bones=['m_mid','m_l','m_r'],weights='auto')
mouth_bones=[dict(bone='m_mid',position=[MX-99,MY-2],length=198)]+[
    dict(group=n+'_t',position=[MX,MY-14],bind=dict(rotation={'from':p,'map':[-1,1,-.41*s,.41*s]}),children=[dict(bone=n,position=[-s*200,-22],length=2)])
    for n,p,s in (('m_l','bendL',1),('m_r','bendR',-1))]
mouth_g=dict(group='mouth_t',children=[named(features(mouth_bones+[
    dict(path='mouth',d=mshapes['sil'],morph={k:v for k,v in mshapes.items() if k!='sil'},skin=MSKIN,fill='#5B211F',stroke=dict(color='#2A1812',width=9,join='round')),
    dict(group='mouth_in',clip='mouth',children=[
        dict(ellipse='tongue',position=[MX,MY+60],size=[190,90],fill='#CF6F63'),
        dict(rect='teeth',position=[MX,MY-40],size=[300,60],radius=[0,0,16,16],fill='#F3ECE1')]),
    dict(path='mouth_line',d=mshapes['sil'],morph={k:v for k,v in mshapes.items() if k!='sil'},skin=MSKIN,stroke=dict(color='#2A1812',width=9,join='round')),
    dict(path='lip',d=f'M{MX-30} 1567 Q{MX} 1571 {MX+30} 1567',stroke=dict(color='#2A1812',width=8,cap='round'))]),'fs_mouth')])
# ---- head
def brow(s):
    n,b=fimg('brow-'+s); return dict(group='brow_g_'+s,position=n['position'],bind=dict(y={'from':'brow','map':[-1,1,n['position'][1]+7,n['position'][1]-11]},rotation={'from':'brow','map':[-1,1,(.12 if s=='l' else -.12),(-.07 if s=='l' else .07)]}),children=[
        # browTilt: + lifts the inner ends (worry), - drops them (anger)
        dict(group='brow_tilt_'+s,bind=dict(rotation={'from':'browTilt','map':[-1,1,(.30 if s=='l' else -.30),(-.30 if s=='l' else .30)]}),children=[{**n,'position':[0,0]}])])
hat=img('noel-hat',PX,PY)
head=dict(group='head',position=[PX,PY],bind=dict(rotation={'from':'roll','map':[-1,1,-.244,.244]}),children=[
    dict(bone='turn_mid',length=40),dict(group='jaw_t',children=[dict(bone='jaw',length=20)]),dict(group='jaw_tf',children=[dict(bone='jaw_f',length=20)]),dict(bone='turn_front',length=40),dict(bone='turn_back',length=40),dict(bone='turn_edge',length=40),
    dict(group='ears_t',children=[fimg('ear-l')[0],fimg('ear-r')[0]]), facemesh(), mouth_g,
    dict(group='eyes_t',children=[features([eye('l',False),eye('r',True)])]),
    dict(group='brows_t',children=[brow('l'),brow('r')]),
    skinned('face-hair',[20,16],zhair), skinned('face-glasses',[16,2],zglass),
    dict(group='hat_t',children=[dict(group='hat_g',opacity=0,children=[hat])])])
torso=[8,8]
S,E_,Wr=(295,900),(150,1035),(152,832)
ang=lambda a,b:math.degrees(math.atan2(b[1]-a[1],b[0]-a[0])); dist=lambda a,b:math.dist(a,b)
u=ang(S,E_); f_=ang(E_,Wr)
rel=(f_-u+540)%360-180
arm_img=img('arm',mesh=[12,18]); arm_img['skin']=dict(bones=['upper','fore','hand'],weights=dict(falloff=4,maxBones=2))
char=dict(group='char',children=[
    dict(group='t_base',children=[dict(group='t_hoodie',children=[img('hoodie',mesh=torso)]),dict(group='t_wave',opacity=0,children=[img('wave-body',mesh=torso)])]),
    dict(group='t_noel',opacity=0,children=[img('noel-sweater',mesh=torso)]),
    dict(ellipse='neck_patch',position=[418,781],size=[78,45],fill='#B48F6D'),
    dict(group='bob',children=[head]),
    dict(bone='upper',position=list(S),rotation=round(u,3),length=round(dist(S,E_),2),children=[dict(bone='fore',rotation=round(rel,3),length=round(dist(E_,Wr),2),children=[dict(bone='hand',length=110)])]),
    dict(group='t_arm',opacity=0,children=[arm_img])])
par=lambda k:dict(x={'from':'parallax','map':[-1,1,-k,k]})
cl=img('clouds'); cx,cy=cl['position']
cl2={**cl,'image':'clouds_b','position':[cx+W,cy],'scaleX':-1}; cl3={**cl,'image':'clouds_c','position':[cx+2*W,cy]}
cl['image']='clouds_a'
random.seed(4); flakes=[]; ftr={}
for i in range(34):
    n=f'flake{i}'; x=random.uniform(240,590); r=random.uniform(1.3,3.2); sp=random.choice([1,1,2]); ph=random.random(); sw=random.uniform(4,14); k=random.choice([1,2,3])
    flakes.append(dict(circle=n,position=[x,0],radius=round(r,2),fill='#F4F6FF'))
    ftr[n+'.y']=dict(expr=f'130+660*mod(p*{sp}+{ph:.3f},1)'); ftr[n+'.x']=dict(expr=f'{x:.1f}+{sw:.1f}*sin(p*tau*{k}+{ph*6:.2f})')
back=dict(group='back',children=[
    dict(group='sky_p',bind=par(20),children=[img('sky'),dict(group='cloud_run',children=[cl,cl2,cl3])]),
    dict(group='snow_p',bind=par(12),children=[dict(group='snow',opacity=0,children=flakes)]),
    dict(group='room_p',bind=par(7),children=[img('room'),
        dict(ellipse='lamp_glow',position=[128,632],size=[420,420],blend='screen',fill=dict(gradient=dict(type='radial',center=[0,0],radius=210,stops=[[0,'#FFC46A88'],[.45,'#FF9E3A33'],[1,'#FF8A2000']]))),
        img('plants-back',mesh=[4,8]),
        img('cat',mesh=[10,4])]),dict(group='stool_p',bind=par(3),children=[img('stool')])])
front=dict(group='front',children=[dict(group='front_p',bind=par(-16),children=[img('plant-l',mesh=[4,8])])])
nodes=[dict(group='cam',position=[W/2,H/2],bind=dict(x='camX',y='camY',scaleX='zoom',scaleY='zoom'),children=[dict(group='world',position=[-W/2,-H/2],children=[
    dict(group='bg_s',position=[W/2,H/2],scale=1.05,children=[dict(group='bg_o',position=[-W/2,-H/2],children=[back])]),char,front])])]
TA,NA=.36,.22
a=f'((p-0.5)*{2*TA})'; b=f'((p-0.5)*{2*NA})'
turn={'jaw_t.scaleX':f'cos({a})','jaw_tf.scaleX':f'cos({a})','jaw_tf.x':f'{D}*sin({a})','turn_mid.scaleX':f'cos({a})','turn_front.scaleX':f'cos({a})','turn_front.x':f'{D}*sin({a})','turn_back.scaleX':f'cos({a})','turn_back.x':f'-{D}*sin({a})','turn_edge.scaleX':f'sqrt(({A0}*cos({a}))^2+({C}*sin({a}))^2)/{A0}'}
nod={'jaw_tf.y':f'{D}*sin({b})','turn_front.y':f'{D}*sin({b})','turn_back.y':f'-{D}*sin({b})'}
for g,z in [('eyes_t',62),('mouth_t',64),('brows_t',66),('hat_t',10),('ears_t',-18)]:
    if g!='hat_t': turn[g+'.scaleX']=f'cos({a})'
    turn[g+'.x']=f'{z}*sin({a})'; nod[g+'.y']=f'{z}*sin({b})'
X=lambda d:{k:dict(expr=v) for k,v in d.items()}
br='(0.5-0.5*cos(t/d*tau))'
def breathe(n): return {n+'.mesh':dict(expr=[f'x*(1+0.010*{br}*sin(v*pi))',f'y-3.2*{SCALE[n]}*{br}*(1-v)'],step='4f')}
SCALE={}   # mesh coordinates are image pixels
for n in ['hoodie','wave-body','noel-sweater']: SCALE[n.replace('-','_')]=2
tr={}
for n in SCALE: tr.update(breathe(n))
tr['bob.y']=dict(expr=f'-3.2*{br}',step='4f')
anims=dict(turn=dict(duration='1s',tracks=X(turn)),nod=dict(duration='1s',tracks=X(nod)),
  blink=dict(duration='1s',tracks={f'{k}_{s}.morph':[[0,'rest'],['1s','shut']] for k in('white','lash') for s in 'lr'}),
  breathe=dict(duration='4s',loop=True,tracks=tr),
  drift=dict(duration='110s',loop=True,tracks={'cloud_run.x':[[0,0],['110s',-2*W]]}),
  lamp=dict(duration='6s',loop=True,tracks={'lamp_glow.opacity':dict(expr='0.82+0.10*sin(p*tau)+0.05*sin(p*tau*5+1)+0.03*sin(p*tau*13)',step='3f')}),
  leaves=dict(duration='6s',loop=True,tracks={'plants_back.mesh':dict(expr=['x+7*(1-v)*sin(p*tau+v*2)','y'],step='6f'),'plant_l.mesh':dict(expr=['x+9*(1-v)^1.5*sin(p*tau+1+v*2)','y'],step='6f')}),
  cat=dict(duration='5s',loop=True,tracks={'cat.mesh':dict(expr=['x',"y-7*(1-v)*sin(u*pi)*(0.5-0.5*cos(p*tau))"],step='4f')}),
  snow_fall=dict(duration='14s',loop=True,tracks=ftr))
for k,(hw,c,t,bm,te,to) in V.items():
    o=bm-t
    anims['v_'+k]=dict(duration='1f',tracks={'mouth.morph':[[0,'rest' if k=='sil' else k]],'mouth_line.morph':[[0,'rest' if k=='sil' else k]],
      'teeth.y':[[0,MY+t-30+min(26,o*.32) if te else MY+t-60]],'teeth.scaleX':[[0,round(hw/170,3)]],'tongue.y':[[0,MY+bm+(14 if to else 70)]],'tongue.scaleX':[[0,round(hw/170,3)]],
      'jaw.y':[[0,round(max(0,bm)*FY*.75,2)]],'jaw_f.y':[[0,round(max(0,bm)*FY*.75,2)]],'lip.y':[[0,round(max(0,bm)*.5,1)]]})
R=round(rel,3); U=round(u,3)
anims.update(
  arm_off=dict(duration='1f',tracks={'t_hoodie.opacity':[[0,1]],'t_wave.opacity':[[0,0]],'t_arm.opacity':[[0,0]],'upper.rotation':[[0,U]],'fore.rotation':[[0,R]],'hand.rotation':[[0,0]]}),
  arm_up=dict(duration='0.42s',tracks={'t_hoodie.opacity':[[0,1],['0.05s',0,'hold']],'t_wave.opacity':[[0,1]],'t_arm.opacity':[[0,0],['0.05s',1,'hold']],
     'upper.rotation':[[0,U-14],['0.3s',U+4,'out'],['0.42s',U,'inOut']],'fore.rotation':[[0,R-98],['0.32s',R+9,'out'],['0.42s',R,'inOut']],'hand.rotation':[[0,-30],['0.36s',10,'out'],['0.42s',0,'inOut']]}),
  arm_wave=dict(duration='0.72s',loop=True,tracks={'t_hoodie.opacity':[[0,0]],'t_wave.opacity':[[0,1]],'t_arm.opacity':[[0,1]],'upper.rotation':dict(expr=f'{U}+1.5*sin(p*tau)'),'fore.rotation':dict(expr=f'{R}+9*sin(p*tau)'),'hand.rotation':dict(expr='13*sin(p*tau-0.7)+13*sin(0.7)*(1-min(1,p*6))*0')}),
  arm_down=dict(duration='0.34s',tracks={'t_hoodie.opacity':[[0,0],['0.32s',1,'hold']],'t_wave.opacity':[[0,1]],'t_arm.opacity':[[0,1],['0.33s',0,'hold']],'upper.rotation':[[0,U],['0.33s',U-14,'in']],'fore.rotation':[[0,R],['0.33s',R-98,'in']],'hand.rotation':[[0,0],['0.33s',-20,'in']]}),
  noel_off=dict(duration='1f',tracks={'t_base.opacity':[[0,1]],'t_noel.opacity':[[0,0]],'hat_g.opacity':[[0,0]],'hat_g.y':[[0,0]],'hat_g.rotation':[[0,0]],'snow.opacity':[[0,0]]}),
  noel_on=dict(duration='0.9s',tracks={'t_base.opacity':[[0,1],['0.18s',1],['0.26s',0]],'t_noel.opacity':[[0,0],['0.18s',1,'inOut']],'hat_g.opacity':[[0,0],['0.10s',0],['0.18s',1]],'hat_g.y':[[0,-150],['0.10s',-150],['0.42s',6,'in'],['0.52s',-4,'out'],['0.62s',0,'inOut']],'hat_g.rotation':[[0,-9],['0.42s',-2,'in'],['0.62s',0,'inOut']],'snow.opacity':[[0,0],['0.9s',1]]}),
)
loop=lambda n,an:dict(name=n,entry='on',states=dict(on=an),transitions=[])
sm=dict(Main=dict(layers=[loop('Breathe','breathe'),loop('Clouds','drift'),loop('Lamp','lamp'),loop('Leaves','leaves'),loop('Cat','cat'),loop('Snow','snow_fall'),
  dict(name='Mouth',entry='sil',states={k:'v_'+k for k in names},transitions=[{'from':'any','to':k,'when':f'viseme == {i}','mix':'0.075s'} for i,k in enumerate(names)]),
  dict(name='Arm',entry='off',states=dict(off='arm_off',up='arm_up',wave='arm_wave',down='arm_down'),transitions=[
     {'from':'off','to':'up','when':'wave'},{'from':'up','to':'wave','after':'100%'},{'from':'wave','to':'down','when':'!wave','mix':'0.08s'},{'from':'down','to':'off','after':'100%'}]),
  dict(name='Outfit',entry='plain',states=dict(plain='noel_off',noel='noel_on'),transitions=[{'from':'plain','to':'noel','when':'noel'},{'from':'noel','to':'plain','when':'!noel','mix':'0.2s'}])]))
num=lambda d=0:dict(type='number',default=d); flag=dict(type='bool',default=False)
scene=dict(artboard='Main',size=[W,H],background='#0B0F1A',
  viewModel=dict(name='Ghibli',properties=dict(lookX=num(),lookY=num(),roll=num(),gazeX=num(),gazeY=num(),blink=num(-1),brow=num(),browTilt=num(),bendL=num(),bendR=num(),viseme=num(),parallax=num(),zoom=num(1),camX=num(W/2),camY=num(H/2),wave=flag,noel=flag)),
  nodes=nodes,animations=anims,joysticks=[dict(name='look',x='turn',y='nod',bind=dict(x='lookX',y='lookY')),dict(name='lids',x='blink',bind=dict(x='blink'))],stateMachines=sm)
# gen_feu.py imports this module and writes the final scene
print('ok',len(names))
