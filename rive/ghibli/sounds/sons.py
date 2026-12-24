# /// script
# dependencies=["numpy","scipy","soundfile"]
# ///
"""Sons du feu de camp : assemble les rendus earshot (libres, faits sur ce Mac) en fichiers pour l'app."""
import numpy as np,soundfile as sf
from scipy.signal import butter,sosfiltfilt,resample_poly
SR=32000; B='brut/'; O='../app/assets/'
def lis(n):
    x,r=sf.read(B+n+'.wav'); x=x.mean(1) if x.ndim>1 else x; return resample_poly(x,SR//8000,r//8000)
def filt(x,k,f): return sosfiltfilt(butter(2,f,k,fs=SR,output='sos'),x)
def ecris(n,x,pic): x=x*10**(pic/20)/abs(x).max(); sf.write(O+n,x,SR,subtype='PCM_16'); print(n,round(len(x)/SR,2),'s rms',round(20*np.log10(np.sqrt((x**2).mean())),1),'dB')
rng=np.random.default_rng(6)
x=lis('feu'); r=np.sqrt((x**2).mean()); x=np.tanh(x/(5*r))      # les gros craquements ecrases : le lit du feu reste audible entre eux
ecris('fond_feu.wav',x,-6); ecris('fond_grillons.wav',lis('grillons'),-9)
for n in ('fond_feu','fond_grillons'):
    q,_=sf.read(O+n+'.wav'); print(n,'saut a la boucle',round(abs(q[0]-q[-1]),4),'saut courant max',round(np.abs(np.diff(q)).max(),4))
# hibou : hou... hou-hou-houuu, cale sur les images ou la gorge se gonfle
y=np.zeros(int(SR*4.2))
for f,t,g in (('h1',.10,.9),('h2',1.23,.65),('h3',1.67,.7),('h4',2.10,1)):
    h=lis(f); i=int(t*SR); h=h/abs(h).max()*g; y[i:i+len(h)]+=h[:len(y)-i]
echo=np.zeros_like(y)                                     # le bois autour : deux echos sourds
for d,g in ((.19,.22),(.37,.13)): k=int(d*SR); echo[k:]+=g*y[:-k]
ecris('hibou.wav',filt(y+filt(echo,'low',900),'low',2600),-5)
# braises : une bouffee douce et une poignee de crepitements, deux variantes
for v,b in enumerate(('bouffee','bouffee2')):
    x=filt(lis(b),'low',3200); x=x/abs(x).max()*.5; n=int(SR*1.9); z=np.zeros(n); m=min(n,len(x)); z[:m]=x[:m]
    for _ in range(46):
        t=.05+rng.gamma(1.6,.28); L=int(SR*rng.uniform(.002,.009)); i=int(t*SR)
        if i+L*4>n: continue
        c=rng.standard_normal(L*4)*np.exp(-np.arange(L*4)/L); z[i:i+L*4]+=c*rng.uniform(.05,.42)*np.exp(-t*.7)
    z=filt(z,'high',160); z[-int(.3*SR):]*=np.linspace(1,0,int(.3*SR)); ecris(f'braises{v}.wav',z,-4)
