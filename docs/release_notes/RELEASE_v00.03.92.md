# Taption 00.03.92 (401)

- Release app version: `00.03.92`
- Document version: `00.03.92-ios`
- App build number: `401`
- Candidate source: the delivered 400 source plus this packaging-only build-number cut and documentation update; no app feature change.

## FINALiER 변경 사항

- BOKKI BYOA 공용 SDK를 원격 `1.0.0-rc.6` 버전과 정확한 리비전으로 고정했습니다.
- 의존성 목록과 그래프가 형제 저장소 없이 같은 원격 패키지 구성을 읽도록 갱신했습니다.
- 릴리스 스택 검사가 외장 볼륨의 전용 시뮬레이터 세트를 사용할 수 있게 했습니다.
- iOS 배포 아카이브에서 앱 대상만 Apple Distribution 인증서를 선택하도록 수정했습니다.
- 기존 사용자 승인, 제품별 권한 및 선택 클립 미리보기 기본 비활성 정책을 유지합니다.

## Evidence status

Remote tag and SwiftPM pin resolve to `fe08c2fc8e790b39c65397a39771f3d3676061f7`.
Dependency catalog tests (12), graph tests (6), documentation, version and
sensitive-content checks passed before the prior cut. The 399 app and UI-test
runner builds and named 896 KB Release stack test passed on the external
simulator. Its archive failed at signing; no IPA or upload was produced.
The 400 Release app build and named 896 KB stack UI test passed (1 test, 0
failures). The archive and IPA readback passed, and Apple reported a VALID
TestFlight delivery (`ios/Reports/TestFlight/00.03.92-400.json`). The full unit
suite was not run. Authenticated product issuer, Pickle/Keyring approval and
physical behavior are separate unverified gates.
Build 401 is a packaging-only follow-up requested after 400 delivery. Its
preflight passed; the 896 KB Release stack gate executed the named UI test
once with 0 failures. The archive and IPA readback both reported 00.03.92
(401), and the archived app carried the production App Attest entitlement.
Apple reported build and import status VALID; the delivery receipt is
`ios/Reports/TestFlight/00.03.92-401.json`. No physical install, full unit
suite, authenticated BYOA workflow or App Review submission was performed.
