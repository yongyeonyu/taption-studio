# Taption 00.03.36 (340)

- Release app version: `00.03.36`
- Document version: `00.03.36-ios`
- App build number: `340`
- Request: `BRD015N502`, `QUA015A`, `UIS015B`, `HLP015G503`, `PKG015F504`, `TRN015D`, `CUT015E`. 대표님 요청(2026-10-16)에 따른 iPad 중간 설치용 개발 빌드이며 TestFlight 업로드와 공개 후보가 아니다.
- Candidate source: 이 빌드는 커밋된 `main`(커밋 직전 HEAD는 설치 기록의 `git rev-parse` 값) 위에 진행 중인 작업 트리 변경을 포함한다. 안정 후보가 아니며 이후 소스 변경은 다음 컷에서만 새 라벨을 얻는다.

## Changes

- 앱 공개 이름 FINALiER 적용(표시 이름·권한 문구·실행 화면·문구). 번들 ID·iCloud 컨테이너·모듈명은 유지.
- 새 도움말 가이드(90단계 골격, 키보드 장 파일럿)와 감사에서 확인된 문구·동작 불일치 수정, 공용 컨트롤로 UI 스타일 통일 일부.
- 진행 중 작업(`.finalier` 패키지 연결, 전환 효과 확장, 컷 검출 단계 재설계)은 완료 여부가 작업별 보고에 따른다.

## Evidence status

- 이 중간 빌드의 빌드·설치·버전 readback은 설치 기록(`handoff/`)에 별도로 남긴다. 실제 동작·손가락 조작 확인은 하지 않았다.

## Candidate-specific unproved gates

- 진행 중 작업의 단위 검사와 시뮬레이터 확인은 `test.md`와 각 `ios/Reports/` 보고서에 있으며 실기기 동작은 미입증이다.
- 이전 `.aissproj`/네이티브 FCPXML 프로젝트는 새 형식에서 열리지 않을 수 있다(구형 호환 없음, 대표님 결정).
