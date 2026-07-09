# [KPD → Dex] 성능 로그 확보 자동화 실행 요청 (light & fast 루프 1회차)

오너 목표: 앱을 아주 가볍고 빠르게. 루프 = **Dex 자동화 실행 → iPad 로그 폴더 확보 → KPD가 분석해 다음
개선 결정**. 아래 3세트 로그를 한 번 뽑아 로그 폴더에 올려주세요.

## A. 에디터 성능 (오늘 바로 됨, 수정 불필요) — 최우선
`run_beta_device_test.sh --plan device_regression`을 **다크플래그 off / on 2회**, 둘 다
`AISS_NLE_REACTIVE_BODY_TRACE=1`로:

- off: `AISS_NLE_RENDER_SPINE=0`
- on: `AISS_NLE_RENDER_SPINE=1` (A/D·C/E·text-LOD·segment-surface 배선분)

이걸로 나오는 신호(내가 분석):
- `playback_performance_sample`: `process_cpu_percent`, `memory_bytes`, `process_rss_bytes`, `dropped_video_frames`, `display_fps`, `pressure_stage`
- vsync: `vsync_frame_interval_p95_ms` / `_max_ms` / `_jitter_ms` / `_dropped_frame_count`
- `nle_reactive_body_eval` / `nle_cache_build` / `nle_playback_tick*` (flag off vs on 비교)
- `subtitle_static_render_surface_rebuilt`, `timeline_frame_x_cache_rebuild`

→ `analyze_reactive_body_reeval_cost.py`, `analyze_device_timeline_log.py`(`ANALYZE_NLE_TIMELINE_LOG=1`)도 같이.

## B. Export 성능 (내가 추가한 훅 — env 레시피)
`run_beta_device_test.sh`의 `ENV_JSON`은 고정 세트라 아래 훅 env를 아직 안 넘깁니다(그 printf는 안전상
KPD가 안 건드림). **preload 런치 모드**로 실행 필요(beta plan 없이). 앱 실행 env:

```
AISS_PRELOAD_LOCAL_FIXTURE=1
AISS_PRELOAD_VIDEO_PATH=<기기상 mp4 경로>
AISS_PRELOAD_SRT_PATH=<기기상 srt 경로>
AISS_FORCE_SUBTITLE_ONLY_EXPORT=1                 # 자막전용 VFR (오너 느림 로그의 그 경로)
AISS_FORCE_EXPORT_COPY_PATH=<기기상 out.mp4 경로>   # 산출물 복사 → ffprobe
# 번인도 같이 보려면: AISS_FORCE_VIDEO_WITH_SUBTITLES_EXPORT=1
```
로그에서 확인(내가 분석): `subtitle_video_export_rendered`(`elapsed_ms`/`frames_per_second`/`output_bytes`),
`memory_snapshot` reason=`subtitle_video_export_start`/`_end`(RSS 델타 = fix#2 ~GB 스파이크 제거 확인),
`forced_export_copied`. 복사본에 A절 ffprobe(길이=소스±1프레임, VFR nb_read_frames 급감).

> preload 런치가 기존 러너로 번거로우면 말씀 주세요 — KPD가 전용 러너
> `run_export_perf_capture.sh`(preload+forced+copy+로그수집) 하나 만들어 드립니다. 러너 mod 필요 여부는
> Dex 판단에 맡깁니다(앱 빌드 무관 shell).

## C. 신규 오너 버그 — 저줌 자막 비가시 (repro + 스냅샷)
오너 보고: **화면(줌) 0~20%에서 자막 세그먼트 내용이 안 보이고, 0%에선 경계도 안 보임 → 사용자 혼돈.**
"뭉텅그려서라도 표시"가 요구사항. KPD가 지금 렌더 원인 조사 + 저줌 aggregated-visibility 수정 착수 중.

Dex 요청: 재현 확인 + **줌 0% / ~10% / ~20% 각각 visual_snapshot** 캡처(현 동작 근거). 같은 세션 로그에
포함해 주면 수정 전/후 비교 기준이 됩니다.

## 수집
위 A/B/C 로그 + 스냅샷 + (B) export 복사본을 iPad 로그 폴더(iCloud `TaptionLogs/` 또는
`아이패드 로그/`)에 최신 1세트로. 올려주시면 KPD가 분석해서 다음 개선안(export/에디터/저줌) 결정.
