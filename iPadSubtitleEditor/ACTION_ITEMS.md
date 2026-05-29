# ACTION_ITEMS.md

## 실행 운영 규칙
- 자동 실행은 이 파일의 가장 위 미완료 작업 1개만 선택한다.
- 완료된 작업은 이 파일에 남기지 않고 같은 배치에서 `complete_action_item.md`로 옮긴다.
- `complete_action_item.md`는 참고용 아카이브이며, 실행 큐로 취급하지 않는다.
- `UX Priority Action Items`에 미완료 작업이 있으면 Phase 8 이후 신규 기능보다 먼저 선택한다.
- repo root `docs/` 허브는 이 하위 앱 문서의 router 역할을 하므로, ownership/validation/handoff 규칙이 바뀌면 같은 배치에서 함께 갱신한다.
- 구현 배치마다 `AGENTS.md`, `FILE_STRUCTURE.md`, `Docs/MOBILE_RELEASE_ROADMAP.md`, `Docs/AUTOMATION_LOGGING.md`를 먼저 확인한다.
- 사용자에게 보이는 앱 UI 문구는 영어로 작성한다.
- 기능 추가/삭제 시 Help 내용과 자동 테스트를 같은 배치에서 갱신한다.
- 구현 전 `/Users/u_mo_c/Downloads/ai_subtitle_studio` 데스크탑 AI Subtitle Studio의 동일 기능 코드와 동작을 먼저 확인하고 모바일에 맞게 포팅한다.
- 데스크탑과 다른 UX/알고리즘을 선택하면 성능, 터치/Pencil UX, iOS 정책, 화면 크기 중 어떤 이유인지 문서에 남긴다.
- 광고/유료 기능 영향이 있는 기능은 Free/Pro 동작 차이를 함께 정의한다.
- 배치 종료 시 `Reports/Morning/latest.md` 또는 자동화 최종 메시지에 짧은 보고를 남긴다.
- 스냅샷이 있는 배치 종료 보고는 경로만 적지 않고, 이 채팅창에 이미지를 바로 보여주는 형식으로 남긴다.

## 완료 항목 아카이브
- 완료된 액션 아이템 상세 이력은 `complete_action_item.md`에 보관한다.
- 과거 구현 방식, supersede된 UX, 오래된 검증 근거가 필요하면 `complete_action_item.md`를 참고한다.
- 이 파일에는 남은 작업과 바로 이어서 실행할 메모만 유지한다.

## UX Priority Action Items

- [ ] `v1.1` 대본작성(Voice Script Authoring) 기능 상세 실행 계획 (`ContentViewModel.swift`, `EditorCanvasView.swift`, `TimelineTrackpadView.swift`, `TouchWidgetPopupViews.swift`, `Core/Speech/*`, `Core/Subtitles/*`, `Core/Audio/*`, `EditorInterfaceSettings.swift`, `VideoTimelinePanels.swift`)
  - 배포 버전 규칙: 이 항목을 신규 `v1.1` 범위로 추가하고, 기존 roadmap의 `01.01.00+` 항목은 `01.02.00+`로 0.1씩 상향 이동한다.
  - UX 기준 문서: `Docs/SUBTITLE_SEGMENT_UX_SCENARIO.md`를 기준으로 탭/롱프레스/화살표/멀티선택/자석/오버라이트의 모드 전이를 일관되게 유지한다.
  - 기준 확정 (2026-05-29): 텍스트 import의 빈 줄은 세그먼트 생성 없이 스킵, 녹음 기본 포맷은 `m4a`(설정에서 `wav` 선택 가능), 녹음으로 세그먼트 길이가 늘어나면 뒤 세그먼트는 자동 ripple shift로 연속 유지.
  - 사용자 확정 반영 (2026-05-29): 빈 줄 처리 `스킵`, 녹음 포맷 기본 `m4a` + 설정 `wav` 선택, 녹음 길이 증가 시 뒤 세그먼트 `연속 유지(ripple shift)` 정책을 다시 확인하고 고정했다.
  - 사용자 확정 반영 (2026-05-29 추가34): 대표님 답변으로 기준값을 재확정했다(`빈 줄 스킵` / `기본 m4a + 설정 wav` / `녹음 길이 증가 시 뒤 세그먼트 연속 유지`).
  - 범위 A - 텍스트 파일 열기/자막 시드 생성:
    - `Open File`에서 텍스트 문서(`.txt` 중심)를 열면 줄바꿈 기준으로 `한 줄 = 자막 세그먼트 1개`를 생성한다.
    - 빈 줄(공백/개행-only line)은 세그먼트를 만들지 않고 스킵한다.
    - 생성된 세그먼트는 기본 duration `2.0초`로 설정하고, 타임라인에 연속 배치한다.
    - 생성 직후 바로 `.srt` 저장 가능 상태로 전환한다(기존 저장 플로우 재사용).
  - 범위 B - `Voice -> Script` 모드 전환:
    - `Voice` 메뉴에 `Script` 진입 경로를 추가하고, 진입 시 Voice 메뉴 패널은 닫는다.
    - 하단 `voice text` 상태는 빨강 형광 점멸(녹화중 인디케이터 스타일)로 표시한다.
    - 스페셜 위젯 키맵을 script 전용으로 교체한다: `Left(이전)`, `Right(다음)`, `Restart(재녹음)`, `Record(녹음)`.
    - 스페셜 위젯에서 마이크 아이콘은 최하단 슬롯으로 유지하고, 모드별 키 구성을 분리 가능한 구조로 고정한다.
  - 범위 C - 세그먼트별 녹음 상태 머신:
    - 상태 정의: `idle(no temp file)` / `hasRecording(play available)` / `recording(active)`.
    - 녹음 시작 시점을 해당 세그먼트 시작 anchor로 잡고, 읽기 종료 시점으로 현재 세그먼트 길이를 자동 계산한다.
    - 현재 세그먼트 외 나머지 세그먼트는 기본 `2초` 규칙을 유지한다.
    - 현재 세그먼트 길이가 녹음으로 증가하면 뒤 세그먼트들을 시간축에서 순차적으로 밀어 연속성을 유지한다(ripple shift). 이 경우 겹침 경고로 멈추지 않는다.
    - `2초 이상 무음` 감지 시 자동 종료 + 임시 폴더 저장을 수행한다.
    - 녹음 완료 후 아이콘은 `마이크 -> 재생`으로 전환하고, 이전/다음 이동 시 temp 파일 존재 여부에 따라 `마이크/재생`을 동적으로 표시한다.
    - `Restart`는 기존 녹음 파일명을 백업 규칙으로 변경한 뒤 신규 파일을 다시 녹음한다.
  - 범위 D - waveform/무음 제거/팝 노이즈 완화:
    - 녹음 중 전체 waveform lane에 실시간 파형을 표시한다.
    - 녹음 완료 후 다음/이전 이동 전까지 waveform을 유지한다.
    - waveform 탭으로 `0.2초 이상 무음` 구간 자동 제거를 제공하고, 연결부는 짧은 fade/crossfade로 pop 노이즈를 줄인다.
    - 무음 제거/트림 결과는 해당 자막 세그먼트 start/end와 동기화한다.
  - 범위 E - 저장 산출물 규칙:
    - `Save` 시 사용자 입력 basename 기준으로 자동 폴더를 생성하고(`예: 영상`), 세그먼트별 파일은 `basename_00`, `basename_01` 순번으로 저장한다.
    - 세그먼트 파일 전체와 함께 이어붙인 full mixdown 파일 1개를 동시 저장한다.
    - 저장 전까지는 임시 폴더 기반으로 작업을 유지해 중간 휴식/재개가 가능해야 한다.
  - 범위 F - 편집 연동(기존 세그먼트 편집 기능 유지):
    - 세그먼트 이동/트림/slice/merge 시 자막과 연결된 오디오 클립도 동일 규칙으로 분할/이동/길이 조정된다.
    - `add row`로 생성된 빈 세그먼트도 동일한 녹음/이동/합치기 정책을 적용한다(빈 세그먼트는 merge만 허용).
  - 범위 G - 설정 확장:
    - Settings에 `Recording Quality`(`Low/Standard/High`)와 `Recording Format`(기본 `m4a`, 옵션 `wav` 포함)을 추가한다.
    - Settings에 `Silence Removal Threshold` 기본값 `0.2s`를 추가한다.
  - 범위 H - 검증/릴리즈 게이트:
    - 단위 테스트: line->segment 변환, 2초 기본 배치, 무음 auto-stop, temp 파일 상태 전환, 저장 파일명/폴더 규칙.
    - 통합 테스트: script 모드 키맵 전환, 이전/다음/재시작/녹음 플로우, waveform 유지/무음 제거 후 자막 동기화.
    - 수동 검증: 실제 iPad에서 마이크 권한 승인 후 다중 세그먼트 녹음/저장/재열기 시나리오 완료.
- [ ] TestFlight 내부 테스트 업로드
- [ ] 대표님 iPad에서 import/edit/export 수동 검증
- [ ] RC 커밋, 태그, 푸시, 새 채팅 handoff 작성

## Phase 10: App Store 출시 준비
## 자동 실행 시간표
- 매일 04:00: 새벽 개발 루프가 상단 미완료 작업 1개 구현
- 매일 05:30-06:10: build/test/snapshot/report 정리
- 매일 08:30: 아침 보고 알림
- 6시간 간격 유휴시간: 승인 불필요한 작은 작업만 1개 수행
- 저녁: 대표님이 결과 확인 후 다음 우선순위 수정

## 현재 가장 중요한 다음 작업
- `TestFlight 내부 테스트 업로드`
