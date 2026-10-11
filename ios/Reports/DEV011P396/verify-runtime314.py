from pathlib import Path
import json
import re

root = Path(__file__).resolve().parent
checks = []
base = '한글 👋 커서 위치를 함께 확인합니다\n둘째 줄도 같은 위치입니다'
second = '다른 자막의 커서도 함께 이동합니다'

def result(command, index):
    return json.loads((root / f'commands/{command}-result.json').read_text())['results'][index]

def check(name, condition, commands):
    checks.append({'name': name, 'pass': bool(condition), 'commands': commands})

def state(command, index, **expected):
    value = result(command, index)['value']
    return all(re.search(r'(?:^| \| )' + key + r' ' + str(value_) + r'(?: \||$)', value)
               for key, value_ in expected.items())

check('editing Shift+Right opens next merge popup without committing',
      result(39638, 3)['hittable'] and state(39638, 2, editingSession=1, editorCount=3), [39638])
check('Enter confirms next merge and restores editing focus',
      state(39640, 3, editingSession=1, editorCount=2, focusedReg=1, textResponder=1)
      and result(39640, 4)['label'] == base.replace('\n', ' ') + 'ZA ' + second, [39640])
check('next Enter exits editing; one Undo restores original row count',
      state(39640, 6, editingSession=0, editorCount=2) and state(39640, 8, editorCount=3), [39640])
check('F2 HID59 editing path opens selected subtitle',
      state(39641, 2, editingSession=1, selectedIndex=1), [39641])
check('Up places caret at beginning of current multiline subtitle',
      result(39641, 7)['label'] == 'B' + base + 'ZA', [39641])
check('Down places caret at end without changing subtitle',
      result(39641, 11)['label'] == 'B' + base + 'ZA\nY'
      and state(39641, 12, editorCount=3, selectedIndex=1, focusedReg=1), [39641])
check('middle Shift+Enter inserts one newline without subtitle split or exit',
      result(39642, 6)['label'] == 'B한\nK글 👋 커서 위치를 함께 확인합니다\n둘째 줄도 같은 위치입니다ZA\nY'
      and state(39642, 7, editingSession=1, editorCount=3, focusedReg=1), [39642])
check('normal Down selects next subtitle after Enter exits editing',
      state(39642, 9, editingSession=0, editorCount=3)
      and state(39642, 11, selectedIndex=2, editingSession=0), [39642])
check('normal Shift+Left previous merge confirms once with Enter',
      state(39642, 14, editorCount=3, editingSession=0)
      and state(39643, 1, editorCount=2, editingSession=0), [39642, 39643])
check('last real subtitle has no next merge target',
      result(39643, 6)['exists'] is False and state(39643, 7, editorCount=3, selectedIndex=2), [39643])
check('touch cancel from previous merge restores same subtitle for input',
      state(39643, 10, editingSession=1, editorCount=3, selectedIndex=2)
      and result(39643, 15)['label'] == second + 'Q'
      and state(39643, 16, editingSession=1, selectedIndex=2, focusedReg=1), [39643])
check('normal Up selects previous subtitle after editing exit',
      state(39643, 18, editingSession=0, selectedIndex=2)
      and state(39643, 20, editingSession=0, selectedIndex=1), [39643])
check('first subtitle has no previous merge in normal or editing mode',
      not result(396431, 1)['exists'] and not result(396431, 5)['exists']
      and state(396431, 6, editorCount=3), [396431])
check('software left and newline change actual text at caret',
      result(39645, 2)['value'] == base and result(39645, 5)['value'] == base[:-1] + '\n다', [39645])
check('software backspace right and space preserve text ownership',
      result(39645, 11)['value'] == base + ' ' and result(39645, 13)['value'] == base, [39645])
check('software toolbar keeps keyboard editing focus and row count',
      state(39645, 14, editingSession=1, focusedReg=1, textResponder=1,
            hardwareKeyboard=0, layoutKeyboardHeight=498, editorCount=3), [39645])
check('editing navigation visits subtitle starts silence and video end both directions',
      [int(re.search(r'F (\d+) /', result(39646, i)['value']).group(1))
       for i in [1, 4, 7, 9, 11, 13]] == [30, 60, 87, 60, 30, 0]
      and state(39646, 14, editorCount=3, editingSession=1, layoutKeyboardHeight=498), [39646])
check('control video has real clip boundary at F15 inside first subtitle',
      'F 15 / 87' in result(39652, 1)['value'] and result(39652, 3)['value'] == '2'
      and state(39652, 5, editorCount=3), [39652])
check('normal navigation visits both clip and subtitle boundaries',
      [int(re.search(r'F (\d+) /', result(39653, i)['value']).group(1))
       for i in [1, 3, 5, 7]] == [0, 15, 30, 15], [39653])
check('editing navigation also visits internal clip and subtitle boundaries with keyboard retained',
      [int(re.search(r'F (\d+) /', result(39653, i)['value']).group(1))
       for i in [11, 13]] == [30, 15]
      and state(39653, 14, editingSession=1, editorCount=3, layoutKeyboardHeight=498, focusedReg=1), [39653])

events = [json.loads(line) for line in (root / 'software-input314.jsonl').read_text().splitlines()]
escape = [{k: event[k] for k in ['timestamp', 'event', 'phase'] if k in event}
          for event in events if event.get('event') == 'input_keyboard_escape'
          and event.get('timestamp', '').startswith('2026-10-11T11:54:09')]
check('physical keyboard Esc cancels visibly open merge popup',
      result(39656, 2)['hittable'] and not result(39657, 0)['exists']
      and {event['phase'] for event in escape} == {'began', 'ended'}, [39656, 39657])
split_events = json.loads((root / 'split-events314.json').read_text())
split_tree = (root / 'commands/39662-split-end-confirmed.txt').read_text()
check('split popup end cursor preserves requested F18 anchor',
      result(39661, 17)['value'] == base + ' | '
      and split_events and {event.get('split_frame') for event in split_events} == {18}, [39660, 39661])
check('end cursor makes two intervals with empty right side and no placeholder',
      state(39662, 1, editorCount=4, timelineCount=4)
      and 'row.subtitle_segment.2|Add subtitle' in split_tree
      and 'row.subtitle_segment.3|' + second in split_tree
      and '00:00.71' in split_tree and 'New subtitle' not in split_tree, [39662])
check('one Undo and one Redo restore split row counts',
      state(39662, 5, editorCount=3) and state(39662, 7, editorCount=4), [39662])
physical_escape = {
    'user_confirmation': 'Esc로 닫힙니다',
    'events': escape,
    'screenshots': ['escape-open314.png', 'escape-closed314.png'],
    'scope': 'Normal-mode merge popup. Other keyboard tests use XCTest-generated keys on physical iPad.'
}
(root / 'physical-escape314.json').write_text(json.dumps(physical_escape, ensure_ascii=False, indent=2) + '\n')

verdict = {
    'candidate': '157c3beb529650cdec3c2f69bf585b4903a54b97', 'version': '00.03.10', 'build': 314,
    'device': 'iPad14,6 / iPadOS 27.0.1',
    'media': 'User-provided 3.453333s HEVC screen recording, actual decoder enabled, controlled Korean multiline and emoji captions.',
    'passed': sum(item['pass'] for item in checks), 'failed': sum(not item['pass'] for item in checks),
    'checks': checks,
    'limits': [
        'XCTest F2 arrives as HID58/F1; requested F3 arrives as HID59/F2. F2 behavior is verified by received HID, not the physical F2 key.',
        'Physical Esc was confirmed by user and input log; other hardware sequences are synthesized on the physical iPad.',
        'Initial fast typing during GC keyboard layout transition is excluded from stable-mode arrow verdicts.',
        'Frame keypad taps obscured by software keyboard (39647-39648) are excluded; they altered only the controlled fixture.',
        'Native video recording was unsupported; screenshot sequences, actual text/frame state and input logs were used.',
        'Subtitle split used existing debug entry with F18 anchor, then real cursor buttons and confirm/undo/redo; it does not prove the physical I shortcut.',
        'Direct right-edge touch of split text control (39659) did not move cursor and triggered playback; unresolved touch routing observation, excluded from end-cursor PASS.',
        'iPad rotation, physical I shortcut, long video cut/VAD accuracy and STT quality are not closed by this run.'
    ]
}
(root / 'runtime314-verdict.json').write_text(json.dumps(verdict, ensure_ascii=False, indent=2) + '\n')
print(json.dumps({'passed': verdict['passed'], 'failed': verdict['failed'], 'failed_checks': [x['name'] for x in checks if not x['pass']]}, ensure_ascii=False))
assert not verdict['failed']
