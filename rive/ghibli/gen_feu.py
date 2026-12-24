# /// script
# dependencies=["pillow","numpy"]
# ///
"""Lumiere vivante : reprend le rig de gen.py et pose par-dessus des ombres vectorielles attachees aux memes os."""
import copy
from gen import *
LT=json.load(open(O+'light.json')); MESH=next(n for n in head['children'] if n.get('image')=='face_base')
def d_of(P): return ' '.join('M'+' L'.join(f'{x:g} {y:g}' for x,y in p)+' Z' for p in P)
top4=lambda w:(lambda t:{k:round(v/sum(x for _,x in t),3) for k,v in t if v>.004})(sorted(w.items(),key=lambda q:-q[1])[:4])
# poids du visage : interpolation dans les triangles du maillage de l'image
import numpy as np
mv=np.array(MESH['mesh']['vertices']); tri=np.array(MESH['mesh']['triangles']); x0,y0,x1,y1=B['face-base']['box']
from PIL import Image
iw,ih=Image.open(O+'rig/assets/face-base.webp').size
def wface(x,y,edge=False):
    p=np.array([(x-HX(x0))/(HX(x1)-HX(x0))*iw-iw/2,(y-HY(y0))/(HY(y1)-HY(y0))*ih-ih/2])
    a,b_,c_=mv[tri[:,0]],mv[tri[:,1]],mv[tri[:,2]]; u=b_-a; v=c_-a; q=p-a; den=u[:,0]*v[:,1]-u[:,1]*v[:,0]
    den=np.where(abs(den)<1e-9,1e9,den)
    l1=(q[:,0]*v[:,1]-q[:,1]*v[:,0])/den; l2=(u[:,0]*q[:,1]-u[:,1]*q[:,0])/den; L=np.stack([1-l1-l2,l1,l2],1)
    i=int(L.min(1).argmax()); L=np.clip(L[i],0,1); L/=L.sum(); w={}
    for k,t in zip(L,tri[i]):
        for bn,val in MESH['skin']['weights'][t].items(): w[bn]=w.get(bn,0)+k*val
    if edge>0:   # bord de l'ombre : la lumiere vient du decor, il suit donc moins que les traits du visage
        s=.45*edge*ss(-112,-92,y)
        for f_,g_ in (('turn_front','turn_mid'),):
            if f_ in w: w[g_]=w.get(g_,0)+s*w[f_]; w[f_]*=1-s
    return top4(w)
hb=[HX(B['face-hair']['box'][0]),HY(B['face-hair']['box'][1]),HX(B['face-hair']['box'][2]),HY(B['face-hair']['box'][3])]
def whair(x,y,edge=False): return weights((x,y,x+1,y+1),[1,1],zhair)[0]
def near(P,S):   # 0 sur la silhouette, 1 a l'interieur, en douceur
    s=np.array([[p[i][0]+(p[(i+1)%len(p)][0]-p[i][0])*k/8,p[i][1]+(p[(i+1)%len(p)][1]-p[i][1])*k/8] for p in S for i in range(len(p)) for k in range(8)])
    return [[ss(1.5,16,float(np.hypot(*(s-np.array(q)).T).min())) for q in p] for p in P]
def tint(n,kinds=('sil','shade','rim'),fn=None,bones=None,skin=None):
    out=[]
    for k in kinds:
        P=LT[n][k]
        if not P: continue
        pre={'sil':'lit','shade':'sh','rim':'rim'}[k]+'_'+n.replace('-','_')
        o=dict(path=pre,d=d_of(P),fill=dict(color='#FFFFFF',evenOdd=True) if 0 else '#FFFFFF',evenOdd=True,blend='screen' if k=='rim' else 'multiply',
               bind={'fill':{'sil':'cLit','shade':'cShade','rim':'cRim'}[k]})
        if k=='rim': o['bind']['opacity']='rimA'
        if fn:
            E_=near(P,LT[n]['sil']) if k=='shade' else [[0]*len(p) for p in P]
            o['skin']=dict(bones=bones,weights=[fn(x,y,e) for p,ee in zip(P,E_) for (x,y),e in zip(p,ee)])
        if skin: o['skin']=copy.deepcopy(skin)
        out.append(o)
    return out
G_=lambda name,kids,**k:dict(group=name,bind=dict(opacity='light'),children=kids,**k)
PLAT=copy.deepcopy(MESH); PLAT.update(image='face_plat',src='assets/face-plat.webp')
FT=tint('face-base',fn=wface,bones=MESH['skin']['bones'])
i=next(i for i,q in enumerate(FT) if q['path'].startswith('sh_')); q=copy.deepcopy(FT[i]); q.pop('bind'); q.update(path='peau_face_base',fill='#CFC9BE'); FT.insert(i,q)   # l'ombre peinte, redessinee en vecteur
hc=head['children']; ix=lambda key,val:next(i for i,n in enumerate(hc) if n.get(key)==val)
hc.insert(ix('image','face_base')+1,G_('li_plat',[PLAT]))
hc[ix('group','ears_t')]['children'].append(G_('li_ears',tint('ear-l')+tint('ear-r')))
hc.insert(ix('image','face_hair'),G_('li_face',FT))
hc.insert(ix('image','face_hair')+1,G_('li_hair',tint('face-hair',fn=whair,bones=BN)))
def body(n):   # respire avec le sweat : etirement vertical depuis le bas
    k=tint(n); y=1248
    for q in k: q['position']=[0,-y]
    return dict(group='tl_'+n.replace('-','_'),position=[0,y],opacity=1 if n=='hoodie' else 0,children=[G_('li_'+n.replace('-','_'),k)])
cc=char['children']
i=next(i for i,n in enumerate(cc) if n.get('ellipse')=='neck_patch')
cc[i:i+1]=[body('hoodie'),body('wave-body')]      # le cou fait partie des calques du sweat (retouche.py)
# ---- bras : deux morceaux rigides articules au coude, l'avant-bras par-dessus ; seul le poignet se deforme
del cc[-2:]                                        # os et image d'un seul tenant de gen.py
SH_,PV=(295,900),(153,1035); TH=ang(SH_,PV); LN=dist(SH_,PV); FA=ang(PV,Wr)
def shift(ns,o): return [dict(group=f'o_{o[2]}',position=[-o[0],-o[1]],children=ns)]
sk=dict(bones=['fore','hand'],weights=dict(falloff=4,maxBones=2))
fi=img('arm-fore',PV[0],PV[1],mesh=[8,18]); fi['skin']=copy.deepcopy(sk)
def tintf(n):
    k=tint(n,skin=sk)
    return k
for k_ in ('sil','shade','rim'): LT['arm-fore'][k_]=[[[x-PV[0],y-PV[1]] for x,y in p] for p in LT['arm-fore'][k_]]
# haut de manche : la couture reste collee a l'epaule, le reste suit le bras
def wup(x,y,edge=False):
    cut=274-16*ss(845,907,y); t=ss(0,62,cut-x); return top4({'ep_fixe':1-t,'up_b':t})
bu=B['arm-upper']['box']; ub=[v/2 for v in bu]; MU=[14,16]
ui=img('arm-upper',mesh=MU); ui['skin']=dict(bones=['ep_fixe','up_b'],weights=[wup(ub[0]+(ub[2]-ub[0])*i/MU[0],ub[1]+(ub[3]-ub[1])*j/MU[1]) for j in range(MU[1]+1) for i in range(MU[0]+1)])
upper=[dict(bone='ep_fixe',position=list(SH_),rotation=round(TH,3),length=40),dict(group='up_g',position=list(SH_),rotation=round(TH,3),children=[dict(bone='up_b',position=[0,0],rotation=0,length=round(LN,2))]),
  ui,G_('li_upper',tint('arm-upper',fn=wup,bones=['ep_fixe','up_b']))]
foreg=dict(group='fore_g',position=list(PV),children=[dict(bone='fore',position=[0,0],rotation=round(FA,3),length=round(dist(PV,Wr),2),children=[dict(bone='hand',length=110)]),fi,G_('li_fore',tintf('arm-fore'))])
cc.append(dict(group='t_arm',opacity=0,children=[*upper,foreg]))
for k_ in range(3): cc.append(dict(group=f't_d{k_}',opacity=0,children=[img(f'arm-d{k_}'),G_(f'li_d{k_}',tint(f'arm-d{k_}'))]))   # poses dessinees, montrees 4 images chacune
# ---- decors
full=lambda n,**k:dict(image=n.replace('-','_'),src=f'assets/{n}.webp',position=[W/2,H/2],size=[W,H],**k)
def patch(n,box,mesh): a_,b_,c_,d_=box; return dict(image=n,src=f'assets/{n}.webp',position=[(a_+c_)/2,(b_+d_)/2],size=[c_-a_,d_-b_],mesh=mesh)
glow=lambda n,x,y,r,cols:dict(ellipse=n,position=[x,y],size=[2*r,2*r],blend='screen',bind=dict(opacity='fire'),fill=dict(gradient=dict(type='radial',center=[0,0],radius=r,stops=cols)))
WARM=[[0,'#FFB04A70'],[.35,'#FF8A2A38'],[1,'#FF7A1800']]
random.seed(9); sp=[]; st={}
for i in range(16):
    n=f'spark{i}'; x=random.uniform(612,712); ph=random.random(); ln=random.uniform(5,13); sw=random.uniform(6,26); rise=random.uniform(230,430); s_=random.choice([1,1,2]); k=random.choice([1,2])
    sp.append(dict(rect=n,position=[x,800],size=[random.choice([2,2.6]),round(ln,1)],radius=1.2,fill=random.choice(['#FFB266','#FF9A4A','#FFD08A'])))
    q=f'mod(p*{s_}+{ph:.3f},1)'
    st[n+'.y']=dict(expr=f'760-{rise:.0f}*{q}^0.8',step='2f'); st[n+'.x']=dict(expr=f'{x:.1f}+{sw:.1f}*sin({q}*tau*{k}+{ph*6:.2f})',step='2f'); st[n+'.opacity']=dict(expr=f'min(1,{q}*8)*(1-{q})^0.7',step='2f')
# ---- braises remuees : deux gerbes d'etincelles (A et B, en alternance), et hibou dessine
def gerbe(L_,seed,n=22):
    rd=random.Random(seed); kids=[]; tr={}
    for i in range(n):
        k=f'br{L_}{i}'; x=rd.uniform(615,712); y=rd.uniform(872,925); w=rd.choice([2,2.6,3.2]); kids.append(dict(rect=k,position=[round(x,1),round(y,1)],size=[w,round(rd.uniform(4,12),1)],radius=1.2,opacity=0,fill=rd.choice(['#FFC27A','#FF9A4A','#FFE0A0','#FF7E3A'])))
        d=rd.uniform(0,.16); f=rd.uniform(.62,1-d); H_=rd.uniform(170,560); dx=rd.gauss(0,62); sw=rd.uniform(5,20); ph=rd.uniform(0,6.28); u=f'min(1,max(0,(p-{d:.3f})/{f:.3f}))'; e=f'(1-(1-{u})^2.4)'
        tr[k+'.y']=dict(expr=f'{y:.1f}-{H_:.0f}*{e}',step='2f'); tr[k+'.x']=dict(expr=f'{x:.1f}+{dx:.1f}*{e}+{sw:.1f}*{u}*sin({u}*9+{ph:.2f})',step='2f')
        tr[k+'.opacity']=dict(expr=f'min(1,{u}*14)*(1-{u})^0.8',step='2f'); tr[k+'.rotation']=dict(expr=f'{dx*.35:.1f}*(1-{u})',step='4f')
    return dict(group='gerbe'+L_,children=kids),tr
GA,TA=gerbe('A',4); GB,TB=gerbe('B',11)
FL=patch('flamme-seule',(500,560,832,968),[14,18]); FL['image']='flamme_seule'; PF=(655,905); FL['position']=[FL['position'][0]-PF[0],FL['position'][1]-PF[1]]
FL=dict(group='flambee',position=list(PF),bind=dict(scaleX={'from':'flambe','map':[0,1,1,1.16]},scaleY={'from':'flambe','map':[0,1,1,1.42]}),children=[FL])
HB=dict(z0=(640.62,240.33,753.12,404.75),z=(642.78,242.49,729.32,324.7))
hib=lambda i:dict(image=f'hibou_{i}',src=f'assets/hibou-{i}.webp',position=[round((HB['z' if i else 'z0'][0]+HB['z' if i else 'z0'][2])/2,2),round((HB['z' if i else 'z0'][1]+HB['z' if i else 'z0'][3])/2,2)],size=[round(HB['z' if i else 'z0'][2]-HB['z' if i else 'z0'][0],2),round(HB['z' if i else 'z0'][3]-HB['z' if i else 'z0'][1],2)],opacity=0 if i else 1)
back=dict(group='back',children=[
    dict(group='sc_feu',bind=dict(opacity='bgFeu'),children=[dict(group='a_fond',children=[full('bg-feu-sans-hibou')]),dict(group='a_feu',children=[patch('flamme',(500,560,832,968),[14,18]),glow('glow_feu',662,820,430,WARM),FL,dict(group='sparks',children=sp),GA,GB]),dict(group='a_hibou',children=[dict(group='hibou',children=[hib(i) for i in range(6)])]),dict(group='a_devant',children=[]),dict(ellipse='nuit',position=[662,820],size=[760,760],blend='multiply',opacity=0,bind=dict(opacity='nuit'),fill=dict(gradient=dict(type='radial',center=[0,0],radius=380,stops=[[0,'#B98C86'],[.45,'#A58E9A'],[1,'#FFFFFF']])))]),
    dict(group='sc_refuge',opacity=0,bind=dict(opacity='bgRefuge'),children=[full('bg-refuge'),patch('foyer',(680,610,832,880),[8,12]),glow('glow_foyer',790,770,330,WARM)]),
    dict(group='sc_toits',opacity=0,bind=dict(opacity='bgToits'),children=[full('bg-toits')])])
nodes=[dict(group='cam',position=[W/2,H/2],bind=dict(x='camX',y='camY',scaleX='zoom',scaleY='zoom'),children=[dict(group='world',position=[-W/2,-H/2],children=[
    dict(group='bg_p',bind=par(12),children=[dict(group='cadre_g',bind=dict(x='cadre'),children=[dict(group='bg_s',position=[W/2,H/2],scale=1.05,children=[dict(group='bg_o',position=[-W/2,-H/2],children=[back])])])]),char])])]
def drop(x):  # hors du test : tenue de Noel
    if isinstance(x,dict) and 'children' in x: x['children']=[drop(c_) for c_ in x['children'] if c_.get('group') not in ('t_noel','hat_t')]
    return x
nodes=[drop(n) for n in nodes]
# ---- animations
for k in ('drift','lamp','leaves','cat','snow_fall','noel_off','noel_on'): anims.pop(k)
anims['turn']['tracks'].pop('hat_t.x'); anims['nod']['tracks'].pop('hat_t.y')
bt=anims['breathe']['tracks']; bt.pop('noel_sweater.mesh')
for n in ('hoodie','wave_body'):
    h=1248-B[n.replace('_','-')]['box'][1]/2
    bt[n+'.mesh']=dict(expr=['x',f'y-{3.2*2*h/482:.3f}*{br}*(1-v)'],step='4f'); bt['tl_'+n+'.scaleY']=dict(expr=f'1+3.2*{br}/482',step='4f')
from scipy.interpolate import PchipInterpolator as PC
def geste(keys,dur):   # cles : t, coude x, coude y, angle avant-bras, longueur avant-bras, main -> une cle par image
    K_=np.array(keys,float); f=PC(K_[:,0],K_[:,1:]); out={k:[] for k in ('fore_g.x','fore_g.y','fore_g.rotation','fore_g.scaleY','hand.rotation','up_g.rotation','up_g.scaleX')}
    for i in range(round(dur*60)+1):
        t=min(i/60,dur); x,y,r,s_,h=f(min(max(t,K_[0,0]),K_[-1,0])); T_=f'{i}f'
        q=(1-min(s_,1))*50; rr=math.radians(r)   # raccourci : le bas du coude reste en place
        L=dist(SH_,(x,y)); e=max(0,L/LN-1)*58/L   # et le haut du bras etire ne depasse pas dessous
        for k,v in zip(out,(x-math.sin(rr)*q+(x-SH_[0])*e,y+math.cos(rr)*q+(y-SH_[1])*e,r,s_,h,ang(SH_,(x,y)),dist(SH_,(x,y))/LN)): out[k].append([T_ if i else 0,round(float(v),4)])
    return out
X0,Y0=PV
UP=[(0,163,1080,40,.62,14),(.2333,163,1080,34,.62,14),(.2833,168,1080,-16,.80,2),(.35,160,1058,-15,.98,-14),(.43,151,1031,4,1.02,-13),(.52,X0,Y0,0,1,-8.37)]
DN=[(0,X0,Y0,0,1,-8.37),(.06,151,1032,-6,1.02,-4),(.12,164,1068,-8,.84,-2),(.1667,163,1080,30,.62,8),(.40,163,1080,40,.62,14)]
SW='0.0333s'
def commut(a_,h,w): t=anims[a_]['tracks']; t.update({'t_hoodie.opacity':h,'tl_hoodie.opacity':copy.deepcopy(h),'t_wave.opacity':w,'tl_wave_body.opacity':copy.deepcopy(w),'t_arm.opacity':copy.deepcopy(w)}); t.update({f't_d{k}.opacity':[[0,0]] for k in range(3)})
def poses(a_,rig,**w):   # rig = visibilite du bras articule, w = fenetres des bras dessines
    t=anims[a_]['tracks']; t['t_arm.opacity']=rig
    for k,(i,j) in w.items(): t[f't_{k}.opacity']=[[0,0],[f'{i}f',1,'hold'],[f'{j}f',0,'hold']]
anims['arm_off']=dict(duration='1f',tracks={k:[[0,v[0][1]]] for k,v in geste(UP,.5).items()}); commut('arm_off',[[0,1]],[[0,0]])
anims['arm_up']=dict(duration='0.52s',tracks=geste(UP,.52)); commut('arm_up',[[0,1],[SW,0,'hold']],[[0,0],[SW,1,'hold']])
q_='1.5*sin(p*tau)'; ra=math.radians(1)
anims['arm_wave']=dict(duration='0.72s',loop=True,tracks={'up_g.rotation':dict(expr=f'{TH:.4f}+{q_}'),'up_g.scaleX':[[0,1]],'fore_g.scaleY':[[0,1]],
  'fore_g.x':dict(expr=f'{X0}-{(Y0-SH_[1])*ra:.4f}*{q_}'),'fore_g.y':dict(expr=f'{Y0}+{(X0-SH_[0])*ra:.4f}*{q_}'),'fore_g.rotation':dict(expr='9*sin(p*tau)'),'hand.rotation':dict(expr='13*sin(p*tau-0.7)')}); commut('arm_wave',[[0,0]],[[0,1]])
poses('arm_up',[[0,0],['14f',1,'hold']],d0=(2,6),d1=(6,10),d2=(10,14))
anims['arm_down']=dict(duration='0.40s',tracks=geste(DN,.40)); commut('arm_down',[[0,0],['0.3833s',1,'hold']],[[0,1],['0.3833s',0,'hold']])
poses('arm_down',[[0,1],['10f',0,'hold']],d2=(10,14),d1=(14,18),d0=(18,23))
def flame(u0,u1,vb,A_,low=0,h=408):   # langues de feu : une onde qui monte, nulle au bord et sur les buches
    e=f'max(0,sin(pi*min(1,max(0,(u-{u0})/{u1-u0}))))*min(1,v*5)*min(1,max(0,({vb}-v)*2.6))'
    return dict(expr=[f'x+{A_}*{e}*(sin(p*tau*4+v*9)+0.55*sin(p*tau*7+v*17+u*5))',f'y+{A_*1.1:.1f}*{e}*sin(p*tau*5+u*11)+{low*h}*max(0,sin(pi*min(1,max(0,(u-{u0-.04})/{u1-u0+.08}))))^0.5*min(1,v*5)*max(0,{vb}-v)'],step='5f')
anims['fire']=dict(duration='4s',loop=True,tracks={'flamme.mesh':flame(.12,.92,.84,13),'flamme_seule.mesh':flame(.12,.92,.84,13),'foyer.mesh':flame(.1,1.6,.62,6),**st})
anims['fire_low']=dict(duration='4s',loop=True,tracks={'flamme.mesh':flame(.12,.92,.84,9,.5),'flamme_seule.mesh':flame(.12,.92,.84,9,.5),'foyer.mesh':flame(.1,1.6,.62,6),**st})
anims['br_off']=dict(duration='1f',tracks={f'brA{i}.opacity':[[0,0]] for i in range(22)}); anims['br_offB']=dict(duration='1f',tracks={f'brB{i}.opacity':[[0,0]] for i in range(22)})
anims['gerbeA']=dict(duration='1.7s',tracks=TA); anims['gerbeB']=dict(duration='1.7s',tracks=TB)
def tetes(dur,*seq):   # seq = (image de debut, tete 0..5) ; une seule tete visible a la fois
    t={f'hibou_{k}.opacity':[[0,1 if seq[0][1]==k else 0]] for k in range(1,6)}
    for (_,a),(f_,b_) in zip(seq,seq[1:]):
        if a==b_: continue
        if a: t[f'hibou_{a}.opacity'].append([f'{f_}f',0,'hold'])
        if b_: t[f'hibou_{b_}.opacity'].append([f'{f_}f',1,'hold'])
    return dict(duration=f'{dur}f',tracks=t)
anims['h_repos']=tetes(1,(0,0))
anims['h_clin']=tetes(12,(0,1),(7,0))
anims['h_tourne']=tetes(150,(0,1),(4,2),(10,3),(112,2),(119,1),(125,0))
anims['h_penche']=tetes(130,(0,1),(5,4),(104,1),(110,0))
anims['h_hulule']=tetes(210,(0,1),(6,5),(50,0),(74,5),(92,0),(100,5),(118,0),(126,5),(186,1),(194,0))
L_=sm['Main']['layers']; sm['Main']['layers']=[l for l in L_ if l['name'] not in('Clouds','Lamp','Leaves','Cat','Snow','Outfit')]+[dict(name='Fire',entry='on',states=dict(on=dict(blend='gust',animations=dict(fire=0,fire_low=1))),transitions=[]),
  *[dict(name='Braises'+x,entry='off',states=dict(off='br_off' if x=='A' else 'br_offB',jet='gerbe'+x),transitions=[{'from':'off','to':'jet','when':'braises'+x},{'from':'jet','to':'off','after':'100%'}]) for x in 'AB'],
  dict(name='Hibou',entry='repos',states=dict(repos='h_repos',**{k:'h_'+k for k in ('clin','tourne','penche','hulule')}),transitions=[t for k in ('clin','tourne','penche','hulule') for t in ({'from':'repos','to':k,'when':'hibou_'+k},{'from':k,'to':'repos','after':'100%'})])]
col=lambda d:dict(type='color',default=d)
trig=dict(type='trigger')
vm=scene['viewModel']['properties']; vm.pop('noel'); vm.update(cLit=col('#FFC2A8'),cShade=col('#6696FA'),cRim=col('#FFAE58'),rimA=num(1),light=num(1),fire=num(1),gust=num(0),bgFeu=num(1),bgRefuge=num(0),bgToits=num(0),nuit=num(0),flambe=num(0),cadre=num(0),vent=num(.3),braisesA=trig,braisesB=trig,hibou_clin=trig,hibou_tourne=trig,hibou_penche=trig,hibou_hulule=trig)
# ---- modules : chacun remplace SES calques, animations et couches (voir outil/LISEZMOI.md)
def cherche(nom,ns=None):   # le noeud qui porte ce nom (group, image, path, ellipse, rect...)
    for n in (nodes if ns is None else ns):
        if nom in [v for v in n.values() if isinstance(v,str)]: return n
        q=cherche(nom,n.get('children',[]))
        if q: return q
couches=sm['Main']['layers']
def couche(nom): return next(l for l in couches if l['name']==nom)
import glob,importlib.util
for f_ in sorted(glob.glob(O+'modules/*.py')):
    sp_=importlib.util.spec_from_file_location(os.path.basename(f_)[:-3],f_); m_=importlib.util.module_from_spec(sp_); sp_.loader.exec_module(m_); m_.applique(globals()); print('module',sp_.name)
scene.update(nodes=nodes,animations=anims,stateMachines=sm)
os.makedirs(O+'rig/scenes',exist_ok=True)
open(O+'rig/scenes/main.yaml','w').write(json.dumps(scene,indent=1))
