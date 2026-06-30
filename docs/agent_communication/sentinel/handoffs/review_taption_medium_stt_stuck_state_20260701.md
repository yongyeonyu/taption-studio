DEX_REVIEW_READY
역할: 서린 (QA Specialist - STT Medium stuck state)
범위: STT Medium stuck delete/install state
읽은 파일:
- ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift
- ios/TaptionTests/UI/ContentViewModelTests.swift
결론:
Whisper Kit 모델이 저장되는 중첩 경로 구조에서 `.cache/huggingface/download/openai_whisper-medium` 등의 숨김 폴더(dot directory)는 `fileManager.enumerator`에서 `.skipsHiddenFiles` 옵션이 설정되어 있어 탐색 및 삭제에서 제외(escape)됨을 확인했습니다. 또한, 삭제 시 최하위 리프 디렉토리만 제거되고 빈 상위 부모 디렉토리가 잔류하여 부분 아티팩트가 남게 됩니다. 이를 해결하기 위해 숨김 폴더를 정리 후보에 포함하고 비어 있는 상위 폴더를 재귀적으로 삭제하는 로직 보완 및 이에 대응하는 테스트 코드 작성을 제안합니다.

findings:
1. **숨김 디렉토리(`.cache`) 삭제 누락 원인**:
   - `ContentViewModel+WhisperProgressiveRecognition.swift`의 `whisperMenuRecursiveDeleteCandidateURLs` 내에서 `fileManager.enumerator` 호출 시 `.skipsHiddenFiles` 옵션이 설정되어 있습니다. 이로 인해 `.cache`로 시작하는 디렉토리와 그 내부의 Hugging Face 다운로드 찌꺼기 파일들이 강제 삭제 로직을 우회하여 영구히 잔존하게 됩니다.
2. **잔류 아티팩트 분석**:
   - **빈 부모 폴더**: 모델의 최하위 variant 디렉토리는 삭제되지만 상위 계층인 `models/`, `<repo_owner>/`, `<repo_name>/` 디렉토리는 비어 있는 채로 여전히 유지됩니다.
   - **Sandbox 외부 캐시**: Hugging Face SDK가 `NSHomeDirectory()` 직하나 `Library/Caches`와 같이 scanned base URLs 외부 영역에 캐시를 생성할 경우, 탐색 영역에서 배제되어 삭제가 완전히 불가능합니다.
3. **최소 Proof / Test 추가 방안**:
   - `ContentViewModelTests.swift`에 숨김 디렉토리(`.cache`)와 빈 부모 폴더들의 생성 및 완벽한 삭제 여부를 정밀 검사하는 `testWhisperMenuDeleteCleansHiddenCacheAndEmptyParentDirs` 단위 테스트를 추가하여 오진(False Confidence) 리스크를 최소화합니다.

defer:
- OS 수준의 저장 공간 부족 알림(low-disk-space warning) 시점에서의 자동 클리닝 연동 설계는 보류하고 이후 마일스톤으로 이월합니다.

덱스 확인 포인트:
- `whisperMenuRecursiveDeleteCandidateURLs`에서 `.skipsHiddenFiles` 옵션을 제거하거나 `.cache` 디렉토리를 explicitly deletion candidates에 추가하십시오.
- 모델 삭제 후 상위 폴더가 비어 있을 경우 이를 역순으로 삭제해 주는 `pruneEmptyParentDirectories` 재귀 헬퍼의 연동을 검토하십시오.
