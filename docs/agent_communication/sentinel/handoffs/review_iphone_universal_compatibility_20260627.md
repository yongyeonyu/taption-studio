DEX_REVIEW_READY
역할: 서린 (QA / false confidence / fixture truth)
범위: iPhone compatibility / compact UI regression audit
읽은 파일:
- [docs/project_reference/COMPATIBLE_DEVICES.md](file:///Users/u_mo_c/Documents/taption/docs/project_reference/COMPATIBLE_DEVICES.md)
- [ios/Taption/Core/Common/Utilities/TaptionOrientationPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Utilities/TaptionOrientationPolicy.swift)

결론:
iPhone/iPad 유니버설(공용) 타깃 앱 환경에서 가로폭 375pt 내외의 컴팩트 화면 대응 시 발생할 수 있는 (1) UI 요소 간의 겹침 및 오버플로우 오작동, (2) 저사양 기기에서의 메모리 peak로 인한 Jetsam OOM 강제 킬, (3) 터치 영역 밀집에 따른 2D 제스처 오조작 회귀 리스크를 QA 관점에서 skeptical하게 도출했습니다.

findings:
1. **Compact UI 폭 (375pt) 오버플로우 및 조작 불능**
   - **위험**: iPad 조작계를 상속받은 타임라인 눈금 위젯 및 하단 푸터 텍스트 단추들이 iPhone의 좁은 화면 영역에서 렌더링될 때, 고정 패딩(`padding(24)`)과 고정 크기로 인해 요소가 가로 화면 밖으로 밀려 잘리거나, 내보내기/자막 버튼 등의 터치 대상이 서로 포개져 클릭이 씹히는 현상이 발생합니다.
   - **대책**: iPhone 전용 컴팩트 레이아웃(`TaptionOrientationPolicy` 연계) 하에서는 터치 영역을 44pt x 44pt 이상 확보하는 동적 Grid Wrap 구조를 적용하고, 폰트 크기 및 패딩을 dynamic scale(UI Idiom 분기)로 대치해야 합니다.

2. **메모리 peak 경합으로 인한 Jetsam OOM 크래시**
   - **위험**: iPhone 저사양 3GB/4GB RAM 기기에서 Whisper STT 엔진(CoreML 가속 로딩)과 고해상도 `AVPlayer` 재생 디코더가 동시 기동될 경우, 순간적인 CPU/RAM peak 임계치가 200MB를 넘어 Jetsam이 앱 프로세스를 강제 종료(OOM crash)시킵니다.
   - **대책**: iPhone 디바이스 등급에 따라 ASR 구동 시 플레이어 재생을 강제 일시정지(`pause()`) 처리하고, Whisper 오디오 전처리 버퍼 세그먼트를 30초 단위로 좁게 split하여 peak footprint를 억제해야 합니다.

3. **스크롤 vs 경계 조절 2D 제스처 충돌 회귀**
   - **위험**: 타임라인 드래그 스크롤 제스처와 자막 미세 조정 화살표 드래그의 터치 타겟(Hit Test Area)이 좁은 iPhone 스크린 내에 밀집되어, 사용자가 스크롤을 하려다 자막 싱크를 망가뜨리거나 경계선을 늘리려다 타임라인이 튀어버리는 제스처 혼선이 발생합니다.
   - **대책**: iPhone 모드에서는 `TimelineTrackpadGesturePolicy` 내의 minimumGestureDistance를 10pt 이상으로 강화하고, 자막 화살표(Arrow handle) 터치 핫스팟만 투명 패딩으로 2.5배 확장하여 제스처 수직/수평 축 판정을 명확히 이원화해야 합니다.

defer:
- 저사양 iPhone 전용으로 Whisper 모델의 비트 정밀도를 4-bit quantized 형태로 다운그레이드 패키징하는 ML 최적화 스프린트는 post-v1으로 보류합니다.

덱스 확인 포인트:
- **iPhone 가로/세로 분기 정책**: iPhone 테스팅 시 세로 모드(portrait)를 강제 락(Lock)하고 가로 모드(landscape)에서만 편집을 허용하여 compact UI layout overflow의 90% 이상을 디자인 단에서 선제 격리할지 여부 조율 필요.
