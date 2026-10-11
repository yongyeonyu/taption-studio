from pathlib import Path
import json,subprocess,sys
r=Path(__file__).resolve().parent
bundle=Path(sys.argv[1]);selectors=Path(sys.argv[2]);label=sys.argv[3]
summary=json.loads(subprocess.check_output(['xcrun','xcresulttool','get','test-results','summary','--path',str(bundle),'--format','json']))
tests=json.loads(subprocess.check_output(['xcrun','xcresulttool','get','test-results','tests','--path',str(bundle),'--format','json']))
(r/(label+'-summary.json')).write_text(json.dumps(summary,indent=2));(r/(label+'-tests.json')).write_text(json.dumps(tests,indent=2))
nodes=[]
def visit(x):
    if isinstance(x,dict):
        if x.get('nodeType')=='Test Case':nodes.append(x)
        for v in x.values():visit(v)
    elif isinstance(x,list):
        for v in x:visit(v)
visit(tests)
requested=selectors.read_text().splitlines();actual={n['nodeIdentifier']:n['result'] for n in nodes}
matched={s:actual.get(s.split('/',1)[1]) for s in requested}
v={'counts':{k:summary.get(k) for k in ['totalTestCount','passedTests','failedTests','skippedTests']},'matched':matched,'missing':[s for s,v in matched.items() if v is None]}
v['all_requested_passed']=len(nodes)==len(requested) and all(x=='Passed' for x in matched.values()) and summary['failedTests']==0 and summary['skippedTests']==0
(r/(label+'-selector-verdict.json')).write_text(json.dumps(v,indent=2));print(json.dumps(v,indent=2))
if not v['all_requested_passed']:raise SystemExit(1)
