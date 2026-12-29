
import sys, json, subprocess, os, glob
import numpy as np, cv2
from PIL import Image

# build.py videos_dir mod_dir -> black|brown/<clip>/NNN.webp and clips.js
from concurrent.futures import ProcessPoolExecutor
SIZE=440
FPS=dict(sleep=12)
ON_TWOS={('black','quirk')}  # the model held each picture for two frames
SETTLE={}  # {(coat, clip): pose} for a clip that ends a little off its pose
SLOW=dict(drop=[(5,12),(94,105)])  # stretches played at half speed
ENDS=dict(stalk='cc',drop='cc',creep='cc',rise='lc',lie='ll',quirk='ll',patlie='ll',up='ls',sit='ss',call='ss',happy='ss',patsit='ss',paw='s-',doze='lz',sleep='zz')
def key(f):
    f=f.astype(np.float32)/255
    b=np.concatenate([f[:12].reshape(-1,3),f[:, :12].reshape(-1,3),f[:, -12:].reshape(-1,3)]); bg=np.median(b,0)
    ex=f[...,1]-np.maximum(f[...,0],f[...,2]); eb=bg[1]-max(bg[0],bg[2])
    a=1-np.clip(ex/eb,0,1)
    a=np.clip((a-0.12)/(0.92-0.12),0,1)
    # keep only the dog: biggest blob, plus soft hair near it
    n,lab,st,_=cv2.connectedComponentsWithStats((a>0.5).astype(np.uint8))
    if n>1:
        m=(lab==1+np.argmax(st[1:,4])).astype(np.uint8); m=cv2.dilate(m,np.ones((15,15),np.uint8)); a=a*m
    c=(f-(1-a[...,None])*bg)/np.maximum(a[...,None],1e-3); c=np.clip(c,0,1)
    # edge colour comes from solid fur just inside, so no fringe or outline stays
    solid=(a>0.97).astype(np.float32); solid=cv2.erode(solid,np.ones((3,3)))
    w=cv2.GaussianBlur(solid,(0,0),3)+1e-4; fill=cv2.GaussianBlur(c*solid[...,None],(0,0),3)/w[...,None]
    near=np.clip(w*20,0,1)[...,None]; mix=((1-np.clip((a-0.35)/0.6,0,1))[...,None])*near
    c=c*(1-mix)+fill*mix
    c[...,1]=np.minimum(c[...,1],np.maximum(c[...,0],c[...,2]))
    p=np.dstack([c*a[...,None],a]); p=cv2.resize(p,(size,size),interpolation=cv2.INTER_AREA)
    aa=p[...,3:]; rgb=np.where(aa>1e-3,p[...,:3]/np.maximum(aa,1e-3),0)
    return (np.clip(np.dstack([rgb,aa]),0,1)*255+.5).astype(np.uint8)

size=SIZE
def frames(src):
    cap=cv2.VideoCapture(src); fr=[]
    while True:
        ok,f=cap.read()
        if not ok: break
        fr.append(f[:,:,::-1])
    return fr
def small(r):
    a=r[...,3:].astype(np.float32)/255
    return cv2.resize(r[...,:3]*a+128*(1-a),(110,110),interpolation=cv2.INTER_AREA)
def dif(a,b): return float(np.sqrt(((a-b)**2).mean()))
def register(fr,art):
    # The video model sometimes reframes the shot. Map it back onto the key art.
    A=cv2.cvtColor(cv2.resize(cv2.imread(art),(960,960),interpolation=cv2.INTER_AREA),cv2.COLOR_BGR2GRAY)
    sift=cv2.SIFT_create(3000); ka,da=sift.detectAndCompute(A,None); best=None
    for j in (0,len(fr)-1):
        kb,db=sift.detectAndCompute(cv2.cvtColor(fr[j],cv2.COLOR_RGB2GRAY),None)
        good=[m for m,n in cv2.BFMatcher().knnMatch(db,da,k=2) if m.distance<0.72*n.distance]
        if len(good)<12: continue
        T,inl=cv2.estimateAffinePartial2D(np.float32([kb[m.queryIdx].pt for m in good]),np.float32([ka[m.trainIdx].pt for m in good]),ransacReprojThreshold=4)
        if T is None: continue
        T[:,:2]=np.eye(2)*np.hypot(T[0,0],T[1,0]); 
        P=np.float32([kb[m.queryIdx].pt for m,i in zip(good,inl) if i[0]]);Q=np.float32([ka[m.trainIdx].pt for m,i in zip(good,inl) if i[0]])
        T[:,2]=np.median(Q-P*T[0,0],0)
        if best is None or inl.sum()>best[0]: best=(int(inl.sum()),T)
    if best is None or (abs(best[1][0,0]-1)<0.02 and np.abs(best[1][:,2]).max()<6): return fr,None
    bg=np.median(fr[0][:12].reshape(-1,3),0).tolist()
    return [cv2.warpAffine(f,best[1],(960,960),flags=cv2.INTER_AREA,borderValue=bg) for f in fr],(best[0],best[1].round(2).tolist())
def mid(a,b):
    # the picture halfway between two frames, by optical flow
    g=lambda f: cv2.cvtColor(f,cv2.COLOR_RGB2GRAY); D=cv2.DISOpticalFlow_create(cv2.DISOPTICAL_FLOW_PRESET_MEDIUM)
    y,x=np.mgrid[:a.shape[0],:a.shape[1]].astype(np.float32); ga,gb=g(a),g(b)
    def half(p,flow): return cv2.remap(p,x-flow[...,0]/2,y-flow[...,1]/2,cv2.INTER_LINEAR,borderMode=cv2.BORDER_REPLICATE).astype(np.float32)
    return ((half(a,D.calc(ga,gb,None))+half(b,D.calc(gb,ga,None)))/2+.5).astype(np.uint8)
def cycle(sm):
    # two steps of a gait that match, so that the stride can repeat without a seam
    n=len(sm); S=np.array([x.ravel() for x in sm]); best=None
    for a in range(20,n-45):
        for b in range(a+12,min(a+45,n-25)):
            step=np.mean([dif(S[i],S[i+1]) for i in (a-1,a,b-1,b)]); d=np.mean([dif(S[a+k],S[b+k]) for k in (-1,0,1)])/step
            if best is None or d<best[0]: best=(d,a,b)
    return best
def one(job):
    src,out,clip=job; cv2.setNumThreads(1)
    fps=FPS.get(clip,24); fr=frames(src); step=24/fps
    c=os.path.basename(src).split('_')[0]; art=os.path.join(os.path.dirname(src),'..','grn',c+'_sit.png')
    if clip in('sit','call','patsit'):
        fr,T=register(fr,art)
        if T: print(c,clip,'registered',T,flush=True)
    if (c,clip) in SETTLE:
        # the last pose is a little off: glide back onto the key art over the last second
        _,T=register([fr[-1],fr[-1]],art.replace('_sit','_'+SETTLE[c,clip]))
        if T:
            print(c,clip,'settles',T,flush=True); k,dx,dy=T[1][0][0],T[1][0][2],T[1][1][2]; n=30; bg=np.median(fr[0][:12].reshape(-1,3),0).tolist()
            for i in range(len(fr)-n,len(fr)):
                t=(i-len(fr)+n+1)/n; t=t*t*(3-2*t); z=1+(k-1)*t
                fr[i]=cv2.warpAffine(fr[i],np.float32([[z,0,dx*t],[0,z,dy*t]]),(960,960),borderValue=bg)
    if (c,clip) in ON_TWOS: fr=[f if i%2==0 or i+1>=len(fr) else mid(fr[i-1],fr[i+1]) for i,f in enumerate(fr)]
    for a,b in reversed(SLOW.get(clip,[])):
        fr[a:b+1]=[g for i in range(a,b) for g in (fr[i],mid(fr[i],fr[i+1]))]+[fr[b]]
    idx=[int(round(i*step)) for i in range(int((len(fr)-1)/step)+1)]
    res=[key(fr[i]) for i in idx]
    if (c,clip) in SETTLE:
        # the coat loses colour through the shot: give it back, the dark hair only
        A=key(cv2.resize(cv2.imread(art.replace('_sit','_'+SETTLE[c,clip])),(960,960),interpolation=cv2.INTER_AREA)[:,:,::-1])
        def coat(r):
            p=r[(r[...,3]>250)&(r[...,:3].max(2)<150)][:,:3].astype(np.float32); return p.mean(0)
        want=coat(A)
        for i,r in enumerate(res):
            g=want/coat(r); q=r[...,:3].astype(np.float32); w=np.clip((190-q.max(2,keepdims=True))/60,0,1)
            r[...,:3]=np.clip(q*(1+(g-1)*w),0,255).astype(np.uint8)
    sm=[small(r) for r in res]
    s,e=0,len(res)
    if ENDS[clip][0]!=ENDS[clip][1] or clip in('call','happy','patsit','patlie'):
        # cut the still head and tail so that the dog reacts at once
        d0=[dif(x,sm[0]) for x in sm]; d1=[dif(x,sm[-1]) for x in sm]
        s=max(0,next((i for i,v in enumerate(d0) if v>3.0),0)-2)
        e=min(len(sm),max((i for i,v in enumerate(d1) if v>3.0),default=len(sm)-2)+4)
    res,sm=res[s:e],sm[s:e]
    seq=[];keep=[]
    for i,x in enumerate(sm):
        if keep and dif(x,sm[keep[-1]])<0.5: seq.append(len(keep)-1); continue
        keep.append(i); seq.append(len(keep)-1)
    exits=[i for i,x in enumerate(sm) if min(dif(x,sm[0]),dif(x,sm[-1]))<2.6]
    kr=[res[i] for i in keep]
    al=np.max([r[...,3] for r in kr],0)>8; ys,xs=np.where(al)
    x0,x1,y0,y1=int(max(xs.min()-1,0)),int(min(xs.max()+2,SIZE)),int(max(ys.min()-1,0)),int(min(ys.max()+2,SIZE))
    os.makedirs(out,exist_ok=True)
    for i,r in enumerate(kr): Image.fromarray(r[y0:y1,x0:x1]).save(f'{out}/{i:03d}.webp',quality=86,method=5)
    more={}
    if clip=='creep':
        d,a,b=cycle(sm); print(c,clip,'stride',a,b,'seam',round(float(d),2),'of a step',flush=True)
        if d<0.9: more=dict(loop=[a,b])
    return out,clip,dict(**more,fps=fps,x=x0,y=y0,w=x1-x0,h=y1-y0,seq=seq,exits=exits),sm[0],sm[-1],(s,e,len(sm),len(keep))
if __name__=='__main__':
    vd,md=sys.argv[1:3]; jobs=[(f'{vd}/{c}_{k}.mp4',f'{md}/{c}/{k}',k) for c in('black','brown') for k in ENDS if os.path.exists(f'{vd}/{c}_{k}.mp4')]
    M={'black':{},'brown':{}}; F={}
    with ProcessPoolExecutor(12) as ex:
        for out,k,m,a,b,info in ex.map(one,jobs):
            c=out.split('/')[-2]; M[c][k]=m; F[c,k]=(a,b); print(c,k,info,'exits',len(m['exits']),m['w'],m['h'],flush=True)
    ref=dict(c='stalk',l='lie',s='sit',z='sleep')
    for (c,k),(a,b) in F.items():
        p,q=ENDS[k]; print(c,k,'start',round(dif(a,F[c,ref[p]][0]),1),'end',round(dif(b,F[c,ref[q]][0]),1) if q!='-' else '')
    open(md+'/clips.js','w').write('// Written by tools/build.py. seq maps playback steps to image files; exits are steps close to the rest pose.\nexport default '+json.dumps(M,separators=(',',':'))+';\n')
