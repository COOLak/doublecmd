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
    (cfg/'doublecmd.xml').write_text(
        '<doublecmd DCVersion="1.3.0 alpha" ConfigVersion="18">'
        f'<Icons><ShowMode>{show}</ShowMode><PanelFolderIconMode>{mode}</PanelFolderIconMode></Icons></doublecmd>')
    folder=cfg if lane.startswith('profile') else sites/('left'+cfg.name)
    folder.mkdir(exist_ok=True)
    right=folder
    xdg=sites/('xdg'+cfg.name)
    xdg.mkdir()
    paths=[]
    for name in ['DESKTOP','DOCUMENTS','DOWNLOAD','MUSIC','PICTURES','VIDEOS']:
        path=folder/('Moved '+name)
        path.mkdir()
        paths.append(f'XDG_{name}_DIR="{path}"\n')
    (xdg/'user-dirs.dirs').write_text(''.join(paths))
    log=cfg/'debug.log'
    exe=root/'programs'/('master' if build=='master' else 'icons')/'doublecmd'
    args=[] if lane=='default' else ['-L',folder,'-R',right]
    start=monotonic()
    try:
        r=subprocess.run([exe,'--no-splash',f'--config-dir={cfg}/',f'--debug-log={log}',*args],
            cwd=exe.parent,env={**os.environ,'XDG_CONFIG_HOME':str(xdg),'CHECK_ICONS':str(int(build=='full'))},capture_output=True,timeout=14)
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
        for mark in ('frmMain.frmMainShow','PANELS_IDLE','CONTROL_OK','PANEL_OK','TREE_OK','Destroying main form','Main form destroyed','Shutting down PixmapManager'):
            if mark in line:
                checkpoints.append(mark)
                if mark=='PANELS_IDLE':before=peak
    checked='PANELS_IDLE' in data and (('TREE_OK' in data and 'PANEL_OK' in data) if build=='full' else 'CONTROL_OK' in data)
    ok=checked and code==0 and 'Main form destroyed' in data and 'Shutting down PixmapManager' in data and not err.exists()
    status='av' if av else 'timeout' if timed else 'pass' if ok else 'other'
    item=dict(n=n,lane=lane,v=build,show=show,mode=mode,first=first,code=code,result=status,peak=peak,before=before,
              checks=checked,steps=checkpoints,err=err.exists(),elapsed=round(monotonic()-start,2),
              view_error='FileView is destroyed' in raw,critical=raw.count('GLib-GObject-CRITICAL'))
    print('PAIR '+json.dumps(item,separators=(',',':')))
    return status

from itertools import permutations
cases=list(permutations(['master','control','full']))*4
rng.shuffle(cases)
counts=collections.Counter()
for n,order in enumerate(cases,1):
    for build in order:
        counts[build,trial(n,build,1 if n%2 else 3,2,build==order[0])]+=1
print('TOTAL',lane,dict(counts))
assert all(counts[v,'pass']==len(cases) for v in ('master','control','full'))
