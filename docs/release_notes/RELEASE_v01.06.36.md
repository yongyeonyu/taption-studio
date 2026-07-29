# Taption 01.06.36 (668)

- Release app version: `01.06.36`
- Document version: `01.06.36-ios`
- App build number: `668`

The two freezes the owner hit while using 667, plus the work that was
finished when this build was cut.

## The freezes

**Twelve seconds on project open.** The scan that finds a source's first and
last presentation time reads every sample buffer to the end of the file,
synchronously, and it was running on the main actor — the enum holding it
carries no nonisolated marker, and with MainActor default isolation that is
enough to bind it, while approachable concurrency makes the nonisolated
async caller inherit rather than escape. The background Task around it never
helped. Only the scan moves, and the peaks hash identically before and
after. The device probe recorded 12,103ms held in one stretch.

The same window explains the 62 seek settles that timed out: every one of
them falls inside it, and after it closes only one does.

**The keyboard hid but the layout stayed.** Mode and keyboard visibility
came from two separate sources, so they could disagree, and the log caught
them disagreeing. The only recovery path gated itself on the editing state
it existed to unwind. Both now derive from one threshold.

## Also in this build

- Silence rows highlight, and the timing button closes a gap from both
  sides — which turns out to have been broken rather than absent, since it
  scanned a document that synthesised silence never appears in.
- A trackpad shuttle and frame detents.
- The project card no longer overflows its popup; filling cells were
  reporting a size that ignored the offered width.
- Beta folder gone, its exports moved into Release, admin mode deleted.
- STT2 open to everyone, chapters menu always present.
- Light-theme handles no longer multiply themselves navy.

## Not verified

No device run. The two freezes are pinned by tests with mutation checks and
diagnosed from the owner's own log, but neither has been reproduced by hand
on hardware. Several tracks were stopped mid-verification to cut this
build, so their focused test counts are outstanding.
