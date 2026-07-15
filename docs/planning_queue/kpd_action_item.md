# kpd_action_item.md — KPD 단독 최적화 큐

오너 지시(2026-07-14)로 만든 KPD 전용 실행 큐입니다. **발동 조건: Dex가 현재
진행 중인 편집 쾌적화 큐(viewport windowing 1~5 + 추가 6~10)를 종료하고
worktree를 clean으로 남긴 뒤.** 그때부터 실행자는 KPD, 검증자는 Dex로 역할이
바뀝니다 — KPD가 아래 항목을 수행해 main에 커밋하고, Dex는 배치로 빌드·기기
검증만 게이트합니다.

## 운영 프로토콜 (전 항목 공통)

- **verify-before-edit**: 착수 전 해당 패턴이 이미 구현/해소됐는지 grep으로
  확인. 코드베이스가 문서보다 앞서 있다 — 이번 주에만 3건이 "이미 완료"로
  판명됐다(메모리압력 캐시 해제, waveform 계측 2건).
- 커밋 프로토콜: fetch → 대상 파일 fresh read → 파일 단위 소커밋 →
  `build-unverified; Dex build-gates` 명시 → push(충돌 시 fetch+rebase).
- 모든 소스 수정은 **테스트 동봉**(Swift Testing, TaptionTests 동기화 그룹
  자동 포함 — pbxproj 수정 불필요).
- ★불변: 120Hz 유지. 편집/undo/접근성 행동 무변경.
- 성능 변경 적용 기준: 기기 A/B에서 **노이즈 밖**(관례 ~2% 이상 또는 p95
  예산선 통과)으로 측정 가능해야 land. 증명 불가능한 마이크로 변경은 Phase 4
  배치로 모아서 한 번에 측정.
- Dex 검증은 배치 단위(항목 3~5개 묶음)로 요청해 검증 대역폭을 아낀다.

## Phase 1 — 소스 전수 오디트 (device-free, main 무해)

1. **패턴 오디트**: 아래를 전수 색출해 발견 목록 작성 (수정은 아직 금지):
   - frame-grid seam(`updatingTiming(startFrame:endFrame:fps:)`)을 우회하는
     잔여 raw-seconds 타이밍 쓰기
   - 구조적 편집에서 남은 전체-`subtitles` 배열 publish (windowing 이후에도
     남는 곳)
   - root-model invalidation 잔재 — waveform leaf store(P1)와 같은 류로
     `ContentViewModel` @Published가 sibling surface를 무효화하는 지점
   - 틱 경로의 UUID 해싱/Dictionary 조회 (window 인덱스로 대체 가능한 곳)
2. **사장 코드 오디트**: libVLC/SwiftVLC 컷오버 잔재, 폐기 실험 플래그
   (retained-tile 등), 미사용 캐시/경로.
3. 발견 목록을 `docs/validation_evidence/kpd_source_audit_<date>.md`로 커밋
   → 오너/Dex와 우선순위 합의 후 Phase 2 착수. **blanket 수정 금지.**

## Phase 2 — 국소 수정 + 테스트 동봉 (파일 단위, Dex 배치 게이트)

4. Phase 1 목록의 상위 항목을 파일 단위로 수술: frame-grid seam 통일,
   publish의 leaf-store/bus 패턴 통일(P1 waveform leaf store 패턴 확장).
   → 최대 항목은 **D1**(단일 세그먼트 splice로 TimelineCache in-place 유지;
   설계·invalidation 모델은 `kpd_source_audit_20260714.md` C-1 + N1 참조;
   Dex batch #1 A/B 결과 게이트).
5. ~~undo 히스토리 diff화~~ → **Dex가 v32에서 완료** (changed-range splice).
   잔여였던 등록 O(n) 비용은 검증 결과 노이즈 미만으로 종결(audit C-2).
6. ~~행 텍스트 레이아웃 메모이즈~~ → **Dex가 v32에서 완료**
   (`SubtitleEditorRowTextLayoutCache`).
7. ~~[N2] 동일 행 undo 병합~~ → **verify 결과 종결**: 텍스트 커밋이 이미
   debounce(`scheduleTextCommit`)라 등록은 타이핑 일시정지당 1회 — 성장 상한
   기존재. 추가 병합은 undo UX granularity 변경(제품 판단)이지 perf 아님.
8. ~~[N3] waveform 레더 파생~~ → **verify 결과 이미 구현됨**:
   `WaveformLowResolutionCache.build`가 `maxPool(currentPeaks, 2)` 체인으로
   coarser를 finer tier에서 파생 중. 채택할 것 없음.

## Phase 3 — OSS 패턴 채굴 연구 — **완료 (2026-07-14)**

산출: `docs/validation_evidence/kpd_oss_pattern_study_20260714.md`.
- 신규 채택: N1(무효화=range set+이웃 경계 hole — D1 설계에 병합),
  N2/N3(위 Phase 2 등록), N4(vDSP 커널 스펙 — Phase 4 부착),
  N5(min/max+RMS 이중 엔벨로프 — 오너 비주얼 판단으로 파킹).
- 수렴 확인(재도출 방지용 근거 문서화): windowing, latest-wins async,
  off-main waveform+leaf store, 프록시 정책, rendered-tile은 full-replacement
  조건 재확인. 라이선스 경계 준수(패턴만, 코드 0).

## Phase 4 — 마이크로 최적화 배치 (측정 게이트)

9. 프로파일 top-N 핫 **순수계산** 함수에 tier-3 일괄 적용: `Int32`/SoA/
   `ContiguousArray`/vDSP — Swift 안에서 C 수준 기계어, FFI 비용 0.
   개별이 아니라 배치로 모아 한 번의 기기 A/B로 검증.
   [N4 커널 스펙] peak min/max는 청크 단위 wide-vector 누적 + horizontal
   reduce, per-sample 분기 금지; vDSP엔 fused min+max가 없으므로
   `vDSP_minv`+`vDSP_maxv` 2패스 vs 수제 단일 루프를 벤치마크로 결정.
   추가 Phase 4 후보(검증 중 발견): `FrameClockSegmentIndex.Entry`의 full
   segment 임베드(rebuild당 3,000 struct 복사), `lastEntry = entries.max`
   추가 O(n) pass.
10. 수치 모듈 한정 컴파일러 최적화 플래그 점검 (코드 재작성 없는 일괄 이득).
11. 언어 전환(C target 분리)은 tier-3 적용 후에도 측정이 Swift 한계를 증명한
    커널 **1개 단위**로만.

## Phase 5 — 테스트/구조 (성능 아님 — 유지보수 속도)

12. 모델/정책 레벨 테스트 확장 (KPD가 device-free로 작성 가능한 영역 전반).
13. 롱파일 분할·구조 정리 (기존 long-file audit 이력의 연장).

## 금지 목록 (근거 문서화됨)

- 빅뱅 전면 리팩토링 (성능은 국소 구조 변경에서만 나왔다 — C-시리즈/P1 이력)
- retained overlay 공존 (`waste_action_item.md` 폐기: CPU 93.9→97.8 악화)
- `Int16` 프레임 (오버플로), 전면 벡터화 (tier-3는 대량 배치만)
- 자막 텍스트 lazy-load (SRT 항목: 데이터는 한 번에, view만 windowing)
- blanket 언어 전환 (측정이 지목한 커널 1개 단위만)
- GPL/LGPL 코드 도입

---

# 2026-07-15 오너 대형 배치 — 그룹 실행 계획 (KPD 브랜치 구현 → Dex 검증)

오너 확정 결정: ① Batch Studio 먼저 완성 ② 릴리즈 게이팅 = 런타임 Feature
Registry ③ disable 목록 = KPD 제안 → 오너 확정 ④ 글꼴 = 다운로드+파일가져오기
둘 다. 모드명 = **Batch Studio**, 백그라운드 = **keep-awake**(충전 중 잠금방지,
백그라운드 진입 시 현재 항목 마무리 후 일시정지·복귀 재개), 자막영상 게이트 =
기존 export 설정 재사용.

## GROUP A — Batch Studio (진행 중, 브랜치 `kpd/batch-studio`)
- [x] A0 VAD 프로젝트 에셋 저장/자동복원 (`78bc011c9`) — `.assets/waveform-vad.tpwvad`
      + resolved-key sidecar; 설정 변경 시 key 불일치로 자연 재분석.
- [ ] A1 줌 축소 시 자막 세그먼트 박스 유지 — dense reducer 아님; 별도
      min-width/zoom 컬링 게이트 탐색(`SubtitleFrameTrackView+Layout` 의심).
- [ ] A2 큐 엔진 코어 — 폴더 열기(문서피커, 폴더 모드) → 지원 영상 스캔(AVFoundation
      확장자) → `BatchStudioQueue` 모델(체크박스 기본 전체) + 실행 엔진:
      VAD·STT·컷경계 = 현 메뉴 설정값 적용, SRT는 원본 동일 폴더 저장, 자막영상은
      기존 export 설정 on일 때만, 항목마다 프로젝트 저장(A0 에셋 포함), 시작 조건 =
      전원 연결, 배터리 ≤30% → 현재 항목 마무리 후 정지, keep-awake, 진행 중 항목
      썸네일을 비디오 플레이어에 표시. 이미 SRT 존재 항목은 스킵(기본).
- [ ] A3 큐테이블 위젯 — 에디터 위젯 영역(`EditorFrameLayout` case 추가) +
      체크박스/상태 컬럼, 자동자막 메뉴에 "Start All"(큐 모드에서만 활성).
- [ ] A4 스페셜 버튼 — 카탈로그 16종(<<//>>, </>, 재생/멈춤, 반복, I정렬, 파란가위,
      노란가위, 지우개, 올가미(멀티선택 덮치기/클립경계삭제), 가나다 맞춤법, ABC
      영어번역, 연필 편집모드, 디스크 저장, 마이크(기구현), undo, redo) + 메뉴에서
      선택 + 드래그앤드랍 배치. 2×3 증설 기구현.
- [ ] A5 메인 플레이백 "컷" 가위 — 자막컷 설정=파랑 / 클립컷 설정=노랑.

## GROUP B — 에디터 소형 UX (한 번에 처리)
- [ ] B1 룰러 세분화 눈금 → 작은 점.
- [ ] B2 설정: 자막 시작/끝시간 표시 — 시작 체크 시에만 끝 체크 활성(끝 단독 불가),
      시간/프레임 표시 형식 선택.
- [ ] B3 저장 메뉴 삭제 → 루마퓨전식 즉각 자동저장(동작 완료마다 프로젝트 저장;
      기존 autosave backup 스토어를 정식 저장으로 승격).
- [x] B4 화자인식 — 기구현 확인(verify-before-edit).

## GROUP C — 테마 (다크그레이 + 4 액센트)
- [ ] C1 base 블랙 → 진한 회색(Claude UI 톤), 테마 4종: default 파랑 / 주황 / 초록 /
      노랑. 웹서치로 고급 색상조합 선정(Cursor·VS Code 팔레트 참고), 설정에서 선택.
      기존 palette(editorInterfaceSettings.palette) 확장.

## GROUP D — 릴리즈 게이팅 (런타임 Feature Registry)
- [ ] D1 `FeatureAvailability` 단일 파일 레지스트리 — 기능별 플래그, 릴리즈 단계별
      on/off, UI 진입점만 숨김(코드 유지).
- [ ] D2 KPD 전체 기능 인벤토리 + 1차 릴리즈 disable 제안 리스트 작성 → 오너 확정.

## GROUP E — 자막 글꼴 추가 (둘 다)
- [ ] E1 언어별 오픈라이선스(OFL) Noto 글꼴 다운로드 — whisper 모델 다운로드 패턴
      재사용(카탈로그/체크섬/저장소 구조).
- [ ] E2 Files에서 ttf/otf 가져오기 → 앱 폴더 복사 + CTFontManager 등록 →
      자막 스타일 글꼴 목록에 노출.

## GROUP F — 런치 화면
- [ ] F1 벡터(PDF/SVG 에셋) "Taption" 워드마크 + 앱 아이콘 중앙 대형 배치
      (LaunchScreen 정적 스토리보드).

## GROUP G — 벤치마크 확장 (Dex 기기 레인 연계)
- [ ] G1 30분/1000자막 매트릭스를 터치입력 자동화(XCUI)까지 세분화 — 기존 Tier
      A/B/C 위에 실터치 제스처 케이스 조합 추가. 기기 실행은 Dex.

실행 순서: A(진행 중) → B+F(소형) → C → D → E → G. 전 그룹 공통: KPD 브랜치
구현(build-unverified, 테스트 동봉) → Dex 빌드게이트+기기검증 → main 랜딩.

## 실행 배치 (한 번에 수행 가능한 묶음 — 같은 표면/같은 Dex 검증 패스 기준)

| 배치 | 항목 | 묶는 이유 | 산출 |
|---|---|---|---|
| ① 타임라인 렌더 | A1 줌축소 박스 유지 + B1 룰러 점눈금 | 같은 타임라인 렌더 표면 — Dex 시각검증 1회로 함께 확인 | 렌더 정책 수정 2건 |
| ② Batch Studio 엔진 | A2 큐엔진 코어 + A3 큐테이블 위젯/Start All | 엔진→위젯 직접 의존 — 한 브랜치 연속 커밋, 기기검증 1회(큐 실행 E2E) | 신규 Core+UI 모듈 |
| ③ 버튼·메뉴 표면 | A4 스페셜버튼 16종/드래그앤드랍 + A5 컷가위(파랑/노랑) | 같은 버튼 카탈로그·플레이백 메뉴 표면 — 배치/색상 검증 1회 | 버튼 카탈로그+설정 |
| ④ 설정·저장 파이프라인 | B2 시작/끝시간 표시 설정 + B3 저장메뉴 삭제→즉각 자동저장 | 설정 화면 + CVM 저장 경로 소형 페어 — 편집 세션 검증 1회 | 설정 2건+저장 전환 |
| ⑤ 전역 스타일 | C1 테마 4종(다크그레이+파랑/주황/초록/노랑) + F1 런치 벡터 로고 | 둘 다 시각 에셋/팔레트 작업 — 색상 웹서치 세션 1회, 전화면 시각검증 1회 | palette 확장+에셋 |
| ⑥ 인프라·문서 | D1 Feature Registry + D2 기능 인벤토리/disable 제안 | 레지스트리를 만들며 인벤토리가 부산물로 나옴 — 자연 결합, 기기검증 불필요(문서+플래그) | 레지스트리+제안서 |
| ⑦ 글꼴 | E1 Noto 다운로드 + E2 파일 가져오기/등록 | 다운로드 인프라와 CTFontManager 등록이 한 몸 — 스타일 메뉴 검증 1회 | 폰트 서브시스템 |
| ⑧ 벤치 확장 | G1 터치입력 자동화 매트릭스 | 독립 테스트 작업 — Dex 기기 레인 협업 | XCUI 케이스+스펙 |

실행 순서(오너 확정 A-우선 반영): **① → ② → ③** (Batch Studio 완성) **→ ④ →
⑤ → ⑥ → ⑦ → ⑧**. 각 배치 = KPD 브랜치 커밋 묶음 1개 + Dex 검증 요청 1회.

## GROUP I — 클립 경계·이동 강화 (2026-07-15 오너 추가, 의미론 확정)
- [ ] I1 클립 경계 화살표 — 자막세그먼트와 동일 위치·동일 아이콘, 화살표로 늘리기/줄이기.
- [ ] I2 확정 의미론: **늘릴 때 자막 그대로**(타이밍 불변, 늘어난 구간 무자막) /
      **줄일 때 걸친 자막은 경계까지 트림, 완전히 벗어나면 삭제** /
      **삭제는 즉시 적용 + 상태메시지 + undo 완전 복구**(팝업 없음).
- [ ] I3 클립 삭제 시 걸친 자막: 클립 경계에서 분리(split) 후 삭제되는 클립에
      포함된 쪽만 삭제.
- [ ] I4 클립 위치 변경 — 꾹 누르면 디밍 + 커서에 클립이 달라붙는 드래그앤드랍
      → 드랍 시 순서 재정렬, 포함 자막 전부 함께 이동.
- [ ] I5 자막세그먼트 드래그앤드랍 이동 — 커서 부착 고스트, 드랍 시 자막 순서
      자동 재정렬 (기존 whole-move 제스처와 통합 검토).
- 실행 배치 ⑨로 편성: ①~③(Batch Studio) 뒤, 같은 타임라인 제스처 표면이므로
  ③(버튼·가위)과 인접 배치. 시각·제스처 정합성은 Dex 기기검증.
- [ ] I6 자막 에디터(리스트)에서 행 꾹 누름 → 위/아래 드래그 → 드랍으로 순서
      변경. 타이밍 의미론은 I5(타임라인 이동)와 동일 규칙 공유 — 드랍 슬롯
      위치로 자막이 이동하고 순서 자동 재정렬(구현 시 슬롯 타이밍 파생 규칙은
      기존 move-insertion-index 정책 재사용).

## GROUP J — 화자분리 발전 (2026-07-15 오너 추가, 결정 확정)
- [ ] J1 화자분리 모델 다운로드 — whisper 모델 다운로드 패턴 재사용(카탈로그/체크섬).
      모델 후보는 KPD 조사·제안(라이선스 안전한 CoreML/onnx 온디바이스 diarization,
      예: sherpa-onnx Apache-2.0 / FluidAudio 계열 — 조사 후 확정).
- [ ] J2 실행 시점 확정: **STT 후 자동 적용(옵션 토글) + 기존 자막 대상 수동 메뉴**.
- [ ] J3 dash 구분 발전 — 한 세그먼트에 복수 화자 시 자동 줄바꿈 + "- " 접두:
      "- 화자 A 자막" / "- 화자 B 자막" (AISS 방식).
- [ ] J4 이모지 화자구분(기구현) 발전 — dash 대신 선택 가능, 기존
      speakerLineAssignments/스피커 아이콘 체계와 통합.

## GROUP K — 설정·팝업 UI 일관성 (결정 확정)
- [ ] K1 전 설정·팝업의 텍스트 크기, 버튼 세로 높이·텍스트 크기 통일.
      방식 확정: **KPD가 현재 크기 전수 오디트 → 다수 값을 공식 디자인 토큰으로
      승격 → 전체 교체**(기존 느낌 유지). 오디트 결과는 문서로 남김.

## GROUP J 확장 — 화자 이모지 (결정 확정)
- [ ] J5 사전 제작 이모지 세트 + **도트픽셀(픽셀아트) 이모지 세트** 추가.
- [ ] J6 사용자 이모지 업로드 — **자동 정사각 크롭+규격 해상도 리사이즈** 후 저장
      (실패 없는 업로드), 화자별 지정.

## GROUP L — 대본 모드 (Script Mode, 결정 확정)
- [ ] L1 파일 열기에서 텍스트 파일 선택 → 대본 모드 진입.
- [ ] L2 줄바꿈 = 자막 세그먼트 1개 규칙으로 파싱.
- [ ] L3 타이밍 부여 확정: **lora/dl(자막학습) duration/패키징 정책 배치만**
      (VAD 매핑·STT 정렬은 채택 안 함). 기존 SubtitleLearning 정책
      (FittedPackagingPolicy 등) 재사용.

## GROUP M — 에디터 시작시간 리플 편집 (결정 확정)
- [ ] M1 자막에디터에서 시작시간 터치 편집 시 "이후 전체 이동" **토글**
      제공(기존 단일 편집 행동 보존).
- [ ] M2 리플 의미론 확정: 선택 세그먼트 **통째 이동**(시작+끝 동일 델타, 길이
      보존) + 이후 전체 자막 동일 델타 이동.
- [ ] M3 앞당김 충돌: **겹침 허용** — 기존 overlap 표시로 사용자 인지·직접 해소.
      프레임그리드 스냅 규칙 준수, undo 1회 복구.

## GROUP L 확장 — 대본 모드 녹음 (결정 확정)
- 모드 정의 확정: **둘 다 영상 위에서 진행** — 100% 대본 모드 = 전구간 녹음,
  하이브리드 = 부분 녹음(기존 영상 오디오 + 중간중간 녹음 덮입힘).
- [ ] L4 웨이브폼 2분할 — 상단 기존 + 하단 음성녹음 웨이브폼.
- [ ] L5 마이크 스페셜 버튼 색상 역할: **빨강=음성인식(기존) / 노랑=대본녹음**,
      노랑 선택 시 즉시 대본 모드 진입.
- [ ] L6 자유 위치 녹음 — 원하는 위치에 녹음, 클립 사이 빈 오디오 세그먼트 자동
      생성(연속 녹음 강제 없음). **리테이크 = 겹치는 구간 덮어쓰기**(undo 복구).
- [ ] L7 에셋 저장 — 대본 텍스트 파일 + 음성 세그먼트 전용 폴더. 녹음 전체는
      **타임라인 정렬(빈 구간 무음 포함) 단일 오디오 파일**로 저장.
- [ ] L8 대본모드 자동자막 — 겹침 오류 자막 **빨간색 표시**, 해소는 사용자 몫
      (기존 overlap 감지 체계 재사용).
- [ ] L9 M(시작시간 리플)과 연동 — 대본 모드 핵심 편집 수단.

### L-UX — 5건 전부 오너 채택 확정 (2026-07-15, 정식 요구사항으로 승격)
1. **텔레프롬프터 하이라이트**: 녹음 중 현재 대본 줄 자동 하이라이트+스크롤.
2. **줄 단위 punch-in**: 대본 줄 탭 → 그 줄부터 녹음 시작, 같은 줄 재탭 =
   리테이크(덮어쓰기 규칙과 결합) — "중간만 녹음"의 가장 쉬운 진입.
3. **3-2-1 카운트다운 + 침묵 자동 정지**: 손이 마이크 버튼에 묶이지 않게.
4. **녹음 직후 원터치 재생 확인** + 대본 줄에 녹음완료 체크마크(진행률 %).
5. **녹음 길이 자동 리플**: 녹음이 대본 예상 길이보다 길면 이후 자막 자동 밀기
   (M 토글 기본 on in 대본 모드).

## GROUP N — 내 목소리 TTS (대본 모드 연계, 조사 항목)
- [ ] N1 1차: **Apple Personal Voice**(iOS 17+) — 사용자 훈련 목소리를
      AVSpeechSynthesizer 권한으로 사용, 대본 모드 "미녹음 구간 내 목소리 합성".
      한국어 지원 여부 기기 확인(Dex).
- [ ] N2 2차 조사: 오픈라이선스 클로닝 TTS 온디바이스 실현성 —
      CosyVoice2(Apache-2.0)/OpenVoice v2(MIT)/GPT-SoVITS(MIT)만 후보.
      XTTS-v2/F5/Fish/ChatTTS 가중치는 비상업 라이선스라 배제.
- [ ] L10 위 L-UX 1~5를 정식 요구사항으로 구현: 텔레프롬프터 하이라이트 /
      줄 단위 punch-in(줄 탭=그 위치 녹음, 재탭=리테이크 덮어쓰기) /
      3-2-1 카운트다운+침묵 자동정지 / 원터치 재생+줄별 체크마크·진행률 /
      녹음 길이 자동 리플(대본 모드 M 토글 기본 on).
