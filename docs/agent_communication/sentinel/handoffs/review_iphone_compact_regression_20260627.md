DEX_REVIEW_READY
역할: 서린 (QA / false confidence / fixture truth)
범위: iPhone compatibility / compact UI regression audit
읽은 파일:
- [docs/project_reference/COMPATIBLE_DEVICES.md](file:///file:///Users/u_mo_c/Documents/taption/docs/project_reference/COMPATIBLE_DEVICES.md)
- [ios/Taption/Core/Common/Utilities/TaptionOrientationPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Utilities/TaptionOrientationPolicy.swift)
- [ios/Taption/Core/Common/Utilities/DeviceResourceManager.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Utilities/DeviceResourceManager.swift)

결론:
Taption의 차기 로드맵인 **iPhone 및 Compact UI 대응 호환성**에 있어, 물리적 디바이스 자원(메모리 락) 제약과 비좁은 화면폭(375pt 내외)에서의 레이아웃 붕괴 및 터치 제스처 충돌로 인한 데이터 파괴 위험(False-Confidence Risk)을 Skeptical한 QA 관점에서 검토하고 방어 대책을 수립했습니다.

findings:
1. **Compact 화면폭(375pt~430pt) 하에서의 NLE 레이아웃 파괴 및 오버플로우**
   - **위험**: iPhone 세로 모드(Portrait)의 극도로 좁은 가로폭 조건에서, 기존 iPad 전용으로 설계된 타임라인 줌 위젯, 오디오 파형 트랙, 설정 팝업 버튼들이 겹치거나 잘려 나가 클릭 인터랙션이 불가능한 상태가 됩니다.
   - **대책**: Horizontal size class가 `.compact` 일 때 에디터의 하단 도구바 단추를 텍스트 생략형 아이콘으로 대체하고, 타임라인 눈금자의 최소 줌 마진을 8초에서 4초 수준으로 좁혀 compact 스케일링을 강제 적용해야 합니다.

2. **메모리(RAM) 스펙 다운에 의한 OOM Jetsam Crash 리스크**
   - **위험**: M시리즈 RAM을 탑재한 고사양 iPad 계열과 달리, iPhone(특히 구형 모델, 2GB~4GB RAM)은 메모리 압박에 매우 취약합니다. Whisper 모델 적재(200MB 이상), 프레임 이미지 캐싱, 비디오/오디오 스트리밍 틱이 동시 동작할 경우 300MB peak 임계치를 초과하여 OS에 의해 백그라운드 킬(OOM)될 위험이 매우 큽니다.
   - **대책**: `DeviceResourceManager.swift` 에서 `.phone` 감지 시 자막 스타일 렌더러 캐시 크기를 50% 수준으로 타이트하게 클램핑하고, Whisper 인식 엔진 스레드 수(`transcriptionWorkerCount`)를 강제로 1개로 직렬화 고정하여 OOM을 억제해야 합니다.

3. **터치 제스처 판정 충돌 및 의도치 않은 자막 변조(Interaction Churn)**
   - **위험**: 화면이 좁은 iPhone에서는 '타임라인 스크롤링' 제스처와 '자막 양끝 바운더리 핸들 미세 드래그' 제스처의 공간적 마진이 겹치게 됩니다. 유저가 화면을 넘기려 문질렀을 때 자막 조절 핀이 잡혀 늘어나거나 꼬이는 데이터 변조 리스크가 극대화됩니다.
   - **대책**: compact UI에서는 시간 조절 핀의 터치 판정 2D 축 감도(`TimelineTrackpadGesturePolicy`)를 2.5배 이상 둔화(damping)시키고, 플레이헤드 근처에서의 드래그 오프셋 임계값(dead-zone)을 확대하여 조작 실수를 게이팅해야 합니다.

defer:
- iPhone 디스플레이 가치 보정을 위한 Haptic Feedback(Taptic Engine 진동 피드백) 연동은 터치 감도 둔화 로직이 수립된 후로 밀어 보류(defer)합니다.

덱스 확인 포인트:
- **iPhone 지원 최소 기종 락**: 메모리 3GB 이하 기종(iPhone SE 2세대 등)을 App Store 배포 대상에서 하드웨어 레벨로 아예 제외할 것인지, 혹은 저사양 성능 프로파일을 통해 저해상도로 억지 지원할 것인지의 제품 사양 결정 필요.
