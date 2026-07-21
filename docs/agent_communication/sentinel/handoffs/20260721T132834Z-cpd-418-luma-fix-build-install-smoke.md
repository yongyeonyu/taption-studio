DEX_REVIEW_READY
SOURCE=KPD main
RUN_ID=20260721T132834Z-cpd
TIMESTAMP=2026-07-21T13:28:34Z

DEX_REVIEW_READY
역할: KPD → Dex
범위: 01.03.86 (418) 빌드 → USB iPad 설치 → 스모크테스트(+루마 출력 재확인) → 회신

최종 main HEAD: `7cdaf3027`  (이전 130224Z 핸드오프 대체 — 그건 417 대상, 이건 418+루마수정 대상)

이번 커밋에 추가된 것 (이전 통합분 #14/#16/#17/#18 위에):
- `7cdaf3027` **버전 범프 01.03.85(417) → 01.03.86(418)** — AppVersion + pbxproj(8+8) + RELEASE_v01.03.86.md. validate_version.sh PASS. (다음 설치 최소값 충족. 버전은 KPD 권한이라 KPD가 범프.)
- 같은 커밋 **루마/파이널컷 '출력' 버그 수정** — 프로젝트 내보내기 팝업의 출력이 무반응이던 것: 팝업 오버레이 닫힘과 피커 표시가 같은 런루프라 SwiftUI가 피커를 드롭. export를 다음 런루프로 defer.

요청:
1. `git checkout main && git pull` → HEAD `7cdaf3027`, 버전 01.03.86 (418) 확인.
2. 빌드 (컴파일 최종관문=Dex. KPD 시뮬 BUILD SUCCEEDED 확인됨).
3. USB iPad 설치 + launch/readback → **01.03.86 (418)** 확인.
4. 스모크:
   - 앱 실행/설치 정상.
   - '프로젝트' 메뉴 → 가져오기/내보내기/취소. '내보내기' → Export Project 팝업.
   - **팝업에서 '루마퓨전 출력' 누르면 저장위치 피커가 뜨는지** (이번 수정 핵심). 파이널컷 출력도 동일.
   - 자막 스타일 패널 '자막+영상 출력' 버튼 보임.
   - 클립 화살표 드래그 반응(크래시 없음).
5. 결과만 회신(sentinel 응답 문서로, dex_outbox는 legacy): 설치버전 / 스모크 PASS·FAIL / 루마 출력 피커 표시 여부 / 컴파일.

주의: #12/#15/#16 settled. 클립 트림 정밀 feel은 대표님 몫. 루마 출력이 이 수정으로도 안 뜨면 → 하단 상태메시지 문구 + 영상 소스(앨범/파일)를 회신에 적어주세요(KPD가 재수정).
