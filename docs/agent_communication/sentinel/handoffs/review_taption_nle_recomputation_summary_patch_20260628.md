DEX_REVIEW_READY
역할: 서린
범위: Taption NLE recomputation summary patch proof checklist
읽은 파일:
- [analyze_device_timeline_log.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/analyze_device_timeline_log.py)
- [ContentViewModel+SubtitleDrag.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+SubtitleDrag.swift)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [optimize.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/optimize.md)
결론:
덱스가 진행 중인 NLE boundary recomputation summary 패치 및 분석기 게이트의 완전성을 진단하고, visual drift 방지를 위한 4대 검토 항목(거짓 신뢰, iPad 명령, 로그 최소화, Touch/STT 충돌)에 대한 QA 체크리스트를 수립했습니다.

findings:
1. **거짓 신뢰 리스크 (False-Confidence Risks)**
   - **분해능 왜곡 리스크**: `average_recomputation_latency_ms` 실측 지연 연산 시 systemUptime 시간 분해능 부족으로 인해, 실제 120Hz를 파괴하는 3ms 이상의 지연이 발생했음에도 `0.0ms` 등의 mockup 값이 수집되어 정상 통과로 판정되는 리스크.
   - **물리적 롤백 실패 리스크**: 1프레임 겹침이나 반올림 오류 감지로 `boundary_overlap_prevented_count > 0` 카운터는 갱신되었으나, 뷰 모델 내 자막 위치가 실제로 원본 백업본(`originalSubtitlesBackup`)으로 안전하게 복원되었는지를 픽셀 및 스냅샷 매칭으로 2차 검증하지 않고 카운트 값만 통과시키는 리스크.

2. **최소 iPad Proof 명령 및 분석기 인자 (Minimum Proof Specs)**
   - **iPad Proof 기동**:
     ```bash
     cd ios && DEVICE_ID="4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E" TEST_PLAN="dense-nle-snap" Scripts/run_beta_device_test.sh
     ```
   - **분석기 게이트 인수**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py \
       --latest ios/Reports/BetaDeviceTest/<RUN_ID>/latest.jsonl \
       --require-fresh \
       --require-boundary-recomputation-proof \
       --max-recomputation-latency-ms 1.5 \
       --assert-no-per-move-logs
     ```

3. **로그 최소화 위반 검토 (Log Verbosity Audit)**
   - **위반 점검**: `SubtitleFrameTrackGestureManager` 및 `ContentViewModel+SubtitleDrag` 내 onChanged 틱마다 발생하는 `subtitle_boundary_adjusted` 세부 무브 로그가 완전 제거되었는지 확인.
   - **합격 요건**: 드래그 세션당 단 1회(`onEnded` 시점)만 `nle_boundary_recomputation_summary` 단일 요약 레코드가 수합되어 출력로그 크기가 1KB 미만으로 고정되어야 함.

4. **다음 Touch/STT와의 충돌 가능성 (Interaction Gaps)**
   - **Touch 경합**: 드래그 종료 시점의 subtitles 상태 락 갱신 순간과, 주기적 플레이헤드 스크러빙 타임스탬프 뷰포트 발행 타이밍이 겹쳐 렌더 지터가 생길 수 있음.
   - **STT 백엔드 경합**: 백그라운드에서 progressive ASR이 완료되어 자막 모델을 갱신하는 시점과, 사용자가 타임라인 세그먼트 경계를 드래그하여 `originalSubtitlesBackup`을 생성하는 타이밍이 겹치면, ASR 완료 결과물이 덮어씌워져 데이터 꼬임이나 교착 상태(Deadlock)를 초래할 수 있음. (드래그 활성 중 ASR 모델 유입 일시 차단 락 필요)

defer: (none)
덱스 확인 포인트:
- `stt_menu_actions` 및 `dense-nle-snap` 교차 기동 시, 백그라운드 progressive ASR과 타임라인 드래그 간의 스레드 격리 구조 검토.
