# KPD 오너 지시 트랙

> **이 문서의 범위 — [KPD_DEBUG_PROMPT.md](KPD_DEBUG_PROMPT.md)와 겹치지 않는다.**
> 덱스 프롬프트는 타임라인 결함 5개(표시 증명·Metal 계약·벡터 스파이크·0% 종료 지연·테스트
> 하네스)를 다루고, 이 문서는 오너가 직접 지시한 계약·구조·UI·음성인식을 다룬다.
> **덱스 프롬프트를 수정하지 말 것.**

- 기준: `main` = `9d2ac76cd` / `AppVersion.current` = `01.06.24` / iPad build `656`
- **미완료 작업만 남긴다.** 랜딩된 항목은 릴리스 노트(`RELEASE_v01.06.23.md`,
  `RELEASE_v01.06.24.md`)와 Git이 기록한다
- 근거 로그: `TaptionLogs-20260729-001210.txt.gz` 세션 `BAB05BBD` (build 656 실기기)

---

## ⚡ 현재 진행 중 — build 656 회귀 수정 (2트랙 병렬)

656 실기기에서 오너가 확인한 것: **멈춤 해소 ✅ / 자막 에디터 수정 ✅ / 미니맵 프레임 정렬 ✅**
(`global_playhead_delta` 전건 0). 그러나 656 배치가 만든 회귀 4건이 발견됐다.

### 트랙 1 — 타임라인 동기화 (진행 중)

| # | 증상 | 확정/유력 원인 |
|---|---|---|
| 1·4 | **클립 세그먼트가 드래그 중 아예 안 움직임** (오너 정정: "늦게"가 아니라 "정지") | 투영 콜백은 240샘플 배치로 정상 발화 — **계산과 레이어 적용 사이 단절.** 클립 박스가 리테인드 번역에 실리지 않고 릴리스-커밋 SwiftUI 상태를 기다리는 구조 추정 |
| 2 | "이상한 줌 배율에서" 세그먼트 애니메이션 | **LOD(`render_quality`) 재빌드가 핀치 중 임계값에서 발화** + 암시적 애니메이션. 656 로그: 재빌드 10건 중 render_quality 6건, 전부 핀치 구간 |
| 3 | 줌 후 드래그해야 정상, **하이라이트 2군데** | 줌 릴리스 시 정적 표면·하이라이트가 옛 지오메트리 잔존. 이전엔 geometry 재빌드가 우연히 청소 |
| — | 모드 A drawable 대기 | `drawable_wait_ms` p50 5.94 / max **14.78ms** (177 stall 기록). 공표 합격선(<4.167) 미달 → **기본값 모드 B 전환 진행** |

핵심 계측 공백(수정과 함께 봉합 중): **`surface_frame_match`가 핀치에만 있고 드래그에 없어서**
클립 정지가 계측을 통과했다. 드래그 경로에 per-lane presented-frame 검증 추가.

### 트랙 2 — 키보드 숨김 버튼 (진행 중)

| # | 증상 | 유력 원인 |
|---|---|---|
| 7 | 편집모드 키보드 **숨김 버튼 안 됨** | `7e77d4d95`가 `resumeTextEditingAfterExplicitKeyboardHide()`를 줌 게이트 위로 올린 것이 **숨김 직후 경로에서도 발화**해 명시적 숨김을 즉시 무효화 추정. 또는 5초 래치 만료의 의미 오구현 |

원칙: **명시적 숨김은 다음 명시적 편집 행위까지 유지.** 시간 만료로 키보드가 저절로
복귀하면 안 된다. ORDER/CLOCK 불변식 테스트는 유지.

**완료 후:** 소스 슬라이스 포함 전 영향 스위트 → 리뷰 → `01.06.25 (657)` 범프 →
커밋·푸시 → iPad 설치.

---

## 0. 오너 확정 사항

| 결정 | 내용 | 상태 |
|---|---|---|
| GPU 정지 | 킬스위치 A/B 측정 먼저 | ✅ 656 실기기 데이터 확보. 모드 A 불합격 → **B 전환 중** |
| 음성인식 | Apple 경로 청킹부터 | 계측 랜딩, 픽스처 대기 (5절) |
| 작업 배분 | 독립 그룹만 병렬 | 유효 |

> ⚠️ 병렬 실행 시 빌드 직렬화 락 필수 (`/tmp/.taption-build.lock` mkdir 스핀).
> 동시 다중 xcodebuild가 디스크를 채워 전 셸을 교착시킨 전력.

---

## 1. 오너 확정 계약 1~16 (불변 — 전 작업의 판정 기준)

### 프레임 단일 진실 (1~9)

1. **클립 세그먼트** 이동의 실시간 프레임 위치 일치
2. **자막 세그먼트** 실시간 이동 위치 일치
3. **비디오 미리보기** 실시간 이동 위치 일치
4. **자막 에디터의 자막** 실시간 이동 위치 일치
5. 1~4는 **편집 모드 / 일반 모드에 동일 적용**
6. **플레이헤드는 항상 화면 중앙 고정. 절대로 움직이지 않음**
7. 위 규칙은 **화면 확대·축소 등 줌 동작에서도** 실시간 동기화
8. 위 전 부분을 담당하는 **글로벌 함수**를 만들어 동기화가 그곳을 통과. 전체 앱의 시간은
   **프레임 기준 단일 변수**로 두고 **모든 함수의 기준점**이 됨
9. 이 모두를 적용한 상태로 **240Hz 예산(4.167ms) 안에 완료**

### 동작 중·후 불변 (10~12)

10. **모든 동작에서** 화면이 240Hz 예산 안에서 실시간 변경
11. 드래그·줌에서 **편집/일반 모드 무관** 실시간 싱크. **UI는 동작 중 절대 깨지거나 변형 금지**
12. **동작 후에도** 싱크 불일치로 UI가 틀어지면 안 됨 (클립↔자막 얼라인 등)

> 11은 동작 중(transient), 12는 동작 후(persistent). **둘 다 실패 조건이다.**

### 웨이브폼 정확성 (13~14)

13. **웨이브폼 길이 = 동영상 길이** 항상 일치
14. **프레임→시간 양자화 함수**로 웨이브폼도 프레임 단위 정렬

### 표면 확장 (15~16) — ✅ 구현 랜딩, 실기기 확인 완료

15. 글로벌 세그먼트(화면박스·빨간 줄)도 싱크 대상 → `ca8a53234` 랜딩, 656 로그 delta 전건 0
16. 자막 에디터 중앙 고정 포커싱 (시작=맨 위, 중간=중앙, 끝=맨 하단) → 랜딩, 오너 확인 ✅

**동기화 대상 표면은 6개다.** 프레임 기준: 동영상 프레임, 혼합 소스는 **최대 fps**.
시간↔프레임 변환은 기존 API(`FrameClockSync.*`, `FrameTimeQuantizer.rate(for:)`)만 사용.

> ⚠️ `FrameTimeQuantizer.seconds(from:)`는 양자화 함수가 아니다 — `CMTimeGetSeconds` +
> 가드뿐, fps를 받지 않는다. (A-1 참조)

---

## 2. 계약 대비 공백 — 잔여

### A-1. 웨이브폼 길이가 프레임 양자화를 거치지 않음 (계약 13·14 위반)

`Core/Release/Media/AudioWaveformExtractor.swift:163` —
`duration = FrameTimeQuantizer.seconds(from: asset.duration)`은 양자화되지 않은 실수 초.
타임라인 `totalFrames`는 프레임 반올림. GPU 셰이더가 둘을 비율 매핑하므로
**웨이브폼 오른쪽 끝이 마지막 프레임에 착지하지 않는다** (30fps·180.017s에서 ≈0.49프레임).

- [ ] `duration`을 프레임 경계로 스냅 (`FrameClockSync.frameCount` → `.time`)
- [ ] `framesPerSecondHint` 필수 승격 또는 nil 시 fail-closed. **기본값 30fps 대체 금지**
- [ ] `FrameTimeQuantizer.seconds(from:)` 오용처 전수 조사
- 참고: 외부 조사 R-1(OTIO 소유권 모델, Apache-2.0 코드 채택 가능)이 구조적 해법.
  peaks는 소스 도메인 소유 + 클립은 source_range 창 (6-B절)

### A-2. 검증에서 빠진 표면 (계약 3·4)

- [ ] **비디오 미리보기** 동기화 검증 편입 (계약 3) — 여전히 미계측
- [ ] 드래그·재생·시크의 per-lane 검증 → **트랙 1이 드래그 경로 작업 중**, 재생·시크 잔여

### A-5. 단일 변수 승격 (계약 8)

- [ ] `TimelinePresentationPacket`(`TimelineScenePresentation.swift:41`)을 단일 진실로 승격,
      6표면 전부 글로벌 함수 하나로 결선. **새 자료구조 금지**
- [ ] `nleTimelinePrimaryFPS`가 혼합 소스에서 **최대 fps**로 해석되는지 확인
- ⚠️ 외부 조사 R-4: Chromium도 **lock-free가 아니라 블로킹 스냅샷 복사**다. lock-free 전제 금지

---

## 3. UI 회귀 — 잔여 (오너 판단 대기)

### B-1-잔여. 빨간 점선 글로우 제거 확인

1pt 지시에 맞춰 글로우(radius 1.5)를 제거했다 — **오너 명시 지시가 아니었으므로 실기기
확인 필요.** 되돌릴 지점: `SubtitleBoundarySnapFeedback.swift` 한 곳.

- [ ] 실기기에서 빨간 점선 1pt 육안 확인, 글로우 필요 여부 판단

### B-3-잔여. 스크럽/정지 표면 불일치 — 오너 판단 필요 9항목

30개 대조 중 12건 정렬 완료(`4f1a4824a`), 잔여는 **기존 테스트된 계약 변경이 필요**해
임의 처리하지 않았다: gap 행 선택 크롬 / 액티브 강조 개수(1행 vs 2행) / gap 행 화자 레인 /
타임태그 테두리·구분선 / 소스 라벨 앵커 / 마커 카운트 배지 / gap 액션 버튼 /
스크롤 인디케이터 동작.

- [ ] 각 항목 배송 목록 기준 통일 여부 오너 판단

---

## 4. 구조 개편 — 잔여

### C-1. Taption Engine 분리 및 버전 계약

**미착수.** 이동·명명·버전 부여 작업 (재작성 아님 — `UX/Release/` 121개 중 113개가 이미
SwiftUI/UIKit 미의존). `Core/Engine/{Frame,Presentation,Policy,Waveform,Sync}` + 
`EngineVersion.swift` 단일 상수(**리터럴 복제 금지**, `validate_version.sh` 검증 추가).
경계는 import 테스트로 기계 강제. `PlaybackRefreshClock`만 UIKit 프로토콜 분리 필요.

> 실행 조건: **다른 코드 작업이 없을 때** (파일 100+ 이동, 병합 충돌 방지).
> 이번 배치로 생긴 신규 정책 파일들(`SegmentTimelineStaticSurfaceRebuildPolicy`,
> `TimelineDestinationGuideVisual`, `HardwareKeyboardPresumptionPolicy`,
> `SubtitleEditorBoundaryFocusPolicy`)도 이관 대상이다.

### C-2-잔여. 고정부/변동부 분리 — 다른 표면 확대

자막 트랙은 완료(`8eb62ee91`, 줌·팬 재빌드 0건 + 회귀 수정 트랙 1 진행 중).
**나머지 표면에는 분리가 없다:** `ruler` / `waveform` / `clip_strip` / `video_preview` /
`subtitle_editor` / `chrome`.

- [ ] 각 표면에 `SegmentTimelineStaticSurfaceRebuildLedger.registerSurface(role:)` +
      `recordRebuild(role:)` 결선 (2줄씩 — role 상수는 이미 존재)
- [ ] 미착수 1건: `SubtitleTimelineStaticTextRasterCache.CacheKey`가 `pixelWidth` 포함으로
      **줌 스텝마다 글리프 타일 재래스터.** 폭을 빼면 말줄임이 잘림으로 바뀌는 회귀 발생 —
      별도 설계 필요(내재 폭 래스터 + 컴포지트 클립 + 말줄임 재현)

### C-3. 표면 × 변경 종류 전용 함수화

**미착수.** 표면 7 × 변경 종류 7 매트릭스, 각 칸 최소 작업 명시, "작업 없음" 칸 명시 확정,
분기 없는 정적 디스패치, 계약 8 글로벌 함수를 유일한 진입점으로.
"표면 교체" 항목 포함(교체 전후 픽셀 동일성 — `TimelineSurfaceSwapParityTests`가 시작점).
⚠️ 매트릭스가 계약 1~16 축소 근거가 되면 안 됨. 각 칸은 측정으로 확정.

### C-4. 자막 인덱스 재구축 억제

자료구조(`FrameClockSegmentIndex`)는 오너 지시 그대로 이미 구현·목표 달성(조회 0.0435ms).
**문제는 재구축**: 한 세션 107회 / 미완료 17회.

- [ ] 증분 갱신 — 자막 1개 편집에 646개 통째 재구축 금지. timing-only 보존 경로가
      실제로 타는지 계측
- [ ] `rebuild_reason` 추가 (현재 결과만 기록, 원인 없음)
- [ ] 미완료 17회 조사

### C-5. NLE 구조 재검토 — 마지막 단계

**전제:** 결함·회귀 수정 완료 + 계측 신뢰 확보 후. 결함을 안고 비교하면 잘못된 안을 채택한다.

| 안 | 내용 | 판정 재료 |
|---|---|---|
| 0 | 현행+수정 (베이스라인) | **먼저 측정** |
| 1 | 핫패스 SwiftUI 제거 | `settle_materialization_ms` max 332ms 겨냥. B-3 구조 소멸 부가 이득 |
| 2 | 전 표면 단일 Metal | 오너 의견 부합. ⚠️ 외부 조사 R-8: **GPU 텍스트+AX 공존 선례 없음** — 위험 상향 |
| 3 | native 코어 | 단독 효과 8% 미만 — 안 1·2 결합 시만 |
| 4 | 디스플레이링크 단일 라이터 | 안 1·2와 조합 |

- [ ] 과거 Metal 테스트 범위 확인 (웨이브폼만인지 전체인지 — 전자면 "무효" 판정 미성립)
- [ ] `content_width`(289,014px) 비례 계산 탐색 — 줌 반응성 저하 후보, 미검증
- [ ] CPU 측 `Int32`/`Float` 좁은 타입 전수 조사 (GPU는 대상 아님 — Metal double 미지원)
- 판정: 성능 수치가 아니라 **계약 1~16 무위반 + 합격 기준 전 항목 0**. 실기기만 인정

---

## 5-B. 🔒 스피치 로드맵 — 오너 확정 (2026-07-29)

**목표: Whisper 인식률·타이밍 정확도 향상 + DL 기반 자막 분할·합침 규칙.**

| 단계 | 내용 | 상태 |
|---|---|---|
| S1 인식률 | 8초 컨텍스트 기아 수정 (60~180s 디코드 윈도우 + 히스테리시스 + `<|startofprev|>` 문맥 프롬프트) | 트랙 5 진행 중 |
| **S2 타이밍** | ① WhisperKit **단어 타임스탬프(DTW)** 활성화 → 자막 경계를 단어 경계에 ② **VAD 스피치 에지 스냅** (30fps 폴백 버그는 트랙 3이 수정 완료, `NLECutBoundarySubtitleAlignment` 인프라 재사용) ③ 프레임 양자화 통과 | **🔒 오너 확정 — 트랙 5 완료 직후 착수** |
| **S3 분할·합침 L1·L2** | L1 결정론: CPS·최대 줄길이·최소/최대 지속·짧은 갭 병합 (기존 `TaptionSubtitlePolicy`·short-caption merge 감사 후 확장) / L2 언어학: **Apple NaturalLanguage**(온디바이스 DL, 한국어 지원, 라이선스·다운로드 無)로 문장·절 경계에 분할점 | **🔒 오너 확정 — S2와 동일 트랙** |
| S3-L3 개인화 | 오너의 수동 분할·병합 편집을 학습 신호로 (기존 `SubtitleLearning` 게이트 패턴) | 후속 — S2·S3 결과 후 |
| S4 LoRA | 인식률 도메인 적응. 파이프라인: 오너 교정 자막+오디오 쌍 → LoRA 훈련 → 병합 → `whisperkittools` CoreML 변환 → 앱 모델 카탈로그 배포. Whisper·WhisperKit MIT — 유료 앱 OK | 후속 — **🔒 훈련 환경 = Mac 로컬 MLX 확정** (비용 0, 데이터 기기 밖 유출 없음). ⚠️ 분할·합침은 LoRA 대상 아님(S3가 담당), LoRA는 인식률 전용 |

## 5. 음성인식 — 픽스처 대기

계측(`stt_window_accuracy_probe`)은 랜딩(`278bc2d8f`). Apple 제어점 조사 완료
(재시작·버퍼 분할·`finalize(through:)` 가능, 내부 seam 조회 불가).
**확정 사실: 현재 두 엔진 모두 히스테리시스 구간이 없다** (`overlapMerge`는 VAD 패딩이지
윈도우 오버랩이 아님. 전 플래너가 맞닿은 윈도우 생성).

- [ ] **차단 해제 조건: 오너가 정확도 저하를 관찰한 실제 긴 영상으로 Apple 1회 + Whisper 1회
      인식 실행** (저장소 픽스처는 전부 합성 톤/무음)
- [ ] 프로브 판독: 경계 결함(dropped/duplicate 몰림 → 윈도우 늘림) vs
      드리프트(confidence 하강 → 줄임/리셋). `(job_id, window_index)`별 최대 `probe_revision`
- [ ] 분류 후 Apple 청킹 도입, A/B로 우위 증명 (나쁘면 도입 안 함)
- [ ] Whisper 전략 A/B — 10분은 `window600Seconds`로 코드 수정 없이 시험 가능
- [ ] Apple `mean_confidence` 실기기 확인 (`confidence_sample_count=0`이면 프리셋 속성
      추가 여부는 오너 판단)

---

## 6. 열린 관찰 항목

### D-1. 벡터 노드 500개 임계점

654 로그: 노드 1~50에서 `max_ms` p50 0.122 → 501+에서 4.987 (113/128 실패).
**fixture 결함(30분 미디어 vs 12초 오버라이드)과 무관한 대표 프로젝트 490노드 1건(4.335ms)이
곡선 위에 있다** — fixture를 고쳐도 비례 관계는 남는다. 덱스 프롬프트 3항과 공유.
`mean_ms`는 예산 안(스파이크이지 상시 비용 아님).

- [ ] 트랙 1 수정 후 1,000자막 재측정: **벡터 예산 검사 전건 통과 목표**
- 외부 조사 R-5: 뷰포트 앵커 희소 구조+bbox 컬링이 선례. **노드 풀링은 선례 못 찾음** — 자체 설계

### D-4-잔여. 계측 신뢰성

헬스 게이트(100ms) 랜딩. 잔여:

- [ ] `background_build_elapsed_ms` 시간 기준 검증 (자막 0개 인덱스가 270.9ms로 기록)
- [ ] 전 계측 시간 기준 단일 `CACurrentMediaTime()` 델타 통일 + 시작 시각 동봉

---

## 6-B. 외부 NLE 조사 결과 (요약 — 근거는 `9d2ac76cd` 이전 판 참조)

| # | 결론 | 적용 |
|---|---|---|
| R-1 ✅ | OTIO 소유권 분리 (Apache-2.0, **코드 채택 가능**): MediaReference가 available_range 소유, 트림=source_range 쓰기 1회 | A-1 구조 해법. peaks 캐시 키는 미디어 동일성, available_range.start 앵커, 범위 밖 조회 처리 |
| R-2 ✅ | BBC `.dat`: 고정 헤더+평탄 배열, 뷰포트 pread 가능. **파일당 1줌레벨**, 성기게만 데시메이트 가능 | peaks 디스크 캐시 포맷 |
| R-3 ✅ | Ardour: 모델=full double, **래스터라이저 직전 뷰포트 변환**. 32767px 임계는 Cairo 잔재 | `content_width` 문제 (C-5) |
| R-4 ✅ | Chromium cc/RenderingNG 스냅샷 발행 (BSD-3). **lock-free 아님 — 블로킹 복사** | 계약 8 설계 (A-5) |
| R-5 ✅ | cc PictureLayerTiling + Ardour bbox 컬링. 멀티스케일 타일링=출하된 LOD | D-1. 풀링 선례는 없음 |
| R-6 ⚠️ | OTIO RationalTime은 double 쌍 — 정수 유리수 아님. **정확성은 양자화 단계에서 복구** | 현행 `FrameTimeQuantizer.rate` 정수 유리수 방식 **유지가 정답** |
| R-7 ❌ | UI 경계 비용: 전 주장 기각 — **우리 실측이 유일한 증거.** 안 1 vs 2는 A/B로만 | C-5 |
| R-8 ❌ | GPU 텍스트+AX 공존: 검증 통과 0건 — **선례 없음 = 안 2 위험 상향** | C-5 |
| R-9 ❌ | 장문 STT: 검증 통과 0건 — 우리 프로브 데이터가 유일한 근거 | 5절 |

---

## 7. 합격 기준 (계약 1~16의 계측 환산 — 전부 0)

`desync_rate` · `max_surface_frame_delta` · `playhead_center_violation_count` ·
`over_240hz_budget_count` · `ui_deform_count` · `post_release_align_delta_frames` ·
`waveform_length_delta_frames` · `global_playhead_delta` / `global_viewport_box_delta` ·
`editor_center_violation` · `static_rebuild_count_by_role`(geometry 사유) ·
1,000자막 벡터 예산 전건 통과.

**하나라도 0이 아니면 성능 수치와 무관하게 실패.**

---

## 8. 실행 순서

```
[지금] 트랙 1 (타임라인 동기화) + 트랙 2 (키보드 숨김) → 657 → 실기기 확인
[다음] A-1 (웨이브폼 양자화 — 덱스 파형 작업과 조율) · A-2 잔여 · C-4
[단독] C-1 (엔진 분리 — 다른 작업 없을 때)
[이후] C-2 확대 · C-3 · A-5
[마지막] C-5 (구조안 평가 — 결함 0 + 계측 신뢰 확보 후)
[병렬 상시] 5절 (음성인식 — 오너 픽스처 제공 시)
```

## 부록 — 잔여 위생

- [ ] `AGENTS.md:19` `Sol-only workflow`("다른 에이전트 위임 금지")와 서브에이전트 운용 충돌 —
      오너 확정("독립 그룹만 병렬")에 맞춰 "타임라인 코어는 단독 진행"으로 완화 정리 (오너 결정)
- [ ] `run_beta_device_test.sh:538` `ENV_JSON`에 `AISS_METAL_PRESENT_MODE` 키 추가
      (B 암 자동화용 — 현재 수동 launch만 가능)
