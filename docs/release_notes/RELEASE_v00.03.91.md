# Taption 00.03.91 (399)

- Release app version: `00.03.91`
- Document version: `00.03.91-ios`
- App build number: `399`
- Candidate source: `afb2dfed6` plus the version cuts and external simulator gate.

## FINALiER 변경 사항

- BOKKI BYOA 공용 SDK를 원격 `1.0.0-rc.6` 버전과 정확한 리비전으로 고정했습니다.
- 의존성 목록과 그래프가 형제 저장소 없이 같은 원격 패키지 구성을 읽도록 갱신했습니다.
- 릴리스 스택 검사가 외장 볼륨의 전용 시뮬레이터 세트를 사용할 수 있게 했습니다.
- 기존 사용자 승인, 제품별 권한 및 선택 클립 미리보기 기본 비활성 정책을 유지합니다.

## Evidence status

Remote tag and SwiftPM pin resolve to `fe08c2fc8e790b39c65397a39771f3d3676061f7`.
Dependency catalog tests (12), graph tests (6), documentation, version and
sensitive-content checks passed before the cut. The prior 398 preflight passed,
but no build or upload followed it. The 399 app build, Release stack gate,
archive, IPA readback, upload and Apple processing verdict remain pending.
Authenticated product issuer, Pickle/Keyring approval and physical behavior
are separate gates.
