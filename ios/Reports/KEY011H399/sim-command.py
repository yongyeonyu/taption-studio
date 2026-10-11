from pathlib import Path
import json
import shutil
import subprocess
import sys
import time

here = Path(__file__).resolve().parent
device, raw = sys.argv[1:]
assert device in ['9A9B8A89-20D0-4E44-BE25-525DEC18107B', 'DBF0A437-57FB-44A4-BDCC-80A0C2A74CF8']
runner = Path(subprocess.check_output(['xcrun', 'simctl', 'get_app_container', device, 'com.taption.studioUITests.xctrunner', 'data'], text=True).strip())
command = json.loads(raw)
out = here / 'commands'
out.mkdir(exist_ok=True)
dest = runner / 'Library/Caches/rc_cmd.json'
temporary = dest.with_suffix('.tmp')
temporary.write_text(json.dumps(command))
temporary.replace(dest)
(out / (str(command['id']) + '.json')).write_text(json.dumps(command, ensure_ascii=False, indent=2))
start = time.monotonic()
while time.monotonic() - start < 55:
    try:
        value = json.loads((runner / 'Library/Caches/rc_out.json').read_text())
    except (FileNotFoundError, ValueError):
        value = {}
    if value.get('id') == command['id'] and value.get('status') == 'done':
        (out / (str(command['id']) + '-result.json')).write_text(json.dumps(value, ensure_ascii=False, indent=2))
        for op, result in zip(command['ops'], value['results']):
            if op['op'] in ('tree', 'shot') and result.get('ok'):
                name = op['name']
                assert '/' not in name
                shutil.copy2(runner / 'Library/Caches' / name, out / name)
        print(json.dumps(value, ensure_ascii=False))
        assert len(command['ops']) == len(value['results']) and all(result.get('ok') for result in value['results']), 'UI operation failed; inspect receipt'
        break
    time.sleep(.3)
else:
    raise SystemExit('Simulator command receipt timed out')
