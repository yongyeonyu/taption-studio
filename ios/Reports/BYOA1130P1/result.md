# BYOA1130P1 — FEAT-028 Phase 1: external AI connection (Bring Your Own AI)

요청: 대표님 2026-11-30 "BYOA 관련 action item 찾아서 진행하자", "나머지 모두 진행".
매니저 세션이 위임한 범위: `FEAT-028` Phase 1(연결)만. 브랜치
`claude/byoa-phase1-257db0`(워크트리 `.claude/worktrees/byoa-phase1-257db0`).

## 1. 원인

- `FEAT-028`은 Phase 0(설계·정책)까지만 끝났고 앱에는 연결 코드가 없었습니다.
  자격 증명 저장소, 전송 계층, 프로젝트별 동의, Claude 공급자 ID가 모두 없었고,
  정책 감사는 앱 소스 어디서든 공급자 호스트 이름을 금지했습니다.

## 2. 해결

| 항목 | 구현 |
|---|---|
| 1. AI 설정 탭의 연결 섹션 | `UI/Release/Features/ExternalAI/ExternalAIConnectionSectionView.swift`를 기존 AI 설정 Providers 탭 맨 위에 넣었습니다. 공급자 목록, 키 입력(SecureField), 저장·교체·삭제, 연결 확인, 이 프로젝트 허용 토글. |
| 2. 레지스트리 공급자 ID | `AIProviderID`에 `claude`, `muse`, `pickle` 추가. `AIProviderConnectionAdmission`: Claude만 `userKeyEnabled`, ChatGPT·Gemini·Muse·Pickle은 `listedDisabled`. Claude에는 기능(capability)을 아직 등록하지 않음(설계 규칙: 기능은 그 기능을 내보내는 단계에서 추가). `AIProviderID` → `SubtitleTranslationProviderID` 매핑 함수 한 곳 추가(설계 "Identity" 규칙). |
| 3. Claude API 키 | `Core/Release/ExternalAI/ExternalAICredentialStore.swift`: 공급자별 Keychain generic-password 1개, `kSecAttrSynchronizable`(iCloud 키체인), `kSecAttrAccessibleWhenUnlocked`. UserDefaults·프로젝트·로그·진단에는 저장하지 않음. 입력값은 앞뒤 공백 제거, 내부 공백·제어문자·512자 초과 거부. 저장 성공 시 입력 초안을 비움. |
| 4. 프로젝트별 허용 | `ExternalAIConsentStore.swift`: 프로젝트 ID별, 기본 꺼짐, 앱 설정(UserDefaults)에만 저장, `.finalier` 패키지에는 넣지 않음. |
| 5. 연결 확인 | `ExternalAITransport`(중계와 사용자 키가 공유하는 프로토콜) + `ExternalAIClaudeTransport`. 사용자가 누를 때만 `GET https://api.anthropic.com/v1/models/claude-opus-5-5` 1회(`x-api-key`, `anthropic-version: 2026-10-21`, 본문 없음, ephemeral 세션·캐시·쿠키 없음). 토큰을 생성하지 않아 비용이 없습니다. 오류는 유형(`authentication_error` 등) → 상태 코드 순으로 12개 실패 유형에 매핑하고 공급자 메시지 원문은 읽지 않습니다. 확인 중 취소, 키 교체·삭제 시 늦게 온 결과는 버립니다. |

- 정책 감사(`audit_external_ai_subtitle_review_policy.py`): `PROVIDER_HOST_ALLOWLIST`로
  `ExternalAIClaudeTransport.swift` 한 파일에 `api.anthropic.com` 한 패턴만 허용.
  그 파일도 다른 공급자 호스트·키 이름·SDK는 여전히 실패합니다.
- 현지화: 새 문구 37개(영어 원문 + 직접 작성한 한국어) `Language/screens/settings.json`,
  `build_localization.py write`로 생성 파일 갱신.
- 화면 노출: AI 탭은 출시 빌드에서 계속 닫혀 있습니다(대표님 2026-11-06·11-16 결정,
  정책 "첫 유료 출시에는 클라우드 AI 없음"). DEBUG 빌드에서만 실행 인자
  `-FinalierExternalAIConnectionPreview`로 AI 탭과 Providers 탭을 열어 시뮬레이터에서
  확인할 수 있게 했습니다.
- 프로젝트 전달: `EditorCanvasView.externalAIProjectURL` → 설정 팝업 → 연결
  코디네이터(manifest의 프로젝트 ID는 URL이 바뀔 때만 읽음)까지 연결했습니다.
  마지막 한 줄(`ContentView`의 `EditorCanvasView(...)`에
  `externalAIProjectURL: model.loadedAISSProjectURL,`)은 `ContentView.swift`가
  매니저의 미커밋 작업 파일이라 브랜치에 넣지 않았습니다.

### 문서와 브리프 차이

- 없음(문서가 이김 원칙 적용 대상 없음). 설계 문서가 모델을 지정하지 않아 브리프의
  기본값 `claude-opus-5-5`를 썼습니다. "최소 요청"은 메시지 생성 대신 무료인 모델 조회로
  구현했습니다.
- `future-approved` 행은 그대로 두었습니다(삭제는 범위 밖).

## 3. 수용 기준

1. Providers 탭에 연결 섹션이 있고, Claude만 활성, 나머지 4개는 "추후 지원"으로 비활성.
2. 키는 Keychain(동기화 항목)에만 저장되고 교체·삭제가 동작하며, UserDefaults에 키 값이 없음.
3. 모든 프로젝트는 기본 꺼짐, 한 프로젝트의 허용이 다른 프로젝트에 번지지 않음, 저장소를 다시 열어도 유지.
4. 연결 확인은 사용자가 누를 때만 요청 1회, 성공/읽을 수 있는 실패를 표시. 키가 없으면 요청하지 않음.
5. 테스트는 네트워크·실제 키를 쓰지 않음(가짜 HTTP 클라이언트, 자리표시 키).
6. 정책 감사 통과, 감사 테스트 통과. 현지화 check 통과.
7. 새 테스트마다 기능을 되돌리면 실패하는 대조 확인.

## 4. 증거(시뮬레이터·소스, 실기기와 별개)

실행 스크립트 `ios/Reports/BYOA1130P1/run.sh`(빌드 잠금, DerivedData
`/Volumes/QUEHDR1125/dd-byoa1130`, 시뮬레이터 BYOA1130P1-iPad iOS 27.0).

| 실행 | 결과 |
|---|---|
| `sim1` | 컴파일 전 실패: 워크트리에서 `finalier-kit` 패키지 링크를 못 찾음(환경). `.claude/worktrees/finalier-kit` 심볼릭 링크를 만들어 해결. 그 앞의 첫 시도는 빌드 잠금 대기 1시간 초과로 실행 안 됨. |
| `sim2` | **58개 실행, 58개 통과, 실패·건너뜀 0**(10개 스위트: ExternalAI 7개, AISettingsContract, Architecture·EngineImport 경계). 요청한 스위트가 모두 xcresult에 있음. |
| `sim3-neg` | 동작 21곳을 되돌림(`mutate.py`). 새 테스트 케이스 23개 중 22개 실패. 기존 스위트는 통과. |
| `sim4-neg` | 남은 1개용 변형(연결 성공을 표시하지 않음): `userStartedCheckReportsConnectedAfterOneRequest()` 실패 확인. 23개 모두 대조 완료. |
| `sim5-final` | 원본 복원 + 아래 `ContentView` 한 줄을 임시로 얹은 상태: **58/58 통과**. 그 한 줄은 실행 후 되돌림(커밋 안 함). |

- 정책 감사 `--require-pass` 통과(exit 0). 감사 테스트 12/12 통과. 대조: 허용 목록을
  없애면 3개 실패, 모든 파일에 허용하면 "전송 파일 밖의 호스트" 테스트 실패.
- `build_localization.py check` 통과.
- `inventory_app_brand.py --check`는 exit 1: 걸린 항목 27개는 모두 이번 변경 이전부터
  있던 파일(진단 로그 파일명, TestConsole, 라이선스 문자열 등)이며 새로 추가한 것 없음.
- 정리 안 됨: 삭제 명령이 Claude Code 안전 검사에 막혔고 사람의 승인이 없어 실행되지
  않았습니다. 남아 있는 것: 시뮬레이터 BYOA1130P1-iPad
  (`101C5741-B4CD-4A5A-862D-384638FE503C`), DerivedData
  `/Volumes/QUEHDR1125/dd-byoa1130`, 심볼릭 링크
  `.claude/worktrees/finalier-kit`. 로그와 xcresult는 이 폴더에 있습니다.

## 5. 남은 게이트

1. **`ContentView` 한 줄**: `EditorCanvasView(...)`의
   `onDeleteTranslationLocalModel:` 다음에
   `externalAIProjectURL: model.loadedAISSProjectURL,` 추가. 그 전까지 앱에서
   프로젝트별 허용 토글은 비활성.
2. **화면 확인 안 함**: 시뮬레이터 화면 접근 허가 요청에 응답이 없어 연결 섹션의
   배치·문구·키 입력·토글을 눈으로 확인하지 못함. 동작은 코디네이터 테스트로만 확인.
3. **Release 빌드 안 함**: `#if DEBUG` 분기의 Release 컴파일과 메인 스택 게이트
   (`check_release_stack.sh`)는 업로드 전에 필요.
4. **대표님 확인**: 실제 Claude API 키로 연결 확인(실제 네트워크 호출은 한 번도 하지
   않음), iPad·iPhone 두 기기의 iCloud 키체인 동기화, 실기기 UI. 앱 삭제 후에도 키가
   Keychain에 남는 점은 개인정보 안내에 반영 필요.
5. **App Review·출시 배치**: 승인, 개인정보 답변, privacy manifest, 심사 노트, Help,
   지원 문서, 공급자 보존·학습 조건 확인. AI 탭은 대표님 결정(2026-11-30)에 따라
   이 자료를 갖춘 출시 배치에서 열며, 그 전에는 열지 않음.
6. **`docs/planning_queue/test.md`**: 매니저의 미커밋 파일이라 수정하지 않음. 위 1~4를
   병합 때 옮겨 적어야 함.
7. Phase 2 이후(자막 전송, 전송 요약 확인, 중계)는 범위 밖.
