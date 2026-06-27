DEX_REVIEW_READY
역할: 서린 (QA & Compatibility Engineer)
범위: AV1 transcode completion contract (same-folder renamed output 추가 계약 및 lesson_n_learned 반영 포인트)
읽은 파일:
- [ContentViewModel+AV1Transcoding.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+AV1Transcoding.swift)
- [ContentViewModel+MediaOpen.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift)

결론:
AV1 트랜스코딩 완료 후 원본과 동일한 폴더에 HEVC로 명명된 파일(`{OriginalName}_HEVC.mp4`)을 보존하는 계약은 파일 입출력 샌드박스 보안 스코프 및 PHAsset 소스 예외 분기 정책이 함께 뒷받침되어야 안전합니다. 트랜스코딩 작업 자체는 앱 전용 임시 디렉토리(`TaptionTemporaryWorkspace/VideoCompatibility`)에서 안정적으로 마친 후, 성공 시점에 비동기로 same-folder 복사를 트리거하는 방식이 트랜스코딩 엔진의 컴파일 및 실행 안정성을 보장하기에 가장 적합합니다.

findings:
1. **iOS 샌드박스 폴더 쓰기 권한 제한 (Security Scoped Directory Restriction)**
   - `UIDocumentPickerViewController` 또는 파일 공유 등으로 유입된 `sourceURL`은 개별 파일 자체에 대해서만 읽기 권한이 보안 스코프(`startAccessingSecurityScopedResource`)로 제공됩니다.
   - 따라서 부모 디렉토리(`sourceURL.deletingLastPathComponent()`)에 새로운 output 파일을 작성하거나 복사하려 할 때, 디렉토리 자체에 대한 쓰기 권한이 없어 `Permission Denied` 에러가 날 가능성이 매우 높습니다.
   - **대책**: 폴더 쓰기 실패 시 에러를 던져 전체 프로세스를 중단하지 말고, 복사 실패 예외를 부드럽게 catch하여 사용자 경고(UI Banner)로 알리되, 세션 자체는 임시 컨테이너 영역에 생성된 트랜스코딩본으로 무사히 구동 및 편집을 진행할 수 있어야 합니다.

2. **Photo Library Asset (PHAsset) 예외 분기**
   - 사용자가 Photo Library(`prompt.photoAsset`)에서 가져온 소스는 `sourceURL`이 로컬 물리 파일 경로가 아니거나 임시 경로이므로 same-folder 개념을 적용할 수 없습니다.
   - 따라서 `prompt.sourceURL`이 유효한 file scheme URL인 경우에만 same-folder 복사 계약을 조건부 적용해야 합니다.

3. **이름 중복 방지 및 덮어쓰기 정책 (Collision Risk)**
   - 동일한 폴더에 이미 `{OriginalName}_HEVC.mp4` 파일이 존재할 수 있습니다. 덮어쓰기 여부를 묻는 팝업을 띄우거나, 넘버링 접사(ex: `_HEVC_1.mp4`)를 붙여 저장하는 파일 네이밍 로직이 필요합니다.

4. **lesson_n_learned 반영 포인트**
   - **보안 스코프 라이프사이클**: `sourceURL`에 접근할 때 `startAccessingSecurityScopedResource()` 및 `stopAccessingSecurityScopedResource()` 페어가 예외 발생 시(try-catch 블록 내)에도 무조건 defer에서 실행되어야 파일 리소스가 잠기는 현상을 방지합니다.
   - **임시 파일 정리 규칙**: 트랜스코딩 취소(`cancelAV1TranscodingActive()`) 또는 실패 시, `activeAV1TranscodeOutputURL` 파일이 파일시스템에 좀비 파일로 남지 않도록 완벽히 삭제(`removeItem(at:)`) 처리해야 합니다.

defer:
- 샌드박스 외부 폴더에 쓰기를 시도하기 위한 `UIDocumentPickerViewController` 폴더 권한 획득 플로우는 이번 구조적 분석 스코프에서 제외합니다.

덱스 확인 포인트:
- **복사 프로세스 흐름**: 트랜스코딩 출력을 곧바로 원본 폴더로 타겟팅하면 쓰기 권한 부족 시 AVAssetExportSession 자체가 즉시 에러(-11838 등)로 중단됩니다. 따라서 **Temp Export -> Post-Copy -> Fail-Safe Fallback** 순서의 3단계 실행 계약 준수를 권장합니다.
