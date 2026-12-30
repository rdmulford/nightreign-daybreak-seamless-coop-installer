import hashlib,json,os,urllib.request,zipfile
# me3 is not kept in git. Fetch the exact official release if it is missing.
man=json.load(open('installer/manifest.json',encoding='utf-8')); me3='installer/'+man['me3Zip']
if not os.path.exists(me3): urllib.request.urlretrieve('https://github.com/garyttierney/me3/releases/download/v0.14.0/'+man['me3Zip'],me3)
if hashlib.sha256(open(me3,'rb').read()).hexdigest().upper()!=man['me3Sha256']: raise SystemExit('me3 checksum mismatch: delete '+me3+' and try again')
src,out='installer','dist/Daybreak-Coop-Installer.zip'; os.makedirs('dist',exist_ok=True)
with zipfile.ZipFile(out,'w',zipfile.ZIP_DEFLATED,compresslevel=9) as z:
    for d,_,fs in os.walk(src):
        for f in fs: p=os.path.join(d,f); z.write(p,'Daybreak Co-op Installer/'+os.path.relpath(p,src).replace('\\','/'))
with zipfile.ZipFile(out) as z: print('\n'.join(f'{i.file_size:>9} {i.filename}' for i in z.infolist()))
print(os.path.getsize(out),'bytes')
