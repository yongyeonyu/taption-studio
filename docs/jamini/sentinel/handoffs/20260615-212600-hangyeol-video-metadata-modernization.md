DEX_REVIEW_READY
역할: 한결
범위: VideoFileMetadata AVFoundation metadata modernization
읽은 파일:
- [VideoFileMetadata.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/VideoFileMetadata.swift)

결론:
`VideoFileMetadata` 내의 AVFoundation deprecated 동기 API(`metadata(forFormat:)` 및 `AVMetadataItem` value 계열 프로퍼티)를 iOS 16+ 비동기 로드 API로 안전하게 마이그레이션하기 위한 리스크 분석 및 최적 Seam 설계 보고서입니다.

findings:
1. **AVMetadataItem Property Deprecations 및 마이그레이션 Seam**:
   - 383, 386, 724, 727, 730, 733, 737라인에서 `stringValue`, `numberValue`, `dateValue`, `dataValue`, `value` 동기 접근을 수행하고 있으며, 166라인의 `asset.metadata(forFormat:)` 또한 Deprecated 경고 대상입니다.
   - **해결 Seam**: 동기식 헬퍼인 `metadataTextValue(from:)`를 비동기식 `loadMetadataTextValue(from:) async`로 전환하고, `loadMetadata(forFormat:)`을 호출하도록 수정합니다. 이 헬퍼의 하위 메타데이터 추출 함수들(`recordedDateLabel`, `cameraSummary`, `locationSummary`, `sourceTimecode`) 역시 async 메서드로 일괄 마이그레이션이 필요합니다.
2. **Import Latency (수입 지연) 리스크**:
   - 수십~수백 개의 메타데이터 아이템을 개별적으로 비동기 `load()`하게 되면 I/O Hop Overhead에 의해 비디오 오픈(Import) 시 사용자가 느끼는 딜레이(레이턴시)가 증가할 수 있습니다.
   - **대책**: 전체 에셋 메타데이터를 일일이 로드하지 않고, `CreationDate`, `Location`, `Make/Model` 등 타깃 메타데이터 태그 식별자로 **1차 필터링된 최소한의 아이템 리스트에 대해서만 비동기 load()를 순차 수행**하도록 제한하여 오버헤드를 방지해야 합니다.
3. **Metadata Correctness (정확성) 리스크**:
   - `try? await item.load(.stringValue)` 등이 메타데이터 컨테이너 규격 차이로 인해 실패하고 `nil`을 리턴할 경우, 기존에 잘 동작하던 위치/카메라 메타데이터 파싱이 누락될 수 있습니다.
   - **대책**: stringValue가 실패할 경우 raw 객체를 가져오는 `load(.value)`를 최종 Fallback으로 매핑하여 로컬에서 String/Data 등으로 안전하게 타입 캐스팅해 복원하는 안전장치가 필수적입니다.

테스트 포인트:
- **MetadataParityTests**: 실제 다국어/카메라/GPS 태그를 품은 video fixture들을 대상으로 비동기 load 적용 전후의 `recordedDate`, `cameraSummary`, `locationSummary` 텍스트 출력이 글자 단위로 완벽하게 일치하는지 비교 검증하는 단위 테스트 작성.

defer:
- tmcd(Timecode) 트랙이 없는 일반 미디어에서의 startFrame 임의 보정 및 GPS 외 고도/속도 메타데이터 추가 분석은 post-release 로드맵으로 이관(defer).

덱스 확인 포인트:
- load details 비동기 전환 시 dynamic loop metadata mapping에 `load(.value)`와 `load(.stringValue)` 비동기 예외 처리를 선제 통합하는 제안 설계의 적절성을 확인해 주십시오.
