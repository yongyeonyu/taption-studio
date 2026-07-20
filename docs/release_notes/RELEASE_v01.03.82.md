# Taption 01.03.82 (414)

- Release app version: `01.03.82`
- Document version: `01.03.82-ios`
- App build number: `414`

## 변경 내용

- 영상 분석 완료 후 Undo/Redo로 타임라인이 단일 NLE 클립 상태가 되어도 영상이 로드된 프로젝트로 유지되도록 수정했습니다.
- 단일 NLE 클립 상태에서도 자동저장과 명시적 Save가 FCPXML 프로젝트를 정상 저장합니다.
- 기존 `01.03.81`의 마커 메모 키보드 회피와 자막 경고 강화 기능을 유지합니다.

## 검증

- 컷 분석 일괄 편집 Undo 후 단일 NLE 영상 상태 focused test
- 단일/다중 NLE 영상 로드 판정 focused test
- 단일 NLE 클립의 실제 임시 FCPXML 저장 focused test
- generic iOS build
- 연결된 iPad device build/install/launch 및 설치 버전 readback

## 남은 수동 확인

- 실제 프로젝트를 다시 열었을 때 저장된 34개 클립과 33개 컷 경계 표시
- 영상 분석 후 Undo/Redo 및 후속 자동저장 동작
