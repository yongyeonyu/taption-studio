# Taption 01.03.81 (413)

- Release app version: `01.03.81`
- Document version: `01.03.81-ios`
- App build number: `413`

## 변경 내용

- 소프트 키보드가 표시된 마커 메모 편집 모드에서 팝업 전체가 키보드 위의 사용 가능 영역 안에 유지되도록 위치와 최대 높이를 조정했습니다.
- 같은 자막 내부의 연속 반복 문구와 바로 이웃한 동일 자막을 편집 실수 경고로 추가했습니다.
- 괄호/대괄호/중괄호 사용, 한 줄의 복수 화자 대시, 여러 줄 화자 대시 형식 불일치를 경고합니다.
- 실제 Canvas 자막 렌더러의 해상도·글꼴·출력 폭을 사용해 물리적으로 두 줄 이상 감기는 자막을 경고합니다.
- Whisper 저신뢰 행을 경고하고, 해당 행에서만 `UITextChecker` 맞춤법 의심 단어를 추가 사유로 표시합니다.
- 자동 자막 완료, 명시적 프로젝트 저장, 수동 검사에서 지원 기기의 Foundation Models로 저신뢰 자막의 인식 오류 가능성을 보조 검토합니다.
- 자막 행의 경고 삼각형을 누르면 한 개 이상의 경고 사유를 번호 목록으로 확인할 수 있습니다.

## 검증

- 자막 반복/인접 중복/괄호/화자 대시 규칙 focused tests
- 실제 Canvas CoreText 물리 줄 수 focused test
- 마커 메모 키보드 회피 focused tests
- generic iOS build
- 연결된 iPad device build/install/launch 및 설치 버전 readback

## 남은 수동 확인

- 실제 프로젝트에서 경고 삼각형과 사유 목록의 가독성
- 소프트 키보드가 표시된 상태에서 마커 메모 팝업의 최종 위치
- Foundation Models 사용 가능/불가 기기에서의 보조 검토 동작
