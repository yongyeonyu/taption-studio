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

def events(name):
    return json.loads((root / 'runtime-source-events.json').read_text())[name]

checks = {}
checks['ipad_first_edge_no_popup'] = no_popup('39571-no-previous.txt')
checks['phone_first_edge_no_popup'] = no_popup('39521-first-edge.txt')
checks['phone_last_real_subtitle_no_next_popup'] = no_popup('39522-no-next.txt')
checks['ipad_cancel_preserves_draft_and_typing'] = values(39571, 'field.subtitle_timeline_text.1') == [first + 'Z', first + 'Z', first + 'ZY']
ipad_states = values(39571, 'screen.editor')
checks['ipad_popup_does_not_merge_or_exit'] = state(ipad_states[1], editingSession=1, editorCount=3, selectedIndex=1)
checks['ipad_cancel_restores_focus'] = state(ipad_states[2], editingSession=1, focusedReg=1, textResponder=1, editorCount=3)
checks['ipad_return_after_cancel_exits'] = state(ipad_states[3], editingSession=0, editorCount=3)
checks['ipad_merge_text_order'] = values(39572, 'field.subtitle_timeline_text.1') == [first.replace('\n', ' ') + 'ZY ' + second]
merge_states = values(39572, 'screen.editor')
checks['ipad_confirm_restores_focus'] = state(merge_states[0], editingSession=1, focusedReg=1, textResponder=1, editorCount=2)
checks['ipad_return_after_confirm_exits'] = state(merge_states[1], editingSession=0, editorCount=2)
checks['ipad_undo_restores_three_rows'] = state(merge_states[2], editorCount=3)
checks['normal_down_still_selects_next'] = state(merge_states[3], editingSession=0, selectedIndex=2, editorCount=3)
checks['native_previous_cancel_keeps_second_text'] = values(39573, 'field.subtitle_timeline_text.2') == [second]
normal_states = values(39573, 'screen.editor')
checks['normal_enter_confirms_previous_merge'] = state(normal_states[-2], editingSession=0, editorCount=2)
checks['normal_previous_merge_undo'] = state(normal_states[-1], editorCount=3)
checks['phone_cancel_preserves_draft_and_typing'] = values(39522, 'widget.playhead.subtitle_preview', 'label') == [first + 'Z', first + 'ZY']
phone_states = values(39522, 'screen.editor')
checks['phone_cancel_restores_focus'] = state(phone_states[0], editingSession=1, focusedReg=1, textResponder=1, editorCount=3)
checks['phone_return_exits'] = state(phone_states[1], editingSession=0, editorCount=3)
checks['phone_last_edge_preserves_selection'] = state(phone_states[-1], editingSession=0, selectedIndex=2, editorCount=3)
phone_merge_states = values(39523, 'screen.editor')
checks['phone_normal_enter_confirms'] = state(phone_merge_states[1], editorCount=2)
checks['phone_undo_restores'] = state(phone_merge_states[2], editorCount=3)

evidence_events = []
for log in ['ipad-r5-simulator.jsonl', 'phone-r1-simulator.jsonl']:
    presentations = [d for d in events(log) if d.get('event') == 'subtitle_merge_proposal_popup_presented']
    assert presentations
    original_id = presentations[0]['proposal_dragged_segment_id']
    neighbor_id = presentations[0]['proposal_covered_segment_ids']
    checks[log + ':directions_and_frames'] = all(
        d['proposal_start_frame'] == 0 and d['proposal_end_frame'] == 660
        and (d['proposal_dragged_segment_id'], d['proposal_covered_segment_ids']) == (
            (original_id, neighbor_id) if d['proposal_target'] == 'next' else (neighbor_id, original_id)
        ) for d in presentations
    )
    checks[log + ':both_directions'] = {d['proposal_target'] for d in presentations} == {'previous', 'next'}
    evidence_events += [{k: v for k, v in d.items() if k.startswith('proposal_') or k in ['event', 'timestamp', 'action', 'merge_style']} for d in events(log) if d.get('event', '').startswith('subtitle_merge_proposal_') or d.get('event') == 'subtitle_segments_merged']

for tree in ['39572-undo.txt', '39573-undo.txt', '39523-undo.txt']:
    content = (commands / tree).read_text()
    checks[tree + ':restored_times'] = all(t in content for t in ['00:00.00', '00:11.00', '00:22.00', '00:30.00'])
    checks[tree + ':restored_draft'] = '둘째 줄도 같은 위치입니다ZY' in content and second in content

assert not state(ipad_states[1].replace('editorCount 3', 'editorCount 2'), editingSession=1, editorCount=3)
assert not no_popup('39521-next-popup.txt')
assert not no_popup('39572-normal-cancel.txt')  # Esc receipt alone is not cancellation proof.

result = {
    'requested_shortcut_and_touch_flow_pass': all(checks.values()),
    'checks': checks,
    'negative_controls_rejected': ['premature_merge', 'popup_still_visible', 'escape_receipt_without_cancellation'],
    'open_gates': ['Physical external keyboard', 'Esc cancellation: simulator synthesis had no cancellation receipt; root cause unconfirmed', 'Editing-origin popup Enter confirmation: mounted native responder passed; end-to-end hardware delivery not established'],
    'fixture': {'fps': 30, 'frames': 900, 'subtitle_ranges_before_and_after_undo': [[0,330],[330,660],[660,900]], 'decoder_disabled': True},
    'physical_device_touched': False
}
(root / 'runtime-verdict.json').write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n')
(root / 'runtime-merge-events.json').write_text(json.dumps(evidence_events, ensure_ascii=False, indent=2) + '\n')
print(json.dumps({'passed': result['requested_shortcut_and_touch_flow_pass'], 'checks': len(checks), 'failed': [k for k,v in checks.items() if not v], 'open_gates': result['open_gates']}, ensure_ascii=False))
assert result['requested_shortcut_and_touch_flow_pass']
