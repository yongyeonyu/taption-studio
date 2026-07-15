# J1 — 화자분리(Speaker Diarization) 온디바이스 모델 후보 조사·제안

작성: KPD (Phase 11 세션), 2026-07-16. **상태: 오너 확정 게이트 대기 — 이 문서 확정 전 J1 다운로드 구현 착수 금지.**

## 0. 요약 (결론 먼저)

| | **1순위 추천: FluidAudio** | 2순위(폴백): sherpa-onnx | 제외 |
|---|---|---|---|
| 배포 형태 | Swift Package (SPM) | C++ + onnxruntime xcframework | — |
| 추론 엔진 | **CoreML → ANE** | ONNX Runtime (CPU) | — |
| 라이선스 | **Apache-2.0** (코드) / 모델 MIT·Apache-2.0 | Apache-2.0(래퍼) / 모델 MIT·Apache-2.0 | Rev reverb = **비상업(제외)** |
| iOS 최소 | 17.0+ (앱은 **18.0** → 충족) | 제약 없음 | — |
| 기존 파이프라인 적합도 | **최상** (WhisperKit와 동일 형태: SPM+CoreML+ANE+HF다운로드) | 중 (별도 C++ 바이너리/빌드 추가) | — |
| 세그먼트 모델 크기 | mlmodelc 번들(수십 MB급) | pyannote-seg-3.0 onnx **6.6MB** + 임베딩 | — |

**추천: FluidAudio(Apache-2.0)를 1순위로 채택.** 근거: 현재 STT 스택이 이미
WhisperKit(= `argmaxinc/argmax-oss-swift`, CoreML+ANE+SPM+HuggingFace 다운로드)라서,
FluidAudio는 **같은 아키텍처 형태**(순수 Swift Package, CoreML `.mlmodelc`, ANE 오프로드,
런타임 HF 다운로드)로 통합 비용이 가장 낮고 런타임 전력/지연이 유리. 라이선스도
코드 Apache-2.0 + 래핑 모델 MIT/Apache-2.0로 금지목록(GPL/LGPL·비상업) 위반 없음.

**폴백: sherpa-onnx** — iOS 타깃이 17 미만으로 내려가거나 CoreML/ANE 경로가 기기에서
불안정할 경우. pyannote-segmentation-3.0(MIT) ONNX 6.6MB + 3D-Speaker CAM++ 임베딩
(Apache-2.0)를 k2-fsa GitHub 릴리스에서 **HF 게이팅 없이** 받는다. 단 C++ onnxruntime
xcframework 추가(바이너리 크기·빌드 복잡도↑), CPU 추론(ANE 미사용).

**명시적 제외: Rev `reverb-diarization-v1/v2`** — pyannote를 파인튜닝했으나 **비상업 라이선스**.
Taption은 프리미엄(상업) 앱이므로 금지목록의 "라이선스 경계" 위반. 채택 불가.

---

## 1. 조사 배경·제약 (오너 요구 + 큐 금지목록)

- 온디바이스(오프라인) 화자분리. 서버 전송 없음.
- **라이선스 안전**: 큐 금지목록 = "GPL/LGPL 코드 도입" 금지. 여기에 더해 상업 배포
  가능해야 하므로 **비상업(NC) 가중치도 제외**. → 허용: MIT / Apache-2.0 / BSD 계열.
- whisper **다운로드 인프라 재사용**(카탈로그/체크섬/저장/진행률) — 아래 5장 통합 설계.
- 불변: 120Hz·undo·접근성 무변경(J1은 백그라운드 분석 잡이라 렌더 경로 무관).

## 2. 후보 상세

### 2-A. FluidAudio (FluidInference/FluidAudio) — **1순위**
- 저장소: `https://github.com/FluidInference/FluidAudio` · SwiftPM · CocoaPods.
- 라이선스: **Apache-2.0**. 래핑 모델은 MIT/Apache-2.0(오픈)로 명시.
- 플랫폼: macOS 14.0+ / **iOS 17.0+**, Swift 6.0+. (앱 배포 타깃 18.0 → 충족)
- 모델(화자분리): **Pyannote Community-1**(segmentation) + **WeSpeaker** 임베딩 + VBx
  클러스터링. 대안 백엔드로 LS-EEND(스트리밍), NVIDIA Sortformer(≤4화자, NVIDIA Open
  Model License — 채택 시 별도 확인 필요, 기본 경로는 pyannote+WeSpeaker).
- 형식: CoreML `.mlmodelc`, **Apple Neural Engine** 오프로드(저전력·근실시간).
- 다운로드: "첫 사용 시 자동 다운로드"(HuggingFace). **레지스트리 URL/프록시 설정 가능**
  → Taption 자체 미러로 가리켜 5장 카탈로그·체크섬 통제 아래 둘 수 있음(중요).
- Swift API: `DiarizerManager`(클래식 파이프라인) / `OfflineDiarizerManager`(오프라인) /
  `LSEENDDiarizer`(스트리밍). 지표 DER/JER 보고, PR마다 CI 회귀.
- 장점: **현 스택과 동형**(SPM+CoreML+ANE+HF) → 통합 최소, 런타임 최적. 순수 Swift.
- 리스크: (a) 모델 자동다운로드가 앱의 pinned-catalog+checksum 철학과 다름 → 레지스트리
  URL override로 자체 미러+체크섬으로 감싸 해소. (b) CoreML/ANE 컴파일 첫 로드 지연 →
  WhisperKit과 동일한 prewarm/캐시 패턴 재사용. (c) Community-1 세그먼트 정확도·다국어
  견고성은 Dex 기기 A/B로 확인(한국어 회의/인터뷰 샘플).

### 2-B. sherpa-onnx (k2-fsa) — 2순위/폴백
- 문서: `https://k2-fsa.github.io/sherpa/onnx/speaker-diarization/` · Swift API 예제 제공.
- 라이선스: 래퍼 **Apache-2.0**. 세그먼트 `pyannote-segmentation-3.0` = **MIT**, 임베딩
  `3D-Speaker CAM++` = **Apache-2.0**(NeMo 임베딩도 선택 가능). 모두 상업 허용.
- 모델 취득: k2-fsa **GitHub 릴리스**(`speaker-segmentation-models`,
  `speaker-recognition-models`)에서 재호스팅 → **HuggingFace 게이팅/토큰 불필요**(장점).
- 크기: pyannote-seg-3.0 ONNX 단일 **~6.6MB**(PyTorch 1.5GB 대비 극소) + 임베딩(수~수십MB).
- 추론: onnxruntime **CPU**(ANE 미사용). C/C++/Swift/… 다국어 바인딩.
- 장점: 초경량 세그먼트, HF 인증 불필요, iOS 버전 제약 없음, 포터블.
- 리스크: **onnxruntime C++ xcframework**를 앱에 추가(바이너리·빌드 복잡도, 현 순수
  Swift/CoreML 스택에 이질적). CPU 추론이라 긴 파일 배터리/지연 불리. 클러스터링·후처리를
  직접 파라미터 튜닝해야 함.

### 2-C. Rev reverb-diarization v1/v2 — **제외**
- pyannote-3.0 아키텍처를 Rev 26,000h로 파인튜닝. 정확도는 좋으나 **비상업 라이선스**
  (상업은 licensing@rev.com 별도 계약). 상업 앱 배포 불가 → **채택 불가**.

### 2-D. (참고) pyannote.audio 직접 사용 — 미채택
- 세그먼트 3.0은 MIT지만 파이프라인은 PyTorch·Python 런타임 의존 → 온디바이스 iOS 부적합.
  또한 HF에서 **게이티드(약관 동의·토큰)** — 앱 자동 다운로드에 마찰. sherpa-onnx/FluidAudio가
  이미 이를 ONNX/CoreML로 변환·재호스팅하므로 직접 사용 이점 없음.

## 3. 라이선스 판정 (금지목록 대조)

| 자산 | 라이선스 | 상업 배포 | 판정 |
|---|---|---|---|
| FluidAudio 코드 | Apache-2.0 | ✅ | 채택 가능 |
| Pyannote Community-1 / segmentation-3.0 | MIT | ✅ | 채택 가능 (게이팅은 재호스트로 우회) |
| WeSpeaker / 3D-Speaker CAM++ 임베딩 | Apache-2.0 | ✅ | 채택 가능 |
| sherpa-onnx 코드 | Apache-2.0 | ✅ | 채택 가능 |
| NVIDIA Sortformer | NVIDIA Open Model License | ⚠️ 별도확인 | 기본경로 아님, 채택 시 검토 |
| **Rev reverb v1/v2** | **비상업** | ❌ | **제외** |
| GPL/LGPL 계열 diarization | — | — | **금지목록·제외** |

## 4. 통합 비용·성능 비교 (요지)

- **통합 비용**: FluidAudio ≪ sherpa-onnx. 전자는 SPM 한 줄 + CoreML(현 WhisperKit과 동일
  운용). 후자는 C++ onnxruntime 바이너리 도입 + 브리징.
- **런타임**: FluidAudio(ANE, 저전력) 유리. sherpa-onnx(CPU)는 초경량 모델이나 긴 파일에서
  전력·지연 불리.
- **모델 통제**: sherpa-onnx는 k2-fsa GitHub 재호스트라 게이팅 0(다운로드 URL 명시적).
  FluidAudio는 HF 자동다운로드지만 레지스트리 override로 자체 미러 가능 → **둘 다 5장
  카탈로그/체크섬으로 감쌀 수 있음**.

## 5. whisper 다운로드 인프라 재사용 설계 (오너 확정 후 J1 구현안)

현 STT 다운로드 스택(검증 완료):
- 카탈로그: `WhisperRecognitionModelCatalogStore.swift` — `…ModelDescriptor`(id/repo/variant/
  **checksum**/`checksumAlgorithm="sha256-directory-v1"`/`expectedByteCount`) + `…Catalog.descriptors`.
- 체크섬: `WhisperRecognitionModelChecksum.digest/byteCount`(디렉터리 SHA256, CryptoKit).
- 저장: `ContentViewModel+WhisperMenuModelStorage.swift`(Documents/WhisperModels/…, install-info
  사이드카, complete-artifact 경로 검증, 재시작 복원·마이그레이션).
- 진행률: `whisperRecognitionMenuState`(phase/progressFraction/detailText) + 타이머 티커.
- ⚠️ **핵심 주의**: 실제 원격 HTTP 전송은 **WhisperKit 패키지**가 수행(`WhisperKit.download`).
  Taption 코드에 범용 HTTP 모델 다운로더는 없음. → diarization 모델은 **자체 전송 프리미티브
  필요**(FluidAudio는 자체 다운로더 보유 / sherpa-onnx는 URLSession 직접).

제안 구현 형태(FluidAudio 채택 시):
1. 신규 `DiarizationModelID` enum + `DiarizationModelCatalog.descriptors`(whisper 카탈로그
   미러; checksum/byteCount 핀). `WhisperRecognitionModelChecksum` 로직 재사용(공용화 or 복제).
2. 저장 헬퍼 미러: `Documents/DiarizationModels/…` + install-info 사이드카 + 복원/마이그레이션.
3. 다운로드: FluidAudio 레지스트리 URL을 Taption 미러로 override → 받은 산출물을 기존
   checksum/byteCount 게이트에 통과시켜 설치 확정(WhisperKit의 pinned-artifact 검증과 동형).
4. 진행률: `diarizationMenuState`(whisper 티커 패턴 복제) — 렌더 경로 무관, 120Hz 불변.
5. 로드: `DiarizerManager` per-folder 캐시 + 메모리압력 해제(WhisperKit 로더 패턴 미러).

(sherpa-onnx 폴백 시: 위 1·2·4는 동일, 3은 URLSession 다운로더 신규 + onnxruntime
xcframework 통합, 5는 sherpa 오프라인 diarizer 세션 구성.)

## 6. 오너 확정 요청 (게이트)

아래 3건만 확정해 주시면 J1 착수합니다:
1. **모델 채택**: (권장) FluidAudio 1순위 / sherpa-onnx 폴백 — 이대로 OK? 아니면 지정.
2. **다운로드 호스팅**: FluidAudio HF 자동다운로드 허용 vs Taption 자체 미러 강제(체크섬 통제).
   (권장: 자체 미러 override로 whisper와 동일한 pinned-checksum 통제.)
3. **Sortformer(NVIDIA) 백엔드**: 기본 경로(pyannote+WeSpeaker)만 쓰고 Sortformer는 배제해도
   되는지(라이선스 단순화). (권장: 배제.)

## 출처
- FluidAudio: https://github.com/FluidInference/FluidAudio (Apache-2.0, iOS17+, CoreML/ANE)
- sherpa-onnx diarization: https://k2-fsa.github.io/sherpa/onnx/speaker-diarization/index.html
- pyannote/segmentation-3.0 (MIT, gated): https://huggingface.co/pyannote/segmentation-3.0
- Rev reverb (비상업): https://huggingface.co/Revai/reverb-diarization-v1
