from pathlib import Path
import os
import subprocess

root = Path.cwd()
mode = os.environ.get('PANEL_MODE', '3')
case = mode + '-' + os.environ['TRIAL']
cfg = root / ('tree-test-' + case)
cfg.mkdir()
(cfg / 'doublecmd.xml').write_text(
    '<doublecmd DCVersion="1.3.0 alpha" ConfigVersion="18">'
    f'<Icons><ShowMode>{mode}</ShowMode><PanelFolderIconMode>2</PanelFolderIconMode></Icons></doublecmd>')
win = os.name == 'nt'
if not win:
    names = ['DESKTOP', 'DOCUMENTS', 'DOWNLOAD', 'MUSIC', 'PICTURES', 'VIDEOS']
    xdg = root / ('xdg-' + case)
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
print('Return code',run.returncode)
print(data[-3500:])
assert 'PANELS_IDLE' in data and 'PANEL_OK' in data
assert 'TREE_PANEL ' + mode in data
assert run.returncode == 0 and 'TREE_OK' in data
assert not (cfg / 'doublecmd.err').exists()
assert 'Shutting down PixmapManager' in data
assert 'Access violation' not in data and 'EAccessViolation' not in data
