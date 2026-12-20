# Taption 00.03.89 (397)

- Release app version: `00.03.89`
- Document version: `00.03.89-ios`
- App build number: `397`
- Candidate source: `6ee8cf7fe` plus the reviewed local changes.

## FINALiER 변경 사항

- BOKKI BYOA 연결 설정과 사용자 승인에 따른 도움말 실행을 연결했습니다.
- 선택 클립 미리보기 계약을 추가했습니다. 운영 권한 등록 후 활성화할 수 있습니다.
- 프로젝트 미디어 관리와 내보내기 상태 처리를 개선했습니다.
- 한국어 음성 인식 검토와 관련 설정을 보완했습니다.

## Evidence status

The 397 candidate was committed and pushed. Apple preflight passed, but the
release stack build stopped when external physical storage ran low. No archive
or TestFlight upload was produced in that attempt.

The subsequent rc.6 package change is not part of the 397 candidate source.
Xcode resolved its exact revision. App build, synthetic workflow execution,
device authentication and agent approvals remain separate gates. See
`ios/Reports/BYOR61220A/result.md` for the interrupted run.
