# RVFY1201 — re-run of the WAVJMP1129 / PLAYRT1129 behavior tests

- Why: confirm in this session, by test execution, that the fixes committed in a204a841b are present and pass.
- How: `run.sh` (Debug, simulator E71E995E iPad Pro 13-inch, dd-sim lane, build lock). The first attempt failed with exit 70 because the IPDGAT1130 simulator UDID no longer exists.
- Result (`unit.log`, `unit.xcresult`): 21 tests in 6 suites passed — NLEClipBodyButtonActionPolicyTests, NLEClipBodyDragOwnershipPolicyTests, PlaybackRatePolicyTests, PlaybackRateButtonLayoutPolicyTests, PlaybackRateStoreTests, VideoPlaybackUXControllerRateTests.
- Remaining: owner hand checks in `docs/planning_queue/test.md` (WAVJMP1129, PLAYRT1129).
