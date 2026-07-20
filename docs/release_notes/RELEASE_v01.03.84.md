# Taption 01.03.84 (416)

- Release app version: `01.03.84`
- Document version: `01.03.84-ios`
- App build number: `416`

## 변경 내용

- 자막 에디터의 노랑·빨강 경고 아이콘을 누르면 해당 행에 붙는 작은 경고 원인 팝오버를 표시합니다.
- 자막 시간 겹침이 포함된 경고 아이콘은 빨강, 일반 자막 품질 경고 아이콘은 노랑으로 구분합니다.
- 팝오버에 표시한 전체 경고 원인을 하단 상태 로그에도 `Subtitle N warning: ...` 형식으로 출력합니다.
- 진단 로그에는 자막 본문을 기록하지 않고 자막 ID, 표시 번호와 경고 개수만 기록합니다.
- 기존 `01.03.78...01.03.83`의 자동저장 컷 경계 내구성, 자막 겹침 방지/경고, 컷·자막 정렬, 키보드/마커 팝업, 빈 화면 문구와 자막 스타일 위치 hotfix를 유지합니다.

## 검증

- 경고 팝오버·하단 상태 로그 focused test `11/11 PASS`
- `git diff --check` PASS
- generic iOS build PASS
- 연결된 iPad/iPhone device build/install/launch/readback 예정

## 남은 수동 확인

- iPad와 iPhone에서 노랑·빨강 경고 아이콘을 눌렀을 때 작은 팝오버와 하단 상태 로그가 함께 표시되는지 확인
- 누적된 자막 스타일 위치, 키보드 종료, 컷 정렬 및 자동저장 동작의 owner-visible 재확인
