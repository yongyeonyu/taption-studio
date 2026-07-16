# D2 — 전체 기능 인벤토리 + 1차 릴리즈 disable 제안

**Phase 7 / Group D2 산출물 (build-unverified)**
작성 기준: origin/main, 2026-07-16. 소스 검증(verify-before-edit) 완료.

> **오너 확정 (2026-07-16)**: 제안 ⓐ 채택 — Subtitle Learning **1차 릴리즈 OFF,
> UI 진입점만 숨김**(코드·백그라운드 정책·인식후 자동교정 유지). 반영:
> `FeatureAvailability.enabledFeatures(on: .publicRelease)` = `[]`. internalPreview는
> 계속 노출. ⓑ 항목은 기존 게이트로 충분(추가 조치 없음).

1차 릴리즈 기준(오너 확정 2026-07-15): **현재 안정 기능 + 버그픽스만.** 신규
대형(Batch Studio / 대본 / TTS 등)은 Feature Registry 플래그 off 탑재 후 순차
오픈. 이 문서는 그 기준으로 전 기능을 분류하고, 실제로 **1차에서 숨겨야 하는
항목**을 제안한다.

## 게이팅 레이어 (혼동 방지)

앱에는 이미 두 개의 독립 게이트가 있고, D1이 세 번째를 추가했다.

| 레이어 | 소스 | 축 | 1차 릴리즈에서의 효과 |
|---|---|---|---|
| **ProductSurfaceMode** (`.release`/`.beta`) | `ProductSurfaceGatingPolicy` | 빌드 전역 베타툴 스위치 | 릴리즈 빌드(=非internal)는 `.release` 해석 → **베타툴 전부 자동 숨김** |
| **FeatureAccessResolver** (`MonetizationState`) | `FeatureAccessResolver` | 유료 접근(hidden/disabled/upsell/enabled) | 광고제거 여부로 잠금/업셀 |
| **FeatureAvailability** (신규, D1) | `Taption/Core/Common/Utilities/FeatureAvailability.swift` | **릴리즈 트레인별 순차 오픈** | 개별 신규 대형 기능을 코드 유지·UI 숨김 |

핵심: `.release` 서핏 빌드는 베타툴을 **이미** 전부 숨긴다
(`ProductSurfaceGatingPolicy.resolvedSurfaceMode`: `guard isInternalBuild else
{ return .release }`). 따라서 D2의 실질 disable 대상은 "**베타 게이트에 안 걸린
채 릴리즈 서핏에 노출되는 신규 대형 기능**"으로 좁혀진다.

## 전체 기능 인벤토리

### A. 현재 안정 (1차 릴리즈 ON — 코어)

| 기능 | 진입점(대표) | 현재 게이트 | 1차 |
|---|---|---|---|
| 비디오 임포트·재생(120Hz) | 프로젝트 열기 / 플레이어 패널 | 없음(코어) | **ON** |
| 음성인식 자동자막(WhisperKit STT) | 자동자막 메뉴 | 없음(코어) | **ON** |
| VAD(음성구간 검출) | 인식 파이프라인 / 설정 | 없음(코어) | **ON** |
| 파형 표시·스크럽 | 타임라인/파형 패널 | 없음(코어) | **ON** |
| 자막 편집(경계 드래그·whole-move·split/merge) | 타임라인/자막 리스트 | 없음(코어) | **ON** |
| 인라인 자막 텍스트 편집 | 자막 에디터 | 없음(코어) | **ON** |
| NLE 멀티클립(트림·이동·split·컷경계) | 타임라인 | 없음(코어) | **ON** |
| SRT 내보내기/가져오기 | 저장/내보내기 | 광고게이트(무료) | **ON** |
| FCPXML 프로젝트 저장(네이티브 포맷) | 저장 | 없음(코어 저장경로) | **ON** |
| 자막 스타일(글꼴/크기/색/위치) | 스타일 패널 | 없음(코어) | **ON** |
| 프로젝트 브라우저(열기/이름변경/복제/삭제) | 홈 | 없음(코어) | **ON** |
| 설정(control/display/speech/system) | 설정 팝업 | 없음(코어) | **ON** |
| 수익화(광고제거/프리미엄)·StoreKit | 업셀/설정 | 코어 | **ON** |
| 아이콘 정렬(iconAlignment) | 편집 | `shouldShowFeature`=항상 | **ON** |

### B. 베타 서핏 게이트 (릴리즈에서 이미 숨김 — 조치 불필요)

`ProductSurfaceGatingPolicy.shouldShowFeature`가 `exposesBetaTools`를 요구 →
릴리즈 빌드에서 자동 숨김. **D2 추가 조치 불필요.**

| ProductFeature | 성격 | 비고 |
|---|---|---|
| `voiceTools` / 대본(voiceScript authoring) | 신규 대형(대본) | 플랜 "대본 off"와 일치, 이미 숨김 |
| `finalCutProjectExport` | FCPXML **내보내기 메뉴** | 이미 숨김 |
| `lumaTools` | Luma 프로젝트 내보내기 | 이미 숨김 |
| `videoWithSubtitlesExport` / `subtitleVideoExport` | 자막 번인 영상 내보내기 | 이미 숨김 |
| `customFontImport`(기존 베타) | 글꼴 가져오기(베타 변형) | 이미 숨김; Phase 9 E2와 구분 |
| `speakerSettings` | 화자 설정 | 이미 숨김 |
| `speechRecognition`(ProductFeature) | STT의 게이트 변형(프리미엄/베타) | 이미 숨김(코어 STT와 별개) |
| `internalSettings` | 내부 빌드 전용 | admin override 필요 |

### C. 신규 대형 — FeatureAvailability(D1)로 제어

| Feature 케이스 | 구현 상태 | 현재 릴리즈 노출 | **1차 제안** |
|---|---|---|---|
| `subtitleLearning` | **구현됨**(대형·최근: 2026-07-15 설계). 언어별 자막정책 학습·교정규칙·이중자막 | **노출됨** — 설정 system 카테고리 `subtitleLearningRow`. 베타 게이트에 **안 걸림** | **OFF 제안** ⓐ |
| `batchStudio` | 미구현(Phase 10 A2/A3) | 진입점 없음 | OFF(사전선언) |
| `textToSpeech` | 미구현 | 진입점 없음 | OFF(사전선언) |

## 1차 릴리즈 disable 제안 (오너 확정 필요)

### ⓐ Subtitle Learning — **OFF 권장** ← 실질적 유일 판단 항목

- **근거**: 1차 기준 "현재 안정 + 버그픽스만". Subtitle Learning은 최근 추가된
  대형 신규 기능이고, 베타 서핏 게이트에 걸려 있지 않아 릴리즈 빌드에 그대로
  노출된다. "신규 대형은 off 후 순차 오픈" 원칙에 해당.
- **현재 상태(D1 기본값)**: **ON 유지** — 오너 확정 전까지 동작 무변경. D1은
  `subtitleLearningRow` 진입점만 `FeatureAvailability.isEnabled(.subtitleLearning)`로
  가드했고, 이 진입점이 **유일한** 진입 경로(→ `onOpenSubtitleLearning` →
  `isSubtitleLearningPresented`)이므로 플래그 하나로 완전 숨김 가능.
- **OFF 적용 방법(오너 GO 시)**: `FeatureAvailability.swift`의
  `enabledFeatures(on: .publicRelease)`에서 `.subtitleLearning` 제거(한 줄).
  코드는 유지, 내부 빌드(`.internalPreview`)에는 계속 노출 → Dex 검증 가능.
- **주의**: 코어 자막 파이프라인은 Subtitle Learning의 런타임 일부를 참조할 수
  있음(`SubtitleLearningRuntime.resolvedLintPolicy`, 인식 후 자동 교정 적용
  `SubtitleLearningPreferences.autoApplyWordCorrectionsAfterRecognition`).
  UI 진입점만 숨겨도 **백그라운드 정책/자동교정이 계속 동작**할 수 있으니,
  오너가 "학습 UI만 숨김 / 백그라운드까지 정지" 중 무엇을 원하는지 확정 필요.
  (본 제안은 플랜의 "UI 진입점만 가드, 코드 유지"에 맞춰 **UI만 숨김**.)

### ⓑ Batch Studio / 대본 / TTS — 조치 확인만

- 대본(voiceScript)·FCP/Luma/번인 내보내기·화자설정: **베타 게이트로 이미 숨김.**
  1차에서 추가 작업 불필요.
- Batch Studio·TTS: 미구현. 레지스트리에 OFF로 사전선언만 해둠(진입점 없음).

## 오너 확정 요청 (2건)

1. **Subtitle Learning을 1차 릴리즈에서 OFF로 게이트할까?** (권장: OFF)
2. OFF라면 **범위**: (a) UI 진입점만 숨김(코드/백그라운드 유지) — 본 제안 기본,
   또는 (b) 백그라운드 정책/자동교정까지 정지.

확정 시 `FeatureAvailability.enabledFeatures(on:.publicRelease)` 한 줄 수정으로
반영(코드 유지·순차 오픈 계약 준수). 그 외 항목은 기존 게이트로 충분하여
1차 릴리즈에 별도 disable 불필요.
