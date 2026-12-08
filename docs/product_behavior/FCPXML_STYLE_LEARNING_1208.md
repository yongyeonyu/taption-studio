# FCPXML 왕복·컷 리듬 학습·무음 컷 프리셋 설계 기록 (`FCPCUT1208`)

미출시 설계 기록. 대표님 확인용으로 한국어로 쓴다. **여기 있는 것은 구현·승인이 아니다.**
대표님이 "착수"라고 하시기 전에는 코드·포맷·`ACTION_ITEMS.md`를 바꾸지 않는다.

- 등록 사유: 대표님이 2026-12-08 20:22 스레드 글(`@excitingpeace` — 2년치 영상 200편 + 프로젝트·자막(`.fcpxml`) + 본인 컷편집 녹화로 `.fcpxml` 자동 생성 에이전트를 만들었다는 사례)을 공유하시고, 같은 아이디어 3가지를 FINALiER 관점으로 정리해 두라고 하셨다(20:23).
- 글쓴이의 "93% 재현"은 **글쓴이 주장**이다. 아래 실측은 전부 이 저장소 `main`에서 2026-12-08에 확인한 것이다.
- 짝 문서: 탭다운 쪽 `yongyeonyu/taption-down` `Docs/pipeline/FCPXMLCUT1208.md`.
- 함께 등록: [`PRIVACY_MOSAIC_DESIGN.md`](PRIVACY_MOSAIC_DESIGN.md) (원클릭 얼굴·로고 모자이크).

## 0. 결론 한 줄

세 가지 중 **두 가지는 이미 앱에 들어 있다.** `.fcpxml` 쓰기·읽기·내보내기가 있고, 무음 구간 다루기와 화자·컷 분석도 있다. 새로 설계할 것은 **① 컷 리듬을 배우는 단계**(지금은 단어 교정만 학습한다)와 **② 파컷 왕복 손실 검증**(내보내기는 있고, 받은 쪽에서 다시 열었을 때의 손실은 아직 증명되지 않았다)이다.

## 1. 저장소 실측 (2026-12-08, `main`)

| 아이디어 | 실측 상태 | 근거 파일 |
| --- | --- | --- |
| `.fcpxml` 저장 | **프로젝트 정본이 곧 FCPXML 계열 패키지**다. 저장은 `.finalier` 한 세대를 원자적으로 발행하고, SRT·VTT·`.fcpxml` 평문은 여기서 쓰지 않는다("export derivatives only") | `ios/Taption/UI/Release/ContentViewModel+FCPXMLSave.swift` |
| `.fcpxml` 내보내기 | **있음.** `.fcpxml`(편집 가능 자막) + `Media/` + SRT 사이드카 + zip 번들, 상대 경로 참조 | `ContentViewModel+FinalCutBundleExport.swift` |
| `.fcpxml` 내보내기(옵션) | `requestFCPXMLExport(videoMode:)`, 기능 노출 게이트 `featureAccessSnapshot.finalCutProjectExport.isVisible`, 사진 라이브러리 원본은 미지원 안내 | `ContentViewModel+ExportThirdParty.swift` |
| `.fcpxml` 열기 | **있음.** `.finalier` 열기(파싱 0)와 3자 Final Cut/LumaFusion 가져오기(`persistsSourceProject == false`)가 같은 상태로 설치된다. 미지원 전환 위치·미해결 미디어(relink) 진단 포함 | `ContentViewModel+FCPXMLProjectOpen.swift`, `+LumaFusionProjectOpen.swift` |
| 파컷이 실제로 여는지 | **대표 실기기 확인 대기(parked)** — 소스 주석에 명시 | `ContentViewModel+FinalCutBundleExport.swift` |
| 멀티클립 손실 | 손실 측정 스크립트와 시험이 이미 있다 | `ios/Scripts/fcpxml_multiclip_loss_report.py`, `test_fcpxml_multiclip_loss_report.py` |
| 전환 평탄화 | 특정 구성은 `requiresFlattenedFCPXMLVideo` → `makeNLETransitionFlatteningInput()`로 평탄화 후 쓴다 | `ContentViewModel+ExportThirdParty.swift`, `ContentViewModel+FCPXMLSave.swift` |
| 파컷 전환 표기 한계 | FCP 내보내기에서 **관측된 리소스일 때만** 그 전환으로 쓰고, 아니면 Cross Dissolve로 쓰고 대체 건수를 결과에 적는다. "파컷 렌더링은 받는 쪽 증거 없이는 주장하지 않는다" | `docs/product_behavior/PRODUCT_DEFINITION.md` |
| 무음·군더더기 | Fillers and Silences 팝업(`AIASST1128`), 무음 화살표(`SILSHR1130`), 자막-무음 경계 편집(`SEGEDT1130`), 스마트컷(무손실) 내보내기 | `docs/project_reference/FEATURE_BOUNDARIES.md`, `ACTION_ITEMS.md` |
| 컷 분석 | 누적 `-10…+10` 레벨, 앱 표시 단계 `-1…+4`(정확 경계 = 허용오차 0프레임) | `docs/product_behavior/CUT_ANALYSIS_LEVEL_CONTRACT.md` |
| 학습(현재) | **단어 교정만** 학습 근거다. "사람이 고친 한 단어 교체"만 증거이고, 컷·구조 편집·번역·실행취소·자동 치환은 학습 증거가 **아니다**. 반복 교정은 서로 다른 근거 3개 + 애플 온디바이스 교정 승인 필요 | `docs/product_behavior/PRODUCT_DEFINITION.md` |
| 개인화 파이프라인 | `PERS1201A01` 설계: (자동 자막 원본 ↔ 사용자가 고친 최종본) 쌍 → 온디바이스 LoRA, 중계엔 봉투만. **미착수** | `docs/product_behavior/PERSONALIZATION_AI_DESIGN.md` |
| 공유 포맷 경계 | `.finalier`는 BOKKI Editor와 공유(`finalier-kit` 심링크). 포맷 변경 = kit 커밋·태그 + 양쪽 리더 + 바이트 왕복 + 각 앱에서 한 프로젝트 열기 | `docs/project_reference/FEATURE_BOUNDARIES.md` |
| LumaFusion 네이티브 호환 | **미주장**(`FEAT-003`) — 벤더 문서 스키마 없이는 주장하지 않는다 | `ACTION_ITEMS.md`, `FEATURE_BOUNDARIES.md` |

**실측이 말하는 것**: "`.fcpxml` 내보내기를 추가하자"는 이미 지난 일이다. 남은 것은 ①파컷에서 열렸는지(대표 실기기) ②왕복에서 무엇이 사라지는지 ③우리가 배우는 것이 단어를 넘어 컷 리듬까지 가도 되는지(정책 결정)다.

## 2. 아이디어 ① — 사용자 편집 스타일 학습 프리셋

### 2-1. 지금 있는 것

`PERS1201A01`은 **텍스트 쌍**만 다룬다: 자동 자막 원본과 사용자의 최종본 차이로 개인 어댑터(LoRA)를 학습하고, 결과는 제안으로만 보여 주고 사용자가 수락·되돌리기 한다. 컷·타임라인 결정은 쌍에 넣지 않는다.

### 2-2. 새로 설계할 부분(제안)

- **결정 이벤트 로그**: 사용자가 타임라인에서 한 일을 "결정"으로 기록한다 — 클립 분할·트림·무음 줄이기·전환 추가/삭제·자막 이동. 각 항목: 시각(프레임), 대상 ID, 전/후 값, 되돌림 여부.
- **프리셋 산출**: 결정 로그에서 반복 패턴을 수치로 뽑는다(예: 평균 컷 길이, 무음 허용 길이, 전환 선호, 자막 유지 시간). 이것이 "내 리듬" 프리셋이 되고, 새 프로젝트에서 **제안**으로만 등장한다.
- **검증 지표**: 수락률, 되돌리기율, 편집 시간 단축. 셋 중 하나라도 나빠지면 프리셋을 리셋할 수 있어야 한다.
- **경계**: 카메라·음성 원본은 기기를 떠나지 않는다. 서버로 가는 것은 수치·해시·봉투뿐(`PERSONALIZATION_AI_DESIGN.md` 구조 유지).

### 2-3. 먼저 정해야 하는 정책

`PRODUCT_DEFINITION.md`는 **컷·구조 편집을 학습 증거에서 명시적으로 제외**하고 있다. 컷 리듬 학습은 이 문장을 바꾸는 일이므로, 대표 결정 없이는 한 줄도 구현할 수 없다. 바꿀 때도 범위는 좁게: "타임라인 결정은 학습 증거가 아니다" → "타임라인 결정은 **로컬 프리셋 제안에만** 쓰고, 자동 적용·서버 학습·단어 교정 규칙에는 쓰지 않는다".

### 2-4. 리스크

- 프로젝트 정본(프레임 정확성)을 학습이 건드리면 안 된다 — 제안은 항상 비파괴, 실행 취소 1회.
- 큐(배치) 실행은 설정을 동결한다(`QUE930F258`). 프리셋도 큐 시작 시점 값으로 동결해야 재현성이 유지된다.
- 개인 프리셋은 기기 밖으로 나가면 안 되고, 백업·복원 경로도 기기 안이어야 한다.

## 3. 아이디어 ② — Final Cut Pro 연동 (`.fcpxml` import/export)

### 3-1. 이미 되는 것

- 내보내기: `.fcpxml` + `Media/` + SRT + zip(상대 경로).
- 열기: 3자 `.fcpxml`/LumaFusion 가져오기 → 편집 가능 상태로 설치(파일은 덮어쓰지 않고 새 세션).
- 손실 측정 도구: 멀티클립 손실 보고 스크립트.

### 3-2. 남은 관문(제안)

1. **받는 쪽 증거**: 파컷(맥)에서 번들이 실제로 열리고 자막·컷이 의도대로 보이는지 — 대표 실기기/맥 확인 항목. 지금은 "parked"로만 기록돼 있다.
2. **왕복 대조표**: 내보낸 뒤 파컷에서 **아무것도 고치지 않고** 다시 `.fcpxml`로 내보내 우리 앱에서 열었을 때, ①클립 수 ②경계 프레임 ③자막 시작·끝 ④전환 종류가 같은지 표로 남긴다. 다르면 "우리 쓰기 문제"인지 "파컷 정규화"인지 구분해 적는다.
3. **대체 전환 고지**: 파컷이 모르는 전환은 Cross Dissolve로 쓰고 건수를 결과에 적는 규칙이 이미 있다. 이 건수를 **내보내기 결과 화면과 도움말**에 보이게 할지 결정 필요.
4. **미지원 미디어**: 사진 라이브러리 원본, 미해결 미디어(relink), HDR/가변 프레임레이트 소스의 정책을 한 표로 확정.
5. **LumaFusion은 계속 미주장**(`FEAT-003`) — 벤더 문서 스키마가 없으면 "호환"이라는 단어를 쓰지 않는다.

## 4. 아이디어 ③ — 무음 컷·강조 구간 태깅 + 프리셋

### 4-1. 이미 되는 것

무음 구간 자체는 이미 편집 대상이다: 무음 화살표로 줄이기, 자막 경계와 무음의 상호작용, Fillers and Silences 팝업, 스마트컷(무손실) 내보내기, 컷 분석 레벨 `-1…+4`.

### 4-2. 새로 얹을 것(제안)

- **강조 구간 태그**: 무음·강조(수치·결함·반전)·CTA를 프레임 구간으로 태그하고, 자막 강조 스타일과 같은 구간을 가리키게 한다. 태깅은 **후보**이고, 적용은 사용자 확인 뒤.
- **프리셋**: 무음 허용 길이·여유(margin)·강조 최소 길이를 사용자별 값으로 저장. 프로젝트 시작 시 기본값, 결과는 항상 되돌릴 수 있게.
- **금지**: 자동으로 컷을 확정하지 않는다. AI가 타임라인을 스스로 고치는 기능은 현재 경계(`PRODUCT_DEFINITION.md`: 자동 교체·구조 편집은 학습·자동 적용 대상 아님) 밖이다.

### 4-3. 리스크

- 스마트컷(무손실)은 원본을 복사하는 경로라 **효과·태그를 렌더할 수 없다**. 강조 표시를 영상에 굽는 기능과 스마트컷은 같이 쓸 수 없고, 어느 쪽을 우선할지 정해야 한다.
- 화자 분리 라벨·자막 타이밍은 바이트 동일 보존이 원칙(2026-07-25 결정)이라, 태그가 자막 타이밍을 바꾸면 안 된다.
- 컷 분석 레벨을 자동으로 올리면 오탐(카메라 흔들림·노출 플래시·번인 자막 변화)이 늘어난다. 레벨 변경은 사용자 몫.

## 5. 하지 말 것

- `AGENTS.md` 규칙 그대로: 요청 없는 SPM 패키지·모델·번들 추가 금지, `SourcePackages`/`Package.resolved` 패치 금지.
- App Store Connect·TestFlight·공개 업로드 변경 금지(대표 명시 승인 없이는).
- `PERS1201A01` 착수 전 구현 금지 — 이 문서는 그 설계를 확장 제안할 뿐 대신하지 않는다.
- 벤더 스키마 없는 포맷 호환 주장 금지(`FEAT-003`).
- 수치·판정을 추정으로 채우지 않는다. 확인 못 한 항목은 "미확인"으로 남긴다.

## 6. 대표 결정이 필요한 것 (객관식)

1. **우선순위**: ⓐ 파컷 왕복 대조(가장 싸고 지금 상태를 확정) / ⓑ 컷 리듬 프리셋(정책 문장 변경 선행) / ⓒ 무음·강조 프리셋 / ⓓ 얼굴·로고 모자이크([`PRIVACY_MOSAIC_DESIGN.md`](PRIVACY_MOSAIC_DESIGN.md))
2. **학습 증거 범위**: ⓐ 단어 교정만 유지 / ⓑ + 로컬 타임라인 프리셋 제안 허용 / ⓒ + 서버 학습(비권장 — 원본이 기기를 떠남)
3. **스마트컷 vs 굽기**: ⓐ 스마트컷 우선(태그 미렌더) / ⓑ 굽기 우선(재인코딩) / ⓒ 프로젝트별 선택
4. **파컷 확인 창구**: ⓐ 대표 맥에서 직접 / ⓑ 별도 맥 세션에 위임

## 7. 참고 파일

- `docs/product_behavior/PERSONALIZATION_AI_DESIGN.md`, `PRODUCT_DEFINITION.md`, `CUT_ANALYSIS_LEVEL_CONTRACT.md`, `SUBTITLE_VIDEO_EXPORT_CONTRACT.md`
- `docs/project_reference/FEATURE_BOUNDARIES.md`, `docs/planning_queue/ACTION_ITEMS.md`
- `ios/Scripts/fcpxml_multiclip_loss_report.py`
