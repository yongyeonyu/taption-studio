# [KPD → Dex] #6 레버 C/E — 저줌 LOD (양자화 + 블록 coalescing), 순수 코어 (device-free)

- 기준: origin/main = `cea735a` / 01.00.70 (127). 브랜치: `claude/editor-bugs-timeline-perf-ifkqbf` (PR #2).
- 합의 순서 B→D→A→**C/E**의 tail(LOD 폴리시). B 랜딩, D/A는 PR #2.
- **주의(정직)**: advisory 기준 C/E는 **가장 작은 레버**. 실이득은 A/D 적용 후 남는 sub-pixel/저줌
  블록밀도 비중에 달려 있어 **device 측정으로 가치 확인 후 배선** 권장. bucket/threshold는 device 튜닝값.
- KPD는 Linux → 순수 코어+테스트. 서명/렌더 배선 + 튜닝 + proof = Dex 레인.

## C — 줌-aware geometry 양자화 (`SegmentTimelineStaticRenderQuantizationPolicy`)

static 서명이 rect를 full precision으로 구분 → 저줌 이동 시 비가시 sub-pixel 이동도 `.geometry`로 침.
- `quantizationBucket(contentPointsPerScreenPixel:minimumBucket:)`: 화면 1px에 대응하는 content
  포인트의 절반(비가시 한계), floor 하한. (contentPointsPerScreenPixel = 가시 content폭 / viewport폭)
- `quantize(_:bucket:)`, `quantizedRect(_:bucket:)`: rect x-edge만 bucket 격자에 스냅(세로는 zoom 불변).
  sub-bucket 이동은 동일 rect로 collapse → 서명 안정.
- 배선(Dex): `SegmentTimelineStaticRenderSignature` build 시 rect를 `quantizedRect`로 통과.
  bucket 크기 비가시성 device 확인(과하면 블록이 눈에 띄게 점프).

## E — 저줌 블록 coalescing (`SegmentTimelineLowZoomBlockCoalescingPolicy`)

저줌에서 1px 미만 인접 블록은 텍스트 판독 불가인데 각자 primitive·geometry 민감도 유발.
- `coalesce(blocks:minRenderWidth:) -> [AggregateBlock]`: 인접 **같은 kind(gap/subtitle)** sub-threshold
  블록의 최대 run을 union rect 1개로 병합. threshold 이상 블록은 그대로 통과, kind 경계(gap↔subtitle)는
  항상 분리(fill 색 정합). `AggregateBlock { ids:[UUID], rect, isGap }`로 소스 id 보존.
- 효과: block.count·geometry 민감도·글리프 raster 동시 감소. minRenderWidth<=0이면 전체 통과(무효).
- 배선(Dex): 저줌 임계에서 렌더 블록 리스트에 적용, aggregate는 fill-only(텍스트 없음). threshold device 튜닝.

## 검증 (KPD device-free)

`TimelineRenderSurfaceStaticCacheTests` +4:
- C: sub-bucket 이동 collapse / supra-bucket 구분 / bucket 밀도 스케일·floor.
- E: 인접 same-kind run 병합 + wide 통과 + kind 경계 분리 / threshold 비활성·empty 통과.
기존 경로/테스트 미변경(순수 additive).

## 인계
- 리뷰 → **device 측정으로 C/E 가치 확인** → 필요분만 배선(bucket/threshold 튜닝) → proof → land = Dex.
- #6 device-free 레버(B/D/A/C/E) 순수 코어 상한 도달. 이후는 Dex 배선·device 결과 기반.
