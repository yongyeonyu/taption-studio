# RELEASE v01.02.90

Release app version: `01.02.90`
Document version: `01.02.90-ios`
App build number: `322`

Status: `OWNER_BATCH6_CANDIDATE` / `NOT_UPLOADED`

Owner 6-item batch (2026-07-16 지시) — 프로젝트 rename UX, 재생 하이라이트 제거,
글로벌 캔버스 마커 표시, 가위 토글, 검정 배경 팔레트 통일, 런치 정적 이미지 제거.

## 변경
1. **Rename: Enter 적용 + Cancel/OK** — alert TextField에 `.onSubmit(applyRename)`
   (return키가 닫기만 하던 버그 수정), 확인 버튼 "Rename"→"OK".
2. **런치 정적 이미지 제거** — `UILaunchScreen`을 색상 전용으로. 낙하 애니메이션이
   첫 화면 (이중 로고 제거).
3. **재생 중 자막세그먼트 하이라이트 제거** — localized leaf의 `highlightPrimitives`가
   재생 중 빈 배열 반환. 일시정지 시 committed context가 플레이헤드 행 하이라이트
   복원(싱크 계약 유지). 비디오 오버레이 자막 텍스트 등 버스 소비자 4곳 무영향.
4. **글로벌 캔버스 마커 빨강 표시** — 무음레인 위 빈 밴드에 마커 프레임 위치마다
   3pt 빨간 틱. `TimelinePresentationContext.timelineMarkers`로 배선, Equatable 편입.
5. **가위 길게 누르면 컷 대상 토글** — 트랜스포트 가위 long-press가
   `playheadSliceAction` clip↔subtitle 플립(노랑↔파랑 틴트·기능 동시 전환).
   `VideoTransportButton.longPressToggle`(원샷) 신설 — 프레임버튼의 반복 스캔과 분리.
6. **완전 검정 배경 → 팔레트 통일** — 앱 루트/트랙패드 컬럼 2분기/줌 툴바/키보드
   편집바/홈 최근프로젝트/트랜스포트 필/도움말 3표면/특수터치 표면 2곳을
   `palette.appBackground`·`panelBackground`로 교체(화이트모드 자동 대응).
   비디오 레터박스·스크림·투명 히트타깃은 의도된 검정으로 유지.

## 검증 게이트 (Dex)
- Rename: 이름 변경 후 Enter → 목록 즉시 갱신; OK 버튼 동작 동일; Cancel 무변경.
- 재생 시 어떤 자막세그먼트도 하이라이트 없음, 일시정지 순간 플레이헤드 행 복원.
- 마커 추가/삭제 시 글로벌 캔버스 상단 빨간 틱 즉시 반영(undo 포함).
- 가위 0.4s 홀드 → 틴트 노랑↔파랑 전환 + 실제 컷 대상 전환(탭=컷 실행 그대로).
- 앱 전 표면에서 순검정 프레임 부재(비디오 레터박스 제외), 화이트모드 정상.
- 런치: 정적 로고 없이 배경색 → 낙하 애니메이션 시작.
