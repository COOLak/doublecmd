from pathlib import Path
import os
import subprocess

root = Path.cwd()
cfg = root / 'tree-test'
cfg.mkdir()
win = os.name == 'nt'
if not win:
    names = ['DESKTOP', 'DOCUMENTS', 'DOWNLOAD', 'MUSIC', 'PICTURES', 'VIDEOS']
    paths = []
    for name in names:
        path = cfg / ('Moved ' + name)
        path.mkdir()
        paths.append(f'XDG_{name}_DIR="{path}"\n')
    (cfg / 'user-dirs.dirs').write_text(''.join(paths))
    os.environ['XDG_CONFIG_HOME'] = str(cfg)
exe = root / ('doublecmd.exe' if win else 'doublecmd')
log = cfg / 'debug.log'
run = subprocess.Popen([exe, '--no-splash', f'--config-dir={cfg}{os.sep}',
                      f'--debug-log={log}', '-L', cfg, '-R', cfg])
try:
    run.wait(timeout=45)
except subprocess.TimeoutExpired:
    print(log.read_text(errors='replace')[-3000:] if log.exists() else 'No debug log')
    if not win:
        subprocess.run(['xwininfo', '-root', '-tree'], timeout=5)
    run.kill()
    run.wait()
    raise
data = log.read_text(errors='replace') if log.exists() else ''
print(data[-3500:])
assert run.returncode == 0 and 'TREE_OK' in data
assert not (cfg / 'doublecmd.err').exists()
