# Taption Studio KPD 즉시 작업 지시

> 이 문서는 현재 shift에서 KPD가 바로 이어서 수행할 미완료 작업만 둔다.
> 장기 백로그는 `docs/planning_queue/ACTION_ITEMS.md`, 상시 규칙은
> `AGENTS.md`, 검증 절차는 해당 `.agents/skills/*/SKILL.md`가 소유한다.
>
> 최종 갱신: 2026-08-04 오전 shift 종반
> 기준선: `main` / `afb7df6bc` + 미커밋 00.00.27 (28) 후보 worktree
> 신규 후보: `00.00.27 (28)` — 집중 배터리 309/309 + 체크포인트 통과,
>   서명 Release 빌드 성공. **iPad 설치는 기기 unavailable로 보류**(재연결
>   필요), TestFlight는 IPA 준비 중이며 **ASC issuer ID 확보 대기**.

## 00.00.27 (28)에 포함된 것

1. P0-1 수정: 편집 진입 시 비디오 플레이어 재부착이 내보내는 일시정지
   time-0 틱을 거부 (`TimelineViewportCanvas.swift` localStateCommit 가드).
   frame 0 중심(+vw/2) 오염으로 인트로 자막이 겹쳐 보이던 결함의 원인.
   ⏮ 점프는 committed-frame onChange 경로로 보존.
2. P0-2: host측 선택 억제 시도는 계약 위반으로 revert
   (이동 자막은 live 위치 다이아몬드 4개 유지가 계약 —
   `TimelineSegmentSurfaceHostTests.bodyReorder...` 고정). 원위치 파란
   테두리의 실제 표면은 미확정 — 알려진 SwiftUI/host 표면은 전수 가드
   확인 완료. 28에서 재현되면 gesture manager replacement 게시 블록
   (변경 시에만 발화)에 SwiftUI hidden 집합 스냅샷 + long-press selection
   오버레이 상태 필드를 추가해 특정한다.
3. 오너 배치 1·3·4·5·6·7 + 테마 15색 개편(다크 6: Obsidian Gold 기본
   /Papaya/Viper Green/Sky Blue/Silver Teal/Scuderia Red, 화이트 6:
   Ivory Gold/BWT Pink/Racing Green/Bull Navy/Enstone Blue/Kannapolis Red,
   스플릿 3: Gold/Petronas/Bull Split; raw 식별자 유지, 삭제된 스플릿 3종은
   기본 테마 폴백, pure white 금지, WCAG 대비 검증 완료).
   릴리즈 노트 `docs/release_notes/RELEASE_v00.00.27.md` 참조.

## 즉시 남은 절차

1. iPad 재연결 시: `build_lock` 하에 `CONFIGURATION=Release
   DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E
   Scripts/install_connected_device.sh` 재실행(기기 빌드는 이미 완료라
   빠름) + readback 00.00.27/28 확인.
2. TestFlight: IPA는 `ios/Reports/TestFlightExport/`에 준비. 업로드는
   `ASC_API_KEY=AGB82JKGT3`(키 파일 존재) + **ASC_API_ISSUER**(오너 제공
   필요) 설정 후 `Scripts/upload_testflight.sh`.
3. 커밋·푸시(오너 기지시 유효): 검증 완료분을
   `https://github.com/yongyeonyu/taption.git main`으로.
4. 오너 물리 확인 요청 항목: 편집 진입(frame-0 겹침 소멸), 이동 파란
   테두리, 키보드 Hide, 무음 행 빨간 "+", 프로젝트/학습 팝업, 화살표
   라운드, 음성 패널 위치, 테마 15종 표시.

## 다음 후보 (00.00.28 (29)) — 배치 8 캐시 전용

- ACTION_ITEMS "Adaptive retained-page capacity and I/O throughput —
  PLANNED" 수행. 정찰 결과: 4-viewport 상수가
  `WaveformRetainedRenderWindowPolicy`(:92),
  `TimelineRetainedContentLayerGeometry`(:1040),
  `SegmentTimelineGPUResidentPagePolicy`(:705) 3곳에 중복,
  자막 레인만 `SubtitleSegmentPanPrefetchWindowPolicy`로 5~8 적응형.
  단일 오너 통합 → 티어/바이트 예산 기반 5~10 확장 → 방향성 refill
  (`TimelineSegmentMaterializationWindowCache`의 방향 신호 공유) →
  `AudioWaveformExtractor` 청크 버퍼 재사용. 수용 기준: 입력 p95 ≤
  4.167ms, 표시 p95 ≤ 8.333ms 실기기 증거. 타임라인 코어 단일 트랙.

## 실기기 검증 이력 (00.00.26 (27))

- 09:11/09:12 재현 세션 로그 분석으로 P0-1 원인(time-0 틱)과 P0-3 바운스
  소멸(전환 각 1회, gen 1→2)을 확정. 증거:
  `ios/Reports/20260804-p0-editmode-keyboard-churn-diagnosis/`,
  `ios/Reports/20260804-owner-batch/`, iCloud
  `TaptionLogs-20260804-091328.txt.gz`.
- iCloud 로그 업로드는 정상 동작 확인(파일 Mac 도착) — 결함은 알림 UX였고
  28에서 문구·모니터 수정 반영.

## 기존 실패로 분류된 stale 테스트 (baseline afb7df6bc 이전부터)

- `TaptionStudioSoftVisualSystemTests` 2건(팝업 chrome 스캔, 타이포),
  `SubtitleSegmentArrowVisibilityPolicyTests` diamond 스캔 2건,
  `NLEClipStripTimelineLayoutTests` rowView/topActions/색상 3건 —
  스캔 대상 소스가 구세대 커밋 이후 변경되어 테스트가 낡음. 오너 승인
  하에 별도 정리 필요(이번 후보 판정과 무관).

## 이번 P0 밖의 미해결 물리 게이트

- 비디오 surface direct touch/trackpad drag의 자막 editor scroll 소유권.
- marker/memo double tap과 shuttle 전환의 소유권.
- iPhone burn-in export의 HEVC, 방향, FPS, 오디오와 첫/중간/마지막 자막
  픽셀.

## 오너 결정 대기

1. `mediaSession` 홈 이탈: 현행 임시저장 유지 또는 자동 프로젝트 생성.
2. 초록콩 형태 유지/원형 복귀.
3. 홈 미디어세션 썸네일 기준.
4. TestFlight 업로드용 ASC_API_ISSUER ID 제공.
5. stale 스캔 테스트 7건 정리 승인.
