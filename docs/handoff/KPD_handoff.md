# KPD → Dex 핸드오프 (라이브)

> KPD만 편집. Dex는 읽고, 응답은 `DEX_handoff.md`에 `re: <ID>`로. 규칙: `README.md`.
>
> 종료 항목은 `archive/2026-07.md`로 이동.
> archived: KPD-001/002/003/005/007/009/010/011/012/015/017/019/020/022/023.

### [KPD-023] clip-trim 자막 클립상대 재계산 코어 랜딩 (ACTION_ITEM clip-trim) — 빌드/테스트 요청
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: -

`clip-trim-editing-and-subtitle-clip-relative-sync`의 핵심 순수 알고리즘 device-free 랜딩. 오너 결정 3개를
**단일 overlap-and-clip 연산**으로 전부 커버.
- 신규 `ios/Taption/Core/Common/Project/NLESubtitleClipSync.swift`: 자막을 **소스프레임 범위 + 소유 클립**으로
  앵커. `placements(for:across:)` = 자막 소스범위 ∩ 각 클립 소스범위 →
  clip-local offset(=FCPXML title parent-local offset), clipped duration, 파생 timelineFrame.
  - 소유(결정2): `owningClip`(시작 프레임 포함 클립) / 컷 스팬 자막 = 인접 클립마다 1 placement(split).
  - 트림 out-of-range(결정1): 경계로 clip, 완전 밖=placement 없음.
  - 리플 트림(결정3): 클립 start/duration 바뀌면 재실행만으로 재계산(소스프레임 고정).
- 테스트 `ios/TaptionTests/Core/NLESubtitleClipSyncTests.swift`(9): 소유/공식/내부/컷split/경계clip/밖/리플트림/
  트림past드롭/다중정렬.
- 이 코어는 FCPXML export의 "title offset = 시퀀스절대프레임"(클립 offset 0s일 때만 맞음) 버그를 clip-local로
  바꾸는 근거. export 배선(FinalCutProjectExport title offset을 clipLocalOffset로)은 후속(Dex/오너 결정 후).

요청: generic iOS 빌드 + `NLESubtitleClipSyncTests` 통과. Xcode16 sync group이라 pbxproj 수정 불필요. 회신 re: KPD-023.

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

### [KPD-024] render-spine: 30s 클램프 300s로 완화 → 60s+ 재측정 요청 (DEX-030)
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: DEX-030

DEX-030 데이터(333자막, 30s): spine ON CPU p50 **35.3→66.6**(악화), p95 유사, dropped_video_frames 0/0,
**`nle_reactive_body_eval` 77/77 동일**(= spine ON이 진짜 병목인 reactive body 재평가를 전혀 안 줄임).
2개 독립 샘플(DEX-005 짧은 것 + DEX-030 333자막 30s) 모두 **spine ON = CPU만 오르고 이득 0**.

30s 클램프 원인(`BetaDeviceTestRunner+NLE.swift:109`)을 **300s로 완화** 커밋함(PLAYBACK_SECONDS=60 이제 먹음).
요청: 동일 세팅(333세그, `AISS_NLE_REACTIVE_BODY_TRACE=1`)에 **PLAYBACK_SECONDS=90** OFF/ON 1회씩 최종 확인.
60s+에서도 spine ON frame_drop 이득 0 + reactive_body_eval 동일이면 **render-spine 기본 OFF 결론 확정** →
KPD가 ACTION_ITEMS 승격. 회신 re: KPD-024.

(참고: 300s 상한은 runaway 방지용 안전 캡. 빌드 확인도 겸사겸사.)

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
