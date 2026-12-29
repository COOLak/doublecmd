import os
from pathlib import Path

root = Path(os.environ['RUNNER_TEMP']) / 'programs'
source = Path('.github/icons.lpr').read_text()
control = source[:source.index('procedure TestPanelIcons;')] + source[source.index('type\n  TSmoke'):]
control = control.replace('    TestTree;', "    DCDebug('CONTROL_OK');")
test = source.replace('    TestTree;', '''    if GetEnvironmentVariable('CHECK_ICONS') = '1' then
      TestTree
    else
      DCDebug('CONTROL_OK');''')
for variant, text in [('master', control), ('icons', test)]:
    target = root / variant / 'src' / 'doublecmd.lpr'
    def mark(tag):
        return "WriteLn(StdErr, 'DC_MARK:" + tag + "'); Flush(StdErr);"

    def trace(src, label, tag):
        assert src.count(label) == 1, label
        return src.replace(label, (chr(10) if label.startswith(chr(10)) else str()) + mark(tag) + '\n    ' + label)

    for label, tag in [('Application.Initialize;', 'INIT'), ('LoadPixMapManager;', 'PIXMAP'),
                       ('Application.CreateForm(TfrmMain, frmMain);', 'FORM'),
                       ('frmMain.Show;', 'SHOW'), ('Application.Run;', 'RUN'),
                       ("DCDebug('PANELS_IDLE');", 'IDLE'), ('frmMain.Close;', 'CLOSE'),
                       ('uKeyboard.CleanupKeyboard;', 'CLEANUP')]:
        text = trace(text, label, tag)
    text = text.replace('  else\n    ' + mark('CLOSE') + '\n    frmMain.Close;',
                        '  else begin\n    ' + mark('CLOSE') + '\n    frmMain.Close;\n  end;')
    assert 'else begin\n    ' + mark('CLOSE') in text
    if variant == 'icons':
        for label, tag in [("DCDebug('PANEL_OK');", 'PANEL'), ("DCDebug('TREE_OK');", 'TREE'),
                           ('TestPanelIcons;\n  gSeparateTree', 'TEST')]:
            text = trace(text, label, tag)
    target.write_text(text)
    main = target.parent / 'fmain.pas'
    text = main.read_text()
    for label, tag in [('\n  LoadTabs;', 'TABS'), ('\n  UpdateWindowView;', 'VIEW'),
                       ('\n    UpdateShellTreeView;', 'SHELL_TREE')]:
        text = trace(text, label, tag)
    if variant == 'icons':
        text = trace(text, 'PixMapManager.UpdatePanelFolderIcons(gColors.FilePanel^.BackColor);', 'PANEL_LOAD')
    main.write_text(text)
    watcher = target.parent / 'platform' / 'ufilesystemwatcher.pas'
    text = watcher.read_text()
    wait = '    FileSystemWatcher.WaitFor;'
    assert text.count(wait) == 1
    text = text.replace('procedure SyncDoWatcherEvent; inline;', '''procedure TraceWatcher(const Tag: ShortString);
begin
  BaseUnix.fpWrite(2, Tag[1], Length(Tag));
end;

procedure SyncDoWatcherEvent; inline;''')
    text = text.replace(wait, "    TraceWatcher('DC_MARK:WAIT'#10);\n" + wait +
                        "\n    TraceWatcher('DC_MARK:RETURN'#10);")
    watcher.write_text(text)
