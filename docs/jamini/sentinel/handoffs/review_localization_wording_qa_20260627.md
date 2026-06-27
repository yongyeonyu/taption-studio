DEX_REVIEW_READY
역할: 서린 (QA / false confidence / fixture truth)
범위: localization / help / settings wording QA
읽은 파일:
- [ios/Taption/Core/Common/Utilities/AppUILocalization.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Utilities/AppUILocalization.swift)
- [ios/Taption/Core/Common/Utilities/AppUIStrings.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Utilities/AppUIStrings.swift)
- [ios/Taption/Core/Common/Help/HelpLanguage.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Help/HelpLanguage.swift)

결론:
설정 창에서 언어(한국어/영어)를 변경했을 때 앱 전체가 재기동 없이 즉각적으로 다국어 반영(Immediate Language Apply)되는지에 대한 **다국어 무결성 검증용 QA 체크리스트**를 정의하고 잠재적 오작동 포인트(Static String Caching)를 분석했습니다.

findings:
1. **런타임 즉시 다국어 반영의 잠재적 오작동 포인트 (False-Confidence Risk)**
   - **정적 문자열 캐싱 위험**: `AppUIStrings.swift` 에 static 상수로 하드코딩되어 한 번 선언된 채로 존재하는 고정 텍스트(예: `AppUIStrings.loadingVideoInfoMessage` 등)는 유저가 설정을 바꿨을 때 뷰 계층이 완전히 소거되고 다시 로드되기 전까지는 번역이 동적으로 갱신되지 않고 이전 언어 상태로 방치됩니다.
   - **도움말 캐싱 정합성**: `HelpLanguage.swift` 또는 static array 형태로 로드 시점에 메모리에 적재되어 있는 자막 편집 팁 데이터는 런타임 언어 스위칭 신호를 리슨하여 갱신하지 않으면 번역 미반영 리젝 사유가 됩니다.

2. **다국어 무결성 검증용 QA 체크리스트**
   - **Check 1: 에디터 하단 탭 메뉴 텍스트 리프레시**
     - 설정 창에서 '한국어' 선택 즉시, 팝업 뒤편 에디터 화면의 하단 메뉴 텍스트(Save -> 저장, Voice -> 음성 등)가 지연이나 화면 깜빡임 없이 즉각 한글로 반응 렌더링되는가?
   - **Check 2: 오디오 트랙 정보 상세 팝업 갱신**
     - 비디오 정보 팝업이 열려 있는 상태에서 다국어 전환 시, 팝업 테이블 내의 'Pixel Resolution', 'Chroma Subsampling' 등의 동적 문자열이 영문/국문으로 반응형 교체되는가?
   - **Check 3: 도움말(Help view) 캐시 강제 소거**
     - 도움말 센터 진입 후 런타임에 다국어 토글 시, 캐싱된 Static Array 헬프 아이템들이 동적 리프레시를 거쳐 다국어로 즉시 인덱싱되는가?
   - **Check 4: 텍스트 길이 오버플로우 검사 (Layout Constraint Break)**
     - 영어 단어(예: "Speech Recognition")가 한국어 번역("음성 자막 인식")으로 대체될 때, 텍스트 가로폭이 늘어나 버튼의 터치 타겟이 찌그러지거나 `...` 말줄임표로 잘려 나가는 레이아웃 파괴 현상이 없는가?

adopt_hold_suggestions:
- **Adopt (즉시 채택)**:
  - 다국어 스트링 반환부를 static constant 상수가 아닌 `computed property`(`static var`) 또는 SwiftUI 환경 변수 `@Environment(\.appUILocalization)` 바인딩 모델 구조로 전면 교체하여 런타임 반응형 동적 변경 보장.
- **Hold (보류)**:
  - 시스템 OS 언어 설정이 변경되었을 때 앱을 켜두고 있어도 노티피케이션을 리슨하여 즉시 앱 언어를 추종하게 하는 전체 OS 언어 동기화 작업은 post-v1으로 보류합니다.

덱스 확인 포인트:
- **다국어 폰트 크기 보정**: 한국어 폰트 렌더링 시 영어 폰트 대비 자간/행간이 좁아지는 시각적 부조화를 막기 위해, 국문 전환 시 dynamic font size metric을 미세 축소 스케일링할지 여부 결정 필요.
