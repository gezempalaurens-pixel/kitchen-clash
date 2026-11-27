"""Downloads only the Godot 4.3 web export templates (range requests on the 1 GB .tpz)."""
import io, zipfile, urllib.request, sys, os
URL="https://github.com/godotengine/godot/releases/download/4.3-stable/Godot_v4.3-stable_export_templates.tpz"
req=urllib.request.Request(URL, method="HEAD"); final=urllib.request.urlopen(req).geturl()
class R(io.RawIOBase):
    def __init__(s,u):
        s.u=u; s.pos=0
        s.size=int(urllib.request.urlopen(urllib.request.Request(u,method="HEAD")).headers["Content-Length"])
    def seekable(s): return True
    def readable(s): return True
    def tell(s): return s.pos
    def seek(s,o,w=0):
        s.pos = o if w==0 else (s.pos+o if w==1 else s.size+o); return s.pos
    def readinto(s,b):
        n=len(b)
        if s.pos>=s.size: return 0
        end=min(s.size,s.pos+n)-1
        d=urllib.request.urlopen(urllib.request.Request(s.u,headers={"Range":f"bytes={s.pos}-{end}"})).read()
        b[:len(d)]=d; s.pos+=len(d); return len(d)
f=io.BufferedReader(R(final), buffer_size=1<<20)
z=zipfile.ZipFile(f)
names=[n for n in z.namelist() if n.endswith("web_nothreads_release.zip") or n.endswith("web_nothreads_debug.zip") or n.endswith("version.txt")]
print(names)
out=os.path.expanduser("~/.local/share/godot/export_templates/4.3.stable"); os.makedirs(out,exist_ok=True)
for n in names:
    if n.endswith("/"): continue
    data=z.read(n); open(os.path.join(out,os.path.basename(n)),"wb").write(data); print("got",n,len(data))
