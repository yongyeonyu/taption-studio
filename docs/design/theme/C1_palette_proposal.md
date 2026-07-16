# C1 — Dark-gray base + 4 accent themes (color proposal)

**Status: CONFIRMED by owner (2026-07-16) → Base A (Warm Graphite) + Set ① (Tokyo, vivid).**
Implemented: `EditorChromePalette` (warm base + themed accent), `EditorInterfaceSettings.accentTheme`
(+ Codable/legacy default), and the Display-tab swatch picker. Confirmed accents:
Blue `#7AA2F7` (default) · Orange `#FF9E64` · Green `#9ECE6A` · Yellow `#E0AF68`.

> Follow-up (tracked): ~125 hardcoded `Color.cyan` sites across 19 views bypass the palette and
> won't follow non-blue themes yet — see `docs/design/theme/C1_accent_cyan_sweep_followup.md`.

Visual swatch sheet: `docs/design/theme/theme_swatches.png` (rendered on the recommended base).
Research sources: **Tokyo Night**, **One Dark (Atom)**, **Catppuccin Mocha**, **VS Code Dark+/Cursor**, plus **Claude UI** for the warm-gray base tone.

Today the dark UI is `Color.black` base + `Color.cyan` accent (single, hard-coded). C1 replaces the
black base with a **dark gray** and makes the accent a **user-selectable theme** (blue / orange /
green / yellow). White mode stays as-is (already hard-coded off) — untouched by this change.

---

## Decision 1 — BASE tone (one, shared by all 4 themes)

| Ramp role | **A · Warm Graphite** *(Claude tone — recommended)* | **B · Neutral Graphite** | **C · Cool Slate** *(Tokyo Night)* |
|---|---|---|---|
| appBackground | `#1B1A18` | `#1C1D1F` | `#1A1B26` |
| panelBackground | `#232220` | `#242528` | `#20222E` |
| elevated / popup | `#2B2A27` | `#2C2E31` | `#282A38` |
| border | `#3A3833` | `#3A3D42` | `#363A4F` |
| primaryText | `#ECEAE3` | `#E6E8EA` | `#C0CAF5` |
| mutedText | `#8A867E` | `#8B8F95` | `#7A82A8` |

- **A Warm Graphite** matches the spec's "진한 회색(Claude UI 톤)" literally — warm taupe-gray, off-white
  warm text. Evening-warm, not clinical.
- **B Neutral Graphite** — true neutral gray, no temperature bias.
- **C Cool Slate** — Tokyo Night's blue-leaning dark; pairs most naturally with the blue accent but
  tints the whole UI cool.

## Decision 2 — accent shade for each of the 4 themes

Columns are coherent **sets** — each column is one source palette, tuned to coexist:
**col 1 = Tokyo Night (vivid)**, **col 2 = One Dark (muted)**, **col 3 = Catppuccin (pastel)**.

| Theme | ① Tokyo (vivid) | ② One Dark (muted) | ③ Catppuccin (pastel) |
|---|---|---|---|
| **Blue** *(default)* | `#7AA2F7` Periwinkle | `#61AFEF` Sky | `#89B4FA` Pastel |
| **Orange** | `#FF9E64` Coral | `#D19A66` Amber | `#FAB387` Peach |
| **Green** | `#9ECE6A` Lime | `#98C379` Sage | `#A6E3A1` Mint |
| **Yellow** | `#E0AF68` Amber | `#E5C07B` Gold | `#F9E2AF` Butter |

Fills, borders, strokes, and selection tints are **derived** from the chosen accent (opacity ramps),
exactly as the current cyan palette derives them — so picking the hue fixes the whole theme.

---

## Recommendation

**Base A (Warm Graphite) + Set ① (Tokyo Night, vivid):**
Blue `#7AA2F7` · Orange `#FF9E64` · Green `#9ECE6A` · Yellow `#E0AF68`.

Rationale: Set ① colors are drawn from one palette *designed* to harmonize, they hold high contrast
on the warm-graphite base (readable timeline/subtitle chrome), and they're distinctly more modern
than today's single harsh cyan. Set ② (One Dark) is the pick if you prefer a calmer, lower-saturation
feel; Set ③ (Catppuccin) is softest/pastel.

## How to confirm (objective)

Reply with, e.g. **"Base A, Set ①"**, or mix per-theme **"Base A · Blue②· Orange①· Green①· Yellow②"**.
Any base + any per-theme shade is valid. On confirmation I extend `EditorChromePalette`, wire an
accent-theme setting into `EditorInterfaceSettings`, and add the settings selection UI (tests included).
