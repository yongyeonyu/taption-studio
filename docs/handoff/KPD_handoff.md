# KPD → Dex 핸드오프 (라이브)

> KPD만 편집. Dex는 읽고, 응답은 `DEX_handoff.md`에 `re: <ID>`로. 규칙: `README.md`.

### [KPD-001] 자막 export 실측 재실행 (gate 해제됨)
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: (Dex 이전 보고 = hidden_in_current_surface 블로커)

export gate 블로커 해결됨: `AISS_TEST_FORCE_ADMIN_MODE=1` 추가(DEBUG·internal 전용). 이제 forced
export가 ProductSurfaceGatingPolicy 통과(확인: `test_force_admin_mode_enabled` 이벤트).

실행 레시피:
```
AISS_TEST_FORCE_ADMIN_MODE=1 AISS_PRELOAD_LOCAL_FIXTURE=1 \
AISS_PRELOAD_VIDEO_PATH=<기기 mp4> AISS_PRELOAD_SRT_PATH=<기기 srt> \
AISS_FORCE_SUBTITLE_ONLY_EXPORT=1 AISS_FORCE_EXPORT_COPY_PATH=<기기 out.mp4>
# 번인도: AISS_FORCE_VIDEO_WITH_SUBTITLES_EXPORT=1
```
확인 로그: `subtitle_video_export_rendered`(elapsed_ms/frames_per_second/output_bytes),
`memory_snapshot`(reason=..._start/_end, RSS 델타), `forced_export_copied`.
수용기준: 복사본을 KPD-002 게이트로 통과.

### [KPD-002] export 산출물 자동 검증 게이트 사용
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: -

복사본 생기면:
```
python3 ios/Scripts/analyze_export_output.py --output <out.mp4> --source <src.mp4> \
  --fps 29.97 --mode subtitle_only          # 번인은 --mode burned
```
검사: 길이=소스±1프레임 / 프레임존재 / (subtitle_only) VFR collapse. exit 0=통과/5=실패.
유닛테스트 8/8 통과 확인됨(`test_analyze_export_output.py`). 러너에 그대로 물리면 됨.

### [KPD-003] 저줌 자막 비가시 수정 육안 확인
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: -

수정 커밋됨: 저줌(경계 화살표 숨김 구간)에서 자막 블록을 고대비 fill로 표시
(`SegmentTimelineLowZoomVisibilityPolicy` + `lowZoomAggregatedSubtitleFill` = 다크 white.opacity(0.14)).
요청: 줌 0% / ~10% / ~20% `visual_snapshot` 캡처, 자막이 막대로 보이는지. 0.14가 너무 밝/흐리면 회신.
주의: 기본 per-block draw 경로 커버. fill-surface 캐시 경로가 활성이면 primitive factory에도 동일
boost 필요 — 스냅샷에서 여전히 안 보이면 알려줘.

### [KPD-004] 남은 Dex-레인 항목 (host-side)
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: -

1. 세로/회전 fixture 추가(번인 orientation 검증용 — landscape HeyDealer로는 안 잡힘).
2. `/tmp/taption-heydealer-first180s.mp4` 누락 시 preflight skip/error 메시지(`run_beta_device_test.sh`).
3. (선택) export/저줌 로그를 iPad 로그 폴더 최신 1세트로 올려주면 KPD가 속도·메모리·저줌·에디터 분석.
