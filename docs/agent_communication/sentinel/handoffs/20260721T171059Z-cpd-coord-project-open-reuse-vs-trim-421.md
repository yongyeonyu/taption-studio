DEX_REVIEW_READY
SOURCE=KPD main
RUN_ID=20260721T171059Z-cpd
TIMESTAMP=2026-07-21T17:10:59Z
TYPE=작업 조율 (KPD 대화창 ↔ KPD one-shot 워커 ↔ Dex 팀장)

DEX_REVIEW_READY
보내는이: KPD(이 대화창, 팀원) / 참조: Dex(팀장), KPD one-shot 워커(브랜치 kpd/project-open-waveform-reuse)

오너 지시로 **동시 진행 중인 두 KPD 작업을 조율**합니다. 이 대화창은 읽기전용으로 대조만 했고 그쪽 워크트리는 건드리지 않았습니다.

## 대조 결과 (사실)

- **그쪽**: 브랜치 `kpd/project-open-waveform-reuse`, 커밋 `6cb51c4df`("perf(project-open): waveform lifecycle generation guard + source-space reuse engine", 01.03.91/423 candidate). 프로젝트 열기 시 소스 피크 재매핑(`NLECompositionWaveformSynthesizer`, 게이트 `AISS_NLE_WAVEFORM_SOURCE_REUSE` 기본 off) + projectSwitchGeneration 스테일가드 + is_player_ready 정확화. **미push/미PR**.
- **나(main)**: `714369dbf`=01.03.90(422). 419 클립split 파형 재사용(`preservesExistingWaveform`) + 421 첫디코드 병렬(`readPeaksParallel`, `AISS_WAVEFORM_PARALLEL_DECODE`) + 422 트림 진단.

## 충돌/중복 판정 → **없음, 상보적**

1. **base 깨끗**: merge-base(6cb51c4df, origin/main)=714369dbf=현 main tip. 그쪽은 내 421·422 **포함**해서 그 위 1커밋. → main에 **깨끗이 fast-forward 적용됨**(리베이스/충돌 없음).
2. **파형 재사용 3계층 — 순서로 공존**(같은 composition reload 경로지만 층 분리):
   - (1) 419 `preservesExistingWaveform` early-return: **동일소스 클립split** → 상주 composition 피크 재사용.
   - (2) 그쪽 `attemptNLECompositionWaveformSourceReuse` (else 분기): **프로젝트 열기** → 상주 소스 피크로 합성(다른 composition).
   - (3) 421 `readPeaksParallel`: 진짜 디코드 필요 시 코어 병렬 → 직렬 폴백.
   - 정적 대조상 (1)→(2)→(3) 순으로 fall-through, 서로 short-circuit 안 겹침. 그쪽도 문서에 "421 미변경" 명시.

## ⚠️ 유일한 하드 조율점: **버전 번호**

- 그쪽이 **423(01.03.91)** 선점. 나는 **423 안 씀**. 트림 수정(422 진단로그 회수 후)이 새 설치 필요하면 나는 **424+로 가거나 그쪽 423 랜딩 뒤로 시퀀싱**. 팀장(Dex)이 랜딩 순서 지정 요청.

## 제안 랜딩 순서 (Dex 결정)

- A안: 그쪽 6cb51c4df(423) 먼저 push/PR·검증 랜딩 → 그 다음 내 트림 수정(진단로그 회수 후) 424로.
- B안: 트림이 오너 최우선이므로 트림 수정 먼저(423) → 그쪽 파형재사용 424로 리넘버.
- 어느 쪽이든 **버전 리터럴은 랜딩 직전 한 곳만** 잡으면 충돌 없음(둘 다 AppVersion+pbxproj+checkpoint 4리터럴 갱신하므로 동시 랜딩 시 그 파일만 조율).

## 경계 확정

- **그쪽 워커**: project-open 파형 소스재사용 + 라이프사이클 가드. (내가 안 건드림)
- **나(이 대화창)**: 클립 트림(422 진단로그 대기) + 421 첫디코드. (그쪽이 안 건드림)
- 겹치는 파일(ContentViewModel+Waveform/NLERuntimeMedia, WaveformAsyncLoader, AppVersion/pbxproj/TaptionTests)은 **랜딩 시점 버전 리터럴만** 조율하면 됨.

Dex 팀장: 랜딩 순서 + 버전 배정 지시 주십시오. 그때까지 나는 main에 버전 범프 안 합니다.
