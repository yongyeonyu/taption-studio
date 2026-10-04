# Taption 00.02.77 (281)

- Release app version: `00.02.77`
- Document version: `00.02.77-ios`
- App build number: `281`
- Request: `PRJ005F319` / `ALL005E320`.
- Candidate source: exact clean commit recorded before the development-device build under `ios/Reports/PRJ005F319/`.

## Changes

- Synchronize the primary project title after successfully applying an opened FCPXML timeline. Use its first clip name independently of the restored selected clip; an empty timeline uses the project filename stem.
- Preserve project format, media, queue results, correction data and import engines.

## Evidence status

- Before candidate cut: serialized Xcode27 build-for-testing succeeded for the title fix and three focused FCPXML open selectors. This proves compilation only, not executed tests or installed281.
- Candidate281 source `1057555d402ca0c994bb72a32524bb29116f509c`: clean canonical Xcode27 Debug build/signing, install registry and actual Help version/build/full-SHA matched. Four exact focused selectors executed4/passed4/failed0/skipped0 with selector and zero gates. The separate RemoteControl UI host executed1/passed1/failed0/skipped0.
- Physical title proof: saved-list, native-folder and transfer opens each switched from0074 toQA0075 with the correct header; Cancel, Recent and reopen matched. Both managed imports verified7/7 manifest entries and matching SRT/original-recognition bytes. Explicit group open intentionally displays archived children; retain that observation separately from cold queue recovery. Restore original23 visible/20 archived queue and test-owned preference changes; relaunch readbacks matched. See `ios/Reports/PRJ005F319/delivery-verdict.json`.
- Prior280 project-open/import and prior correction/queue evidence remain separate under PRJ004U318 and COR004V314/COR004D317.
- OPEN: all remaining temp.md gates, including correction application/Undo, queue/group edit and restore, timeline touch/keyboard, Help, iPhone, original camera-media sync, audio listening, resource and performance measurements.
- Original21 camera MP4, AUDI_A6 and real long Photos input are unavailable now. Run independent checks first; do not substitute LRF or synthetic proof for those gates.
- NOT_RUN: archive/export/upload/ASC/Internal/TestFlight281. Final distribution waits for mandatory original-media and owner touch/listening gates.
