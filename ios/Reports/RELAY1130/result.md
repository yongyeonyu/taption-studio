# RELAY1130 — `finalier-ai-relay` Worker 로컬 구현 (FEAT-031)

- 요청: 2026-11-30, 매니저 세션 지시. 설계 기준은 `ios/Reports/AIASST1128/result.md` 2~4절과 결정 4(전용 Worker, BOKKI 모듈 복사·고정).
- 범위: `tools/finalier-ai-relay/`에 Worker 소스와 테스트를 새로 만들고 로컬 `node --test`까지.
- 하지 않은 것: `wrangler deploy`·`wrangler login`, secret 입력, AWS·Apple·Deepgram 등 실제 네트워크 호출, Xcode 빌드, 커밋·스테이징, 이 두 폴더 밖 수정.

## 1. 원인/요청

1단계 정책(`TaptionSpeechPolicy/AIAssist/`)은 있지만 앱 소유 중계가 없어 2단 클라우드 AI를 붙일 수 없었습니다. 배포 전 단계로, 크레딧 보호 관문과 기기 인증이 테스트로 고정된 Worker가 필요했습니다.

## 2. 만든 것

| 파일 | 내용 |
|---|---|
| `src/index.js` | 라우팅(`/v1/challenge`, `/v1/attest`, `/v1/entitlement`, `/v1/subtitle/context-check`), 설정 fail-closed(placeholder면 503), 본문·키 미기록 |
| `src/ai-gate.js` | 관문. 순서: 권한 → 월 예산 차단 → 기기별 일 한도(60) → 분당 6회 → 동시 1건 → 입력 12,000자 → 출력 `maxTokens` 상한. 앞에서 막히면 모델 호출·차감 없음, 성공 시에만 일 한도 차감 |
| `src/app-attest.js` | 신규. challenge 발급·1회 사용, assertion 검증(저장된 기기 공개키 서명, 앱 ID 해시, counter 단조 증가). 암호·저장소는 주입 |
| `src/entitlement.js` | Pro 구독 판정(번들·상품·구독 유형·환불·만료·환경). 한 번 제시한 거래는 최대 24시간만 인정 |
| `src/context-check.js` | ① 문맥 교정 v1 계약: 요청 검증(모르는 필드는 거부), Bedrock Converse 본문 생성, 모델 답 정리 |
| `src/store-d1.js`, `migrations/0001_init.sql` | D1 저장소. 경합하면 안 되는 규칙은 `RETURNING`이 붙은 SQL 한 문장으로 처리 |
| `src/pinned/{bedrock,ai-pricing,app-store}.js` | BOKKI에서 그대로 복사(SHA-256 일치). 출처는 `PINNED_FROM.md` |
| `wrangler.toml` | placeholder만. 계정 ID·DB ID·호스트·secret 없음 |
| `test/*.test.mjs`(5개), `support/helpers.mjs` | 의존성 없는 `node --test`. D1은 `node:sqlite` 메모리 DB에 실제 마이그레이션을 올려 대체, Bedrock은 가짜 fetch |

동작 요약:

- 과금 요청은 헤더 3개(`x-finalier-key-id`, `x-finalier-challenge`, `x-finalier-assertion`)가 필요합니다. 서명 대상은 `SHA-256(본문 ‖ challenge)`라서 본문이나 challenge가 바뀌면 거부됩니다.
- 요청 본문은 `ContextCorrectionRequest` 필드(`schemaVersion`, `requestID`, `sourceRevision`, `language`, `glossary`, `cues[{id,text}]`)만 받습니다. 영상·이미지·음성·프로젝트 파일용 필드는 없고, 모르는 필드가 하나라도 있으면 422입니다. `application/json`이 아니면 415입니다.
- 응답의 `requestID`·`sourceRevision`은 요청 값으로 채웁니다(모델 출력 아님). 추가로 `quota`(오늘 사용량과 서버 한도)를 붙였습니다.
- 응답 코드는 앱 `AIAssistFailurePolicy`에 맞췄습니다: 403 `not_entitled`, 503 `budget_paused`, 429 `quota_exceeded`/`rate_limited`(+`Retry-After`), 413 `input_too_large`, 401(재인증), 모델 출력 불량은 재시도를 막으려고 422.

## 3. 수용 기준

- [x] 관문 순서와 "앞에서 막히면 비용 없음", "성공 시에만 차감"
- [x] App Attest: assertion 검증, challenge 발급·1회 사용, counter 단조 증가, 암호·저장소 주입
- [x] 주입된 fetch 뒤의 Bedrock Converse 경로와 ① v1 요청/응답 계약, 텍스트 payload만 허용
- [x] `wrangler.toml` placeholder만
- [x] 의존성 설치 없는 `node --test` 통과, 로그 저장
- [x] 규칙을 지우면 실패하는 테스트(관문 순서, challenge 재사용 포함) 실증
- [x] `PINNED_FROM.md`에 출처 파일과 커밋 기록

## 4. 증거

- 실행: `tools/finalier-ai-relay`에서 `node --test`, Node v26.0.0, 2026-11-30T07:30Z. 로그 `ios/Reports/RELAY1130/test.log`.
  - **tests 71, pass 71, fail 0, skipped 0** (exit 0). 첫 실행부터 통과했고 제품 코드를 테스트에 맞춰 고친 일은 없습니다.
- 규칙 제거 실증: `ios/Reports/RELAY1130/mutate.mjs`가 스크래치 복사본에서 규칙을 하나씩 지우거나 순서를 바꾼 뒤 테스트를 돌립니다(저장소 파일은 수정하지 않음). 결과 `mutation.log`.
  - **37개 변형, 37개 모두 실패로 잡힘, 통과한 변형 0.** 끝에 복사본이 원본과 같음을 `diff -rq`로 확인했습니다.
  - 관문: 6개 규칙 각각 제거, 순서 바꾸기 4가지, `maxTokens` 상한 제거, 거절 후 락 미해제, 실패를 성공처럼 차감, 성공 미차감.
  - App Attest: challenge 미소비(재전송), challenge를 읽기만 하고 삭제 안 함, 만료 무시, 서명 미검증, 본문/ challenge 미결합, 앱 ID 미확인, counter 미확인, 같은 counter 허용, 검증기 없이 등록 허용.
  - payload: 모르는 필드 무시(요청·cue), 아무 content-type 허용, 본문 크기 상한 제거, 모델이 `requestID` 지정, 모르는 cue의 제안 유지.
  - 권한·설정: 환불 무시, 만료 무시, 24시간 재확인 제거, 단가 없는 모델 허용, placeholder 허용.
- 복사본 일치: `cmp`로 3개 파일이 원본과 같음을 확인했습니다. 원본 커밋 `2cd2bf188fb659718321cbf32e4a81eb551dcfab`.
- 증명하지 않은 것: 실제 Workers 런타임(workerd)·실제 D1·실제 Bedrock·실제 기기의 App Attest·Swift 클라이언트와의 왕복. 전부 로컬 단위 테스트입니다.

## 5. 미확인(1차 자료로 확인하지 않음)

1. (2차 작업에서 문서 대조 완료, 맨 아래 "App Attest registration (second pass)" 참고) **App Attest assertion 형식**: CBOR `{signature, authenticatorData}`, authenticatorData = rpIdHash(32) + flags(1) + counter(4), nonce = SHA-256(authenticatorData ‖ clientDataHash), 그 nonce에 대한 P-256 DER 서명, rpIdHash = SHA-256(`TeamID.bundleID`). Apple 문서 기억에 의존했고 이번에 조회하지 않았습니다. 테스트는 "검사가 강제된다"는 것만 증명하고, 실제 기기 출력과 맞는지는 증명하지 않습니다.
2. (2차 작업에서 구현, 맨 아래 절 참고) **App Attest 등록(attestation 객체) 검증은 만들지 않았습니다.** Apple App Attest 루트 인증서, 인증서 nonce 확장, aaguid 값, receipt를 확인할 수 없어 지어내지 않았습니다. `/v1/attest`는 검증기를 주입하지 않으면 503 `attestation_unavailable`입니다. 즉 지금 상태로는 운영 기기를 등록할 수 없습니다.
3. **StoreKit 거래 필드**: `type` "Auto-Renewable Subscription", `expiresDate`(ms), `revocationDate`, `environment` 값. 복사한 `app-store.js`의 Apple Root CA G3 지문도 제가 다시 확인하지 않았습니다.
4. **단가**: `ai-pricing.js`의 Nova Lite 단가는 BOKKI의 2026-11-24 콘솔 실측값 그대로입니다. AWS 가격 페이지로 확인하지 않았습니다. 다른 모델은 단가가 없으면 Worker가 503으로 거부합니다.
5. **보존·학습 조건**: AWS Bedrock과 Deepgram의 데이터 보존·학습 사용 조건을 확인하지 않았습니다.
6. **Bedrock 호출 형태**: Converse 본문과 `toolChoice: {tool}`을 Nova Lite가 받는지 실제 호출로 확인하지 않았습니다. SigV4는 AWS 문서의 공개 예시 벡터로만 확인했습니다.
7. **Cloudflare**: `wrangler.toml`을 wrangler로 읽어 보지 않았습니다(TOML 문법만 확인). D1 SQL은 `node:sqlite`에서만 돌렸습니다. `compatibility_date`는 BOKKI 값을 따랐습니다.
8. **Swift 왕복**: 앱 transport가 아직 없어 `Codable` 인코딩 결과와 실제로 맞는지 실행으로 확인하지 못했습니다(소스를 읽고 맞춤).

## 6. 설계와 다른 점·알려진 한계(결정 필요)

- 24시간 기기 토큰을 만들지 않았습니다. 요청마다 assertion을 검증하므로 토큰이 없어도 되고, 토큰용 secret이 하나 줄어듭니다. 설계 2.2의 2~3단계와 다릅니다.
- 시뮬레이터용 dev 디버그 토큰(설계 2.2의 5)은 만들지 않았습니다.
- Worker KV 멱등 캐시(7일)는 만들지 않았습니다. 자막에서 나온 응답을 서버에 보관하게 되므로 보존 정책 결정이 먼저입니다.
- 구독 거래는 요청마다가 아니라 `/v1/entitlement`로 제시하고 최대 24시간 인정합니다. App Store Server API를 쓰지 않으므로 환불은 다음 제시 때 반영됩니다.
- 구독 한 건이 여러 기기 키에 쓰이는 것을 막지 않습니다(같은 Apple ID의 여러 기기는 정상 사용). 기기 수 상한이 필요하면 추가해야 합니다.
- 일 한도는 App Attest 키 기준입니다. 앱을 다시 설치하면 새 키가 되어 일 한도가 새로 시작합니다(월 예산이 전체 상한).
- 월 예산은 "확인 후 지출"이라 동시 요청만큼 소폭 초과할 수 있고, 금액은 AWS 청구가 아니라 단가표 추정입니다.
- `/v1/challenge`는 인증 없이 열려 있고 IP 제한이 없습니다. 배포 전에 Cloudflare rate limit 바인딩이 필요합니다.
- 제가 정한 값(설계에 숫자 없음): 출력 상한 1,500토큰, 본문 128 KB, cue 600개·cue당 2,000자, 용어집 200개·80자, challenge 수명 5분.
- ②③④ 경로, Deepgram, Voyage, 운영자 사용량 조회는 만들지 않았습니다. `api-usage.js`에서는 코드를 가져오지 않고 "숫자만 저장" 원칙만 따랐습니다.

## 7. 배포 전 대표님 승인이 필요한 것

1. Cloudflare에 `finalier-ai-relay` Worker와 D1 생성, 실제 DB ID 입력, `wrangler deploy`.
2. AWS 키 secret 입력과 실제 Bedrock 호출(크레딧 사용).
3. Team ID·번들 ID·Pro 구독 상품 ID, 월 예산 상한(제안 $150), 모델과 지역 확정.
4. App Attest 등록 검증기 작성(Apple 문서 확인 후)과 운영 검증. 이것 없이는 기기 등록이 안 됩니다.
5. 5절 1·3·4·5·6 항목의 공식 문서 확인.
6. 6절의 설계 차이(기기 토큰 생략, 권한 24시간 인정, KV 캐시 생략) 승인 또는 변경 지시.
7. 커밋(현재 `tools/finalier-ai-relay/`는 untracked, 스테이징 안 함).

## 8. 남은 게이트

- workerd 로컬 실행(`wrangler dev`)과 실제 D1 마이그레이션: 미실행.
- 앱 쪽 `AIAssistRelayTransport`·`AIAssistDeviceAttestation`이 생긴 뒤 실기기 App Attest 왕복: 실기기 게이트, 시뮬레이터로 대체 불가.
- `audit_external_ai_subtitle_review_policy.py`와 CODEMAP에 이 폴더를 반영할지: 이번에 건드리지 않았습니다.

## 9. 문서 반영 제안(제가 수정하지 않음)

`docs/planning_queue/ACTION_ITEMS.md`의 FEAT-031 아래:

```text
  - **Done (source + local node tests, not deployed)**: `tools/finalier-ai-relay/`
    (`RELAY1130`) — relay Worker with the credit gate (entitlement → month
    budget → device daily → 6/min → 1 in flight → input size → output cap),
    App Attest assertion check (one-time challenge, counter), feature 1
    context-check route over Bedrock Converse, D1 store, BOKKI modules pinned
    (`PINNED_FROM.md`). `node --test` 71/71; 37 rule-removal mutations caught.
  - **Open before deploy**: App Attest key registration verifier (not built;
    `/v1/attest` fails closed), primary-source checks (App Attest format,
    StoreKit fields, Bedrock price and retention), owner approval for D1,
    secrets and deploy. Evidence `ios/Reports/RELAY1130/result.md`.
```

`docs/planning_queue/test.md`:

```text
- RELAY1130 finalier-ai-relay: `wrangler dev` + real D1 migration run (not done).
- RELAY1130 finalier-ai-relay: physical-device App Attest round trip (attest,
  assertion, replay refused) once the app transport exists. Physical gate.
- RELAY1130 finalier-ai-relay: first real Bedrock context-check call after
  owner approval; confirm spend ledger against the AWS bill.
```

## App Attest registration (second pass)

- 요청: 2026-11-30, 매니저 세션 지시. 등록(attestation 객체) 검증기를 Apple 1차 문서에서 만들고, 이미 있던 assertion 검사를 같은 문서와 대조.
- 범위: `tools/finalier-ai-relay/`와 이 폴더만 수정. 설치·다운로드·배포·로그인·secret·커밋·스테이징·Xcode 빌드 없음. 네트워크는 developer.apple.com 문서 페이지 읽기뿐입니다.

### 읽은 문서

HTML 주소는 본문이 스크립트로 그려져 WebFetch에 제목만 왔습니다. 같은 페이지의 developer.apple.com 문서 데이터 주소(`/tutorials/data/documentation/devicecheck/<이름>.json`)로 읽었습니다.

| 문서 | 쓴 곳 |
|---|---|
| Validating apps that connect to your server | attestation 11단계, assertion 8단계 |
| Attestation Object Validation Guide | 예제 attestation 객체와 단계별 기대값 |
| Establishing your app's integrity | 앱이 `attestKey`·`generateAssertion`에 넘기는 값 |
| Preparing to use the App Attest service | 환경(개발/운영)과 배포 빌드의 환경 |

읽은 내용은 요약 모델을 거쳐 왔습니다. 그래서 예제 객체는 받은 값을 그대로 믿지 않고 직접 계산해 확인했습니다(아래 "문서 예제 대조").

### 만든 것

| 파일 | 내용 |
|---|---|
| `src/attestation.js` | 등록 검증기. `verifyAttestation`(1~11단계), `verifyStatement`(2~11단계), `attestationVerifierFor`(설정에서 검증기 생성) |
| `src/x509.js` | 최소 X.509 DER 판독과 체인 검사(ECDSA P-256/P-384). 인증서는 한 장도 들어 있지 않습니다 |
| `src/cbor.js` | 최소 CBOR 판독(정수·바이트열·문자열·배열·맵, 길이 고정형만) |
| `src/app-attest.js` | assertion 검사 수정(아래 "assertion 대조"), 확장 정책 `checkAppExtensions`, `verifyEcdsa` 추가 |
| `src/index.js` | `/v1/attest`가 설정된 루트로 검증기를 만들어 사용. 환경·확장 정책 설정 추가 |
| `wrangler.toml` | `APP_ATTEST_ROOT_CA_PEM`, `APP_ATTEST_ENVIRONMENT`, `APP_ATTEST_VALIDATION_CATEGORIES` placeholder, `APP_ATTEST_REQUIRE_EXTENSIONS = "true"` |
| `test/attestation.test.mjs`, `test/cbor-x509.test.mjs`, `support/attest-helpers.mjs` | 테스트 안에서 만든 루트·중간·잎 인증서와 attestation 객체 |
| `apple-sample-check.mjs`, `apple-sample-data.mjs`(이 폴더) | Apple 문서 예제를 relay 코드에 넣어 보는 증거용 스크립트. Worker나 테스트 묶음에는 들어가지 않습니다 |

Apple App Attest 루트 인증서는 내려받지도 넣지도 않았습니다. `APP_ATTEST_ROOT_CA_PEM`이 비어 있거나 placeholder이거나 인증서 한 장으로 읽히지 않으면 검증기가 만들어지지 않고 `/v1/attest`는 503 `attestation_unavailable`입니다.

### 단계 대응 (문서 "Verify the attestation" 번호 → 코드)

| 문서 단계 | 코드 | 거부 코드 |
|---|---|---|
| 객체 형식(`fmt`, `attStmt{x5c, receipt}`, `authData`) | `decodeAttestation` | `bad_format` |
| 1. x5c의 잎·중간 인증서를 루트로 검증 | `verifyChain`, `issuedBy`(`src/x509.js`) | `bad_chain` |
| 2. clientDataHash = SHA-256(challenge), authData 뒤에 붙임 | `verifyAttestation`, `verifyStatement` | |
| 3. 그 결과의 SHA-256 = nonce | `verifyStatement` | |
| 4. 잎 인증서 확장 `1.2.840.113635.100.8.2`의 octet string = nonce | `nonceFromCertificate` | `nonce_mismatch` |
| 5. 잎 인증서 공개키(X9.62 비압축)의 SHA-256 = 키 식별자 | `verifyStatement` | `key_id_mismatch` |
| 6. SHA-256(App ID) = RP ID 해시 | `verifyStatement` | `wrong_app` |
| 7. counter = 0 | `verifyStatement` | `counter_not_zero` |
| 8. aaguid = 개발/운영 값 | `verifyStatement`, `AAGUID` | `wrong_environment` |
| 9. credentialId = 키 식별자 | `verifyStatement` | `credential_id_mismatch` |
| 10. 확장 `apple_validation_category_01` | `checkAppExtensions` | `validation_category`, `extensions_missing` |
| 11. 확장 `apple_bundle_version_01` | `checkAppExtensions` | `bundle_version` |
| 공개키 저장, 이미 등록된 키는 거부 | `attestRoute` → `putDevice`(기존) | 409 `already_registered` |

지시에 없던 10·11단계가 현재 문서에 있어 함께 만들었습니다. 4단계의 macOS 전용 `aclBlob` 검사는 iPad/iPhone 앱이라 만들지 않았습니다.

1단계에서 실제로 보는 것: x5c는 2~4장(잎 + 중간 1장 이상), 각 인증서의 서명을 다음 인증서 공개키로 확인, 발급자 이름 = 상위 주체 이름, 상위는 CA, 전부 유효 기간 안, 모르는 critical 확장 거부, 서명 알고리즘 표기 일치. 폐기 확인(OCSP/CRL)과 pathLen은 보지 않습니다. 문서에 없는 항목입니다.

문서에 없어 제가 정한 것:

- 키 식별자는 32바이트의 표준 base64 한 가지 표기만 받습니다. 같은 키를 다른 표기로 두 번 등록해 일 한도를 늘리는 것을 막습니다. 문서 예제의 키 식별자가 이 표기입니다.
- challenge는 base64url을 푼 32바이트를 해시합니다. 앱은 `attestKey`에 `SHA-256(challenge 32바이트)`를 넘겨야 합니다.
- 10단계에서 받을 값은 설정(`APP_ATTEST_VALIDATION_CATEGORIES`)으로 정합니다. 문서 표의 0과 7~9는 설정에 써도 거부합니다.
- 11단계는 숫자와 점으로 된 버전 형식인지 보고, `APP_ATTEST_MIN_BUNDLE_VERSION`을 주면 그보다 낮은 버전을 거부합니다.
- 확장이 아예 없는 객체는 `APP_ATTEST_REQUIRE_EXTENSIONS`가 `true`면 거부합니다. 기본값을 `true`로 두었습니다.

### assertion 대조 (문서 "Verify the assertion" 번호)

| 문서 단계 | 판정 |
|---|---|
| 형식: CBOR `{signature, authenticatorData}` | 일치 |
| 1. clientDataHash = SHA-256(clientData) | 일치. clientData = 본문 ‖ challenge는 이 relay의 약속 |
| 2. nonce = SHA-256(authenticatorData ‖ clientDataHash) | 일치 |
| 3. 저장된 공개키로 nonce에 대한 서명 확인 | 일치. 서명 표기(DER, P-256, SHA-256)는 문서에 없음 |
| 4. SHA-256(App ID) = RP ID | 일치 |
| 5. counter가 직전 값보다 큼, 첫 번째는 0보다 큼 | 일치(저장 초기값 0, 엄격히 큼) |
| 6. clientData 안의 challenge = 서버가 준 challenge | 일치(헤더의 challenge를 1회 소비하고 서명 대상에 포함) |
| 7. 확장의 `validationCategory` | **없었음 → 추가** |
| 8. 확장의 `bundleVersion` | **없었음 → 추가** |

고친 것 2가지:

1. `authenticatorData`를 정확히 37바이트로만 받던 것을 37바이트 + 확장 사전으로 고쳤습니다. 이전 코드는 확장이 붙은 assertion을 모두 `bad_assertion`으로 거부했을 것입니다.
2. 7·8단계 검사를 서명 확인 뒤, counter 갱신 앞에 넣었습니다. 정책은 등록과 같은 설정을 씁니다.

`src/app-attest.js` 머리말의 "UNVERIFIED" 목록을 확인된 것과 여전히 문서에 없는 것으로 나눠 다시 썼습니다.

### 문서 예제 대조

`apple-sample-check.mjs`가 Attestation Object Validation Guide의 예제 객체를 relay 코드로 읽습니다. 결과 `apple-sample.log`: 전부 통과.

- 형식 해석, 잎 인증서가 예제 중간 인증서로 서명됨, 4단계 nonce 추출, 2~11단계 통과, 값 하나를 바꾸면 해당 단계에서 거부.
- 예제로 확인된 사실: authData는 rpIdHash(32) + flags(1) + counter(4) + aaguid(16) + 길이(2) + credentialId(32) + 키(77) + 확장. nonce 확장은 `SEQUENCE { [1] { OCTET STRING } }`. validation category는 4바이트 little-endian 바이트열. flags는 0x40인데 확장이 붙어 있어, 확장 유무는 flags가 아니라 남은 바이트로 판단합니다.
- 이 대조에서 빠진 것: 루트까지의 체인(루트가 저장소에 없음), receipt(본문을 옮기지 않고 0으로 채움).
- 문서끼리 다른 점 1: 본문 2단계는 clientDataHash = SHA-256(challenge)인데, 예제의 nonce는 challenge 바이트를 해시 없이 붙여야 재현됩니다. nonce는 앱이 `attestKey`에 넘긴 값을 묶으므로 앱과 서버가 같은 값을 쓰면 됩니다. relay는 본문 2단계를 따릅니다.
- 문서끼리 다른 점 2: 개발 환경 aaguid가 Validating 문서는 `appattestdevelop`, Preparing 문서는 `appattestsandbox`입니다. 개발 설정일 때만 둘 다 받고, 운영 설정은 둘 다 거부합니다.

### 증거

- `node --test`(Node v26.0.0, 2026-11-30): **tests 109, pass 109, fail 0, skipped 0**. 로그 `test2.log`. 기존 71개는 그대로 통과합니다.
- 규칙 제거 실증: `mutate.mjs`에 2차 항목 30개를 더해 스크래치 복사본에서 다시 돌렸습니다. 결과 `mutation2.log`: **67개 변형(기존 37 + 2차 30), 67개 모두 실패로 잡힘, 통과한 변형 0.** 끝에 복사본이 원본과 같음을 `diff -rq`로 확인했습니다. 지시된 세 가지(체인 검증, nonce 검사, counter 검사)가 들어 있습니다.
  - 등록: 체인 검증 전체 제거, 체인 연결 미확인, 인증서 서명 미확인, 발급자 이름·CA·유효 기간·critical 확장·중간 인증서 요구·알고리즘 표기 각각 제거, nonce 미검사, nonce에서 challenge 또는 authData 제외, 키 식별자 미비교·표기 제한 제거, App ID·counter·aaguid·credentialId·확장 각각 제거, `fmt` 미확인, 루트 없이 검증기 생성.
  - 확장 정책과 assertion: 필수인데 누락 허용, 허용 목록 무시, 0·7~9 허용, 최소 버전·버전 형식 무시, assertion 확장 미검사, relay가 정책을 넘기지 않음, 확장 뒤 여분 바이트 허용, 환경·정책 placeholder 허용.
  - 첫 실행에서 "route가 검증기 판정을 무시" 변형 하나가 잡히지 않았습니다. 판정이 실패면 공개키도 없어 바로 옆 조건이 같은 결과를 내는 중복 조건이라 목록에서 뺐습니다. 제품 코드는 그대로입니다.
- 첫 실행부터 통과했고, 테스트에 맞추려고 제품 코드를 고친 일은 없습니다. 개발 aaguid 두 값 허용은 문서를 더 읽은 뒤 넣은 변경입니다.

### 문서로 확인하지 못한 것

1. assertion 서명 표기와 검증 방식(DER ECDSA P-256, nonce에 SHA-256을 한 번 더 적용). 문서에 없습니다. 실기기로만 확인됩니다.
2. assertion의 확장 표기. 문서는 키 이름(`validationCategory`, `bundleVersion`)만 주고 예제가 없습니다. 37바이트 뒤 CBOR 사전, 값은 정수 또는 4바이트로 가정했습니다. 다르면 `bad_assertion`으로 거부됩니다.
3. 확장이 어느 OS 버전부터 오는지. 문서에 없습니다(예제는 OS 27.0). `APP_ATTEST_REQUIRE_EXTENSIONS = "true"`면 확장을 안 보내는 OS의 기기는 등록되지 않습니다.
4. `apple_bundle_version_01`이 빌드 번호인지 표시 버전인지. 문서는 "배포된 앱의 버전"이라고만 합니다(예제 값 `1`).
5. 개발 환경 aaguid의 실제 값(위 "문서끼리 다른 점 2").
6. 루트 인증서 자체. 받지 않았으므로 Apple 루트로 끝나는 실제 체인은 한 번도 검증하지 않았습니다. 예제의 중간 인증서 발급자 이름은 `Apple App Attestation Root CA`입니다.
7. receipt 검증·저장과 fraud metric. 문서는 등록 직후 검증·저장을 권하지만 만들지 않았습니다. 검증기는 receipt를 돌려주기만 하고 route는 저장하지 않습니다.
8. 실제 Workers 런타임에서 P-384 ECDSA `raw` 키 가져오기와 검증. Node WebCrypto에서만 돌렸습니다.
9. 실기기 왕복. 모든 테스트는 제가 만든 인증서와 객체입니다.

### 대표님이 주셔야 하는 것

1. Apple App Attest 루트 인증서: `https://www.apple.com/certificateauthority/private` 에서 받아 `APP_ATTEST_ROOT_CA_PEM`에 PEM 또는 base64 DER로 넣습니다. 넣는 값이 맞는지는 코드가 판단하지 못하므로 Apple 페이지의 지문과 대조가 필요합니다.
2. Team ID와 번들 ID: `APP_ATTEST_APP_ID`(`TeamID.bundleID`), `APP_BUNDLE_ID`.
3. 환경: `APP_ATTEST_ENVIRONMENT` = `production` 또는 `development`. Preparing 문서에 따르면 TestFlight·App Store 배포 빌드는 항상 production입니다.
4. 받을 validation category: `APP_ATTEST_VALIDATION_CATEGORIES`. 문서 표로는 TestFlight 2, App Store 4, 개발 서명 3입니다.
5. 확장 없는 기기를 받을지(`APP_ATTEST_REQUIRE_EXTENSIONS`), 최소 버전을 둘지(`APP_ATTEST_MIN_BUNDLE_VERSION`).

### 남은 게이트

- 실기기 App Attest 왕복(등록, assertion, 재전송 거부): 실기기 게이트. 위 1~5번이 여기서 확인됩니다.
- `wrangler dev`(workerd)에서 등록 경로 실행: 미실행.
- receipt 검증·저장: 미구현, 필요 여부 결정 필요.

## Code review fixes (2026-11-30)

- Entitlement: a payload that cannot be verified (malformed, bad signature,
  foreign root) no longer zeroes a stored entitlement; only a transaction Apple
  signed that is not a live subscription does (`src/index.js`).
- In-flight lock: `claimLock` returns its `expires_at` as an owner token and
  `releaseLock` deletes only that lock, so a request that outlived its lock
  cannot release a later owner's lock (`src/store-d1.js`, `src/ai-gate.js`).
- Tests: `node --test` 111/111 (2 new). With the two fixes undone, exactly the
  2 new tests fail.
- Open (owner): `/v1/challenge` is unauthenticated and writes one D1 row per
  call; needs a Cloudflare rate-limit rule or a stateless HMAC challenge (new
  secret). The connection check's strict model-id equality in
  `ExternalAIClaudeTransport` needs the real `GET /v1/models/{id}` response
  confirmed.

## 2026-12-01 — Stateless signed challenge (owner choice "1 1 1", item 2)

- Cause: `/v1/challenge` needed no authentication and wrote one D1 row per call, so anyone could fill the table.
- Solution: the challenge is 32 bytes = nonce(8) | expiresAt(8, big-endian ms) | HMAC-SHA256(`CHALLENGE_SECRET`, "finalier-challenge-v1" | nonce | expiresAt)[0..16]. Issuing writes nothing. `openChallenge` checks the MAC in constant time and the expiry. `store.spendChallenge` (INSERT … ON CONFLICT DO NOTHING RETURNING) runs only after the attestation or assertion passes, so a failed check stores nothing and a replay is refused.
- Config: `relayConfig` requires `CHALLENGE_SECRET` (≥ 32 chars). Deploy must set it (`wrangler secret put CHALLENGE_SECRET`) — needs owner approval, not done.
- Evidence: `node --test` 112/112. Moving the spend before the signature check fails exactly "a failed check stores nothing"; order restored.
- Remaining: deploy and secret (owner), model-id equality check (BUG-009). The month-budget race bound (calls in flight, one per device, capped output) was accepted by the owner 2026-12-01; no reservation step.
- SQL check (no wrangler installed; SQLite 3.51 locally, D1 is SQLite): `0001_init.sql` applies; `spendChallenge`'s INSERT … ON CONFLICT DO NOTHING RETURNING returns the value on first spend and nothing on replay; the expiry DELETE empties the table. A deleted expired row cannot be replayed because `openChallenge` rejects expired challenges before the store is touched. `wrangler dev` and a real D1 migration remain open.
- Self-review fix (2026-12-01): the spend was keyed by the request's challenge text, but `fromBase64` also accepts padded and standard-alphabet spellings of the same bytes, and the signature covers the bytes. A re-spelled spent challenge was therefore accepted once more (the counter check still stopped a replayed assertion; a fresh device signature passed). `openChallenge` now returns the canonical base64url `key` and both `verifyAssertion` and `/v1/attest` spend that. Test "a spent challenge stays spent when its text is re-encoded" fails without the fix (ok: true) and passes with it. `node --test` 113/113.
