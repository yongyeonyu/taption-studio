DEX_REVIEW_READY
역할: 한결
범위: mobile cut-boundary snap design only; no code changes
읽은 파일:
- [SubtitleBoundarySnapping.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleBoundarySnapping.swift)
- [timeline_subtitle_segment_editing.py](file:///Users/u_mo_c/Downloads/ai_subtitle_studio/ui/editor/ux/timeline_subtitle_segment_editing.py) (Desktop)
- [_native_cut_boundary.cpp](file:///Users/u_mo_c/Downloads/ai_subtitle_studio/core/native/_native_cut_boundary.cpp) (Desktop)

결론:
모바일(iPhone/iPad) 환경에서 실시간 렌더링 성능(120Hz/60Hz)을 완전히 보장하고 프레임 드랍(Hitch) 및 배터리 과열을 예방하기 위해, 드래그 중의 실시간 디코딩을 원천 차단하고 **"백그라운드 사전 연산 & 캐싱(AVAssetReader + Luma MAD + Local Median Adaptive Thresholding)"** 방식을 채택하는 것이 가장 안전하고 가벼운 설계입니다.

findings:
1. **데스크탑 컷 감지 로직의 Parity 분석**
   - 데스크탑의 컷 경계 감지(`_compute_live_cut_boundary_scores_standalone`)는 무거운 Dense Optical Flow 대신, 프레임을 96픽셀 크기 그레이스케일/컬러 이미지로 초소형 축소한 뒤 인접 프레임 간의 평균 절대 오차(Mean Absolute Difference, MAD)를 구하는 경량 알고리즘을 사용합니다.
   - 컷 후보 추출 시 로컬 중간값(Median) 대비 오차량의 튀는 강도(`median_score + 7.0` 및 로컬 클러스터링)를 기준으로 Adaptive Threshold를 설정해 카메라 팬(Pan)이나 연속 움직임에 유연하게 대응합니다.

2. **모바일 스냅 엔진과의 통합 Seam**
   - Taption의 iOS 스냅 구조(`SubtitleBoundarySnapping.swift`)는 이미 `candidates(from:...)`에서 여러 스냅 타겟(VAD, subtitle, gap, playhead, timeline)을 하나의 정렬된 후보 배열(`[SubtitleBoundarySnapCandidate]`)로 병합하고, 이진 탐색(`firstCandidateIndex`)을 통해 즉각적으로 스냅 대상 프레임을 반환합니다.
   - 따라서 별도의 복잡한 실시간 물리/그래픽 연산 없이, 비디오의 컷 경계 프레임 인덱스 목록(`[Int]`)만 백그라운드에서 캐시로 확보되면 `kind: "cut"`으로 후보 배열에 넣어주기만 하면 기존 스냅 파이프라인에 완벽히 통합됩니다.

3. **모바일용 경량 설계 후보군 비교**
   - **후보 A (백그라운드 사전 연산 & JSON 캐싱) [가장 추천]**
     - *동작*: 비디오 임포트 시점(또는 최초 재생 준비 시점)에 `AVAssetReader`를 통해 비디오 프레임을 순차 디코딩하고, Luma(Y) 채널만 Accelerate.framework(`vImageScale`)를 이용해 64x64 이하로 초소형 축소한 뒤 MAD를 계산합니다. 감지된 컷 경계 프레임 목록을 프로젝트 메타데이터 JSON에 캐싱합니다.
     - *장점*: 드래그/재생 중 추가 연산이 완전히 \(O(1)\)에 수렴하여 렌더링 스레드에 영향이 전혀 없습니다.
     - *단점*: 최초 임포트 시점에 백그라운드 CPU 소모가 발생하나, QoS를 `.background`로 제한하여 사용자 경험을 해치지 않고 처리할 수 있습니다.
   - **후보 B (I-Frame/Keyframe 메타데이터 근사 분석)**
     - *동작*: 비디오의 디코딩 없이 Sample Cursor(`AVSampleCursor`)를 활용하여 파일 인덱스 테이블의 키프레임(I-frame) 타임스탬프 목록만 추출합니다.
     - *장점*: 디코딩 연산이 전혀 없으므로 분석 속도가 ms 단위로 끝나며 배터리 소모가 거의 없습니다.
     - *단점*: 인코더 설정에 따른 정기적 키프레임(장면 전환이 아닌 구간)이 포함되거나, 정작 실제 컷 경계에서 키프레임이 생성되지 않은 미세 장면 전환을 놓치는 오진/미진 위험이 큽니다.
   - **후보 C (드래그 중 온디맨드 윈도우 스캔)**
     - *동작*: 사용자가 드래그를 시작하면, 드래그 핸들 기준 앞뒤 \pm 1~2초 범위의 비디오 프레임들을 비동기 디코딩하여 실시간으로 MAD를 계산합니다.
     - *위험 (치명적)*: 드래그하는 120Hz/60Hz 렌더링 루프 중에 비동기 디코딩 스레드가 집중되면 렌더링 히치(Hitch)를 유발하며, 컷 경계 감지 딜레이로 인해 스냅 가이드라인이 드래그 속도를 쫓아오지 못하고 버벅이는 UX 정체가 발생합니다.

4. **모바일 핵심 최적화 세부 설계 (후보 A 적용 시)**
   - **디코딩 옵션**: `AVAssetReaderTrackOutput` 설정 시 `kCVPixelBufferPixelFormatTypeKey`를 `kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange`로 주어 디컴프레션 시점에 그레이스케일(Y 채널)만 바로 리드하고, RGB 변환 오버헤드를 생략합니다.
   - **메모리 절약**: CVPixelBuffer의 Y 평면 포인터를 Accelerate.framework의 `vImage_Buffer`로 직접 래핑한 뒤 vImageScale을 사용하여 CPU 수준에서 극도로 빠르게 크기를 축소해 메모리 할당을 최소화합니다.

defer: none

덱스 확인 포인트:
1. 컷 스냅 활성화 여부를 기존 "자석 기능(Magnet Snapping)" 스위치에 통합할 것인지, 아니면 "Cut-boundary Snap" 개별 토글로 제공할 것인지 기획 설정 필요.
2. 비디오 교체/삭제 또는 프로젝트 저장/불러오기 시 컷 경계 캐시 메타데이터가 깨지지 않도록 비디오 파일 해시 기반 캐시 검증 로직 도입 필요.
