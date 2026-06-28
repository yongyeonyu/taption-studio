DEX_REVIEW_READY
역할: 한결 (architecture / rollback / state ownership)
범위: NLE docs relocation / action item consolidation review
읽은 파일:
- [docs/README.md](file:///Users/u_mo_c/Documents/taption/docs/README.md)
- [docs/planning_queue/ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)

결론:
`docs/` 루트 디렉토리 아래에 무질서하게 누적된 70여 개의 NLE 및 Whisper 세부 마일스톤 체크포인트 파일들을 **`docs/nle_engine/` 및 `docs/Whisper/` 서브 디렉토리로 구조화하여 재배치(Relocation)**하고, 흩어진 문서 내에서 **`docs/planning_queue/ACTION_ITEMS.md`로 통합하여 단일 창구 관리해야 할 LIVE TODO 항목**을 도출했습니다.

findings:
1. **서브 디렉토리 이주 대상 문서 목록 (Docs Relocation Map)**
   - **`docs/nle_engine/` 하위 이동 대상 (NLE Core & History)**:
     - `docs/nle_engine/NLE_C0_BOOTSTRAP_CHECKPOINT_20260626.md` ~ `docs/nle_engine/NLE_C88_SOFTWARE_CODEC_RELEASE_GATE_APPROVAL_20260627.md` (루트 아래에 위치한 모든 `NLE_C*` 마일스톤 파일 총 75개)
     - `docs/nle_engine/NLE_EXECUTION_PROTOCOL.md` (NLE 마이그레이션 실행 규정)
     - `docs/nle_engine/NLE_GOAL_PROTOCOL.md` (NLE 최종 목표 규정)
   - **`docs/Whisper/` 하위 이동 대상 (ASR Core & History)**:
     - `docs/speech_stt/WHISPER_C01_PACKAGING_MENU_CHECKPOINT_20260627.md` ~ `docs/speech_stt/WHISPER_C09_POST_V1_CORRECTION_CHECKPOINT_20260627.md` (모든 `WHISPER_C*` 파일 총 9개)
     - `docs/speech_stt/Whisper_STT.md` (Whisper 온디바이스 개발 분석서)

2. **`docs/planning_queue/ACTION_ITEMS.md`로 통합 이전해야 할 잔여 Live TODO**
   - 기존 세부 분석서들에 분산 기재되어 있으나 아직 최종 완료되지 않은 핵심 릴리즈 항목들을 단일 TODO queue로 이전하여 추적성을 보장합니다.
   - **통합 대상 Live TODO**:
     - 1) **NLE Cut-exact frame snap logic**: 플레이헤드가 자막 경계 드래그 시 1프레임 틈(gap) 없이 정확히 자석 결합(snap)되는 물리 정렬 루틴 고도화.
     - 2) **AV1 Decoder Frame-skipping Recovery**: dav1d 재생 프레임 드랍 발생 시 비디오 프레임을 선제 드랍하여 오디오 오리지널 클럭과 강제 싱크 동기화를 유지하는 연산 복구 장치.
     - 3) **Whisper Model Partial Auto-repair**: 로컬 ML 모델(.bin) 다운로드 중 파일 손상 또는 체크섬(SHA256) 검증 실패 시, 전체 다운로드 대신 불완전 바이트를 이어받아 복구하는 부분 자가 복구(Partial repair) 파이프라인 구축.

adopt_hold_suggestions:
- **Adopt (즉시 채택)**:
  - `docs/` 루트 아래의 `NLE_C*` 및 `WHISPER_C*` 계열 파일들을 터미널 MV 명령을 통해 `docs/nle_engine/` 및 `docs/Whisper/` 서브 폴더로 한꺼번에 격리(Relocation)하는 정리 작업을 즉시 수행하는 것을 적극 추천합니다.
- **Hold (보류)**:
  - 이주 과정에서 각 문서 내부의 다른 마크다운 링크(Markdown Hyperlinks)들의 상대 경로들을 일체 자동 치환하는 스크립트 작성 작업은, 링크 누수의 위험성이 크므로 수동 정리로 점검하며 보류(defer)합니다.

덱스 확인 포인트:
- **NLE 폴더명 고정**: NLE 문서들을 모을 서브 디렉토리명을 `NLE` 로 할지, 혹은 대소문자 컨벤션에 맞춰 `nle` 또는 `NLE_Milestones` 로 분류할 것인지 네이밍 컨벤션 확인 필요.
