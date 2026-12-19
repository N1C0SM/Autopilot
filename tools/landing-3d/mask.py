import json,numpy as np,matplotlib; matplotlib.use('Agg'); import matplotlib.pyplot as plt
D='/home/claude/makehumancommunity/makehuman/makehuman/data/'
V=[];F=[];g=None
for l in open(D+'3dobjs/base.obj'):
    if l.startswith('v '): V.append(list(map(float,l.split()[1:4])))
    elif l.startswith('g '): g=l.split()[1]
    elif l.startswith('f ') and g=='body': F.append([int(t.split('/')[0])-1 for t in l.split()[1:]])
V=np.array(V); used=np.unique(np.concatenate([np.array(f) for f in F]))
w=json.load(open(D+'rigs/default_weights.mhw'))['weights']
def W(b):
    a=np.zeros(len(V))
    for i,x in w[b]: a[i]=x
    return a
br=W('breast.L')+W('breast.R'); ua=W('upperarm01.L')+W('upperarm01.R'); ua2=W('upperarm02.L')+W('upperarm02.R'); sh=W('shoulder01.L')+W('shoulder01.R')
np.save('wts.npy',np.stack([br,ua,ua2,sh]))
m=np.isin(np.arange(len(V)),used)
fig,ax=plt.subplots(1,3,figsize=(15,7))
for k,(a,b,t) in enumerate([(0,1,'front'),(2,1,'side'),(0,1,'back')]):
    sel=m&((V[:,2]>0.3) if t=='front' else (V[:,2]<0.3) if t=='back' else m)
    for name,arr,c in [('br',br,'gold'),('ua',ua,'red'),('ua2',ua2,'blue'),('sh',sh,'green')]:
        pass
    ax[k].scatter(V[sel,a],V[sel,b],s=.3,c='lightgray')
    for arr,c in [(br,'orange'),(ua,'red'),(ua2,'blue'),(sh,'green')]:
        s2=sel&(arr>.3); ax[k].scatter(V[s2,a],V[s2,b],s=1,c=c)
    ax[k].set_aspect('equal'); ax[k].set_ylim(2,7); ax[k].set_title(t)
plt.savefig('mask.png',dpi=70)
ax_=np.abs(V[:,0]); x,y,z=ax_,V[:,1],V[:,2]
ss=lambda e0,e1,v: np.clip((v-e0)/(e1-e0),0,1)
pec = ss(0.05,0.3,x)*ss(1.85,1.55,x)*ss(3.45+0.45*(x/1.7),3.75+0.45*(x/1.7),y)*ss(5.15,4.85,y)*ss(0.75,1.05,z)
delt = ss(.2,.45,ua+sh*0)*ss(-0.35,0.05,z)
tri = ss(.25,.5,ua2)*ss(0.25,-0.05,z)*ss(1.75,1.95,x)
g=np.clip(np.maximum.reduce([pec,delt,tri]),0,1)
# suavizado por vecindad de la malla
nb=[set() for _ in range(len(V))]
for f in F:
    for i in range(len(f)):
        a,b=f[i],f[(i+1)%len(f)]; nb[a].add(b); nb[b].add(a)
for it in range(4):
    g=np.array([ (g[i]+sum(g[j] for j in nb[i]))/(1+len(nb[i])) if nb[i] else g[i] for i in range(len(V))])
np.save('gold.npy',g)
fig,ax=plt.subplots(1,3,figsize=(15,7))
for k,t in enumerate(['front','side','back']):
    a=2 if t=='side' else 0
    sel=m&((V[:,2]>0.3) if t=='front' else (V[:,2]<0.3) if t=='back' else (V[:,0]>0))
    ax[k].scatter(V[sel,a],V[sel,1],s=.5,c=g[sel],cmap='copper',vmin=0,vmax=1); ax[k].set_aspect('equal'); ax[k].set_ylim(2,7)
plt.savefig('mask2.png',dpi=70)
