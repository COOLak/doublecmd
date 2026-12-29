from pathlib import Path
import subprocess,os,json,re,collections
root=Path.cwd()
variant=os.environ['VARIANT']
counts=collections.Counter()
for n in range(1,41):
    mode='1' if n%2 else '3'
    cfg = root / ('tree-test-' + str(n))
    cfg.mkdir()
    (cfg / 'doublecmd.xml').write_text(
        '<doublecmd DCVersion="1.3.0 alpha" ConfigVersion="18">'
        f'<Icons><ShowMode>{mode}</ShowMode><PanelFolderIconMode>2</PanelFolderIconMode></Icons></doublecmd>')
    win = os.name == 'nt'
    if not win:
        names = ['DESKTOP', 'DOCUMENTS', 'DOWNLOAD', 'MUSIC', 'PICTURES', 'VIDEOS']
        xdg = root / ('xdg-' + str(n))
        xdg.mkdir()
        paths = []
        for name in names:
            path = cfg / ('Moved ' + name)
            path.mkdir()
            paths.append(f'XDG_{name}_DIR="{path}"\n')
        (xdg / 'user-dirs.dirs').write_text(''.join(paths))
        os.environ['XDG_CONFIG_HOME'] = str(xdg)
    exe = root / ('doublecmd.exe' if win else 'doublecmd')
    log = cfg / 'debug.log'
    timed=False
    try:
        r=subprocess.run([exe, '--no-splash', f'--config-dir={cfg}{os.sep}',
                  f'--debug-log={log}', '-L', cfg, '-R', cfg],capture_output=True,timeout=14)
        code=r.returncode
        out=(r.stdout+r.stderr).decode(errors='replace')
    except subprocess.TimeoutExpired:
        timed=True
        code=-9
        out=''
    err=cfg/'doublecmd.err'
    raw='\n'.join([out]+[f.read_text(errors='replace') for f in [log,err] if f.exists()])
    av=bool(re.search('access violation|EAccessViolation|segmentation fault', raw,re.I)) or code==-11
    data=log.read_text(errors='replace') if log.exists() else ''
    peak=active=0
    for line in data.splitlines():
        if 'FileSystemWatcher thread starting' in line:active+=1
        if 'FileSystemWatcher thread finished' in line:active-=1
        peak=max(peak,active)
    done='PANELS_IDLE' in data and (('PANEL_OK' in data and 'TREE_OK' in data) if variant.startswith('themed') else 'CONTROL_OK' in data)
    ok=done and code==0 and 'Shutting down PixmapManager' in data and not err.exists()
    status='av' if av else 'timeout' if timed else 'pass' if ok else 'other'
    counts[status]+=1
    print('RESULT '+json.dumps(dict(v=variant,n=n,show=mode,code=code,result=status,peak=peak,checks=done,thread_error='EThreadError' in raw,view_error='FileView is destroyed' in raw),separators=(',',':')))
print('TOTAL',variant,dict(counts))
assert counts['pass']==40
