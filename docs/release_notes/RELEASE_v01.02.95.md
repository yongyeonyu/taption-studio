# RELEASE v01.02.95

Release app version: `01.02.95`
Document version: `01.02.95-ios`
App build number: `327`

Status: `PLAYHEAD_WIDGET_TONE_CANDIDATE` / `NOT_UPLOADED`

## 변경
- 플레이헤드 시간/프레임 위젯(`widget.playhead.time_frame`)과 자막 미리보기
  위젯: 검정(0.72/0.85) 배경 → 램프 최암색 `surfaceRecessed`(#1F1E1C, 0.92).
  시간 위젯의 시안 프레임 텍스트는 테마 정보색(`infoAccentColor`) 추종.
- v326 테마 색-패밀리 + v325 집계 포함. 검증은 kpd-main **구현 순서 큐**로 진행
  (outbox 참조).
