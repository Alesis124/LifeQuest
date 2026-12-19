"""Generate the data-only Release asset and pin each entry to this app build."""
from pathlib import Path
import hashlib, json, zipfile, sys
app = Path(__file__).resolve().parents[1]
adir = app/'android/app/src/main/assets'
assets = Path(sys.argv[1]).resolve()
name = 'LifeQuest-IA40-datos.zip'
out = Path(sys.argv[2]).resolve()/name
if not (assets/'es40.sqlite').is_file() or not (assets/'semantica40.onnx').is_file():
    sys.exit('Faltan el diccionario o el modelo')
items = [f for f in assets.iterdir() if f.name.endswith(('.npz','.sqlite','.npy','.gz','.onnx'))]
items.extend((adir/'licencias'/file) for file in ('LEEME.txt','Apache-2.0.txt','CC-BY-SA-4.0.txt'))
def info(f):
    with f.open('rb') as src: digest=hashlib.file_digest(src,'sha256').hexdigest()
    return dict(name=f.name,size=f.stat().st_size,sha256=digest)
with zipfile.ZipFile(out,'w') as z:
    for f in sorted(items,key=lambda f:f.name):
        entry=zipfile.ZipInfo(f.name,(2026,12,18,0,0,0))
        entry.create_system=3
        entry.external_attr=0o100644<<16
        z.writestr(entry,f.read_bytes(),zipfile.ZIP_DEFLATED,9)
meta=info(out)
meta.update(tag='ia40-datos-v1', files=[info(f) for f in sorted(items,key=lambda f:f.name)],installed=sum(f.stat().st_size for f in items))
print(meta['size'], meta['installed'],meta['sha256'])
if meta['size']>=100000000:sys.exit('Supera el límite de 100 MB')
(adir/'paquete.json').write_text(json.dumps(meta,indent=2)+'\n',encoding='utf8')
