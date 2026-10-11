from pathlib import Path
import copy
import hashlib
import importlib.util
import json

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
spec = importlib.util.spec_from_file_location('catalog_reader', HERE.parent / 'KEY011J398/read-catalog.py')
reader = importlib.util.module_from_spec(spec)
spec.loader.exec_module(reader)
inventory = json.loads((ROOT / 'docs/product_behavior/EXTERNAL_KEYBOARD_SHORTCUTS.json').read_text())
rows = sum((inventory[group] for group in ['function_keys', 'single_keys', 'combination_keys']), [])
catalog = {row['id']: row for row in reader.read_catalog()}
assert set(catalog) == {row['id'] for row in rows}
assert hashlib.sha256((ROOT / inventory['authority']['declarations']).read_bytes()).hexdigest() == inventory['source_snapshot']['catalog_sha256']
for row in rows:
    assert row['keys'] == catalog[row['id']]['keys']
entries = json.loads((ROOT / 'Language/screens/help.json').read_text())['entries']
new = [row for row in entries if row.get('key', '').startswith('shortcuts.guide.') or row.get('key') == 'shortcuts.help.menu']
expected = {'shortcuts.guide.' + key for key in catalog} | {'shortcuts.help.menu', 'shortcuts.guide.introduction', 'shortcuts.guide.custom', 'shortcuts.guide.custom.empty'}

def validate(candidate):
    errors = []
    keys = [row['key'] for row in candidate]
    if len(keys) != len(set(keys)) or set(keys) != expected:
        errors.append('missing, duplicate or unexpected key')
    for row in candidate:
        if row['source'] != row['eng'] or not row['eng'].strip() or not row['kor'].strip() or row['kor'] == 'N/A':
            errors.append('missing authored language: ' + row['key'])
        if any(code not in row for code in ['eng', 'kor', 'jpn', 'spa', 'fra', 'deu', 'por', 'hin', 'zho']):
            errors.append('missing reserved language: ' + row['key'])
    return errors

errors = validate(new)
assert not errors, errors
missing = copy.deepcopy(new)
missing.pop()
assert validate(missing), 'negative control failed: missing item accepted'
missing_korean = copy.deepcopy(new)
missing_korean[0]['kor'] = 'N/A'
assert validate(missing_korean), 'negative control failed: missing Korean accepted'
summary = {'request': 'KEY011H399', 'status': 'PASS', 'catalog_items': len(catalog), 'inventory_items': len(rows), 'localized_entries': len(new), 'authored_languages': ['eng', 'kor'], 'negative_controls': ['missing item rejected', 'missing Korean rejected'], 'runtime_catalog_changed': False}
(HERE / 'localization-inventory-audit.json').write_text(json.dumps(summary, ensure_ascii=False, indent=2) + '\n')
print(json.dumps(summary, ensure_ascii=False, indent=2))
