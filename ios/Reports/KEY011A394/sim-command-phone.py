from pathlib import Path
import json,subprocess,sys,time,shutil
r=Path(__file__).resolve().parent
device='DBF0A437-57FB-44A4-BDCC-80A0C2A74CF8'
runner=Path(subprocess.check_output(['xcrun','simctl','get_app_container',device,'com.taption.studioUITests.xctrunner','data'],text=True).strip())
cmd=json.loads(sys.argv[1]); out=r/'commands';out.mkdir(exist_ok=True)
dest=runner/'Library/Caches/rc_cmd.json'; temporary=dest.with_suffix('.tmp')
temporary.write_text(json.dumps(cmd));temporary.replace(dest)
(out/(str(cmd['id'])+'.json')).write_text(json.dumps(cmd))
start=time.monotonic()
while time.monotonic()-start<60:
 try: value=json.loads((runner/'Library/Caches/rc_out.json').read_text())
 except (FileNotFoundError,ValueError):value={}
 if value.get('id')==cmd['id'] and value.get('status')=='done':
  (out/(str(cmd['id'])+'-result.json')).write_text(json.dumps(value,ensure_ascii=False,indent=2))
  for op,result in zip(cmd['ops'],value['results']):
   if op['op'] in ('tree','shot') and result.get('ok'):
    name=op['name'];assert '/' not in name
    shutil.copy2(runner/'Library/Caches'/name,out/name)
  print(json.dumps(value,ensure_ascii=False));break
 time.sleep(.3)
else:raise SystemExit('Simulator command receipt timed out')
