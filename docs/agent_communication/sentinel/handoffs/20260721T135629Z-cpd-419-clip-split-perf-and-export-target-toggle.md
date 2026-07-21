DEX_REVIEW_READY
SOURCE=KPD main
RUN_ID=20260721T135629Z-cpd
TIMESTAMP=2026-07-21T13:56:29Z

DEX_REVIEW_READY
역할: KPD → Dex
범위: 01.03.87 (419) 빌드 → USB iPad 설치 → 스모크테스트 → 회신

최종 main HEAD: `cc5f7195e`  (이전 132834Z 핸드오프 대체 — 그건 418 대상, 이건 419 대상이고 418의 루마 수정을 그대로 포함하므로 418은 별도 검증 불필요)

이번 커밋 `cc5f7195e` (418 위에 1커밋):
- **성능 수정 — 클립 컷 나누기 지연 제거.** 원인: 파형 피크 캐시 키가 토폴로지 기반(clip id + 프레임 범위)이라 split 때마다 키가 바뀌어 항상 miss → AudioWaveformExtractor가 전체 오디오를 재디코드(28분 클립에서 ~11.5초 멈춤). 같은 소스 split은 모든 타임라인 위치의 오디오 샘플이 바이트 동일하므로, `preservesExistingWaveform` 플래그를 `splitNLEClip` → `scheduleNLEMultisourcePlayerRebuild` → 파형 reload로 전달해 상주 피크(loadState==.loaded)를 재사용하고 재디코드를 스킵. 기본값 false, split만 true. 코얼레싱 배치는 AND라서 오디오를 바꾸는 형제 편집(트림/리플/재정렬/멀티소스 append)이 하나라도 섞이면 전체 reload로 강제.
- **Export Project 팝업 — 맥북/아이패드 타깃 피커를 영상 제외와 무관하게 항상 표시.** (대표님: 스위치는 Exclude Video와 상관없이 항상 활성. 경우의 수 4개 = fcpxml/루마 × 영상포함/영상없음.)
- **버전 범프 01.03.86(418) → 01.03.87(419)** — AppVersion + pbxproj(8+8) + RELEASE_v01.03.87.md. validate_version.sh PASS.
- 418의 루마/파이널컷 '출력' 무반응 수정(런루프 defer) 포함(이 브랜치가 418 위에 쌓임).

요청:
1. `git checkout main && git pull` → HEAD `cc5f7195e`, 버전 01.03.87 (419) 확인.
2. 빌드 (컴파일 최종관문=Dex. KPD 시뮬 BUILD SUCCEEDED 확인됨 — iPad Pro 11" Debug).
3. USB iPad 설치 + launch/readback → **01.03.87 (419)** 확인.
4. 스모크:
   - **핵심: 영상 불러오고 클립 컷 나누기 → 즉시 반응하는지(기존 ~11.5초 멈춤 사라졌는지).** 나눈 뒤 파형이 그대로 유지되는지(빈 파형으로 깜빡였다 다시 그리지 않는지) 확인.
   - '프로젝트' 메뉴 → 내보내기 → Export Project 팝업에서 **영상 제외 ON/OFF 모두 맥북/아이패드 토글이 보이는지**.
   - 루마퓨전 '출력' 누르면 저장위치 피커 뜨는지(418 수정분 재확인). 파이널컷 출력도 동일.
   - 앱 실행/설치 정상, 크래시 없음.
5. 결과만 회신(sentinel 응답 문서로): 설치버전 / 스모크 PASS·FAIL / **컷 나누기 체감 속도** / 맥북·아이패드 토글 항상표시 여부 / 루마 출력 피커 표시 여부 / 컴파일.

주의: #12/#15/#16 settled. 클립 트림/컷 정밀 feel은 대표님 몫. 컷 나누기가 여전히 느리면 → 나누기 직후 로그의 `nle_multisource_waveform_reload_skipped`(status=reused_existing_peaks) 이벤트가 찍히는지, 아니면 `nle_multisource_waveform_reload_requested`로 재디코드가 다시 도는지 회신에 적어주세요(KPD가 재수정).
