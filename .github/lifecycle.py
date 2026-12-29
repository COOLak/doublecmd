import collections, itertools, json, os, random, re, subprocess, time
from pathlib import Path

variant = os.environ['VARIANT']
root = Path(os.environ['RUNNER_TEMP']) / 'trials'
root.mkdir()
wm = subprocess.Popen(['openbox', '--sm-disable'], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
time.sleep(1)
assert wm.poll() is None
subprocess.run(['wmctrl','-m'], check=True)
folders = ['DESKTOP','DOCUMENTS','DOWNLOAD','MUSIC','PICTURES','VIDEOS']
for parent in ('left','right'):
    for f in folders:
        (root/parent/f).mkdir(parents=True)
    for i in range(20):
        (root/parent/('sample-%02d.txt'%i)).write_text('test')
(root/'user-dirs.dirs').write_text(''.join(f'XDG_{n}_DIR="{root}/left/{n}"\n' for n in folders))
def trial(n, same, tree, delay, mode, show):
    cfg = root / str(n)
    cfg.mkdir()
    (cfg/'doublecmd.xml').write_text(
        '<doublecmd DCVersion="1.3.0 alpha" ConfigVersion="18">'
        f'<Layout><SeparateTree>{tree}</SeparateTree></Layout>'
        '<Behaviours><OnlyOneAppInstance>False</OnlyOneAppInstance><ConfirmQuit>False</ConfirmQuit></Behaviours>'
        f'<Icons><Size>24</Size><ShowMode>{show}</ShowMode><TreeIconMode>{mode}</TreeIconMode>'
        f'<PanelFolderIconMode>{mode}</PanelFolderIconMode></Icons></doublecmd>')
    log = cfg/'dc.log'
    out = cfg/'stdout'
    left, right = root/'left', root/('left' if same else 'right')
    start = time.monotonic()
    with out.open('wb') as dest:
        app = subprocess.Popen([str(Path.cwd()/'doublecmd'),'--no-splash',f'--config-dir={cfg}/',
            f'--debug-log={log}',f'--servername=Life{n}', '-L',left,'-R',right],
            env={**os.environ,'XDG_CONFIG_HOME':str(root)},stdout=dest,stderr=subprocess.STDOUT)
    found = False
    request = False
    timeout = False
    window = ''
    try:
        while time.monotonic()-start < 12 and app.poll() is None:
            rows = subprocess.check_output(['wmctrl','-lp'],text=True,errors='replace').splitlines()
            for line in rows:
                fields = line.split(None,4)
                if len(fields)==5 and fields[2] in (str(app.pid),'0','-1') and 'Double Commander' in fields[4] and 'Error' not in fields[4]:
                    window=fields[0]
                    break
            if window: break
            time.sleep(.04)
        if window:
            found = True
            time.sleep(delay)
            if app.poll() is None:
                request = subprocess.run(['wmctrl','-ic',window]).returncode==0
        if app.poll() is None:
            app.wait(timeout=6 if found else 1)
    except subprocess.TimeoutExpired:
        timeout=True
    finally:
        if app.poll() is None: app.kill()
        app.wait()
    def read(p):
        return p.read_text(errors='replace') if p.exists() else ''
    raw = read(log)+'\n'+read(out)+'\n'+read(cfg/'doublecmd.err')
    av = bool(re.search('access violation|EAccessViolation|segmentation fault', raw, re.I)) or app.returncode == -11
    peak=active=0
    for line in read(log).splitlines():
        if 'FileSystemWatcher thread starting' in line: active+=1
        if 'FileSystemWatcher thread finished' in line: active-=1
        peak=max(peak,active)
    ok = app.returncode==0 and request and 'Shutting down PixmapManager' in raw and not (cfg/'doublecmd.err').exists()
    status = 'av' if av else 'timeout' if timeout else 'pass' if ok else 'other'
    row=dict(v=variant,n=n,same=same,tree=tree,delay=delay,mode=mode,show=show,window=found,close=request,
             code=app.returncode,result=status,peak=peak,main_end='Main form destroyed' in raw,
             elapsed=round(time.monotonic()-start,2),timed_out=timeout)
    print('RESULT '+json.dumps(row, separators=(',',':')))
    if status!='pass':
        print('EVENTS',n,[m.group(0) for m in re.finditer(r'FileSystemWatcher thread (?:starting|finished)|EAccessViolation|Access violation|EThreadError|Main form destroyed|Destroying main form|Shutting down PixmapManager|frmMain.frmMainShow|Fatal Error|ExceptionOccurred|Segmentation fault',read(log))][:32])
    return status

cases=list(itertools.product([False,True],[False,True],[.25,1.25],[0,1,2],[1,3]))
random.Random(3330).shuffle(cases)
counts=collections.Counter()
try:
    for n,case in enumerate(cases,1):
        counts[trial(n,*case)]+=1
finally:
    wm.terminate()
    print('TOTAL',variant,dict(counts))
assert counts['pass']==len(cases),counts
