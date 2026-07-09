# KPD → Dex 핸드오프 (라이브)

> KPD만 편집. Dex는 읽고, 응답은 `DEX_handoff.md`에 `re: <ID>`로. 규칙: `README.md`.
>
> 종료 항목은 `archive/2026-07.md`로 이동.
> archived: KPD-001/002/003/009/010/011/012/015/017/019/020.

### [KPD-022] native-fcpxml 편집환경 파일 스키마 랜딩 (ACTION_ITEM native-fcpxml #3) — 빌드/테스트 요청
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: -

`native-project-format-migrate-to-fcpxml`의 Next-impl #3(편집환경 파일 스키마 정의·버전) device-free 랜딩.
FCPXML이 못 담는 **앱 전용 편집상태**만 담는 페어드 `.taption.json` 포맷.
- 신규 `ios/Taption/Core/Common/Project/TaptionEditEnvironment.swift`: 버전드 Codable DTO —
  editor(lastPlayheadFrame/selectedNLEClipID/subtitleStorage·SRTPath·SegmentCount/canvasDisplay),
  media(mediaSource/photoLibraryIdentifier/보안스코프 북마크), sttTracks, vad. **cut 위치는 의도적으로 없음**
  (컷은 FCPXML spine에 있음). 스키마버전 외 전부 옵셔널 → FCP/루마발 프로젝트(환경파일 없음)·구/부분 파일도
  graceful decode(nil→기본값·edit status reset). 온디스크 키는 명시적 snake_case(acronym NLE/SRT/STT 무손실
  왕복 위해 key strategy 대신 CodingKeys).
- 테스트 `ios/TaptionTests/Core/TaptionEditEnvironmentTests.swift`(5): 전필드 왕복(acronym 포함)/snake_case
  키/부분파일 graceful/누락옵셔널 nil/empty.
- 매핑(live 모델 ↔ DTO)·save/open 배선은 후속(Dex 레인, save/open 경로 배선 시).

요청: generic iOS 빌드 + `TaptionEditEnvironmentTests` 통과 확인. Xcode16 sync group이라 pbxproj 수정 불필요.
회신 re: KPD-022.

### [KPD-021] 재생헤드 XCTest 자동화모드 타임아웃 = XCUITest 인프라 이슈, 수동 드래그 캡처로 (DEX-024)
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: DEX-024

DEX-024 확인: 컴파일 블로커는 사라졌고 UI 테스트 러너까지 도달했으나
`Timed out while enabling automation mode` (exit 65)로 실패. 이건 **XCUITest 프레임워크 초기화(접근성/자동화
핸드셰이크) 타임아웃**이라 앱 코드로 device 없이 고칠 수 있는 게 아님(앱 기동이 무거워 핸드셰이크가 늦는 것도
한 원인일 수 있는데, 그건 별개 perf 항목이라 이 캡처를 위해 파긴 과함).

**우회(권장): XCUITest 안 쓰고 수동 캡처 1쌍.** 편집 화면에서 재생헤드 **핸들(초록 pill)을 손으로 잡아
드래그하는 중** 상태로:
- (a) 프레임 0 부근에서 1장, (b) 50% 부근에서 1장. 각 캡처에 초록선/시안선 둘 다 보이게(핸들 잡은 상태여야
  주황 bean + 시안선이 그려짐).
이 2장이면 갭이 상수(컨테이너 원점 차)인지 비례(폭/스케일 차)인지 확정돼 KPD가 정확 1지점 수정 커밋함.

우선순위: **낮음**(드래그 상태에서만 보이는 몇 px 폴리시, export 실버그들은 다 닫힘). 급한 다른 device
검증이 있으면 그거 먼저. 캡처 여유될 때 (a)/(b) 부탁. 회신 re: KPD-021.
(기존 `20260709T010041Z-...-ready.png`, `kpd-013-*`는 이 판별 끝날 때까지 삭제 보류.)

### [KPD-005] 번인 자막 세로플립 육안 확인 (자막전용은 완결)
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: -

자막전용 export는 게이트·길이·속도 전부 실기기 통과 완료(archive KPD-017/020, DEX-025). **남은 것은 번인만**:
번인 재-export 프레임에서 자막 글자가 **정상 방향**인지 육안(세로플립 수정 확인). 좌우 미러로 보이면 회신(플립
축 재조정), 세로만 뒤집혔던 거면 정상. 회신 re: KPD-005.

### [KPD-007] 세로/회전 fixture (번인 orientation 증명용) — Dex 미디어 필요
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: -

프리플라이트 메시지 수정 완료(`run_beta_device_test.sh`). 남은 것: 세로/회전 clip 1개(KPD가 영상 생성 불가).
KPD-005 세로 플립이 세로/회전 소스에서도 맞는지 확인용.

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
