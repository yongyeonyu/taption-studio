DEX_REVIEW_READY
역할: 유진 (Editor workflow / Interaction clarity)
범위: ProjectBrowserView project metadata rows
읽은 파일:
- [SharedEditorHomeViews.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Common/SharedEditorHomeViews.swift)
- [RecentProjectStore.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Project/RecentProjectStore.swift)

결론:
Managed Project Browser의 리스트 아이템에 날짜, 비디오 사양, 자막 정보를 노출하는 변경은 사용자 편의성에 우수하지만, 1) UserDefaults 영속화 구조체(`RecentProjectEntry`)의 Decoder KeyNotFound 크래시(P0)를 방지하는 Optional 스키마 하향 호환성 보장, 2) 콤팩트 뷰포트 내 가로 너비 부족 시 텍스트 겹침/화살표 가림을 방지하기 위한 3행 배치 및 truncation 레이아웃 설계, 3) 비동기/Lazy 메타데이터 파싱을 통한 리스트 UI 메인 스레드 블로킹 방지가 준수되어야 합니다. 본 UI 패치 설계에 대해 Accept 판정을 내립니다.

findings:
### 1. 데이터 모델 하향 호환성 (Decoder Crash) 리스크 (P0)
- **Codable 스펙 보장:**
  - 최근 프로젝트 목록 정보는 [RecentProjectStore.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Project/RecentProjectStore.swift)에 의해 `UserDefaults`에 JSON 직렬화되어 저장됩니다.
  - 영상 정보(해상도, 재생 시간), 자막 개수 등의 정보를 `RecentProjectEntry` 내에 non-optional 필드로 추가할 경우, 기존 기기에 저장되어 있던 구버전 JSON 데이터를 불러오며 `keyNotFound` 디코딩 에러가 발생해 최근 프로젝트 목록이 리셋되거나 크래시가 유발됩니다.
  - **수정 제안:** 추가할 모든 메타데이터 프로퍼티는 반드시 **Optional(`?`)**로 정의하고, `decodeIfPresent` 및 DistantPast / Empty String / 0 등 안전한 디폴트값 Fallback을 보장해야 합니다.

### 2. 긴 텍스트 줄바꿈 및 UI Overflow 리스크 (UX)
- **콤팩트/가로 너비 부족 대응:**
  - iPad 멀티태스킹 Split View나 소형 뷰포트 환경에서, 긴 프로젝트명(`displayName`) 및 절대 경로(`folderDisplayName`)와 더불어 상세 메타데이터들이 HStack 일렬로 들어가면 정보가 뭉개지거나 chevron 화살표가 화면 밖으로 밀려납니다.
  - **수정 제안:**
    - 제목(1행), 경로(2행) 하위에 HStack 형태의 **3행 메타데이터 배지 그룹**(캘린더, 비디오 정보, 자막 정보)을 배치하여 레이아웃을 다단화합니다.
    - 배지 내의 텍스트들에는 `.lineLimit(1)` 및 `.truncationMode(.tail)`을 지정하고 최소 스케일 비율을 지정하여 겹침을 미연에 방지합니다.

### 3. 기존 Open/Import 파이프라인 보존 (UI Responsiveness)
- **Main Thread UI Freeze 방지:**
  - 브라우저를 열 때마다 `Documents/project/` 내부의 모든 `.aissproj` JSON 파일들을 전체 동기 파싱하여 메타데이터를 유도하면, 파일 수가 많아질 때 UI가 정지(freezing)됩니다.
  - `RecentProjectEntry` 내부의 캐시된 메타데이터를 우선 보여주거나, 리스트 스캔 시에는 가볍게 Date/Name만 획득하고 상세 정보는 lazy 로딩하는 비동기 바인딩 처리가 요구됩니다.
  - 우측 상단 `Import Project File` (`onImportProjectFile`) 액션 체인과의 독립성을 유지해야 합니다.

### 4. Hold/Accept 판단
- **판정:** **ACCEPT**
- Codable 호환 모델 및 3행 다단화 레이아웃이 보장된다면, 복잡한 프로젝트 자산을 관리하는 사용자 경험(UX) 관점에서 가독성을 대폭 끌어올려 주는 패치이므로 동의합니다.

defer:
- (없음)

덱스 확인 포인트:
1. `RecentProjectEntry`에 추가될 신규 속성들의 Codable 호환을 위한 유닛 테스트 작성 여부.
2. 메타데이터 3행 레이아웃이 적용되었을 때 태블릿 Portrait 모드 분할 화면에서의 시각적 마진 확보 여부.
