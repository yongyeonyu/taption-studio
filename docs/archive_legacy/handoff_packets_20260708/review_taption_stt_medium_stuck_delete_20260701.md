DEX_REVIEW_READY
역할: 서린 (QA Specialist)
범위: STT Medium 모델 캐시 이동 후 미삭제(stuck) 부분 아티팩트 및 삭제/설치 상태 로직 정밀 검토

## 1. 좁은 작업 범위
- **목표**: Whisper STT 모델 저장소가 신규 중첩 경로 구조(`Documents/WhisperModels/Menu/models/<repo>/<variant>`)로 변경된 후, 모델 삭제(`Delete`) 및 부분 다운로드 정리(`Cleanup`) 실행 시 디바이스 상에 잔류할 수 있는 미삭제 부분 아티팩트(stuck artifacts) 문제를 진단하고 개선책을 제시합니다.
- **분석 파일**:
  - [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift)
- **코드 수정 여부**: 코드 수정 없음 (No code edits).

## 2. 읽은 파일
- [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift)

## 3. 결론
- **판단**: **수정채택 (Adopt with modifications)**
- **주요 원인**: 모델 디렉토리가 중첩 구조로 이동함에 따라 개별 `<variant>` 폴더는 지워지나 상위 계층인 `<repo_name>` 및 `<repo_owner>` 빈 디렉토리들이 삭제 대상에서 누락되어 잔류합니다. 또한 마이그레이션 실패 시의 레거시 찌꺼기 폴더나, 토큰 기반 삭제 필터가 감지하지 못하는 시스템 임시 파일(`CFNetworkDownload_*.tmp` 등)이 클리닝 과정에서 방치되고 있습니다.

## 4. 상세 분석 결과 및 사각지대 (Findings & Gaps)

### 4.1 상위 빈 디렉토리 방치 (Lingering Empty Parent Folders)
- `whisperMenuModelDirectoryURL` 메서드는 다음과 같이 중첩 디렉토리 경로를 생성합니다:
  ```
  baseURL/models/<repo_owner>/<repo_name>/<variant>
  (예: Documents/WhisperModels/Menu/models/argmaxinc/whisperkit-coreml/openai_whisper-medium)
  ```
- `performWhisperMenuModelDelete`에서 모델 삭제 시 `deleteURL`로 잡히는 최종 자식 디렉토리(`<variant>`)만 `fileManager.removeItem(at:)`으로 제거됩니다.
- 이로 인해 그 위의 부모 폴더인 `<repo_name>/` (예: `whisperkit-coreml`) 및 `<repo_owner>/` (예: `argmaxinc`)은 하위 내용물이 없어졌음에도 불구하고 비어있는 상태로 디스크상에 계속 유지되어 partial artifact로 남게 됩니다.

### 4.2 마이그레이션 실패 시의 잔재 (Orphaned Legacy Files on Failed Migration)
- `migrateLegacyWhisperMenuModelIfNeeded`는 기존 플랫 구조(`legacyURL`)에 존재하던 완전한 모델을 신규 중첩 구조(`modelURL`)로 `moveItem`을 통해 이동시킵니다.
- 만약 이동(Move)이 모종의 쓰기 권한이나 파일 시스템 제약으로 실패하여 `catch` 블록으로 빠지면, `copyItem`을 통해 수동 복사를 시도합니다.
- 복사 시도 이후에 기존 `legacyURL` 폴더와 불완전하게 쓰인 신규 `modelURL` 폴더의 잔여 임시 파일들이 제대로 와이프아웃되지 않고 병존할 경우, 동일한 대용량 모델 파일이 중복 저장되어 디스크 용량 오버헤드가 발생합니다.

### 4.3 임시 다운로드 파일의 사각지대 (CFNetwork Temporary Files Leak)
- 다운로드 도중 생성되는 `CFNetworkDownload_XXXX.tmp` 형태의 다운로드 캐시 또는 시스템 생성 파일들은 파일명에 모델 고유 토큰(예: `openaiwhispermedium`, `mediummultilingual` 등)을 가지지 않습니다.
- 따라서 토큰 포함 여부로 매칭 대상을 판별하는 `whisperMenuModelDeleteCandidateMatches` 및 `whisperMenuModelDeleteCandidateMatchesPath` 필터 구조에서는 이 임시 파일들이 완전히 누락되어 영구히 방치됩니다.

### 4.4 `cleanupWhisperMenuPartialDownload` 정리 범위의 비대칭성
- 다운로드 중단 시 실행되는 `cleanupWhisperMenuPartialDownload`는 오직 `Self.whisperMenuModelDirectoryURL` 단 한 군데의 디렉토리만 직접 삭제 시도합니다.
- 이에 반해 완전 삭제 기능인 `performWhisperMenuModelDelete`는 `whisperMenuModelDeleteCandidateURLs`를 사용해 레거시 베이스 경로 및 토큰 기반 매칭 경로를 통째로 훑어 지우도록 되어 있습니다.
- 결과적으로, 다운로드 중단에 따른 정리 단계에서는 토큰 매칭을 활용한 넓은 범위의 임시 찌꺼기 폴더 클리닝 혜택을 받지 못합니다.

## 5. Defer (보류 사항)
- OS 수준의 낮은 저장공간 확보 경고(low-disk-space warning) 시점에 수동으로 클리닝을 가속 호출하는 트리거 로직 설계는 현 파일 범위 분석에서 제외하여 이월합니다.

## 6. 덱스 확인 포인트
- 모델 삭제 루프가 종료되는 시점에 부모 디렉토리가 비어 있는지 검사하여 역순으로 빈 상위 폴더를 청소해 주는 **Recursive Empty Directory Cleaner** 도입을 검토하십시오.
- `cleanupWhisperMenuPartialDownload` 시점에도 단순 특정 단일 디렉토리 삭제 외에 `whisperMenuModelDeleteCandidateURLs`를 일부 수정 적용하여, 다운로드 시도 중 주변부에 남았을 수 있는 파생 잔재를 완벽히 걷어낼 수 있게 보완해 주시기 바랍니다.
