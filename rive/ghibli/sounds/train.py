# /// script
# dependencies=["numpy","scipy","soundfile"]
# ///
"""Sons du train : assemble les rendus earshot (libres, faits sur ce Mac) en fichiers pour l'app.

uv run train.py <dossier des rendus bruts> <assets/foley>
Bruts : wind_open, wind_window, rumble_quake, thump_soft_1..4, boom_door_1..2, curtain_draw_1 (.wav).
"""
import sys
import numpy as np,soundfile as sf
from math import gcd
from scipy.signal import butter,sosfiltfilt,resample_poly
SR=32000; B,O=(p.rstrip('/')+'/' for p in sys.argv[1:3]); H=np.random.default_rng(20)
def lis(n):
    x,r=sf.read(B+n+'.wav'); x=x.mean(1) if x.ndim>1 else x; g=gcd(SR,r); return resample_poly(x,SR//g,r//g)
def filt(x,k,f): return sosfiltfilt(butter(2,f,k,fs=SR,output='sos'),x)
def boucle(x,k,f):                                        # filtre sans casser la boucle : on filtre trois tours, on garde celui du milieu
    n=len(x); return filt(np.tile(x,3),k,f)[n:2*n]
def norme(x): return x/np.sqrt((x**2).mean())
def ecris(n,x,pic):
    x=x*10**(pic/20)/abs(x).max(); sf.write(O+n,x,SR,subtype='PCM_16')
    print(n,round(len(x)/SR,2),'s crete',pic,'rms',round(20*np.log10(np.sqrt((x**2).mean())),1),'dB'); return x
def saut(q): print('  saut a la boucle',round(abs(q[0]-q[-1]),4),'saut courant max',round(np.abs(np.diff(q)).max(),4))
D=12; N=D*SR                                             # les deux boucles ont la meme longueur que les vents
def cale(x): return np.resize(x,N)                       # une boucle qui tombe juste : 12 s, ou 2 s six fois
def choc(noms,f):                                        # une roue sur un joint de rail, vue du dedans : un coup mat
    y=[]
    for n in noms:
        c=filt(filt(lis(n),'low',f),'high',45); i=max(0,int(np.argmax(abs(c)))-int(.010*SR)); c=c[i:]
        k=int(.004*SR); c[:k]*=np.linspace(0,1,k); k=min(len(c)//2,int(.06*SR)); c[-k:]*=np.linspace(1,0,k); y.append(c/abs(c).max())
    return y
def joints(coups,sourds,echo=0):                         # ta-dam, ta-dam : deux essieux, puis les deux du bogie suivant
    x=np.zeros(N); T=D/9                                 # neuf fois par boucle, sans coupure au bout
    for m in range(9):
        for d,v in ((0,1),(.17,.72),(.56,.86),(.73,.6)):
            a=int((m*T+d+H.normal(0,.004))*SR); g=v*H.uniform(.85,1.08)
            for c,p in ((coups[H.integers(len(coups))],1),(sourds[H.integers(len(sourds))],.55)):
                for e in range(4 if echo else 1):        # le tunnel renvoie le bruit
                    idx=(a+int(e*.083*SR)+np.arange(len(c)))%N; np.add.at(x,idx,c*g*p*echo**e if e else c*g*p)
    return x
vent=cale(lis('wind_open')); vitre=cale(lis('wind_window')); grond=cale(lis('rumble_quake'))
# le roulement : grondement du plancher, air le long de la caisse, joints de rail
grave=norme(boucle(boucle(vent,'low',220),'high',50)); air=norme(boucle(boucle(vent,'low',1500),'high',300))
fond=norme(boucle(grond,'low',160)); vague=1+.10*np.sin(2*np.pi*np.arange(N)/N*3)
r=(1.0*grave+.25*fond+.42*air)*vague
j=joints(choc(['thump_soft_1','thump_soft_2','thump_soft_3','thump_soft_4'],1600),choc(['boom_door_1','boom_door_2'],700))
x=np.tanh((r+3.4*j)/6); q=ecris('bed_train.wav',x,-9); saut(q)
# le tunnel : le meme train, enferme. Plus d'air ni d'aigus, les coups renvoyes par les murs
b=norme(boucle(boucle(vitre,'low',420),'high',90))
r=(1.25*grave+.45*fond+.55*b)*vague
j=joints(choc(['thump_soft_1','thump_soft_2','thump_soft_3','thump_soft_4'],650),choc(['boom_door_1','boom_door_2'],420),echo=.55)
x=boucle(np.tanh((r+3.0*j)/6),'low',620); q=ecris('bed_tunnel.wav',x,-9); saut(q)
# rideau : les anneaux glissent sur la tringle, le temps du geste (0,4 s) et ce qui retombe
c=lis('curtain_draw_1'); e=np.convolve(c**2,np.ones(int(.4*SR)),'same'); m=int(np.argmax(e))
print('rideau : passage le plus plein a',round(m/SR,2),'s')
a=max(0,m-int(.30*SR)); c=c[a:a+int(.85*SR)].copy(); c=filt(filt(c,'low',6500),'high',160)
k=int(.02*SR); c[:k]*=np.linspace(0,1,k); k=int(.35*SR); c[-k:]*=np.cos(np.linspace(0,np.pi/2,k))**2
ecris('curtain_0.wav',c,-7)
