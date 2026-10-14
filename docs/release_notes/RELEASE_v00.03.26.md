# Taption 00.03.26 (330)

- Release app version: `00.03.26`
- Document version: `00.03.26-ios`
- App build number: `330`
- Request: `DEV014R480`. 대표님 승인 범위는 main 커밋·iPad 직접 설치·동일 조건 비교 검증이며 푸시·TestFlight 업로드는 제외한다.
- Candidate source: `1c69eac68e4dbc3251d0e805a7738fb58744c4b6`. clean main에서 빌드했고 설치 앱의 전체 SHA와 일치한다. `ios/Reports/DEV014R480/candidate-commit.json`. 후속 문서 전용 커밋은 새 앱 후보가 아니다.

## Changes

- 전체 Whisper STT2 비교에서 STT1 빈 구간 후보 준비를 첫 모델 수명에 묶고, STT2 전체 비교 뒤 같은 모델로 독립 확인한다. 후보가 있을 때 모델 준비 4→2회, 후보가 없을 때 3→2회를 목표로 하며 동시 모델 상주를 허용하지 않는다.
- 요청·모델·FPS·자막·빈 구간 계획이 달라지면 준비 값을 재사용하지 않는다. 선택형 STT2/Apple Speech·보호 편집·취소/실패·resource gate·프레임 단위 gap 계획·최종 게시를 유지한다.
- STT2 모델 준비와 빈 구간 준비/확인/캐시 해제의 단계별 시간을 남긴다. 모델 준비는 전체 STT2 시간에 포함된다. 원래 STT2 runtime wall과 새 runtime wall만 단독 비교하지 않는다.
- 개발 규칙에 Device Hub를 연결 실기기 UI/동작 검증의 기본 경로로 명시했다.

## Evidence status

- STT014R479 정확 selector 32/32 PASS·실패/스킵/누락 0, 최종 계측 포함 앱 빌드 PASS. 후보 컷 직전 소스 입력 3,022개가 해당 검증 해시와 일치한다. 버전 소유 파일 외 기능 소스를 추가 변경하지 않는다. `ios/Reports/STT014R479/result.md`.
- 모델 수명·확인 cue/word·다른 STT2 텍스트 거부·중간 취소/편집·계획 무효화의 집중 검증을 재사용한다. 실제 모델 속도와 청취 품질은 이 검사만으로 확정하지 않는다.
- 기존 설치329의 동일 42.926초 사본/Large STT1·Turbo STT2 전체 비교/VAD ON·컷 OFF 기준은 첫 실행198.235초, 반복22.610초다. 이 차이는 동일329의 초기/반복 조건 차이이며 코드 개선율이 아니다.
- 330 버전 정적 일치·정확 버전 checkpoint1/1·canonical device 빌드/서명 PASS. iPadOS27.0.1/iPad Pro 설치/실행/전체SHA readback 일치. 검증 후 후보 입력3,022개 불변. `ios/Reports/DEV014R480/result.md`.
- Device Hub 정상 생성3회·자동자막 단계 중지1회. 같은42.926초 사본/설정의 반복 전체21.708·22.435초, gap4.628·4.656초를 관측했다. 이전329 반복 전체22.610/gap6.007초보다 감소했지만 표본/계산gain/인식 경계 차이가 있어 보편적 개선율로 확정하지 않는다. 실제 prepared reuse·STT2 캐시 유지/독립 확인/해제·STT1 12행 유지 확인. 양성 gap 추가는0개다.
- 원래 큐JSON·native39파일 바이트 동일, STT2 OFF 저장·원래 큐 미리보기 복귀. 대표님 승인 iCloud 진단 패키지의 헤더/현재session/전체SHA를 대조했다. 수집 연결 실패는 제품 실패로 세지 않는다.
- archive·TestFlight 업로드/처리/Internal 변경 없음.

## Candidate-specific unproved gates

- 최초 준비 지연: 첫330 전체392.668초 중 STT1 사전 준비 대기197.422초 후 cancelled/fallback, STT2 준비175.348초. 오디오 준비0.835초와 구분하며 최초 모델 준비의 세부 원인은 미확정이다. 반복 표본 확대·양성 gap 추가 품질·STT2/확인 단계 취소는 미완료다. 자동자막 중지 후 부분 자막 유지 관측을 이전 결과 전체 복원으로 보지 않는다.
- 장시간 peak memory/발열, 청취/음성 싱크, 큐 전체·복수 출력/폴더·편집 trim/cut, iPhone 및 대표님 직접 손가락/트랙패드 입력은 별도 미완료 기준을 유지한다.
- 기존329에서 관측한 STT2 후처리 진행 중100% 표시 문제는 별도 미완료다. 실제 완료는 상세 단계와 combined_run_completed 로그로 판정한다.
- 앞선 후보의 미완료 짧은 세그먼트/VAD 표시·그룹/설정 복원 등은 각 temp/test 항목에 유지한다.
