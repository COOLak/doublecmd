from pathlib import Path
import os
import subprocess

root = Path.cwd()
exe = root / ('doublecmd.exe' if os.name == 'nt' else 'doublecmd')
for n, case in enumerate(['drive', 'tab', 'quit'] * 6):
    cfg = root / ('test-' + case + str(n))
    cfg.mkdir()
    log = cfg / 'debug.log'
    run = subprocess.run([exe, '--no-splash', f'--config-dir={cfg}{os.sep}',
                          f'--debug-log={log}', '-L', cfg, '-R', cfg],
                         env={**os.environ, 'CHECK_CLOSE': case}, timeout=90)
    data = log.read_text(errors='replace') if log.exists() else ''
    print('RUN', n, case, run.returncode, flush=True)
    if run.returncode or (cfg/'doublecmd.err').exists():
        print(data[-2000:])
    assert run.returncode == 0 and not (cfg / 'doublecmd.err').exists()
    assert data.index('TASK_DONE') < data.index('Destroying main form')
    if case == 'tab':
        assert data.index('TASK_DONE') < data.index('TAB_CLOSED')
    else:
        assert data.index('QUIT_DEFERRED') < data.index('TASK_DONE')
    assert 'Shutting down PixmapManager' in data
    print('PASS', case)
