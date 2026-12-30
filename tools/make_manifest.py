"""Build installer/manifest.json and installer/files/*.csv from the real downloads."""
import csv, glob, hashlib, json, os, re, sys, zipfile
from concurrent.futures import ProcessPoolExecutor
DL, OUT = sys.argv[1], sys.argv[2]
N = "https://www.nexusmods.com/eldenringnightreign/mods/%d?tab=files"
MODS = [
 dict(id="daybreak", name="Daybreak", version="2.1.9 Hotfix-1", want="Daybreak 2.1.9-Hotfix1 (6.2 GB, not the Legacy Patch)", url=N%578,
      glob="daybreak.zip", prefix="Daybreak 2.1.9 Hotfix-1/", dest="", key="mod/regulation.bin", pattern=r"^daybreak",
      exclude=r"^dll/ServerRedirector/|\.me3$|^tools/Save Copier/"),
 dict(id="seamless", name="Seamless Co-op", version="1.1.3", want="Nightreign Seamless Co-op v1.1.3", url=N%3,
      glob="Nightreign Seamless Co-op v1.1.3*.zip", prefix="SeamlessCoop/", dest="dll/SeamlessCoop/", key="nrsc.dll", pattern=r"nightreign seamless co-?op",
      exclude=r"nrsc_settings\.ini$"),
 dict(id="sixplayer", name="6 Player Fixes", version="1.1.1", want="Nightreign 6 Player Fixes 1.1.1", url=N%596,
      glob="Nightreign 6 Player Fixes*.zip", prefix="", dest="dll/", key="LilyHook.dll", pattern=r"6 player fixes",
      exclude=r"^(?!LilyHook\.dll$)"),
 dict(id="revenant", name="RevenantFix", version="1.0.1", want="RevenantFix 1.0.1", url=N%864,
      glob="RevenantFix 1.0.1*.zip", prefix="RevenantFix/", dest="dll/RevenantFix/", key="RevenantFix.dll", pattern=r"^revenantfix", exclude=r"^$"),
 dict(id="sixui", name="SixUI", version="1.1.0", want="SixUI 1.1.0 (main file)", url=N%1057,
      glob="SixUI 1057*.zip", prefix="SixUI/", dest="SixUI/", key="dll/SixUI.dll", pattern=r"^sixui(?!.*(daybreak|bloodmoon))", exclude=r"\.me3$"),
 dict(id="sixuidaybreak", name="SixUI Daybreak Patch", version="1.1.0", want="SixUI Daybreak 2.1.9 Patch 1.1.0 (optional files)", url=N%1057,
      glob="SixUI Daybreak*.zip", prefix="SixUI-Daybreak/", dest="SixUI-Daybreak/", key="mod/menu/01_common_h.tpf.dcx", pattern=r"^sixui.*daybreak", exclude=r"^$"),
]
def sha(f):
    h = hashlib.sha256()
    while b := f.read(1 << 22): h.update(b)
    return h.hexdigest().upper()
def part(a):
    path, names = a
    with zipfile.ZipFile(path) as z:
        out = []
        for n in names:
            with z.open(n) as f: out.append((n, z.getinfo(n).file_size, sha(f)))
        return out
def whole(p):
    with open(p, "rb") as f: return sha(f)
if __name__ == "__main__":
    res = []
    with ProcessPoolExecutor(8) as ex:
        jobs = []
        for m in MODS:
            hit = glob.glob(os.path.join(DL, m["glob"])); assert len(hit) == 1, (m["id"], hit)
            with zipfile.ZipFile(hit[0]) as z:
                names = [i.filename for i in z.infolist() if not i.is_dir() and i.filename.startswith(m["prefix"])
                         and not re.search(m["exclude"], i.filename[len(m["prefix"]):])]
            jobs.append((m, hit[0], ex.submit(whole, hit[0]), [ex.submit(part, (hit[0], names[i::32])) for i in range(32) if names[i::32]]))
        for m, p, w, parts in jobs:
            rows = sorted(r for f in parts for r in f.result()); L = len(m["prefix"])
            with open(os.path.join(OUT, "files", m["id"] + ".csv"), "w", newline="", encoding="utf-8") as f:
                c = csv.writer(f); c.writerow(["src", "dst", "size", "sha256"])
                for n, s, h in rows: c.writerow([n[L:], m["dest"] + n[L:], s, h])
            key = [r for r in rows if r[0] == m["prefix"] + m["key"]][0]
            res.append(dict(id=m["id"], name=m["name"], version=m["version"], want=m["want"], url=m["url"], pattern=m["pattern"], archivePrefix=m["prefix"],
                archiveSize=os.path.getsize(p), archiveSha256=w.result(), keyFile=m["key"], keySize=key[1], keySha256=key[2]))
            print(m["id"], len(rows), "files", sum(r[1] for r in rows))
    json.dump(dict(name="Nightreign Daybreak Co-op", setupVersion="1", gameAppId="2622380", gameVersion="1.3.3.0", dlcName="The Forsaken Hollows", dlcAppId="3531720",
        me3Zip="me3-windows-amd64.zip", me3Sha256="9B8F07C83A6AFB97C1E5D6C31CD61090EEC284B35C37EC98F3D61A7BCC632B52", mods=res),
        open(os.path.join(OUT, "manifest.json"), "w", encoding="utf-8"), indent=1)
