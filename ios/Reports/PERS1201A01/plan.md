# PERS1201A01 0~1단계 계획 (PR 단위)

- 지시서: `pickle-bridge/inbox/2026-12-01-pers1201a01-personalization-pipeline.md`
- 승인 범위: 대표님 2026-12-08 "0~1단계 착수". 14절 "대표 승인 후에만" 항목과 2단계 이후는 범위 밖.
- 기준 소스: origin/main `dff86f49f`.
- 설계 기록: `docs/product_behavior/PERSONALIZATION_AI_DESIGN.md` (소유자 표 4절, 위험 8절을 따름).

## 현재 소스 대조 (이번 세션에서 직접 확인한 것)

| 지시서 항목 | 현재 소스 | 판단 |
|---|---|---|
| 모델 표(5.1) | 같은 표가 세 곳에 따로 있음: `tools/subtitle_learning_trainer/catalog.py`, `AIModelCatalogStore.swift`, `.agents/skills/taption-speech-ai/references/subtitle-learning-model-matrix.json`. 지금 값은 서로 같음 | 일치를 강제하는 게이트가 없음. 한쪽만 바뀌어도 아무것도 실패하지 않음 |
| G1 Mac 스튜디오 기본 베이스 | `Ai-Subtitle-Studio` 저장소 소관 | 이 저장소에서는 못 닫음. 필요한 변경을 보고만 함 |
| 쌍 스키마(4.1) | `SubtitleLearningDatasetManifest.swift` v1, `pipeline.prepare_dataset()` | v2 필드, 필터 없음 |
| 암호화(6절) | `ios/Taption/Core/Release/Security/` 없음 | 전부 신규 |
| 워커 필드(7.1) | `jobs.py` job request에 `worker` 없음 | 추가 |

## 작업 단위

### U1. 모델 표 단일 소스 게이트 (0단계, G1 중 이 저장소 몫)
- 기준 파일: `subtitle-learning-model-matrix.json`. 게이트 스크립트 `ios/Scripts/audit_subtitle_learning_model_table.py` 가 세 파일의 id, 저장소, 리비전, 라이선스, MLX 버전, 최소 메모리를 대조하고 하나라도 다르면 실패.
- 테스트: `ios/Scripts/test_audit_subtitle_learning_model_table.py` (값 하나를 바꾼 사본에서 실패하는지).
- 앱 코드 변경 없음. Xcode 빌드 불필요.
- 보고: `Ai-Subtitle-Studio/core/personalization/text_lora_runner.py` 기본 베이스 교체 필요 사항.

### U2. 워커 `worker` 필드 (7.1)
- `tools/subtitle_learning_trainer/jobs.py`: job request에 `worker` (`mac_mlx` 기본, `kakao_gpu`, `aws_gpu`, `ipad_local`) 검증과 state 기록. 없는 요청은 `mac_mlx` 로 읽어 기존 요청과 호환.
- 실제 실행은 `mac_mlx` 만. 나머지 값은 계약에만 있고 이 도구가 원격 자원을 부르지 않음.
- 테스트: `tools/subtitle_learning_trainer/tests/test_jobs.py`.

### U3. 쌍 스키마 v2 + 노이즈 필터 (4.2, 4.3) : 맥 도구
- `pipeline.prepare_dataset()` 이 v1, v2 모두 읽고, v2 행에 4.3 하드 제외를 적용해 `rejected.jsonl` 에 `rejectReason` 기록.
- 테스트: `tests/test_pipeline.py` (조건별 제외, v1 입력 결과 불변).

### U4. 쌍 스키마 v2 + 노이즈 필터 : 앱 패키지
- `TaptionSubtitleLearningKit`: v2 예시 필드, `SubtitleLearningNoiseFilter`(순수 함수), manifest v2 인코딩/디코딩, v1 읽기 호환.
- 자동 수집(편집 저장 시 적재)은 사용자 데이터 흐름이 바뀌는 지점이라 켜지 않음. 내보내기는 계속 v1 을 쓰고, v2 는 형식과 필터만 구현.
- 테스트: 패키지 테스트 + U3 과 같은 입력으로 맥/앱 판정이 같은지 맞춤 픽스처(합성 문장만).

### U5. 키 계층과 암호화 (6.1, 6.2, 6.4)
- `ios/Taption/Core/Release/Security/`: `PersonalizationKeyVault`(PIN→KEK, MK 래핑, PIN 변경=재래핑, 시도 제한), `PersonalizationRecoveryKey`(32바이트, Crockford Base32), `PersonalizationEnvelopeCrypto`(AES-256-GCM, 파일별 nonce, AAD).
- 시스템 API만: CryptoKit AES.GCM, CommonCrypto PBKDF2-HMAC-SHA256 600,000회, `SecRandomCopyBytes`. Argon2id 는 시스템 API 에 없고 새 패키지를 넣지 않으므로 지시서 6.2 의 "미지원 시 PBKDF2" 경로를 씀.
- 어디에서도 호출하지 않음(기능 꺼짐 유지). 화면 없음.
- 테스트: 왕복, 틀린 PIN/복구 키/AAD 거부, PIN 변경 후 기존 데이터 복호, 시도 제한. 테스트 값은 실행 중 난수로 만들고 고정 키를 파일에 넣지 않음.
- 경계 문서에 소유자 등록.

### U6. 위임 봉투 (6.3, 6.4 `PersonalizationDelegationSeal`)
- EK 생성, 워커 공개키로 봉인(CryptoKit HPKE 또는 P-256 ECDH+HKDF), 형식만. 전송 코드 없음.
- 워커 공개키 알고리즘이 지시서에 "EC/RSA"로 열려 있어 제품 결정은 아니지만 trip-relay 쪽 구현과 맞춰야 함. U5 뒤에 착수하며 필요하면 객관식으로 여쭘.

## 하지 않는 것 (이번 승인 밖)
중계 서버 배포·secret, 카카오/AWS 자원, 실제 자막 쌍 전송, 심사 제출, 자동 수집 켜기, iPad 온디바이스 학습, 다른 저장소 직접 수정.

## 진행 기록
- (단위가 끝날 때마다 PR 번호와 검증을 `result.md` 에 적음)
