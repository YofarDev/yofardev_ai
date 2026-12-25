# /// script
# dependencies=["numpy","scipy","soundfile"]
# ///
"""Le moteur du cou de RoboCop : deux petits sons de servo, entierement calcules (aucun rendu a fournir).

uv run costumes.py <assets/foley>
"""
import sys
import numpy as np,soundfile as sf
from scipy.signal import butter,sosfilt
SR=32000; O=sys.argv[1].rstrip('/')+'/'; H=np.random.default_rng(21)
def filt(x,k,f): return sosfilt(butter(2,f,k,fs=SR,output='sos'),x)
def servo(nom,duree,bas,haut,fin):
    n=int(duree*SR); u=np.arange(n)/n
    monte=np.clip(u/.18,0,1); monte=monte*monte*(3-2*monte); freine=np.clip((u-.72)/.28,0,1)**2
    f=bas+(haut-bas)*monte+(fin-haut)*freine                       # le regime : il part, tient, freine
    f=f*(1+.012*np.sin(2*np.pi*31*np.arange(n)/SR)); ph=2*np.pi*np.cumsum(f)/SR
    moteur=sum(np.sin(k*ph+k)/k**1.1 for k in range(1,9))          # le bobinage
    dents=np.sin(6.5*ph)*(.6+.4*np.sin(ph))                        # les dents de l'engrenage
    souffle=filt(H.normal(0,1,n),'band',[1400,5200])*(.5+.5*np.sin(2*ph))
    x=filt(.8*moteur+.45*dents+.5*souffle,'band',[260,5600])
    x*=np.clip(u/.05,0,1)*np.cos(np.clip((u-.8)/.2,0,1)*np.pi/2)
    m=int(.09*SR); x=np.r_[x,np.zeros(m)]                          # l'arret : une butee metallique, courte
    a=n-int(.030*SR); t=np.arange(int(.075*SR))/SR
    x[a:a+len(t)]+=sum(g*np.sin(2*np.pi*q*t)*np.exp(-t/d) for q,g,d in ((1180,.9,.010),(2630,.6,.007),(410,1.1,.014)))
    x[-int(.01*SR):]*=np.linspace(1,0,int(.01*SR)); x-=x.mean(); x*=10**(-7/20)/abs(x).max()
    sf.write(O+nom,x,SR,subtype='PCM_16'); print(nom,round(len(x)/SR,2),'s crete -7 rms',round(20*np.log10(np.sqrt((x**2).mean())),1),'dB')
servo('servo_0.wav',.24,150,330,210)
servo('servo_1.wav',.19,170,290,190)
