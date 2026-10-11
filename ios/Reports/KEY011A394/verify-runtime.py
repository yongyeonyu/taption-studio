from pathlib import Path
import json, copy
r=Path(__file__).resolve().parent
original='한글 👋 커서 위치를 함께 확인합니다\n둘째 줄도 같은 위치입니다'

def observations(command_id):
    cmd=json.loads((r/f'commands/{command_id}.json').read_text())
    result=json.loads((r/f'commands/{command_id}-result.json').read_text())
    assert result['id']==command_id and len(cmd['ops'])==len(result['results'])
    assert all(x['ok'] for x in result['results']), command_id
    return [(op,item) for op,item in zip(cmd['ops'],result['results']) if op['op']=='get']

def state_assert(value, editing, selected):
    parts=dict(part.strip().split(' ',1) for part in value.split('|') if ' ' in part.strip())
    assert parts['editingSession']==str(editing), parts
    assert parts['selectedIndex']==str(selected), parts
    assert parts['editorCount']=='3' and parts['timelineCount']=='3', parts
    if editing:
        assert parts['editingTimelineIndex']=='1' and parts['focusedReg']=='1' and parts['textResponder']=='1',parts
    else:
        assert parts['focusedReg']=='0' and parts['editingTimelineIndex']=='-1',parts
    return {k:parts[k] for k in ('editingSession','selectedIndex','editingTimelineIndex','focusedReg','textResponder','editorCount','timelineCount')}

def validate(entry_id, exit_id, phone):
    entry=observations(entry_id)
    text_key='label' if phone else 'value'
    assert entry[1][1][text_key]==original+'Z'
    assert entry[2][1][text_key]=='A'+original+'Z'
    first=state_assert(entry[0][1]['value'],1,1)
    after_arrows=state_assert(entry[3][1]['value'],1,1)
    leave=observations(exit_id)
    expected='A\nB'+original+'Z'
    assert leave[0][1][text_key]==expected
    during=state_assert(leave[1][1]['value'],1,1)
    after_enter=state_assert(leave[2][1]['value'],0,1)
    assert leave[3][1]['label']==expected
    next_row=state_assert(leave[4][1]['value'],0,2)
    previous_row=state_assert(leave[5][1]['value'],0,1)
    return {'entry':first,'afterRepeatedArrows':after_arrows,'afterShiftEnterAndRepeatedF2':during,
            'afterEnter':after_enter,'outsideDown':next_row,'outsideUp':previous_row,
            'afterDownText':entry[1][1][text_key],'afterUpText':entry[2][1][text_key],
            'committedText':expected}

result={'sourceFreeze':'source-freeze-r2.json','originalText':original,
        'iPad':validate(39411,39412,False),'iPhone':validate(39423,39424,True)}
# Independent negative control: the old behavior switched to row 2 in editing.
try:
    state_assert('editingSession 1 | selectedIndex 2 | editingTimelineIndex 2 | focusedReg 1 | textResponder 1 | editorCount 3 | timelineCount 3',1,1)
except AssertionError:
    result['wrongSubtitleNegativeControlRejected']=True
else:
    raise AssertionError('The old wrong-row behavior was accepted')
result.update(passed=True, physicalKeyboardVerified=False, physicalDeviceInstalled=False,
              controlledFixture=True,videoDecoderDisabled=True)
(r/'runtime-verdict.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
print(json.dumps({'passed':True,'iPad':True,'iPhone':True,'physicalDevice':False}))
