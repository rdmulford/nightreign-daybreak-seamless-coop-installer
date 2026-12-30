import sys,os,hashlib
from concurrent.futures import ThreadPoolExecutor
def tree(r):
    return {os.path.relpath(os.path.join(d,f),r).replace('\\','/').lower():os.path.join(d,f) for d,_,fs in os.walk(r) for f in fs}
def h(p):
    with open(p,'rb') as f: return hashlib.file_digest(f,'sha256').hexdigest()
a,b=tree(sys.argv[1]),tree(sys.argv[2]); c=sorted(a.keys()&b.keys())
with ThreadPoolExecutor(12) as ex: ha=list(ex.map(h,(a[k] for k in c))); hb=list(ex.map(h,(b[k] for k in c)))
print(len(c),'shared; different:',[k for k,x,y in zip(c,ha,hb) if x!=y])
print('only in first:',sorted(a.keys()-b.keys())); print('only in second:',sorted(b.keys()-a.keys()))
