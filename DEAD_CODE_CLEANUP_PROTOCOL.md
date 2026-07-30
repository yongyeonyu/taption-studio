# 미사용 코드 정리 프로토콜 (Dex 전담 실행 — 전용 브랜치, main 직접반영 금지)

`DEX_HANDOFF_PROTOCOL.md`와 `.agents/skills/taption-device-handoff/SKILL.md`의 하위
절차다. 빌드 락·디스크 규율·baseline 대조 방식은 그 문서들을 그대로 따른다.

## ⚠️ 역할 예외 — 이 작업에 한함

`DEX_HANDOFF_PROTOCOL.md` §1과 `taption-device-handoff` 스킬은 "Dex는 소스를 절대
수정·커밋·푸시하지 않는다"를 원칙으로 못박고 있다. **이 문서는 오너가 2026-07-30
직접 승인한 그 원칙의 유일한 예외다** — 미사용 코드 정리에 한해 Dex가 안전확인부터
삭제·커밋까지 전부 수행한다. 다른 어떤 작업에도 이 예외를 확장하지 마라.

예외는 무제한이 아니라 아래 울타리 안에서만 유효하다:

- **전용 워크트리 + 전용 브랜치에서만 작업한다.** 버전 검증 루프가 쓰는
  `/Users/u_mo_c/Documents/taption-dex`가 아니라 새 워크트리를 판다(그 루프는 주기적으로
  `origin/main`으로 detach-checkout하므로 같은 자리에서 장기 작업을 하면 폴링이 진행
  중인 정리 작업을 날려버린다):
  ```bash
  git -C /Users/u_mo_c/Documents/taption worktree add \
    /Users/u_mo_c/Documents/taption-dex-deadcode -b dead-code-cleanup origin/main
  ```
- **`origin/main`은 절대 직접 건드리지 않는다.** 커밋도 푸시도 `dead-code-cleanup`
  브랜치로만: `git push origin dead-code-cleanup`. main으로의 merge/rebase/fast-forward는
  시도하지 않는다 — 그건 KPD/오너가 브랜치를 리뷰한 뒤에 한다.
- 이 작업 동안에도 버전 설치 검증 루프(`taption-dex` 워크트리, 범프 감시)는 평소대로
  계속한다. 서로 다른 워크트리라 충돌하지 않는다 — 빌드 락만 공유해서 직렬화된다.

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

## 삭제 전 개별 안전 확인 (Dex, 각 항목마다)

목록에 있다고 곧바로 지우지 말고, 삭제 전 다음을 grep으로 확인한다:

1. 이름이 문자열로 참조되는가 — `#selector`, `NSStringFromSelector`, `Notification.Name`,
   KVO `keyPath:`, `CodingKeys`, JSON 키 문자열, 로컬라이제이션 키.
2. 프로토콜 요구사항의 기본 구현인가 — 다른 타입이 프로토콜을 통해 이 멤버를
   간접 호출할 수 있는가.
3. `assignOnlyProperty` 항목은 "왜 읽는 코드가 없는지"부터 판단 — 진짜 죽은 상태인지,
   빠진 로직인지 먼저 결론 내고, 후자로 보이면 그 항목은 삭제하지 말고 진행 로그
   (아래 §진행 기록)에 "버그 의심"으로 남긴다. 이 정리 배치에서 임의로 "고치지"
   않는다 — 범위 밖이고, KPD/오너가 `KPD_OWNER_DIRECTIVES.md`로 옮길지 판단한다.
4. 애매하면 삭제하지 않고 목록에 남겨둔다. 억지로 0건을 만들지 않는다.

## 배치 규칙 (Dex가 직접 수행)

- 배치당 **40~60건**, 같은 디렉터리/모듈 단위로 묶는다(디프가 읽히고, 문제 생기면
  이등분해서 원인 좁히기 쉽다).
- 배치 순서: 삭제 → **로컬에서 generic Release 빌드 1회 통과** → **전체 유닛/UI
  테스트 스위트** 실행(포커스드 아님 — 전역 삭제라 소유 범위를 특정할 수 없다) →
  `DEX_HANDOFF_PROTOCOL.md` §4 기준 baseline(같은 소스 revision의 known-failure
  집합) 대조 → 여기까지 통과해야 커밋.
- 새 실패가 baseline을 초과하면 그 배치를 커밋하지 말고 원인 항목(방금 지운 것 중
  하나가 실제로는 쓰이고 있었다는 뜻)을 되돌린 뒤 다시 검증한다.
- 커밋 메시지 접두어 `chore(deadcode): `. **버전 범프가 아니다** — main으로 가지
  않으므로 `DEX_HANDOFF_PROTOCOL.md` §3의 범프 트리거·설치 사이클과 아예 무관하다.
- 빌드는 `ios/Scripts/build_lock.sh`로 여전히 직렬화한다(버전 검증 루프와 락 공유).
- 배치 완료마다 재스캔해서 잔여 건수를 갱신한다:
  ```bash
  cd ios && periphery scan --project taption.xcodeproj --schemes Taption \
    --format json --exclude-tests --relative-results > /tmp/periphery-rescan.json
  ```
  제거로 인해 새로 드러나는 미사용 항목(체인의 다음 고리)도 이 재스캔이 잡는다.
- 배치마다 `git push origin dead-code-cleanup`으로 브랜치를 갱신해 진행 상황이
  중간에 끊겨도 남는다.

## 진행 기록

`handoff/dead-code-cleanup-progress.md` (버전 사이클 `summary.md`들과 이름으로
구분되는 단일 누적 파일 — 배치마다 새 폴더를 만들지 않는다) 에 배치마다 한 줄:

```
<UTC 시각> | 배치 N | 커밋 <SHA> | 삭제 K건 (미사용 X · 대입전용 Y) | 재스캔 잔여 M건 | 보류/버그의심 항목 있으면 요약
```

## main 랜딩 (Dex가 하지 않는다)

Dex는 `dead-code-cleanup` 브랜치를 계속 갱신만 한다. 잔여가 충분히 줄었거나 오너가
중단을 지시하면, 진행 기록에 종료를 명시하고 멈춘다. **브랜치를 main으로 병합하는
것은 KPD 또는 오너의 몫이다** — diff 리뷰 후 결정한다. Dex는 여기서 손을 뗀다.

## 종료 조건

- Dex 쪽: 재스캔 잔여가 0에 가까워지거나(진짜 0은 애매 항목 보류로 인해 안 될 수
  있음) 오너가 중단을 지시하면 배치 작업을 멈추고 진행 기록에 종료를 명시한다.
- KPD/오너 쪽: `dead-code-cleanup` 브랜치를 리뷰해 main으로 병합한 뒤에야
  `KPD_OWNER_DIRECTIVES.md`에서 이 항목을 삭제한다(이력은 git log). 병합 전까지는
  이 항목을 "덱스 진행 중 — 브랜치 리뷰 대기"로 유지한다.
