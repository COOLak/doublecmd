from pathlib import Path
import os
import subprocess

root = Path.cwd()
mode = os.environ.get('PANEL_MODE', '3')
cfg = root / ('tree-test-' + mode)
cfg.mkdir()
from xml.sax.saxutils import quoteattr
left = cfg / 'left' / 'Downloads'
right = cfg / 'right' / 'Downloads'
for d in (left, right):
    d.mkdir(parents=True)
(cfg / 'doublecmd.xml').write_text(
    '<doublecmd DCVersion="1.3.0" ConfigVersion="18">'
    f'<Icons><ShowMode>{mode}</ShowMode><FolderIcons>'
    f'<Folder Path={quoteattr(str(left))} Icon="go-up"/>'
    f'<Folder Path={quoteattr(str(right))} Icon="does-not-exist-3349"/>'
    '</FolderIcons></Icons></doublecmd>')
win = os.name == 'nt'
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
assert 'PANELS_IDLE' in data and 'Shutting down PixmapManager' in data
assert 'Access violation' not in data and 'EAccessViolation' not in data
