from pathlib import Path
import hashlib
import importlib.util
import json
import re

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
spec = importlib.util.spec_from_file_location('catalog_reader', HERE / 'read-catalog.py')
reader = importlib.util.module_from_spec(spec)
spec.loader.exec_module(reader)
document = json.loads((ROOT / 'docs/product_behavior/EXTERNAL_KEYBOARD_SHORTCUTS.json').read_text())
expected = {row['id']: row for row in reader.read_catalog()}
actual_rows = sum((document[group] for group in ['function_keys', 'single_keys', 'combination_keys']), [])
actual = {row['id']: row for row in actual_rows}
errors = []

if len(actual) != len(actual_rows):
    errors.append('duplicate shortcut id')
if actual.keys() != expected.keys():
    errors.append({'missing': sorted(expected.keys() - actual.keys()), 'unexpected': sorted(actual.keys() - expected.keys())})
for key in actual.keys() & expected.keys():
    want = expected[key]
    got = actual[key]
    if got['keys'] != want['keys'] or got['catalog'] != {k: v for k, v in want.items() if k not in ['id', 'keys']}:
        errors.append('catalog mismatch: ' + key)
    if not got['title_ko'] or not got['contexts']:
        errors.append('missing explanation: ' + key)
    if got.get('alias_of', key) not in actual:
        errors.append('invalid alias: ' + key)
    for owner in got['owner_refs']:
        if owner not in document['owners']:
            errors.append('missing owner: ' + owner)
for owner, record in document['owners'].items():
    path = ROOT / record['path']
    if not path.is_file():
        errors.append('missing source: ' + owner)
        continue
    source = path.read_text()
    for symbol in record['symbols']:
        if symbol.split('.')[-1] not in source:
            errors.append('missing source symbol: ' + owner + '.' + symbol)
source = (ROOT / document['authority']['declarations']).read_bytes()
if hashlib.sha256(source).hexdigest() != document['source_snapshot']['catalog_sha256']:
    errors.append('stale catalog hash')
special = (ROOT / document['owners']['special_buttons']['path']).read_text().split('nonisolated var id:', 1)[0]
actions = re.findall(r'^    case (\w+)\s*$', special, re.M)
if actions != [row['id'] for row in document['configurable_shortcuts']['available_actions']]:
    errors.append('configurable action mismatch')
settings = (ROOT / document['owners']['settings']['path']).read_text()
if 'static let defaultSpecialButtonKeyBindings: [SpecialButtonKeyBinding] = []' not in settings:
    errors.append('default custom bindings changed')
binding_ids = [b['id'] for r in actual_rows for b in r['catalog']['bindings']]
if len(binding_ids) != len(set(binding_ids)):
    errors.append('duplicate binding id')
if len(actual) != document['source_snapshot']['catalog_shortcuts'] or len(binding_ids) != document['source_snapshot']['ui_key_command_bindings']:
    errors.append('count mismatch')
verdict = {'request': 'KEY011J398', 'status': 'PASS' if not errors else 'FAIL',
           'catalog_shortcuts': len(actual), 'ui_key_command_bindings': len(binding_ids),
           'configurable_actions': len(actions), 'groups': {k: len(document[k]) for k in ['function_keys', 'single_keys', 'combination_keys']},
           'missing_or_different': errors, 'application_source_changed': False,
           'physical_runtime_claim': False}
(HERE / 'inventory-verdict.json').write_text(json.dumps(verdict, ensure_ascii=False, indent=2) + '\n')
print(json.dumps(verdict, ensure_ascii=False, indent=2))
raise SystemExit(bool(errors))
