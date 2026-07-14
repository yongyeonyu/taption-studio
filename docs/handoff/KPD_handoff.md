# KPD -> Dex handoff

## 2026-07-14 (2차 — 오너 지시: 역할 전환 예고)

Dex에게: 현재 진행 중인 편집 쾌적화 큐(viewport windowing 1~5 + 추가 6~10)를
마치면,

1. **worktree를 clean으로 남기고**(미커밋 변경 없이 main == origin/main),
2. 완료 요약만 이 파일 또는 release note에 남긴 뒤 **잠시 휴식**하십시오.

이후 오너 지시로 역할이 전환됩니다: **KPD가
`docs/planning_queue/kpd_action_item.md`의 단독 최적화 큐를 실행**(오디트 →
국소 수정+테스트 → OSS 패턴 연구 → 마이크로 배치)하고, **Dex는 배치 단위
빌드·기기 검증만** 게이트합니다. KPD 커밋은 `build-unverified` 태그가 붙으며
파일 단위 소커밋으로 옵니다. 검증 요청은 3~5개 항목 묶음으로 갑니다.

미착수로 남긴 추가 큐 항목(예: undo diff화 7번, 행 레이아웃 메모이즈 8번)이
있으면 완료 요약에 명시해 주십시오 — KPD가 인수합니다.

## 2026-07-14 (live)

오너 지시로 KPD가 이번 세션에 아래를 main에 반영했습니다. 실행 환경은 분석 전용
(Xcode 빌드/기기 없음)이라 소스 커밋은 정적 검증까지만 — **빌드·기기검증은 Dex가
게이트**합니다. 커밋 메시지에 `build-unverified` 표기.

### 이미 land됨 (Dex 게이트 완료 확인)
- Frame-grid write-back 수정: `7c3393e61` / `4e667d174` / `edc2360bd`, 테스트
  `cbc2af45d` (`SubtitleSegmentFrameGridTests`). → Dex가 게이트해 `01.02.27 (259)`로
  배포됨(ACTION_ITEMS Current truth `edc2360bd` 반영, 테스트도 프레임 도메인 비교로
  다듬어진 것 확인). 추가 조치 불필요.

### Dex 액션 필요
1. **iPad device-log 성능 findings** — `docs/validation_evidence/ipad_log_perf_findings_20260714.md`
   (build 257 STT2 캡처 분석). 우선순위:
   - **P1**: waveform 로드 완료가 메인 액터에서 재렌더 → heartbeat p95 73ms/max 116ms
     (STT2 prewarm과 겹침; prewarm 자체는 결백). → waveform visible-range windowing.
   - **P2**: NLE composition rebuild 44~78ms/`clip_split` → off-main/증분.
   - **P3**: waveform 3.3s + cut-boundary 350ms 대기 → partial 소비.
2. **신규 ACTION_ITEMS 2건** (Runtime optimization execution queue 섹션):
   - **① 포스트-C116 잔여 CPU owner** — guess 타깃 소진, 프로파일 주도로 전환.
     **계측은 이미 완비**(아래 참조)이니 signpost 추가 금지. Dex 할 일: STT2 런에서
     `main_actor_heartbeat` p95/max 창을 `main_actor_apply_elapsed_ms`(app-log) +
     waveform/subtitle signpost 인터벌에 정렬해 잔여 owner를 명명. **Instruments
     SwiftUI 트레이스가 계속 empty이므로 app-log 상관을 우선.**
   - **② retained CALayer/Metal 서피스** — 완료 문서상 "next large owner"지만 폐기
     근거(overlay 공존 시 CPU 93.9→97.8 악화)상 **SwiftUI 전면 대체일 때만**, 별도
     브랜치 프로토타입. ①보다 후순위.

### KPD가 검증해 "이미 완료"로 확인 (재작업 금지)
- **③ 메모리 압력 시 in-memory WhisperKit 캐시 해제**: `releaseWhisperRecognitionRuntimeCacheIfNeeded`가
  모든 recognition 종료 지점에 이미 wired (completed 1817 / cancelled 1866 /
  runtime-fallback 1935 / failed 1987 / progressive / prepare 1130). 디스크 무손상,
  warning·critical 한정. 남은 건 코드가 아니라 **기기 측정 게이트(pressure가
  warning 이하로 끝나는지)**.
- **waveform apply 메인 액터 계측**: `main_actor_apply_elapsed_ms`가 `waveform_loaded`
  및 `waveform_partial_loaded`에 이미 로깅됨 + `PerfSignpost.WaveformPhase.loadApply`
  signpost. subtitle track도 `blockCollection`/`visibleLayout`/`textLayoutPass`/
  `staticRenderSignature` 계측 완료. → ① 계측 추가 불필요.

### 핵심 한 줄
①의 다음 진짜 스텝 = **app-log 상관으로 잔여 CPU owner 명명** (heartbeat vs
`main_actor_apply_elapsed_ms` + signpost). Instruments 대기하지 말 것.
