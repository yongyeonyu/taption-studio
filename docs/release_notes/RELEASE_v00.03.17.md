# Taption 00.03.17 (321)

- Release app version: `00.03.17`
- Document version: `00.03.17-ios`
- App build number: `321`
- Request: `REV013N440`. 320 후보 교차 리뷰에서 확인한 무음 컷·사진 출력 경로를 보완한 다음 iPad와 TestFlight Internal에 전달한다.
- Candidate source: `b6aa99bdd0da1d4a5348c54c61753753fc53f118`. TestFlight iPad 앱의 세부 버전 화면에서도 전체 SHA가 일치한다.

## Changes

- VAD 결과가 영상 범위를 벗어나면 일부 결과만 신뢰해 무음 삭제를 진행하지 않도록 했다. 자동 삭제 후 플레이헤드가 남은 영상의 동일 위치 또는 접합 지점으로 이동한다.
- 대기열 사진 출력은 저장 전 읽기·쓰기 권한을 확인해, 추가만 허용된 상태에서 사진은 만들어지고 작업이 실패로 표시되는 경로를 차단했다. 전달 중 취소된 결과는 완료로 표시하지 않는다.

## Evidence status

- 수정 전 실패 재현, 수정 후 iPad Pro M5 iOS 27 시뮬레이터의 관련 17개 검사 통과와 이전 HDR·스마트 컷 검사 재사용 근거는 `ios/Reports/REV013N440/result.md`에 있다.
- 321 버전 체크포인트 exact 1/1, clean main 후보 고정·푸시, 아카이브/IPA 버전·소스 SHA·서명, TestFlight 업로드 `VALID`·Internal/테스터 1명 노출을 확인했다.
- iPad에서 TestFlight 321을 실제 설치·실행하고 앱 세부 버전의 전체 소스 SHA를 읽었다. 기존 문서 286파일의 경로·크기·수정 시각과 대기열 3,970파일의 경로가 유지됐다. 대기열 메타데이터 3파일은 재실행 중 갱신됐다. 세부 근거는 `ios/Reports/REV013N440/result.md`와 `handoff/00.03.17-321-20261012T233519Z/summary.md`에 있다.

## Candidate-specific unproved gates

- iPad 실제 장시간 VAD→무음 컷→STT→영상 컷 분석/저장·재열기, 실제 사진 출력과 큰 MOV 취소, `IMG_2153` HDR 전환 전/중/후 색감, 사용자 원본의 음성 싱크·청취와 발열.
- 기존 컷과 최종 프레임 복구가 충돌하면 기존 컷을 보존하고 분석을 롤백한다. 기존 컷을 유지하며 복구까지 완료하는 경로는 후속 작업이다.
