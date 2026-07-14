# kpd_action_item.md — KPD 단독 최적화 큐

오너 지시(2026-07-14)로 만든 KPD 전용 실행 큐입니다. **발동 조건: Dex가 현재
진행 중인 편집 쾌적화 큐(viewport windowing 1~5 + 추가 6~10)를 종료하고
worktree를 clean으로 남긴 뒤.** 그때부터 실행자는 KPD, 검증자는 Dex로 역할이
바뀝니다 — KPD가 아래 항목을 수행해 main에 커밋하고, Dex는 배치로 빌드·기기
검증만 게이트합니다.

## 운영 프로토콜 (전 항목 공통)

- **verify-before-edit**: 착수 전 해당 패턴이 이미 구현/해소됐는지 grep으로
  확인. 코드베이스가 문서보다 앞서 있다 — 이번 주에만 3건이 "이미 완료"로
  판명됐다(메모리압력 캐시 해제, waveform 계측 2건).
- 커밋 프로토콜: fetch → 대상 파일 fresh read → 파일 단위 소커밋 →
  `build-unverified; Dex build-gates` 명시 → push(충돌 시 fetch+rebase).
- 모든 소스 수정은 **테스트 동봉**(Swift Testing, TaptionTests 동기화 그룹
  자동 포함 — pbxproj 수정 불필요).
- ★불변: 120Hz 유지. 편집/undo/접근성 행동 무변경.
- 성능 변경 적용 기준: 기기 A/B에서 **노이즈 밖**(관례 ~2% 이상 또는 p95
  예산선 통과)으로 측정 가능해야 land. 증명 불가능한 마이크로 변경은 Phase 4
  배치로 모아서 한 번에 측정.
- Dex 검증은 배치 단위(항목 3~5개 묶음)로 요청해 검증 대역폭을 아낀다.

## Phase 1 — 소스 전수 오디트 (device-free, main 무해)

1. **패턴 오디트**: 아래를 전수 색출해 발견 목록 작성 (수정은 아직 금지):
   - frame-grid seam(`updatingTiming(startFrame:endFrame:fps:)`)을 우회하는
     잔여 raw-seconds 타이밍 쓰기
   - 구조적 편집에서 남은 전체-`subtitles` 배열 publish (windowing 이후에도
     남는 곳)
   - root-model invalidation 잔재 — waveform leaf store(P1)와 같은 류로
     `ContentViewModel` @Published가 sibling surface를 무효화하는 지점
   - 틱 경로의 UUID 해싱/Dictionary 조회 (window 인덱스로 대체 가능한 곳)
2. **사장 코드 오디트**: libVLC/SwiftVLC 컷오버 잔재, 폐기 실험 플래그
   (retained-tile 등), 미사용 캐시/경로.
3. 발견 목록을 `docs/validation_evidence/kpd_source_audit_<date>.md`로 커밋
   → 오너/Dex와 우선순위 합의 후 Phase 2 착수. **blanket 수정 금지.**

## Phase 2 — 국소 수정 + 테스트 동봉 (파일 단위, Dex 배치 게이트)

4. Phase 1 목록의 상위 항목을 파일 단위로 수술: frame-grid seam 통일,
   publish의 leaf-store/bus 패턴 통일(P1 waveform leaf store 패턴 확장).
   → 최대 항목은 **D1**(단일 세그먼트 splice로 TimelineCache in-place 유지;
   설계·invalidation 모델은 `kpd_source_audit_20260714.md` C-1 + N1 참조;
   Dex batch #1 A/B 결과 게이트).
5. ~~undo 히스토리 diff화~~ → **Dex가 v32에서 완료** (changed-range splice).
   잔여였던 등록 O(n) 비용은 검증 결과 노이즈 미만으로 종결(audit C-2).
6. ~~행 텍스트 레이아웃 메모이즈~~ → **Dex가 v32에서 완료**
   (`SubtitleEditorRowTextLayoutCache`).
7. **[N2] 동일 행 undo 병합** (OSS study): 같은 세그먼트에 연속된 text-only
   커밋을 현재 undo frame에 병합해 빠른 타이핑 중 스택 성장을 상한.
   verify-before-edit: 현재 키스트로크당 커밋/등록 빈도 확인 후 착수.
8. **[N3] waveform 레더 파생 최적화** (OSS study): coarser tier를 raw가 아닌
   **finer cached tier에서 파생**(전체 O(N)) + 전역 max를 캐시에 동반 저장.
   verify-before-edit: `WaveformLowResolutionCache.build`의 현재 파생 방식 확인.

## Phase 3 — OSS 패턴 채굴 연구 — **완료 (2026-07-14)**

산출: `docs/validation_evidence/kpd_oss_pattern_study_20260714.md`.
- 신규 채택: N1(무효화=range set+이웃 경계 hole — D1 설계에 병합),
  N2/N3(위 Phase 2 등록), N4(vDSP 커널 스펙 — Phase 4 부착),
  N5(min/max+RMS 이중 엔벨로프 — 오너 비주얼 판단으로 파킹).
- 수렴 확인(재도출 방지용 근거 문서화): windowing, latest-wins async,
  off-main waveform+leaf store, 프록시 정책, rendered-tile은 full-replacement
  조건 재확인. 라이선스 경계 준수(패턴만, 코드 0).

## Phase 4 — 마이크로 최적화 배치 (측정 게이트)

9. 프로파일 top-N 핫 **순수계산** 함수에 tier-3 일괄 적용: `Int32`/SoA/
   `ContiguousArray`/vDSP — Swift 안에서 C 수준 기계어, FFI 비용 0.
   개별이 아니라 배치로 모아 한 번의 기기 A/B로 검증.
   [N4 커널 스펙] peak min/max는 청크 단위 wide-vector 누적 + horizontal
   reduce, per-sample 분기 금지; vDSP엔 fused min+max가 없으므로
   `vDSP_minv`+`vDSP_maxv` 2패스 vs 수제 단일 루프를 벤치마크로 결정.
   추가 Phase 4 후보(검증 중 발견): `FrameClockSegmentIndex.Entry`의 full
   segment 임베드(rebuild당 3,000 struct 복사), `lastEntry = entries.max`
   추가 O(n) pass.
10. 수치 모듈 한정 컴파일러 최적화 플래그 점검 (코드 재작성 없는 일괄 이득).
11. 언어 전환(C target 분리)은 tier-3 적용 후에도 측정이 Swift 한계를 증명한
    커널 **1개 단위**로만.

## Phase 5 — 테스트/구조 (성능 아님 — 유지보수 속도)

12. 모델/정책 레벨 테스트 확장 (KPD가 device-free로 작성 가능한 영역 전반).
13. 롱파일 분할·구조 정리 (기존 long-file audit 이력의 연장).

## 금지 목록 (근거 문서화됨)

- 빅뱅 전면 리팩토링 (성능은 국소 구조 변경에서만 나왔다 — C-시리즈/P1 이력)
- retained overlay 공존 (`waste_action_item.md` 폐기: CPU 93.9→97.8 악화)
- `Int16` 프레임 (오버플로), 전면 벡터화 (tier-3는 대량 배치만)
- 자막 텍스트 lazy-load (SRT 항목: 데이터는 한 번에, view만 windowing)
- blanket 언어 전환 (측정이 지목한 커널 1개 단위만)
- GPL/LGPL 코드 도입
