# /// script
# dependencies=["pillow","numpy","scipy","scikit-image"]
# ///
"""Decoupe les tenues dessinees sur fond vert : rig/assets/{robo,bat}-*.webp, espace.webp et tenues.json
(boites, silhouettes, ombre et lisere pour une lumiere venue de la droite `d` ou de la gauche `g`, visiere).
Usage : cd <dossier des dessins> && uv run <ici>/tenues_prep.py   (casque, masque, armure, cape .png)"""
import json,os
import numpy as np
from PIL import Image,ImageDraw
from scipy.ndimage import gaussian_filter as G,binary_fill_holes as fill,label,binary_erosion as ero,binary_dilation as dil,binary_closing as clo,distance_transform_edt as EDT
from skimage.measure import find_contours,approximate_polygon
ICI=os.path.dirname(os.path.abspath(__file__))+'/'; OUT=ICI+'rig/assets/'
rd=lambda n:np.asarray(Image.open(n).convert('RGB')).astype('f4')
def cle(a):                                   # 1 = dessin, 0 = fond vert
    r,g,b=a[...,0],a[...,1],a[...,2]; v=g-np.maximum(r,b)
    return np.clip(1-(v-14)/46,0,1)
def gros(m,n=1):                              # les n plus gros morceaux
    l,k=label(m); s=np.bincount(l.ravel()); s[0]=0; return np.isin(l,np.argsort(-s)[:n])
def poly(shape,pts):
    im=Image.new('L',(shape[1],shape[0])); ImageDraw.Draw(im).polygon(pts,fill=255); return np.asarray(im)>0
def bord(a,m):                                # couleur du bord prise a l'interieur : plus de lisere vert
    inn=ero(m>.9,iterations=2); i=EDT(~inn,return_distances=False,return_indices=True); q=a.copy(); o=~inn; q[o]=a[i[0][o],i[1][o]]; return q
D={}
def contours(m,s,o,seuil=400,tol=1.6):
    P=[]
    for c in find_contours(np.pad(m,1),.6):
        c=c[:,::-1]-1; ar=.5*abs(np.dot(c[:-1,0],c[1:,1])-np.dot(c[1:,0],c[:-1,1]))
        if ar<seuil: continue
        P.append([[round(float(x*s+o[0]),2),round(float(y*s+o[1]),2)] for x,y in approximate_polygon(c,tol)[:-1]])
    return P
def decale(m,dx,dy):                          # la silhouette deplacee ; hors de l'image on prolonge le bas
    q=np.zeros_like(m); H,W=m.shape; dx,dy=round(dx),round(dy)
    ys=np.arange(H)-dy; xs=np.arange(W)-dx; ok=(xs>=0)&(xs<W); q[:,ok]=m[np.clip(ys,0,H-1)][:,xs[ok]]; return q
def sauve(nom,a,m,s,o,ombre=30,poids=1.0,ouvert=None,sans=''):   # ouvert : ouverture a compter comme pleine ; sans : cote sans lisere             # s : unites par pixel ; o : position du coin (0,0) de l'image, en unites
    m=np.clip(G(m.astype('f4'),.7),0,1); ys,xs=np.where(m>.02); x0,x1,y0,y1=max(0,xs.min()-1),min(m.shape[1],xs.max()+2),max(0,ys.min()-1),min(m.shape[0],ys.max()+2)
    im=Image.fromarray(np.dstack([bord(a,m),m*255]).clip(0,255).astype('u1'),'RGBA').crop((x0,y0,x1,y1))
    w,h=round(im.width*poids),round(im.height*poids); im.resize((w,h),Image.LANCZOS).save(OUT+nom+'.webp',quality=90,method=6)
    P=contours(m,s,o); D[nom]=dict(box=[round(float(v),2) for v in (x0*s+o[0],y0*s+o[1],x1*s+o[0],y1*s+o[1])],px=[w,h],sil=P)
    pl=fill((m>.5)|(ouvert if ouvert is not None else False)); plein=pl.astype('f4'); dedans=m*plein
    for cote,k in (('d',1),('g',-1)):         # ombre : ce que la silhouette poussee vers la lumiere ne couvre plus
        om=G(np.clip(dedans-decale(plein,k*ombre/s,ombre*.35/s),0,1),2); li=np.clip(dedans-decale(plein,-k*2.6/s,1.2/s),0,1)
        D[nom][cote]=dict(ombre=contours(om,s,o,900,2.4),lisere=[] if cote==sans else contours(li,s,o,600,1.6))
    print(nom,D[nom]['box'],(w,h),[len(p) for p in P],{c:{q:sum(map(len,v)) for q,v in D[nom][c].items()} for c in 'dg'})
peau=lambda a:(a[...,0]>a[...,2]+32)&(a[...,0]>a[...,1]+12)&(a[...,0]>95)
# ---- casque : metal et visiere ; la peau, la bouche et le cou s'en vont
a=rd('casque.png'); m=cle(a); p=fill(clo(gros(peau(a)),iterations=6)); p=dil(p,iterations=1)
cou=poly(m.shape,[(0,1216),(0,930),(110,812),(236,897),(272,893),(272,820),(564,820),(564,893),(604,897),(726,812),(832,930),(832,1216)])
m=m*(~p)*(~cou); m=m*gros(m>.5); K=.3125; O=(422-416*K,801-938*K); sauve('robo-casque',a,m,K,O,ouvert=p|poly(m.shape,[(236,800),(604,800),(640,960),(200,960)]))
# visiere : contour du trou noir
lum=a.max(-1); vis=np.zeros(m.shape,bool); vis[462:566,130:708]=True
v=(lum<60)&vis; v=gros(ero(v,iterations=3)); v=dil(clo(v,iterations=14),iterations=2)&vis; c=max(find_contours(np.pad(G(fill(v).astype('f4'),2),1),.5),key=len)[:,::-1]-1
D['visiere']=[[round(float(x*K+O[0]),2),round(float(y*K+O[1]),2)] for x,y in approximate_polygon(c,1.2)[:-1]]
# ---- masque : deux trous pour les yeux, un pour le bas du visage ; les fentes des sourcils sont bouchees
a=rd('masque.png'); m=cle(a); s=peau(a)|(a.min(-1)>150); tr=np.zeros(m.shape,bool)
for z in ((172,728,384,886),(462,728,668,886),(190,836,650,1216)):
    q=np.zeros(m.shape,bool); q[z[1]:z[3],z[0]:z[2]]=True; tr|=fill(clo(gros(s&q),iterations=7))&q
tr[1206:,330:520]=True
f=np.zeros(m.shape,bool); f[640:735,160:384]=True; f[640:735,462:672]=True; f&=~dil(tr,iterations=9); f&=dil(peau(a)&f,iterations=8); a[f]=(37,36,36)
for x0,x1 in ((160,384),(462,672)):      # le sourcil dessine dans la fente
    z=a[640:728,x0:x1]; z[(z[...,0]-z[...,2]>9)]=(37,36,36)
cou=poly(m.shape,[(0,1216),(0,1085),(186,1112),(312,1216)])|poly(m.shape,[(832,1216),(832,1085),(644,1112),(520,1216)])
m=m*(~dil(tr,iterations=1))*(~cou); m=m*gros(m>.5); K=.285; sauve('bat-masque',a,m,K,(422-416*K,679-793*K),ouvert=tr|poly(m.shape,[(186,1000),(646,1000),(560,1216),(270,1216)]))
# ---- armure : buste (avec cou et epaulettes) devant, un bras de chaque cote derriere
a=rd('armure.png'); m=cle(a); K=.62; O=(421-602*K,801-96*K); H,W=m.shape
a[:44,490:716]=np.where((a[:44,490:716].max(-1)>70)[...,None],(44,42,40),a[:44,490:716])     # col : l'interieur clair passe derriere le menton
CG=[(293,340),(285,372),(281,395),(279,430),(279.5,460),(283,495),(289,530),(296,558),(302,580),(302,610),(312,640),(312,720)]     # bord du plastron, trait compris
CD=[(917,340),(921,372),(922,395),(922,430),(921,460),(917,500),(911,530),(904,558),(898,580),(898,610),(888,640),(888,720)]
BG=[(0,340),(130,345),(142,364),(188,370),(262,332)]; BD=[(1184,340),(1070,345),(1058,364),(1012,370),(938,332)]
cote=lambda B,C,d,fin,ext:poly((H,W),B+[(x+(d if y<585 else 0),y) for x,y in C]+[(fin,740),(fin,880),(ext,880)])
bg,bd=cote(BG,CG,0,300,0),cote(BD,CD,0,904,1184)            # ce que le buste n'a pas
ag,ad=cote(BG,CG,5,300,0),cote(BD,CD,-5,904,1184)           # le bras passe un peu sous le trait
haut=lambda c:[(((np.mgrid[:H,:W][1]-c[0])/c[2])**2+((np.mgrid[:H,:W][0]-c[1])/c[3])**2)<1][0]
for n,q,c in (('robo-bras-g',ag,(222,330,62,48)),('robo-bras-d',ad,(978,330,62,48))):
    e=haut(c)&~q; b=a.copy(); b[e]=(30,28,27); mm=np.maximum(m*q,e.astype('f4')); mm*=gros(mm>.5); sauve(n,b,mm,K,O,sans='d' if n.endswith('g') else 'g')
mm=m*(~(bg|bd)); mm*=gros(mm>.5); sauve('robo-buste',a,mm,K,O)
# ---- costume et cape
a=rd('cape.png'); m=cle(a); m*=gros(m>.5); r=(a[...,0]-a[...,2]>14)&(a[...,0]>70); a[r]=a[r].mean(-1,keepdims=True)*[.62,.6,.6]     # lisere brun : reste de la lumiere du salon
a[40:92,480:692]=np.where((m[40:92,480:692]>.5)[...,None],(30,28,27),a[40:92,480:692])
K=.64; sauve('bat-corps',a,m,K,(421-587*K,801-158*K))
# ---- l'espace : nebuleuse et etoiles sur fond noir (posee en "screen")
rng=np.random.default_rng(7); N=900
def nuage(e):
    q=np.zeros((N,N),'f4'); s,p=170.,1.
    while s>5: z=G(rng.standard_normal((N,N)).astype('f4'),s,mode='wrap'); q+=p*z/z.std(); s/=1.9; p*=.62
    q=(q-q.min())/(q.max()-q.min()); return np.clip((q-e)/(1-e),0,1)
yy,xx=np.mgrid[:N,:N]/N; voie=np.exp(-((yy-.42-.45*(xx-.5)-.05*np.sin(xx*9))/.13)**2)
n1,n2=nuage(.42),nuage(.45); v=n1*(.35+1.5*voie); r=n2*(.12+.9*voie)
c=v[...,None]*np.array([84,58,190],'f4')+r[...,None]*np.array([120,38,130],'f4')+(v*voie)[...,None]*np.array([50,30,70],'f4')
et=np.zeros((N,N),'f4')
for n,l,s in ((1500,300,.62),(260,1500,.9),(34,5200,1.5)):
    z=np.zeros((N,N),'f4'); z[rng.integers(4,N-4,n),rng.integers(4,N-4,n)]=rng.uniform(.4,1,n)*l; et+=G(z,s)
c=np.clip(c+et[...,None]*np.array([.92,.88,1]),0,255).astype('u1'); Image.fromarray(c).save(OUT+'espace.webp',quality=82,method=6)
json.dump(D,open(ICI+'tenues.json','w'))
