# /// script
# dependencies=["pillow","numpy","scipy","scikit-image"]
# ///
# Decoupe les cartes de lumiere (mix/*-doux.png) en polygones par calque -> light.json (unites du plan de travail).
import json
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter as G, distance_transform_edt as EDT, shift, label
from skimage.measure import find_contours, approximate_polygon
import os
O=os.path.dirname(os.path.abspath(__file__))+'/'; B=json.load(open(O+'boxes.json')); W,H=1664,2496
PX,PY,CX=422,780,1021.5
HX=lambda p:(p-CX)*.16175
HY=lambda p:(1070+(p-177)*.3296-1560)/2
def alpha(n,face):
    x0,y0,x1,y1=B[n]['box']
    if face: x0,x1=2*(PX+HX(x0)),2*(PX+HX(x1)); y0,y1=2*(PY+HY(y0)),2*(PY+HY(y1))
    im=Image.open(O+f'rig/assets/{n}.webp').convert('RGBA').split()[3]; w,h=im.size
    # sortie(X,Y) -> source
    t=(w/(x1-x0),0,-x0*w/(x1-x0),0,h/(y1-y0),-y0*h/(y1-y0))
    return np.asarray(im.transform((W,H),Image.AFFINE,t,Image.BICUBIC)).astype('f4')/255
def lum(name,at,size):
    r=np.full((H,W),.46,'f4'); m=np.asarray(Image.open(O+f'ref/{name}.png').convert('L')).astype('f4')/255
    r[at[1]:at[1]+size[1],at[0]:at[0]+size[0]]=m[:size[1],:size[0]]; return r
F=('ear-l','ear-r','face-base','face-hair'); BD=('hoodie','wave-body','arm-upper','arm-fore')
A={n:alpha(n,n in F) for n in F+BD}
yy,xx=np.mgrid[:H,:W]; patch=(((xx/2-418)/39)**2+((yy/2-781)/22.5)**2<1)
rest=lum('gauche-doux',(238,996),(1200,1500)); salut=rest
over=lambda ns:np.max([A[n] for n in ns],0) if ns else np.zeros((H,W),'f4')
head=over(F)
def polys(mask,minarea,tol=.75,seg=40):
    out=[]; m=np.pad(mask,1)
    for c in find_contours(m,.5):
        c=c[:,::-1]-1+.5
        a=.5*abs(np.dot(c[:-1,0],c[1:,1])-np.dot(c[1:,0],c[:-1,1]))
        if a<minarea: continue
        p=approximate_polygon(c,tol)[:-1]; q=[]
        if len(p)<3: continue
        for i in range(len(p)):
            u,v=p[i],p[(i+1)%len(p)]; k=max(1,int(np.ceil(np.hypot(*(v-u))/seg)))
            q+=[u+(v-u)*j/k for j in range(k)]
        out.append(q)
    return out
def part(n,above,m,hidden_dark,whole,sil=None):
    a=A[n] if sil is None else sil; cover=over(above); vis=(a>.6)&(cover<.3)
    known=(EDT(vis)>(2 if n.startswith('arm') else 4))&(abs(m-.46)>.27)
    dark=np.zeros_like(known)
    if hidden_dark: dark=(EDT(over(F if n in BD[:2] else above)>.5)>9)&(a>.3)
    val=np.where(dark,0,m); src=known|dark
    i=EDT(~src,return_distances=False,return_indices=True); v=(val[i[0],i[1]]>.5).astype('f4')
    v=G(v,1.6); body=np.clip((G(a,1.2)-(.78 if not n.startswith('arm') else np.where(G(over(['wave-body','arm-upper'] if n=='arm-fore' else ['wave-body']),3)>.5,.42,.78)))*4+.5,0,1)       # silhouette rentree dans le trait
    if n.startswith('arm'): v=np.ones_like(v)      # pas de carte de gauche pour le salut : teinte simple, aucune ombre inventee
    if n=='wave-body': v=np.where((xx<760)&(yy>1700),1,v)      # les plis du bras baisse n'existent pas ici
    shade=np.minimum(body,1-v)
    r=np.clip(whole-shift(whole,(4,11),order=1),0,1); r=G(r*(a>.5)*(cover<.5)*(v>.5),1.3)
    f=lambda P:[[[round(float(x)/2-ox,2),round(float(y)/2-oy,2)] for x,y in p] for p in P]
    ox,oy=(PX,PY) if n in F else (0,0)
    d=dict(sil=f(polys(body,200)),shade=f(polys(shade,60)),rim=f(polys(r,40,.55)))
    print(n,{k:(len(p),sum(map(len,p))) for k,p in d.items()}); return d
w1=np.maximum(head,A['hoodie']); w2=np.maximum.reduce([head,A['wave-body'],A['arm-upper'],A['arm-fore']])
out={'ear-l':part('ear-l',['face-base','face-hair'],rest,0,w1),'ear-r':part('ear-r',['face-base','face-hair'],rest,0,w1),
 'face-base':part('face-base',['face-hair'],rest,1,w1),'face-hair':part('face-hair',[],rest,0,w1),
 'hoodie':part('hoodie',F,rest,1,w1),
 'wave-body':part('wave-body',list(F)+['arm-upper','arm-fore'],salut,1,w2),
 'arm-upper':part('arm-upper',['arm-fore'],salut,1,w2),'arm-fore':part('arm-fore',[],salut,0,w2)}
for k in range(3):     # bras dessines : teinte simple seulement (ni ombre ni lisere)
    n=f'arm-d{k}'; a=alpha(n,0); body=np.clip((G(a,.8)-.45)*4+.5,0,1)
    out[n]=dict(sil=[[[round(float(x)/2,2),round(float(y)/2,2)] for x,y in p] for p in polys(body,200)],shade=[],rim=[])
json.dump(out,open(O+'light_gauche.json','w'))
