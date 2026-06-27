DEX_REVIEW_READY
역할: 서린 (QA / false confidence / fixture truth)
범위: localization / help / settings wording QA
읽은 파일:
- [ios/Taption/Core/Common/Utilities/AppUILocalization.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Utilities/AppUILocalization.swift)
- [ios/Taption/Core/Common/Help/HelpContent.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Help/HelpContent.swift)
- [ios/Taption/Core/Common/Help/HelpLanguage.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Help/HelpLanguage.swift)
- [ios/Taption/UI/Release/Components/Help/HelpScreenView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/Components/Help/HelpScreenView.swift)
- [ios/Taption/ContentView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/ContentView.swift)

결론:
Taption 다국어화 시스템의 번역 품질 및 즉각 적용(Immediate Language Apply) 정책을 QA 관점에서 검토한 결과, **SwiftUI의 Sheet/Cover 뷰 계층 분리에 따른 환경 변수 전파 누락 결함**과 **도움말-언어 리소스 간 정적 ID 동기화 분리에 따른 번역 누락 위험(False-Confidence Risk)**이 다수 노출되었습니다. 이를 극복하기 위한 세부 QA 체크리스트를 제안합니다.

findings:
1. **SwiftUI Sheet/Cover 뷰 계층의 다국어 갱신 누락 (Immediate Apply 실패)**
   - `ContentView.swift`의 `mainNavigationStack` (187라인)에만 `.environment(\.appUILocalization, appUILocalization)`이 적용되어 있습니다.
   - SwiftUI의 특성 상, 최상단 `body` (297라인)의 `.sheet` 및 `.fullScreenCover` (예: `projectBrowserSheet`, `helpScreenCover` 등) 내부 뷰 계층으로는 부모의 `.environment`가 상속되지 않습니다.
   - 따라서 사용자가 설정에서 음성 입력 언어를 바꾸더라도, 시트/팝업 뷰 안에 표시되는 다국어 텍스트들은 즉시 번역되지 않고 기존 언어(혹은 기본 영어)로 굳어지는 결함이 발생합니다.
   - **체크리스트 & 수정방향**: `projectBrowserSheet` 및 `.sheet` 수식어 내부에도 명시적으로 `.environment(\.appUILocalization, appUILocalization)` 주입이 누락되었는지 확인하고 보강해야 합니다.

2. **도움말과 HelpLanguage.swift 간 정적 ID 매핑 붕괴 리스크**
   - `HelpContent.swift`에 정의된 `HelpTopic` 배열과 `HelpLanguage.swift` 내부에 하드코딩된 다국어 Summary/Description 간에 `topicID`와 `slideID` 매칭에 의존하고 있습니다.
   - 만약 새로운 도움말 항목이나 슬라이드가 추가/삭제될 때, `HelpLanguage.swift`에 정의된 거대한 switch-case 내의 키값들이 함께 동기화되지 않는다면 번역 누락 및 이전 텍스트 덮어씌우기 현상이 조용히 방치(Silent bug)될 수 있습니다.
   - **체크리스트 & 수정방향**: 도움말 데이터 구조를 `HelpContent.swift` 한 곳으로 통합하거나, Notion 동기화 스크립트(`sync_notion_help.py`) 빌드 타임 가드에서 정적 키 일치 정합성 테스트를 반드시 통과시키도록 설계해야 합니다.

3. **7개 비영어권 언어의 Fallback 번역 부재 (UX 결함)**
   - `HelpLanguage.swift`는 `english` 와 `korean` 외에 7개 다국어(일본어, 프랑스어 등)를 선언하고 있으나, `immediateSummary` 등 fallback용 정적 텍스트는 영어를 제외하면 매핑이 비어 있습니다.
   - 기기가 오프라인이거나 Apple `TranslationSession`이 통신 문제로 번역에 실패하는 경우, 비영어권 다국어 선택 유저에게 번역 캐시 로딩 전까지 원본 한국어 텍스트가 여과 없이 그대로 노출되는 취약점이 있습니다.
   - **체크리스트 & 수정방향**: 런타임 번역 실패 시 다국어 번역의 최종 Fallback은 한국어가 아닌 기본 영어(`HelpLanguage.english`) 데이터로 강제 리턴되도록 폴백 정책을 전환해야 합니다.

4. **Dynamic String 치환자 가독성 및 정합성 위반**
   - `AppUILocalization.text(_:replacements:)`에서 플레이스홀더 `{count}`, `{filename}` 등을 번역된 딕셔너리에서 찾아 대입합니다.
   - 만약 번역 리소스 `Localizable.strings`에서 번역가에 의해 `{count}`가 `{개수}` 또는 `{파일명}` 등으로 한글화 번역되어 기록될 경우, 대치자가 일치하지 않아 플레이스홀더 껍데기가 사용자 화면에 생짜로 인쇄되는 리스크가 있습니다.
   - **체크리스트 & 수정방향**: 번역 키 내부의 플레이스홀더 명칭은 반드시 영문 소문자 형태(e.g., `{count}`, `{filename}`)로 고정하고, 번역 딕셔너리 정적 검사 단위 테스트(`AppUIStringsTests`)에서 템플릿 치환이 완료되지 않은 중괄호 기호(`{`, `}`)가 결과 텍스트에 남아있는지 검사하는 Assert 로직을 구축해야 합니다.

defer:
- 다국어 번역 완료 후 디스크 및 메모리에 적재되는 인메모리 번역 캐시 `translatedTopicCache` 의 persistent 덤프 클린업 수명 주기는, 전체 도움말 뷰 세션이 닫힐 때 혹은 앱 디스크 청소 트리거가 일어날 때 clear() 시퀀스에 같이 묶어서 정리하도록 유예합니다.

덱스 확인 포인트:
- **모달/시트 환경값 개별 주입**: `ContentView.swift` 내의 모든 모달/시트(fullScreenCover)에 개별적으로 `.environment(\.appUILocalization, appUILocalization)` 주입 패치를 적용할지 여부.
- **플레이스홀더 정적 유효성 보증**: 정적 Localizable 리소스 내의 플레이스홀더 강제 ASCII 검사 룰 및 템플릿 유출 방지 단위 테스트 코드 도입 여부.
