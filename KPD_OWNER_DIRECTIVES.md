# KPD 작업 추적 (남은 것만 — 완료분은 커밋 시 삭제, 이력은 git log)

> 운영 규칙: 항목이 랜딩 커밋에 실리면 이 문서에서 **지운다**. 문서에 있는 것 = 아직 안 끝난 것.

## 진행 중 (671 대상)

| 트랙 | 상태 |
|---|---|
| **셔틀 크래시 수정 + 초록콩 네모** | 검증 실행 중(테스트 수거 대기). 원인: `setRate(_:time:atHostTime:)` 전제(`automaticallyWaitsToMinimizeStalling=false`) 누락 → AVFoundation 예외 즉사. 무음 폴백 포함 |
| `?` 아이콘 3개 배선 + 자막 파일명 두 줄 | 검증 중. 확정: 비디오 우상단/룰러/터치위젯 3분할, 일반모드·iPad·가로세로, 위젯에 부착(화면좌표 금지) |

## 671에 실림 (로컬 커밋 완료, 푸시 대기)

- 저장 버튼 정정 A안 · 하단 로그 중앙 정렬 · pbxproj 정정 · 화자 이름·이모지 + **S4 동등화 실체화**(어제 커밋이 테스트만 싣고 코드 유실됐던 것)

## 착수 안 함 (672 이후)

| 항목 | 비고 |
|---|---|
| **편집모드 코드편집기화 완성** | 최대 덩어리. Enter=분할, 맨앞 Backspace=병합, 배경 없는 1줄, 편집 가능, 다른 줄 편집 시 그 자막으로 플레이헤드 이동. 668에 절반 랜딩된 상태 |
| 렌더 클록 난립 | `@State private var x = TimelineRenderClock()` 뷰 재생성마다 평가 — 세션당 4천개. 원인 특정됨(`TimelinePlayheadOverlayComponents.swift:373`, `TimelineViewportCanvas.swift:1091`), ObservableObject 발행 금지 주의 |
| 캐럿 호스트 스래싱 | `EditModeSubtitleOverlayWindowPolicy.hostsSubtitleTextEditor`가 키보드 파생 모드를 읽어 상승 700ms간 소유권 왕복. 실기기 판단 필요 |
| 계약 16 위반 | `editor_center_violation` — 레이아웃 전환 순간 ratio 0.5→1.0 |
| 파형 드래그 한 박자 | 진단 완료(파형만 CA 트랜잭션 밖). **실기기 A/B**(`AISS_METAL_PRESENT_MODE=a`) — 덱스 항목 |
| Apple Speech STT2 실구동 | 슬롯 배정 개방됨. STT2 레인=Whisper post-pass라 시스템 엔진 결선은 별건 — **오너 판단 대기** |
| 스크럽 트랜스크립트 아바타 | 이모지만 반영됨. 이미지형 아바타는 성능 계약 보호로 스코프 제외 — 필요시 후속 |
| 기존 테스트 실패 정리 | 팔레트 10→12(KPD 몫) · 화이트모드 6건 · 로그 상태 2건(prune `>=`, coalescing 자릿수) · 파일명 61/62 칩 |
| **반반모드** | 오너 확정: 단독 세션. 경계=터치위젯 상단(트랙패드 따라감), 강조색 분리, 저블루·웜화이트=변형. ⚠️ 설정 이관 함정: `accentTheme` 미지 raw값 throw→전 설정 초기화. UIKit 텍스트뷰는 전역 테마 직독이라 런타임 미러 필요. `whiteModeEnabled` 84곳 |

## ⏰ 오너 결정 대기

1. **셔틀 오디오 컷오프** — 현재 2배(`TrackpadShuttleAudioPolicy.maximumAudibleRate`). 선택지 2/5/10
2. **셔틀 역방향 무음 승인** — AVFoundation이 음수 배속 오디오 미지원(기술 한계)
3. **셔틀 방향 반전 제외 유지** 여부
4. **정밀 스크럽 감속 배율 2** (8→16pt/프레임, `preciseScrubSlowdownFactor`)
5. **챕터 미리보기 팝업 삭제 유지** (B안: 목록에 `보기` 버튼 복원 가능)
6. **홈 미디어세션 썸네일** — 프로젝트 미저장 항목의 편집 지점 (A현행/B기록추가/C아이콘)

## 덱스

- 하네스 도장 시점 수정 적용 확인됨. 670 사이클=버전 게이트 FAIL(KPD pbxproj 실수, 정정됨) → **671부터 정상 사이클**
- 백로그 검증 100여 건 + 파형 present-mode A/B + 캐럿 호스트 실기기 판단

## 반복 함정 (커밋 전 확인)

- **pbxproj는 소문자 `ios/taption.xcodeproj/project.pbxproj`로 add** (대문자는 조용히 무시됨)
- 에이전트 **스테이징 금지** — 스테이징된 것은 다음 커밋에 딸려 들어감
- 공유 워크트리 커밋 = **격리 워크트리 HEAD 빌드 증명 후 푸시**
- 범프 시 `versionMatchesCurrentReleaseCheckpoint()` 4리터럴 + 릴리스 노트 헤더 형식
