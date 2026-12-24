# /// script
# dependencies=["pillow","numpy","opencv-python-headless"]
# ///
import json
import feu3_prep as p
ims=json.load(open('feu3.json'))
same=lambda a,b: a['d']==b['d']
print('image 80 = image 0 :', same(p.image((p.NB/p.FPS,False)),ims[0]))
f=p.image(((p.F0+p.NF+1)/p.FPS,True)); b=ims[p.F0+p.NF+1]
print('suite de la flambee = boucle :', same(f,b), f['aire'], b['aire'])
f=p.image((p.F0/p.FPS,True)); print('depart de la flambee = boucle :', same(f,ims[p.F0]))
