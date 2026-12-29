from ctypes import WINFUNCTYPE, byref, create_unicode_buffer, windll
from ctypes.wintypes import BOOL, DWORD, HWND, LPARAM
from pathlib import Path
from subprocess import Popen, TimeoutExpired
from time import sleep, monotonic
import collections, itertools, random

user = windll.user32
callback = WINFUNCTYPE(BOOL, HWND, LPARAM)
root = Path.cwd()
exe = root / "doublecmd.exe"
assert exe.exists()

def close_trial(index, same, tree, delay):
    cfg = root / ("trial-" + str(index))
    cfg.mkdir()
    (cfg / "doublecmd.xml").write_text(
        '<doublecmd DCVersion="1.3.0 alpha" ConfigVersion="18">'
        f'<Layout><SeparateTree>{tree}</SeparateTree></Layout>'
        '<Behaviours><OnlyOneAppInstance>False</OnlyOneAppInstance><ConfirmQuit>False</ConfirmQuit></Behaviours>'
        '<Icons><ShowMode>3</ShowMode></Icons></doublecmd>')
    left = cfg / "left"
    right = cfg / "right"
    for folder in (left, right):
        folder.mkdir()
        for i in range(20):
            (folder / str(i)).write_text("test")
    log = cfg / "dc.log"
    err = cfg / "doublecmd.err"
    app = Popen([exe, "--no-splash", "--config-dir=" + str(cfg) + "\\",
                 f"--debug-log={log}", f"--servername=Shutdown{index}",
                 "-L", left, "-R", left if same else right])
    closed = False
    timeout = False
    windows = []
    classes = set()

    @callback
    def collect(hwnd, unused):
        pid = DWORD()
        user.GetWindowThreadProcessId(HWND(hwnd), byref(pid))
        if pid.value == app.pid and user.IsWindowVisible(HWND(hwnd)):
            name = create_unicode_buffer(300)
            user.GetClassNameW(HWND(hwnd), name, len(name))
            title = create_unicode_buffer(512)
            user.GetWindowTextW(HWND(hwnd), title, len(title))
            classes.add(name.value)
            if ("double commander" in title.value.lower()
                    and "error" not in title.value.lower()
                    and name.value not in ("#32770", "TApplication")
                    and user.GetWindow(HWND(hwnd), 4) == 0):
                windows.append(hwnd)
        return True

    try:
        start = monotonic()
        while app.poll() is None and monotonic() - start < 15 and not err.exists():
            user.EnumWindows(collect, 0)
            if windows:
                sleep(delay)
                pid = DWORD()
                user.GetWindowThreadProcessId(HWND(windows[0]), byref(pid))
                if pid.value == app.pid and app.poll() is None:
                    closed = bool(user.PostMessageW(HWND(windows[0]), 0x0010, 0, 0))
                break
            sleep(.05)
        app.wait(timeout=12 if closed else 1)
    except TimeoutExpired:
        timeout = True
    finally:
        if app.poll() is None:
            app.kill()
        app.wait()
    text = log.read_text(errors="replace") if log.exists() else ""
    if err.exists() or "access violation" in text.lower():
        return "exception"
    if not closed:
        print("Classes", sorted(classes), "Shown", "frmMain.frmMainShow" in text, "Exit", app.returncode)
        return "missing-window"
    if timeout:
        return "timeout"
    if app.returncode or "Shutting down PixmapManager" not in text:
        return "incomplete"
    return "pass"

cases = list(itertools.product([False, True], [False, True], [.25, 1.25])) * 6
random.Random(3332).shuffle(cases)
counts = collections.Counter()
for i, case in enumerate(cases):
    status = close_trial(i, *case)
    counts[status] += 1
    print(i, case, status, flush=True)
    if counts["missing-window"] >= 2:
        break
print("TOTAL", dict(counts))
assert counts["pass"] == len(cases)
