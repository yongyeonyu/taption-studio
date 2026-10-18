# Taption 00.03.39 (344)

- Release app version: `00.03.39`
- Document version: `00.03.39-ios`
- App build number: `344`
- Request: 대표님 지시(2026-10-18); 342 업로드 직후 SUB018(큐 자막 영상 글자 크기 1/2.8) 수정이 확인되어 343으로 재컷해 업로드했으나 343 아카이브가 자동 패키지 재해석으로 `Package.resolved` 핀과 다른 의존성(swift-collections 1.6.0→1.7.3, swift-asn1, swift-huggingface, swift-jinja)으로 빌드되어 provenance가 `-dirty`로 기록됨. 핀 고정(`-onlyUsePackageVersionsFromResolvedFile`)으로 344를 다시 컷한다. 342(큐 자막 크기 결함)·343(의존성 핀 불일치)은 테스트 대상에서 제외한다. "워크트리 클린 → 메인 커밋 푸시 → TestFlight 빌드 업 → iPad 다운로드". 공개 이름 FINALiER의 첫 TestFlight 후보.
- Candidate source: 커밋된 `main` HEAD(버전 컷 커밋). 이후 소스 변경은 다음 컷에서만 새 라벨을 얻는다.

## Changes

- 공개 이름 FINALiER, 아이콘 전용 하단 메뉴(설명 캡션·툴팁 제거), 글꼴 위계·간격·WCAG 대비 통일(UXD015H), 접근성 라벨·동작(CMP-023).
- `.finalier` 원자 프로젝트 패키지 단일 정본(PKG015F504): iCloud 미다운로드 보호, 세대 스냅샷, 재연결/통합, 이름 변경 식별자 유지(REVIEW018 A1–A8).
- 자막 작업 대기열: 메모리/발열 일시정지 자동 재개, 완료 항목 100% 편집·생성 중 항목 잠금, 접힌 헤더 진행률, 모음 열기 제거(QUE018).
- 발열 사다리: 경고 단계 전속력, `.critical`에서만 성능 저하, 멈춤은 최후 수단(THM018).
- 찾기/바꾸기·텍스트 정리·대본/QC 내보내기·WebVTT 가져오기·용어집(CMP015C), 전환 효과 13종(TRN015D), 컷 검출 6단계(CUT015E), 한국어 OS 맞춤법 사전.
- 도움말 90단계 가이드는 출시 게이트로 공개 빌드에서 숨김(26/90 캡처, HLP015G503 후속).
- 큐 자막 영상 출력이 프로젝트 저장 스타일과 편집기 기준폭을 사용해 편집기 출력과 같은 글자 크기(SUB018).
- Debug 실기기 실행 크래시(메인 스택 1MB) 수정(CRH016L341).

## Evidence status

- 소스/단위: 전체 회귀 r3(`ios/Reports/UXD015H/full/r3.xcresult`) 결과: 8642 중 8592 통과·13 실패·37 건너뜀. 실패 13건은 기준선 큐 테스트 6·부하 플레이크 6·기준선 1로 신규 제품 실패 없음.
- 빌드·아카이브·업로드·설치·readback은 `ios/Reports/REL018/result.md`(342)와 `ios/Reports/REL018/result.md`의 343/344 절에 각각 별개 사실로 기록한다.

## Candidate-specific unproved gates

- 실기기: 발열 `.critical` 거동, 메모리 경고 자동 재개, VoiceOver·Switch Control, 하드웨어 키보드·Pencil, iCloud 플레이스홀더 동작, XCUITest 스모크(하네스 수정 후 재실행 필요).
- 구형 `.aissproj`/네이티브 FCPXML 프로젝트는 열리지 않는다(구형 호환 없음, 대표님 결정). 기존 구형 그룹 프로젝트는 대표님이 iPad에서 삭제함.
- 도움말 가이드 캡처 64단계 미완(공개 빌드 숨김).
