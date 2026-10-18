# Taption 00.03.42 (347)

- Release app version: `00.03.42`
- Document version: `00.03.42-ios`
- App build number: `347`
- Request: 대표님 지시(2026-10-19) "다 진행". 346 위에 최근 기록 정리(REC019: 열 수 없는 최근 행 제거)와 Avatars·huggingface 폴더를 Files에서 숨김(HIDE019: Application Support로 이동 마이그레이션)을 더한 TestFlight 후보. 342–346은 테스트 대상에서 제외하고 347을 쓴다.
- Candidate source: 커밋된 `main` HEAD(버전 컷 커밋). 이후 소스 변경은 다음 컷에서만 새 라벨을 얻는다.

## Changes

- 공개 이름 FINALiER, 아이콘 전용 하단 메뉴(설명 캡션·툴팁 제거), 글꼴 위계·간격·WCAG 대비 통일(UXD015H), 접근성 라벨·동작(CMP-023).
- `.finalier` 원자 프로젝트 패키지 단일 정본(PKG015F504): iCloud 미다운로드 보호, 세대 스냅샷, 재연결/통합, 이름 변경 식별자 유지(REVIEW018 A1–A8).
- 자막 작업 대기열: 메모리/발열 일시정지 자동 재개, 완료 항목 100% 편집·생성 중 항목 잠금, 접힌 헤더 진행률, 모음 열기 제거(QUE018).
- 발열 사다리: 경고 단계 전속력, `.critical`에서만 성능 저하, 멈춤은 최후 수단(THM018).
- 찾기/바꾸기·텍스트 정리·대본/QC 내보내기·WebVTT 가져오기·용어집(CMP015C), 전환 효과 13종(TRN015D), 컷 검출 6단계(CUT015E), 한국어 OS 맞춤법 사전.
- 도움말 90단계 가이드는 출시 게이트로 공개 빌드에서 숨김(26/90 캡처, HLP015G503 후속).
- 큐 자막 영상 출력이 프로젝트 저장 스타일과 편집기 기준폭을 사용하고, 큐 실행 중 앱을 떠나도 첫 출력 시점의 창 기준폭을 모든 항목에 재사용(SUB018/SUB2).
- 자막 작업 대기열 출력: 한 번의 실행에서 Files 폴더를 한 번만 고른다(이후 파일 출력은 같은 폴더 재사용).
- 최근 프로젝트는 지금 열 수 있는 행만 표시(시작·활성화·목록 표시 때 검증, 파일은 지우지 않음).
- `Avatars`·`huggingface` 폴더가 Files 앱에서 사라지고 앱 전용 영역으로 이동(이동만, 충돌은 비공개 보관, 실패 시 재시도).
- Debug 실기기 실행 크래시(메인 스택 1MB) 수정(CRH016L341).

## Evidence status

- 소스/단위: 전체 회귀 r3(`ios/Reports/UXD015H/full/r3.xcresult`) 결과: 8642 중 8592 통과·13 실패·37 건너뜀. 실패 13건은 기준선 큐 테스트 6·부하 플레이크 6·기준선 1로 신규 제품 실패 없음.
- 빌드·아카이브·업로드·설치·readback은 `ios/Reports/REL018/result.md`(342)와 `ios/Reports/REL018/result.md`의 347 절에 각각 별개 사실로 기록한다.

## Candidate-specific unproved gates

- 실기기 데이터 이동(Avatars/huggingface)은 시뮬레이터 단위 테스트만 통과했고 실제 iPad 데이터 이동은 설치 후 확인 필요.

- 실기기: 발열 `.critical` 거동, 메모리 경고 자동 재개, VoiceOver·Switch Control, 하드웨어 키보드·Pencil, iCloud 플레이스홀더 동작, XCUITest 스모크(하네스 수정 후 재실행 필요).
- 구형 `.aissproj`/네이티브 FCPXML 프로젝트는 열리지 않는다(구형 호환 없음, 대표님 결정). 기존 구형 그룹 프로젝트는 대표님이 iPad에서 삭제함.
- 도움말 가이드 캡처 64단계 미완(공개 빌드 숨김).
