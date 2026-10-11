from pathlib import Path
import hashlib
import json
import re

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
commands = HERE / 'commands'
localization = {row['key']: row for row in json.loads((ROOT / 'Language/screens/help.json').read_text())['entries'] if 'key' in row}
inventory = json.loads((ROOT / 'docs/product_behavior/EXTERNAL_KEYBOARD_SHORTCUTS.json').read_text())
expected = {row['id'] for group in ['function_keys', 'single_keys', 'combination_keys'] for row in inventory[group]}
receipts = {}
for number in [39901, 39902, 39903, 39904, 39905, 39910, 39911, 39912]:
    request = json.loads((commands / f'{number}.json').read_text())
    result = json.loads((commands / f'{number}-result.json').read_text())
    assert result['id'] == number and result['status'] == 'done'
    assert len(request['ops']) == len(result['results'])
    assert all(row.get('ok') for row in result['results'])
    receipts[number] = list(zip(request['ops'], result['results']))

def query(number, identifier):
    return next(result for op, result in receipts[number] if op['op'] == 'get' and op['id'] == identifier)

for name in ['39902-shortcuts-ko-all.txt', '39904-shortcuts-en-all.txt', '39910-phone-ko-all.txt']:
    text = (commands / name).read_text()
    ids = re.findall(r'\|row\.keyboard_shortcuts\.([^|]+)\|', text)
    assert len(ids) == len(set(ids)) == 24 and set(ids) == expected

for ident in expected:
    actual = query(39910, 'row.keyboard_shortcuts.' + ident)
    assert localization['shortcuts.guide.' + ident]['kor'] in actual['label']
for number in [39903, 39911]:
    empty = query(number, 'label.keyboard_shortcuts.custom.empty')
    assert empty['hittable'] and empty['label'] == localization['shortcuts.guide.custom.empty']['kor']
for number in [39903, 39905, 39911, 39912]:
    assert query(number, 'button.help.keyboard_shortcuts')['hittable']
custom = (commands / '39904-custom-en.txt').read_text()
assert '⌘⇧P' in custom and 'Play / Pause' in custom
assert 'label.keyboard_shortcuts.custom.empty' not in custom
assert json.loads((HERE / 'simulator-settings-restored.json').read_text())['restored']

for device in ['ipad', 'phone']:
    summary = json.loads((HERE / f'ui-{device}-summary.json').read_text())
    assert summary['totalTestCount'] == summary['passedTests'] == 1
    assert summary['failedTests'] == summary['skippedTests'] == 0
    tests = json.loads((HERE / f'ui-{device}-tests.json').read_text())
    actual = []
    def walk(value):
        if isinstance(value, dict):
            if value.get('nodeType') == 'Test Case':
                actual.append((value['nodeIdentifier'], value['result']))
            for child in value.values():
                walk(child)
        elif isinstance(value, list):
            for child in value:
                walk(child)
    walk(tests)
    assert actual == [('RemoteControlUITests/testRemoteControlSession()', 'Passed')]

freeze = json.loads((HERE / 'source-freeze.json').read_text())
assert all(hashlib.sha256((ROOT / name).read_bytes()).hexdigest() == value for name, value in freeze['sha256'].items())
verdict = {'request': 'KEY011H399', 'status': 'PASS', 'simulators': ['iPad Pro 13-inch (M5), iOS 27.0', 'iPhone 17e, iOS 27.0'], 'menu': 'visible and tappable in tutorial Help on both simulators', 'ipad_rendered_ids': {'ko': 24, 'en': 24}, 'iphone_korean_descriptions_matching_json': 24, 'custom_empty_state': 'visible after scrolling on both simulators', 'custom_assignment': 'Command+Shift+P / Play / Pause displayed; simulator settings restored byte-for-byte', 'dismissal': ['Done on iPad', 'outside tap on iPad', 'Done on iPhone portrait and landscape'], 'phone_landscape_popup_frame': query(39911, 'popup.keyboard_shortcuts')['frame'], 'ui_harness_selectors': {'executed': 2, 'passed': 2, 'failed': 0, 'skipped': 0, 'missing': 0}, 'reference_layout': 'common menu is outside tutorial/reference branching; no separate reference-layout UI fixture used', 'physical_device_accessed': False, 'shortcut_behavior_change': False, 'source_freeze_matches': True}
(HERE / 'runtime-verdict.json').write_text(json.dumps(verdict, ensure_ascii=False, indent=2) + '\n')
print(json.dumps(verdict, ensure_ascii=False, indent=2))
