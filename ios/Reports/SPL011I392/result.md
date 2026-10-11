# SPL011I392 · 자막 분할 3분할 및 시간 위치 수정

## 원인과 수정

첨부 녹화(3.453초)의 분할창에서 글자 커서를 끝으로 보낸 뒤 확인하면 510→512행이 된다. 원문 07:24.03–07:29.12가 원문/무음/New subtitle 세 행으로 바뀐다. 표시 플레이헤드는 F26817이다. 업로드 최신 로그 `TaptionLogs-20261011-162541.txt.gz`에도 16:19:18 KST `subtitle_segment_split_with_silence`가 있으며 10855–11185의 330프레임을 198/66/66프레임으로 분배했다. 업로드 로그와 녹화는 서로 다른 시각의 재현이며 동일 키 이벤트라고 주장하지 않는다.

`ContentViewModel+SubtitleSegmentEdit.swift`의 trailing empty 분기는 요청 splitFrame을 사용하지 않고 60/20/20% 분할을 수행했다. 짧은 자막은 일반 분할의 빈 오른쪽 텍스트를 New subtitle로 대체했다. 두 경로를 제거하고 공통 두 구간 분할에서 오른쪽 공백을 기존 silence 소유자로 생성한다. 선택은 남은 실제 자막에 유지한다. `SubtitleSegmentSplitPreview.swift`도 공백 쪽을 무음으로 표시한다. 엔진·FPS·원본·저장 형식·다른 편집 기능은 변경하지 않는다.

분할창의 글자 커서는 시간 경계와 독립이다. 요청 프레임은 기존 각 0.1초 최소 길이 범위 안에서만 clamp한다. 처음 글자 분할은 기존처럼 앞 무음/뒤 원문이며 중간은 두 문장, 마지막은 앞 원문/뒤 무음이다.

## 집중 검사

- 수정 전 r0: exact5 실행, 1 PASS / 4 FAIL / 0 SKIP. 세 행 생성·짧은 자막의 placeholder·preview 무음 표시 불일치를 재현했다.
- 수정 후 r1: build/test exit0, exact42/42 PASS, 실패/누락/스킵0, zero-execution PASS.
- 60000/1001fps의 F26615–26920를 F26817에서 분할: 글자 처음/중간/끝 모두 같은 두 프레임 범위를 미리보기·확정에서 확인했다. 인접 원문/프레임 보존, 새 placeholder0.
- 30fps 요청 F30/31/50/105/118/120 → F33/33/50/105/117/117로 기존 최소 제한을 검증했다. 서로 다른 내부 요청 F50/F105를 구분하는 negative control을 포함한다.
- 한 번 Undo/Redo로 두 구간 전체 복원, 최소 길이 및 너무 짧은 자막의 no-op, callback 내 committed rows 게시, 기존 텍스트 커서/소프트 Return/분할 draft 검사를 통과했다.
- `selector-verdict-r0.json`, `selector-verdict-r1.json`, `source-freeze-r1.json`, `zero-execution-verdict.json`. 원본 build/focused xcresult는 같은 폴더에 보존한다.

## 화면 검증 및 전달

- 실제 시뮬레이터 분할창에서 글자 끝/중간/처음 확정: 공통 F150 경계, 0–150/150–330 두 구간이며 전체 timeline은3→4행이다. New subtitle0. 기존 startup fixture hook으로 production popup을 열고 실제 글자 커서/확인 버튼을 눌렀다.
- 처음 커서에서 취소: 원래3행·시간 유지. 끝 분할 후 실제 Undo/Redo 각1회:4→3→4행 및 같은 문구/시간 복원. `runtime-verdict.json`, commands39211–39216의 receipt/tree/shot에 근거를 남겼다.
- UI runner exact `RemoteControlUITests/testRemoteControlSession()` 1/1 PASS. 마지막 quit 후 실행 종료0 및 owner-aware lock 해제를 확인했다.
- 초기 메인 I 버튼 경로는 `main_playback_transport` 경계 정렬로 관측됐으며 그 버튼으로 3분할은 재현되지 않았다. 이후 분할창 확정의 3분할 원인을 수정했다. 앞선 frame-jump/cut 선택 자동화는 소프트 키보드가 좌표를 가려 fixture 입력이 달라졌으므로 PASS 근거에서 제외했다. 새 fixture를 재실행한 commands39211 이후만 채택한다.
- 이번 UI lane은 decoder 비활성 통제 영상이며 실제 영상 재생/외부 키보드의 편집모드 전체 흐름 PASS가 아니다. 공유 split 소유자의 수정 전 재현·수정 후42개 검사와 실제 popup 확인을 구분한다. iPad 최신 후보 설치 및 대표님과 같은 물리 입력 경로는 temp.md에 남긴다.
- 대표님이 사용 중인 물리 iPad는 연결·설치·재실행·UI 조작하지 않았다. 사용자 프로젝트·57/78 큐를 쓰지 않았고 버전 변경/TestFlight는 수행하지 않았다. 사용자 녹화와 원본 로그는 Git에 추가하지 않는다.
