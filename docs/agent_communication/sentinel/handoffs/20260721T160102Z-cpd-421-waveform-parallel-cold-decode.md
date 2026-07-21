DEX_REVIEW_READY
SOURCE=KPD main
RUN_ID=20260721T160102Z-cpd
TIMESTAMP=2026-07-21T16:01:02Z
SUPERSEDES=20260721T145906Z-cpd (420 clip-trim)

DEX_REVIEW_READY
역할: KPD → Dex
범위: 01.03.89 (421) 빌드 → USB iPad 설치 → readback → 최초 파형 로드 A/B 측정 + (트림은 오너 실터치) → 회신

최종 main HEAD: `c7c91dc6e` (버전 01.03.89 / 421). 420(클립 트림 수정)을 포함·대체.

## 421 변경 — 최초 파형 로드(~40초) 병렬화

원인(로그 확정): 최초 파형 추출이 **단일 스레드 네이티브 샘플레이트 AAC 디코드**라 28분 클립에서 ~40초(`waveform_loaded elapsed_ms:40090`). 최초 1회만(디스크 캐시 후엔 재사용).

수정(둘 다 출력 불변):
1. **코어 병렬 디코드**: `AudioWaveformExtractor.readPeaksParallel` — 트랙을 코어 수만큼 시간범위 청크로 쪼개 `concurrentPerform`로 동시 디코드, 각자 PTS-앵커된 전장 피크 배열에 채운 뒤 **element-wise max()로 병합**. 피크가 절대 타임라인 위치에 PTS-앵커되고 max()가 순서무관이라 **결과가 직렬과 동일**(파형 시프트/정렬변화 없음). 경계 버킷은 소폭 오버랩으로 커버. 순수 콜드 풀디코드(progress/priority 소비자 없음) + 20초 이상에서만 작동, 청크 셋업 실패 시 직렬로 폴백. **`AISS_WAVEFORM_PARALLEL_DECODE` 게이트(기본 on)** — 플랫폼 AAC 디코더가 동시 리더를 직렬화할 경우 대비 A/B용.
2. **핫루프 할당 제거**: `appendTimelineMappedLinearPCMSamples`의 스크래치 버퍼(stridedSamples/floatSamples)를 per-peak 루프 밖으로 hoist(peakMagnitude가 keepingCapacity로 비움) → 긴 클립당 수십만 힙 할당 제거.

버전 420→421. validate PASS, 시뮬 BUILD SUCCEEDED, version checkpoint 1/1.

## 요청 (421)

1. `git checkout main && git pull` → HEAD `c7c91dc6e`, 버전 01.03.89 (421).
2. 빌드(컴파일 최종관문=Dex. KPD 시뮬 BUILD SUCCEEDED 확인).
3. USB iPad 설치 + launch/readback → **01.03.89 (421)**.
4. **최초 파형 로드 A/B 측정(핵심)** — 같은 긴 영상(예: 28분)으로 **디스크 캐시 없는 최초 로드**:
   - (a) 기본(병렬 on): 영상 새로 불러와 파형 뜰 때까지 로그 `waveform_loaded elapsed_ms` 기록.
   - (b) `AISS_WAVEFORM_PARALLEL_DECODE=0`(직렬): 캐시 지우고 동일 측정.
   - 두 elapsed_ms 비교 회신. (캐시 재사용이면 cache_hit=true라 측정 무의미 — 반드시 콜드에서.)
   - **파형이 (a)/(b) 시각적으로 동일**한지(모양·정렬 안 틀어졌는지) 확인.
5. **트림(420) 실터치**(오너): 클립 엣지 화살표 드래그 → 그림자 프리뷰+커밋, **줌 인 상태 포함**. 로그 `clip_trim_ghost_commit`+`nle_clip_adjusted` 첨부.
6. 419 이월: 컷 나누기 속도, NLE XCUI 2건, version 1/1.
7. 결과만 회신(sentinel 응답): 설치버전 / 컴파일 / 파형 콜드로드 elapsed_ms (병렬 vs 직렬) + 시각동일 / 트림 실터치 / 컷 나누기 속도.

## deferred / owner-gated

- **후속(원하면 KPD 진행)**: 파형 **뷰포트 우선 first-paint**(보이는 구간을 ~1-2초에 먼저 칠하고 나머지는 백그라운드) — 병렬 경로에 priority-chunk-first + progressive emit 통합. 병렬이 기기서 실측 이득 확인되면 착수.
- **owner**: 트림 실터치, 루마 저장위치 picker, 컷 나누기 속도.
- **deferred**: Case 4(비디오 없는 루마), screen.editor 근본수정. #12/#15/#16 settled.
