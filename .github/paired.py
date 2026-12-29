from pathlib import Path
import collections, json, os, random, re, subprocess
from time import monotonic
root=Path(os.environ['RUNNER_TEMP'])
lane=os.environ['LANE']
sites=root/'sites'
sites.mkdir()
rng=random.Random(723+int(os.environ['SEED']))
def trial(n, build, show, mode, first):
    cfg=sites/(str(n)+'-'+build)
    cfg.mkdir()
    option='<AutoRefresh><Options>0</Options></AutoRefresh>' if lane=='no-watch' else ''
    (cfg/'doublecmd.xml').write_text(
        '<doublecmd DCVersion="1.3.0 alpha" ConfigVersion="18">'+option+
        f'<Icons><ShowMode>{show}</ShowMode><PanelFolderIconMode>{mode}</PanelFolderIconMode><TreeIconMode>{mode}</TreeIconMode></Icons></doublecmd>')
    folder=cfg if lane not in ('separate','split') else sites/('left'+cfg.name)
    folder.mkdir(exist_ok=True)
    right=folder if lane!='split' else sites/('right'+cfg.name)
    right.mkdir(exist_ok=True)
    xdg=sites/('xdg'+cfg.name)
    xdg.mkdir()
    paths=[]
    for name in ['DESKTOP','DOCUMENTS','DOWNLOAD','MUSIC','PICTURES','VIDEOS']:
        path=folder/('Moved '+name)
        path.mkdir()
        paths.append(f'XDG_{name}_DIR="{path}"\n')
    (xdg/'user-dirs.dirs').write_text(''.join(paths))
    log=cfg/'debug.log'
    exe=root/'programs'/build/'doublecmd'
    start=monotonic()
    try:
        r=subprocess.run([exe,'--no-splash',f'--config-dir={cfg}/',f'--debug-log={log}','-L',folder,'-R',right],
            cwd=exe.parent,env={**os.environ,'XDG_CONFIG_HOME':str(xdg)},capture_output=True,timeout=14)
        code=r.returncode
        out=r.stdout+r.stderr
        timed=False
    except subprocess.TimeoutExpired as e:
        code=-9
        out=(e.stdout or b'')+(e.stderr or b'')
        timed=True
    err=cfg/'doublecmd.err'
    data=log.read_text(errors='replace') if log.exists() else ''
    raw='\n'.join([data,out.decode(errors='replace'),err.read_text(errors='replace') if err.exists() else ''])
    av=bool(re.search('access violation|EAccessViolation|segmentation fault',raw,re.I)) or code==-11
    peak=active=before=0
    checkpoints=[]
    for line in data.splitlines():
        if 'FileSystemWatcher thread starting' in line:active+=1
        if 'FileSystemWatcher thread finished' in line:active-=1
        peak=max(peak,active)
        for mark in ('frmMain.frmMainShow','PANELS_IDLE','READY_TREE','REQUEST_CLOSE','Destroying main form','Main form destroyed','Shutting down PixmapManager'):
            if mark in line:
                checkpoints.append(mark)
                if mark=='PANELS_IDLE':before=peak
    checked='READY_TREE' in data
    ok=checked and code==0 and 'REQUEST_CLOSE' in data and 'Shutting down PixmapManager' in data and not err.exists()
    status='av' if av else 'timeout' if timed else 'pass' if ok else 'other'
    item=dict(n=n,lane=lane,v=build,show=show,mode=mode,first=first,code=code,result=status,peak=peak,before=before,
              checks=checked,steps=checkpoints,err=err.exists(),elapsed=round(monotonic()-start,2),
              view_error='FileView is destroyed' in raw,critical=raw.count('GLib-GObject-CRITICAL'))
    print('PAIR '+json.dumps(item,separators=(',',':')),flush=True)
    return status
cases=[(show,mode,first) for show in (1,3) for mode in (0,2) for first in (0,1)]*4
rng.shuffle(cases)
counts=collections.Counter()
for n,(show,mode,first) in enumerate(cases,1):
    builds=['master','icons']
    if first:builds.reverse()
    for i,b in enumerate(builds):
        counts[b,trial(n,b,show,mode,i==0)]+=1
print('TOTAL',lane,dict(counts))
assert all(counts[b,'pass']==len(cases) for b in builds)
