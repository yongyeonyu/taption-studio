DEX_REVIEW_READY
역할: 한결
범위: LumaProjectExport memory-risk review
읽은 파일:
- [LumaProjectExport.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Beta/Export/LumaProjectExport.swift)
- [ContentViewModel+ExportThirdParty.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Beta/ContentViewModel+ExportThirdParty.swift)
- [ProductManager.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Monetization/ProductManager.swift)
- [FeatureAccessResolver.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Monetization/FeatureAccessResolver.swift)

결론:
Luma `.lfpackage` 생성 시 거대 비디오 원본을 통째로 RAM에 로드하고, 압축 데이터를 다시 RAM에 중복 할당하는 in-memory ZIP 생성 경로의 OOM 크래시 위험 분석 및 release1 gating 구조 진단 보고서입니다.

findings:
1. **Luma .lfpackage 생성 시 In-Memory ZIP Allocation Spike**:
   - `LumaProjectExport.swift` 246라인에서 `let videoData = try Data(contentsOf: sourceVideoURL, options: .mappedIfSafe)`를 호출하여 원본 비디오를 풀 로드합니다.
   - `StoreZipCreator.createZip(entries: [archiveEntry, videoEntry])`를 실행하여 RAM 메모리 공간에 압축 파일 바이너리 전체를 표현하는 `packageData: Data`를 중복 할당하여 조립합니다.
   - 결과적으로 대용량 비디오 에셋(수백 MB 이상) 패키징 시 원본 비디오 크기의 2.5배에 달하는 메모리 피크(allocation spike)가 즉각 발생하여 iOS 시스템에 의해 OOM(Out of Memory) 강제 크래시를 유발할 잠재적 위험이 큽니다.
2. **Release1 Gating Boundary 진단**:
   - `ProductManager.swift` 및 `FeatureAccessResolver.swift`에 의해, 상용 릴리즈 모드(`surfaceMode == .release`)일 경우 `.lumaTools` 및 `.finalCutProjectExport`는 visible이 `false`로 제한되어 UI 및 기능적으로 완전히 `.hidden` 격리되어 있습니다.
   - 1차 출시 릴리즈본에서는 오염이나 오출시 걱정 없이 안전하게 보류 상태가 유지됩니다.
3. **테스트 및 문서에 기록할 최적화 Seam**:
   - **Unit Test 제안**: 모의 에셋 패키징 시 메모리 점유율을 모니터링하여 OOM 임계값을 검증하는 `MemoryAllocationXCTest` 도입.
   - **개발 문서 제안**: 향후 Luma/FCPXML 내보내기 기능을 beta에서 release로 이관하여 재개하기 전, in-memory `Data` ZIP 조립을 **File-based streaming zip writer**로 리팩토링하는 최적화 패치를 필수 선행 조건(Prerequisite)으로 명시.

defer:
- StoreZipCreator를 대체할 스트리밍 기반 서드파티 라이브러리 브릿징 및 memory mapping 최적화 세부 구현은 Luma/FCPXML 재오픈 시점인 post-release 로드맵으로 이관(defer).

덱스 확인 포인트:
- 1차 공개 출시본에는 해당 기능들이 `.hidden`으로 처리되어 사용 가능성이 없으나, 향후 Beta 해제 시점에 대비해 `ZipArchive` 등을 활용하여 파일 디스크립터 스트림 단위로 비디오 청크를 복사/압축해 내려가는 File-based zip streaming 리팩토링 설계 필요성을 검토해 주십시오.
