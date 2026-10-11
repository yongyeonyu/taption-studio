from pathlib import Path
import json, subprocess, sys

report = Path(__file__).resolve().parent
bundle, selector_file, stem = sys.argv[1:]

def read_result(kind):
    return json.loads(subprocess.check_output([
        'xcrun', 'xcresulttool', 'get', 'test-results', kind,
        '--path', str(report / bundle), '--format', 'json'
    ], text=True))

summary, tree = read_result('summary'), read_result('tests')
executed = {}
def walk(value):
    if isinstance(value, dict):
        if value.get('nodeType') == 'Test Case':
            executed[value['nodeIdentifier']] = value.get('result')
        for item in value.values(): walk(item)
    elif isinstance(value, list):
        for item in value: walk(item)
walk(tree)
requested = (report / selector_file).read_text().splitlines()
def verdict(selectors):
    normalized = [s.split('/', 1)[1] for s in selectors]
    missing = [s for s in normalized if s not in executed]
    failed = {s: executed[s] for s in normalized if s in executed and executed[s] != 'Passed'}
    return {'requested': selectors, 'executed': executed, 'missing': missing,
            'notPassed': failed, 'passed': not missing and not failed and bool(normalized)}
result = verdict(requested)
assert not verdict(requested + ['TaptionTests/NegativeControl/neverExecuted()'])['passed']
result['missingSelectorNegativeControlRejected'] = True
(report / (stem + '-summary.json')).write_text(json.dumps(summary, indent=2) + '\n')
(report / (stem + '-tests.json')).write_text(json.dumps(tree, indent=2) + '\n')
(report / (stem + '-verdict.json')).write_text(json.dumps(result, indent=2) + '\n')
print(json.dumps({k: summary.get(k) for k in ['totalTestCount','passedTests','failedTests','skippedTests']}))
print(json.dumps({'passed': result['passed'], 'requested': len(requested),
                  'executed': len(executed), 'missing': result['missing'], 'notPassed': result['notPassed']}))
sys.exit(0 if result['passed'] else 1)
