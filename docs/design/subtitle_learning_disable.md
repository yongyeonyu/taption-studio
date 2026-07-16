# Subtitle Learning — reversible disable

The release UI is intentionally hidden while the menu-window UI is unified.
`SubtitleLearningFeature.isEnabled` is the single visibility gate for the
settings entry point and the presentation sheet. Core models and views remain
in the target; re-enabling is a flag change followed by the planned UI pass.

The tripwire test `SubtitleLearningFeatureTests.subtitleLearningSurfaceStaysDisabled`
keeps this product decision explicit.
