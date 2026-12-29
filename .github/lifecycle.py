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
    caption = 'none'
    transient = 0
    found = False
    request = False
    timeout = False
    window = ''
    try:
        while time.monotonic()-start < 12 and app.poll() is None:
            listing = subprocess.run(['wmctrl','-lp'], capture_output=True, text=True, errors='replace')
            if listing.returncode != 0:
                if 'BadWindow' not in listing.stderr:
                    raise RuntimeError(listing.stderr)
                transient += 1
                time.sleep(.04)
                continue
            rows = listing.stdout.splitlines()
            for line in rows:
                fields = line.split(None,4)
                if len(fields)==5 and fields[2] in (str(app.pid),'0','-1') and 'Double Commander' in fields[4] and 'Error' not in fields[4]:
                    caption='versioned' if 'Double Commander 1.' in fields[4] else 'other'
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
    traces = {}
    for k,data in [('log',read(log)), ('stderr',read(out)), ('err',read(cfg/'doublecmd.err'))]:
        traces[k] = re.findall(r'(?i)EAccessViolation|Access violation|segmentation fault|EThreadError|Thread error|ExceptionOccurred|FileView is destroyed while loading file list|Destroying main form|Main form destroyed|FileSystemWatcher thread (?:starting|finished)|frmMain.frmMainShow|Shutting down PixmapManager', data)[:40]
    row=dict(v=variant,caption=caption,shown='frmMain.frmMainShow' in raw,n=n,same=same,tree=tree,delay=delay,mode=mode,show=show,window=found,close=request,
             code=app.returncode,result=status,peak=peak,main_end='Main form destroyed' in raw,
             elapsed=round(time.monotonic()-start,2),timed_out=timeout,retries=transient)
    print('RESULT '+json.dumps(row, separators=(',',':')))
    if status!='pass':
        print('TRACE',n,json.dumps(traces,separators=(',',':')))
    return status

cases=list(itertools.product([False,True],[False,True],[.25,1.25],[0,2],[3]))*4
random.Random(3330).shuffle(cases)
counts=collections.Counter()
try:
    for n,case in enumerate(cases,1):
        counts[trial(n,*case)]+=1
finally:
    wm.terminate()
    print('TOTAL',variant,dict(counts))
assert counts['pass']==len(cases),counts
