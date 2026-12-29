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
    target.write_text(text)
