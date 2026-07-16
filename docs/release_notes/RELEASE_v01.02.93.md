# RELEASE v01.02.93

Release app version: `01.02.93`
Document version: `01.02.93-ios`
App build number: `325`

Status: `KPD_MAIN_AGGREGATE_CANDIDATE` / `NOT_UPLOADED`

## 토폴로지 (오너 확정 2026-07-17)
- **kpd-main** 신설: KPD가 오너 요청 선반영 + phase 구현 취합. 이 후보의 기준 브랜치.
- **main**: Dex 검증 PASS 후 **Dex가** kpd-main을 main으로 승격(릴리즈 머지).

## 이 후보에 포함된 것
1. **클로드톤 팔레트 램프** — 베이스 #262624/패널 #30302E/팝업 #3B3A37 + surfaceRecessed/toolbarBackground 분화, near-black 하드코딩 17곳 darkPopupSurface 통일, 트랜스포트 필 액센트 아웃라인, 편집바 라벨 라운드 클립.
2. **phase 통합 머지 (9개)** — phase5(I1-I6 이동/경계), phase7(D1 레지스트리/D2/U1/G1), phase8(R1-R8 음성인식), phase9(E1 폰트), phase10(A2/A3 Batch Studio+VAD 에셋), phase11(J1-J6 화자분리/이모지), phase12(T1/.taptionproj 문서타입/Q8/Q3/Q5/Q6 — 광고게이트 2줄 드랍), phase13(L3/L7 대본), phase14(N1-N13 TTS).
3. **perf/stutter-root-invalidation** — 핫패스 env-dict 제거, 자막 인덱스 캐시 revision 키, 플레이헤드 스냅 무변경 쓰기 차단.
4. main의 v322 오너 6건 배치 + Dex Display 크래시 픽스(01.02.92) 포함.
- codex/fix-segment-flicker-zoom-sync는 **머지 안 함**: 코어 픽스(synchronizePublishedZoomScale)가 main에 동일 반영·배선 확인됨(완전 대체).

## Dex 게이트
- 빌드/설치/런치 + v322 6게이트 재검증 + Display 탭 회귀 + phase별 스모크(각 phase 대표 1경로) + 새 팔레트 시각 확인(순검정 잔존 0, 화이트모드).
- PASS 시: **Dex가 kpd-main → main 승격 머지 + push** (신규 규칙).
