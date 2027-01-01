from pathlib import Path
import os
import subprocess

root = Path.cwd()
exe = root / ('doublecmd.exe' if os.name == 'nt' else 'doublecmd')
for trial in range(3):
    cfg = root / ('close-test-' + str(trial))
    left = cfg / 'left'
    right = left if trial == 0 else cfg / 'right'
    left.mkdir(parents=True)
    right.mkdir(exist_ok=True)
    (cfg/'doublecmd.xml').write_text('<doublecmd DCVersion="1.3.0" ConfigVersion="18"></doublecmd>')
    log = cfg / 'debug.log'
    try:
        result = subprocess.run([str(exe), '--no-splash', '--config-dir=' + str(cfg) + os.sep,
                                 '--debug-log=' + str(log), '-L', str(left), '-R', str(right)],
                                timeout=55, check=False)
    finally:
        data = log.read_text(errors='replace') if log.exists() else ''
        print(data[-5200:])
    assert result.returncode == 0 and 'PROBE_OK' in data
    assert 'PROBE_ERROR' not in data and 'Shutting down PixmapManager' in data
    assert not (cfg/'doublecmd.err').exists()
    for tag in ['ADDRESS', 'COPY', 'MOVE']:
        assert 'AUDIT_' + tag + '_QUIT=False' in data
        assert 'AUDIT_' + tag + '_CANCEL=OK' in data
    assert 'AUDIT_SEAL_OK' in data and 'AUDIT_DIALOG_RELEASE_OK' in data
    assert (cfg/'to/test.txt').read_bytes() == bytes([42])
    print('Passed', trial)
