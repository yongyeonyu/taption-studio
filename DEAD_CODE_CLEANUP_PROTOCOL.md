# 미사용 코드 정리 프로토콜 (KPD 제거 → Dex 빌드·테스트 검증)

`DEX_HANDOFF_PROTOCOL.md`의 하위 절차다. 역할 경계·빌드 락·디스크 규율·baseline 대조
방식 등 공유 규칙은 그 문서를 그대로 따르고, 여기서는 이 작업 고유의 트리거와
배치 절차만 정의한다.

## 근거 데이터 (2026-07-30 스캔)

Periphery 3.8.0으로 `Taption` + `TaptionSubtitlePolicy` 타겟 전체(5,652개 .swift 파일)를
스캔한 결과. 원본은 이 저장소가 아니라 **로컬 공유 메일박스**에 있다 (KPD·Dex 둘 다
같은 Mac이므로 git 없이 바로 읽는다):

```
handoff/dead-code-audit-2026-07-30/
├── periphery-scan-raw.json            ← 원본 JSON(2,076개 전체 finding)
├── unused-functions-variables.txt     ← 참조 0회, 997건 (파일 / 줄 / 소스텍스트)
└── assign-only-properties.txt         ← 대입만 되고 안 읽힘, 776건 (같은 형식)
```

- **참조 0회(unused)** 997건 — 선언 이후 호출·읽기·쓰기가 전혀 없음. 삭제 후보 신뢰도 최상.
- **대입전용(assignOnlyProperty)** 776건 — 값은 계속 쓰지만 읽는 코드가 없음. 로직
  누락일 수도 있으니 무조건 삭제하지 말고 항목별로 "정말 안 쓰는지" 먼저 판단한다.
- 표본 점검(997건 전수의 attributes/modifiers)에서 SwiftUI `body`, `override`, `@objc`
  패턴은 0건이었다. 다만 정적분석은 문자열/리플렉션 기반 동적 호출(셀렉터 문자열,
  `NotificationCenter` name, KVO keyPath, `CodingKeys`, environment key 문자열 등)을
  못 본다 — 이건 개별 확인이 반드시 필요하다.

## 삭제 전 개별 안전 확인 (KPD, 각 항목마다)

목록에 있다고 곧바로 지우지 말고, 삭제 전 다음을 grep으로 확인한다:

1. 이름이 문자열로 참조되는가 — `#selector`, `NSStringFromSelector`, `Notification.Name`,
   KVO `keyPath:`, `CodingKeys`, JSON 키 문자열, 로컬라이제이션 키.
2. 프로토콜 요구사항의 기본 구현인가 — 다른 타입이 프로토콜을 통해 이 멤버를
   간접 호출할 수 있는가.
3. `assignOnlyProperty` 항목은 "왜 읽는 코드가 없는지"부터 판단 — 진짜 죽은 상태인지,
   빠진 로직인지 먼저 결론 내고 후자면 별도 버그로 `KPD_OWNER_DIRECTIVES.md`에 올린다
   (이 정리 배치에서 임의로 "고치지" 않는다 — 범위 밖).
4. 애매하면 삭제하지 않고 목록에 남겨둔다. 억지로 0건을 만들지 않는다.

## 배치 규칙

- 배치당 **40~60건**, 같은 디렉터리/모듈 단위로 묶는다(디프가 읽히고, 문제 생기면
  이등분해서 원인 좁히기 쉽다).
- 커밋 메시지 접두어 `chore(deadcode): `. **버전 범프가 아니다** — 이 커밋은
  `DEX_HANDOFF_PROTOCOL.md` §3의 범프 트리거를 타지 않는다(아래 Dex 절차가 별도 트리거).
- 커밋 전 로컬에서 최소 1회 generic Release 빌드를 통과시킨다(이미 AGENTS.md 표준 절차).
- 배치 완료마다 재스캔해서 잔여 건수를 갱신한다:
  ```bash
  cd ios && periphery scan --project taption.xcodeproj --schemes Taption \
    --format json --exclude-tests --relative-results > /tmp/periphery-rescan.json
  ```
  제거로 인해 새로 드러나는 미사용 항목(체인의 다음 고리)도 이 재스캔이 잡는다.

## Dex 검증 (빌드+테스트 전용 — 설치 사이클과 분리)

- **트리거**: `chore(deadcode): ` 접두어 커밋. 버전 범프 여부와 무관하게, 이 접두어를
  보면 아래 절차를 수행한다(범프 감시 루프와 별도 조건 — 둘 다 있는 커밋은 둘 다 수행).
- **수행**: 전용 워크트리에서 generic 빌드 + **전체** 유닛/UI 테스트 스위트(포커스드 아님
  — 전역 삭제라 소유 범위를 특정할 수 없다) + `DEX_HANDOFF_PROTOCOL.md` §4 기준
  baseline(같은 소스 revision의 known-failure 집합) 대조.
- **기기 설치는 하지 않는다.** 행동 불변 리팩터이므로 다음 정식 버전 범프 때 자연히
  기기 검증된다. 새 실패가 baseline을 초과하면 즉시 FAIL로 기록하고 KPD가 원인을
  파악할 수 있도록 원문을 남긴다 — 그 배치의 삭제 중 하나가 실제로는 쓰이고 있었다는
  뜻이다.
- **핸드오프 위치**: `handoff/deadcode-<UTC타임스탬프>/summary.md` — 버전 사이클 폴더
  (`<버전>-<빌드>-<UTC>/`)와 이름으로 구분해 감시 루프가 혼동하지 않게 한다. 형식은
  `DEX_HANDOFF_PROTOCOL.md` §2의 summary.md 규칙을 그대로 따른다.

## 종료 조건

- 재스캔 잔여가 0에 가까워지거나(진짜 0은 애매 항목 보류로 인해 안 될 수 있음), 오너가
  중단을 지시하면 종료.
- 마지막 배치 랜딩 후 `KPD_OWNER_DIRECTIVES.md`에서 이 항목을 삭제한다(이력은 git log).
