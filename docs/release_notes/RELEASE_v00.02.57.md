# Taption 00.02.57 (261)

- Release app version: `00.02.57`
- Document version: `00.02.57-ios`
- App build number: `261`
- Delivery request: `IPD002I287`; owner-approved local main commit and iPad development install. No push or TestFlight upload in this cycle.
- Source: exact clean committed candidate recorded in `ios/Reports/IPD002I287/candidate-source.json` before build.

## Changes

- Align narrow queue content to the top and allow the list to fill tall portrait panels while retaining short viewport scrolling.
- Align frame-jump input with keypad width and balance horizontal margins.
- Let settings content fill the bounded popup above its pinned footer instead of leaving a separate spacer.
- Include existing focused queue theme/layout regression coverage.

## Evidence status

- Source behavior: UIP002A286 final simulator queue selectors executed2/passed2/failed0/skipped0. Remote UI audit harness1/1; captured58 JPEGs are bounded observations, not all UI PASS.
- Prior simulator menu/rotation/theme evidence is retained in test.md and Reports/UIX001V280, SEQ001V278 and QUE002V285.
- Candidate0faf0b018e5fdff1ac76b61e57500d6ded73c936: clean device build/signing and wireless install/launch PASS. Installed bundle readback00.02.57/261; built provenance SHA matches candidate. Installed SHA screen readback and physical interaction remain OPEN. Evidence: ios/Reports/IPD002I287/verdict.json. Static version validation is separate from named checkpoint test execution.
- OPEN: physical interaction, clip transition popup and device-only voice UI, unobserved states/all theme and OS Dynamic Type combinations; Help excluded and iPhone deferred.
- Preserve prior OPEN: original failed-five retry, external output/source hashes,0085 listening,reopen/background expiration,memory/thermal,240Hz/120Hz and physical editing gates. Prior260 device automation passcode prerequisite is not considered resolved by this install.
- App Store state:261 not uploaded; no distribution claim.
