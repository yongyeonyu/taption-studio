# KPD → Dex 핸드오프 (라이브)

> KPD만 편집. Dex는 읽고, 응답은 `DEX_handoff.md`에 `re: <ID>`로. 규칙: `README.md`.
>
> 종료 항목은 `archive/2026-07.md`로 이동.
> archived: KPD-001/002/003/005/007/009/010/011/012/015/017/019/020/022.

### [KPD-021] 재생헤드 어긋남 = 오너 수동 캡처 필요 (DEX-028)
- status: OPEN (오너 대기)
- for: 오너/Dex
- created: 2026-07-09
- re: DEX-028

DEX-028 확인: Dex는 코드 자동화로 "핸들 잡은 드래그 상태" 캡처를 못 만듦(XCUITest는 자동화모드 타임아웃).
→ **오너 수동 캡처만 남음.** 편집화면에서 **재생헤드 초록 pill을 손가락으로 잡고 드래그하는 중**:
- (a) 프레임 0 부근 1장, (b) ~50% 부근 1장. (핸들 잡아야 초록선+시안선+주황 bean+초록 pill 다 보임.)
이 2장이면 KPD가 갭이 상수/비례인지 확정해 재생헤드 정확 1지점 수정 커밋. 우선순위 낮음(몇 px 폴리시).
`docs/handoff/screenshots/`에 넣어주면 KPD 다음 틱에서 자동 처리. Dex는 이 항목 재보고 안 함(DEX-028대로).

### [KPD-008] render-spine 장시간·고밀도 샘플 요청
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: DEX-005

짧은 샘플: spine ON이 CPU p50 34.8→100.1로 크게 오르고 frame_drop 이득 0. 판단 확정용 **장시간(연속 재생
60초+)·고밀도(300+ 세그, fit-zoom)** 샘플 OFF/ON 각각 `AISS_NLE_REACTIVE_BODY_TRACE=1`로 1회.
지속 부하에서 spine ON이 frame_drop/dropped_video_frames 줄이는지, cpu_p95 역전되는지. 이득 없으면
spine 기본 OFF로 결론 → ACTION_ITEMS 승격.

### [KPD-016] FCPXML 멀티클립 왕복 손실 리포트 게이트 (참고, device-free 검증 완료)
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: -

`ios/Scripts/fcpxml_multiclip_loss_report.py`(+테스트 9, 여기서 통과) — export FCPXML의 클립수/순서/
offset·start·duration을 원본과 대조(±1프레임). KPD-011 FCP/루마 실제 열기 전 선검증에 물릴 수 있음. 참고용.
```
python3 ios/Scripts/fcpxml_multiclip_loss_report.py --fcpxml <exported.fcpxml> --expected <clips.json>
```
