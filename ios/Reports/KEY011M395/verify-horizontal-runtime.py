from pathlib import Path
import json

root = Path(__file__).resolve().parent
commands = root / 'commands'
first = '한글 👋 커서 위치를 함께 확인합니다\n둘째 줄도 같은 위치입니다'
second = '다른 자막의 커서도 함께 이동합니다'


def receipts(number):
    request = json.loads((commands / f'{number}.json').read_text())
    result = json.loads((commands / f'{number}-result.json').read_text())
    assert result['id'] == number and result['status'] == 'done'
    assert len(request['ops']) == len(result['results'])
    assert all(r.get('ok') for r in result['results'])
    return list(zip(request['ops'], result['results']))


def values(number, identifier, key='value'):
    return [r[key] for op, r in receipts(number)
            if op['op'] == 'get' and op.get('id') == identifier]


def state(value, **expected):
    fields = dict(part.split(' ', 1) for part in value.split(' | '))
    return all(fields.get(k) == str(v) for k, v in expected.items())


def no_popup(name):
    return 'button.subtitle_merge.' not in (commands / name).read_text()


checks = {}
checks['ipad_first_edge_no_previous'] = no_popup('39603-first-edge.txt')
checks['ipad_last_real_subtitle_no_next'] = no_popup('39604-last-edge.txt')
checks['ipad_first_draft_and_enter_merge_text'] = values(39603, 'field.subtitle_timeline_text.1') == [
    first + 'Z', first.replace('\n', ' ') + 'Z ' + second]
ipad_next = values(39603, 'screen.editor')
checks['ipad_editing_next_popup_no_early_merge'] = state(ipad_next[0], editingSession=1, editorCount=3, selectedIndex=1)
checks['ipad_repeated_chord_no_duplicate_or_merge'] = state(ipad_next[1], editingSession=1, editorCount=3, selectedIndex=1)
checks['ipad_editing_enter_merges_and_restores_focus'] = state(ipad_next[2], editingSession=1, editorCount=2, focusedReg=1, textResponder=1)
checks['ipad_undo_restores_three_rows'] = state(ipad_next[3], editingSession=0, editorCount=3, selectedIndex=1)
ipad_previous = values(39604, 'screen.editor')
checks['ipad_normal_next_enter_merges'] = state(ipad_previous[0], editingSession=0, editorCount=2)
checks['ipad_normal_merge_undo'] = state(ipad_previous[1], editingSession=0, editorCount=3)
checks['ipad_normal_down_and_previous_popup'] = state(ipad_previous[2], editingSession=0, editorCount=3, selectedIndex=2)
checks['ipad_normal_cancel_preserves_selection'] = state(ipad_previous[3], editingSession=0, editorCount=3, selectedIndex=2)
checks['ipad_editing_previous_popup_keeps_session'] = state(ipad_previous[4], editingSession=1, editorCount=3, editingTimelineIndex=2)
checks['ipad_previous_cancel_restores_typing'] = state(ipad_previous[5], editingSession=1, editorCount=3, focusedReg=1, textResponder=1)
checks['ipad_return_after_cancel_exits'] = state(ipad_previous[6], editingSession=0, editorCount=3)
checks['ipad_previous_cancel_preserves_draft'] = values(39604, 'field.subtitle_timeline_text.2') == [second, second + 'Q']

phone = values(39611, 'screen.editor')
checks['phone_editing_next_popup_keeps_session'] = state(phone[0], editingSession=1, editorCount=3, selectedIndex=1)
checks['phone_editing_enter_merges_and_restores_focus'] = state(phone[1], editingSession=1, editorCount=2, focusedReg=1, textResponder=1)
checks['phone_undo_restores_three_rows'] = state(phone[2], editingSession=0, editorCount=3)
checks['phone_editing_previous_popup_keeps_session'] = state(phone[3], editingSession=1, editorCount=3, editingTimelineIndex=2)
checks['phone_cancel_restores_typing'] = state(phone[4], editingSession=1, editorCount=3, focusedReg=1, textResponder=1)
checks['phone_return_after_cancel_exits'] = state(phone[5], editingSession=0, editorCount=3)
checks['phone_merge_and_cancel_text'] = values(39611, 'widget.playhead.subtitle_preview', 'label') == [
    first.replace('\n', ' ') + 'P ' + second, second + 'Q']

for name in ['39603-undo.txt', '39604-final.txt', '39611-final.txt']:
    content = (commands / name).read_text()
    checks[name + ':time_ranges_retained'] = all(t in content for t in ['00:00.00', '00:01.19', '00:02.38', '00:03.45'])
    checks[name + ':popup_closed'] = no_popup(name)

events = json.loads((root / 'horizontal-source-events.json').read_text())
for log, popup_count, merge_count in [('horizontal-ipad-simulator.jsonl', 4, 2), ('horizontal-phone-simulator.jsonl', 2, 1)]:
    presentations = [e for e in events[log] if e.get('event') == 'subtitle_merge_proposal_popup_presented']
    merged = [e for e in events[log] if e.get('event') == 'subtitle_segments_merged']
    checks[log + ':event_counts'] = len(presentations) == popup_count and len(merged) == merge_count
    first_id = presentations[0]['proposal_dragged_segment_id']
    second_id = presentations[0]['proposal_covered_segment_ids']
    checks[log + ':previous_next_targets_and_frames'] = all(
        e['proposal_start_frame'] == 0 and e['proposal_end_frame'] == 60
        and (e['proposal_dragged_segment_id'], e['proposal_covered_segment_ids']) == (
            (first_id, second_id) if e['proposal_target'] == 'next' else (second_id, first_id)
        ) for e in presentations
    ) and {e['proposal_target'] for e in presentations} == {'previous', 'next'}

assert not state(ipad_next[0].replace('editorCount 3', 'editorCount 2'), editorCount=3)
assert not no_popup('39603-escape.txt')  # A synthesis receipt is not cancellation proof.
assert (root / 'commands/39601-result.json').exists() is False  # Never executed: build-lock wait.
result = {
    'horizontal_merge_flow_pass': all(checks.values()), 'checks': checks,
    'negative_controls_rejected': ['premature_merge', 'escape_popup_still_visible'],
    'source_freeze': 'source-freeze-resume-r2.json',
    'fixture': 'resume-real-media-manifest.json',
    'decoder_enabled': True,
    'open_gates': ['Physical external keyboard', 'Esc end-to-end delivery: XCTest event did not reach instrumented callbacks'],
    'physical_device_touched': False
}
(root / 'horizontal-runtime-verdict.json').write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n')
print(json.dumps({'passed': result['horizontal_merge_flow_pass'], 'checks': len(checks),
                  'failed': [k for k, v in checks.items() if not v]}, ensure_ascii=False))
assert result['horizontal_merge_flow_pass']
