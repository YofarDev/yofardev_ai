# /// script
# dependencies=["numpy","scipy","soundfile"]
# ///
"""Sons du salon : assemble les rendus earshot (libres, faits sur ce Mac) en fichiers pour l'app.

uv run salon.py <dossier des rendus bruts> <assets/foley>
Bruts : cat_purr, switch_lamp, switch_light, city_distant, room_tone_quiet (.wav).
"""
import sys
import numpy as np,soundfile as sf
from math import gcd
from scipy.signal import butter,sosfiltfilt,resample_poly
SR=32000; B,O=(p.rstrip('/')+'/' for p in sys.argv[1:3])
def lis(n):
    x,r=sf.read(B+n+'.wav'); x=x.mean(1) if x.ndim>1 else x; g=gcd(SR,r); return resample_poly(x,SR//g,r//g)
def filt(x,k,f): return sosfiltfilt(butter(2,f,k,fs=SR,output='sos'),x)
def boucle(x,k,f):                                        # filtre sans casser la boucle : on filtre trois tours, on garde celui du milieu
    n=len(x); return filt(np.tile(x,3),k,f)[n:2*n]
def ecris(n,x,pic):
    x=x*10**(pic/20)/abs(x).max(); sf.write(O+n,x,SR,subtype='PCM_16')
    print(n,round(len(x)/SR,2),'s crete',pic,'rms',round(20*np.log10(np.sqrt((x**2).mean())),1),'dB'); return x
# ville : lointaine, derriere une fenetre ouverte (sans aigus), sur le souffle de la piece
v=lis('city_distant'); p=lis('room_tone_quiet')
assert len(v)==len(p),(len(v),len(p))
v=boucle(boucle(v,'low',1800),'high',60); v/=np.sqrt((v**2).mean()); p=p/np.sqrt((p**2).mean())
x=v+.25*p; x=np.tanh(x/(4*np.sqrt((x**2).mean())))
q=ecris('bed_city.wav',x,-9)
print('  saut a la boucle',round(abs(q[0]-q[-1]),4),'saut courant max',round(np.abs(np.diff(q)).max(),4))
# lampe : le clic de la chainette, un clic plus sec dessous
a=lis('switch_lamp'); b=lis('switch_light'); a=a/abs(a).max(); b=b/abs(b).max()
i=max(0,int(np.argmax(abs(a)))-int(.012*SR)); a=a[i:]      # le doigt touche, la lampe repond tout de suite
j=max(0,int(np.argmax(abs(b)))-int(.012*SR)); b=b[j:]
z=np.zeros(int(.45*SR)); m=min(len(z),len(a)); z[:m]+=a[:m]; m=min(len(z),len(b)); z[:m]+=.35*b[:m]
z=filt(filt(z,'low',5200),'high',140); k=int(.12*SR); z[-k:]*=np.linspace(1,0,k)
k=int(.002*SR); z[:k]*=np.linspace(0,1,k); ecris('lamp_0.wav',z,-6)
# ronron : deux respirations bout a bout, dure le temps ou le chat est content (3,6 s)
c=filt(filt(lis('cat_purr'),'low',2600),'high',90); c+=2.2*filt(c,'high',300); c/=abs(c).max();   # un haut-parleur de telephone ne rend rien sous 300 Hz
f=int(.45*SR); L=int(3.6*SR)
z=np.zeros(max(L,2*len(c)-f)); w=np.sin(np.linspace(0,np.pi/2,f))
d=c.copy(); d[-f:]*=w[::-1]; e=c.copy(); e[:f]*=w; z[:len(d)]+=d; z[len(d)-f:len(d)-f+len(e)]+=e; z=z[:L]
z[:int(.18*SR)]*=np.linspace(0,1,int(.18*SR)); k=int(.9*SR); z[-k:]*=np.cos(np.linspace(0,np.pi/2,k))**2
ecris('purr_0.wav',z,-5)
