# Dyad Design System

The gate every screen passes before it is considered done. Source of truth is
`App/Design/DesignTokens.swift`; this document explains the rules and the reasoning.

---

## Banned defaults

Do not use these, ever, not even as a starting point.

| Banned | Instead |
|---|---|
| Inter, Roboto, or system font at one uniform weight | SF Pro Rounded at `.black`/`.heavy` for numerals and headlines, SF Pro at `.medium` for body. Extreme weight contrast, never five shades of medium |
| Purple-to-blue gradients | One signature gradient, coral → amber, everywhere |
| Evenly-spaced 3-card grids of identical rounded rectangles | Vary size and weight by importance. The streak number and rings dominate; everything else is quieter |
| Centred hero with a generic blue "Get Started" button | Gradient, pill-shaped, bottom-anchored for thumb reach |
| Flat white or grey backgrounds | Dark-first with genuine depth: three layered surfaces, real shadows |
| Sharp corners | Continuous curvature only, via `.squircle(_:)` |

---

## Colour

Defined in `Palette`. No view may introduce a colour not listed here.

| Token | Dark | Role |
|---|---|---|
| `canvas` | `#0B0A0F` | Page background. Near-black with a violet cast, never pure black |
| `surface` | `#16141C` | Cards sit on this |
| `surfaceRaised` | `#201D2A` | Chips and pills that sit on cards |
| `textPrimary` | `#F5F3F7` | Near-white, not pure white |
| `textSecondary` | `#9B95A8` | Supporting copy |
| `textTertiary` | `#635D70` | Labels, timestamps, de-emphasised actions |
| `ringTrack` | `#2A2634` | Unfilled ring |
| `hairline` | `#2A2634` | Card borders |
| `danger` | `#FF453A` | At-risk state only |

### Gradients

- **`Grad.signature`** — `#FF6B4A` → `#FFB020`. Rings, primary buttons, check-in glow, rank badges,
  heatmap, Wrapped card. This is the brand.
- **`Grad.partner`** — `#A855F7` → `#FF5C8A`. **The one documented exception to "only one gradient."**
  In a two-person app the most important thing to read at a glance is whose ring is whose, and a
  single gradient cannot express that. Same saturation and warmth family, different hue.

Use `Grad.angular(_:)` on circular strokes so the gradient travels with the ring rather than
sitting behind it.

---

## Type

Four steps, defined in `Typo`. Hierarchy comes from weight contrast, not size alone.

| Token | Face | Size | Weight | Use |
|---|---|---|---|---|
| `displayHero` | SF Pro Rounded | 88 | `.black` (900) | The shared streak count on Today. Nowhere else |
| `display(_:)` | SF Pro Rounded | 56 default, 48–64 range | `.black` (900) | Stats tiles, Wrapped, ring initials |
| `headline(_:)` | SF Pro Rounded | 26 default | `.heavy` (800) | Screen and section titles |
| `button` | SF Pro Rounded | 18 | `.heavy` (800) | Buttons |
| `label` | SF Pro Rounded | 13 | `.heavy` (800) | All-caps micro labels, with kerning |
| `body` | SF Pro | 17 | `.medium` (500) | Body copy |
| `caption` | SF Pro | 13 | `.medium` (500) | Secondary copy, always on a muted colour |

---

## Spacing

**`Space`: 8, 16, 24, 32, 48. These five values are the only spacing permitted in the app.**

No view introduces its own padding or stack spacing number. If a layout seems to need 14, it needs
16 or it needs 8.

| Token | Value |
|---|---|
| `Space.xs` | 8 |
| `Space.sm` | 16 |
| `Space.md` | 24 |
| `Space.lg` | 32 |
| `Space.xl` | 48 |

---

## Radius

Corner radius is a separate design decision from spacing rhythm, so it has its own small fixed set
rather than being forced onto the 8pt scale.

| Token | Value | Use |
|---|---|---|
| `Radius.sm` | 12 | Chips, pills, small controls |
| `Radius.md` | 20 | Buttons, tiles, inputs |
| `Radius.lg` | 28 | Cards, sheets, large surfaces |

Applied via `.squircle(_:)` or `.card(_:border:)`. Never `cornerRadius(_:)` without
`style: .continuous`.

---

## Motion

Defined in `Motion`. Every state change animates; nothing in this app cuts.

| Token | Use |
|---|---|
| `standard` | Default transition |
| `bouncy` | Success, with visible overshoot |
| `snappy` | Presses, chips, immediate feedback |
| `ringFill` | A ring closing on check-in |
| `reveal` | The blind reveal unlock |
| `shatter` | The break |

Always wrap in `Motion.respecting(_:)`, which degrades to a cross-fade under Reduce Motion.

---

## Per-screen checklist

Run this against every screen before calling it done.

- [ ] Every colour comes from `Palette` or `Grad`
- [ ] Every font comes from `Typo`
- [ ] Every padding and stack spacing is a `Space` value
- [ ] Every corner radius is a `Radius` value, applied continuously
- [ ] Weight contrast is extreme, not uniform
- [ ] The most important element is visibly the largest; secondary info is quieter
- [ ] Primary CTA is gradient, pill-shaped, bottom-anchored
- [ ] Nothing changes state without animating
- [ ] Reduce Motion is respected
- [ ] Tap targets are at least 44pt

---

## Screen sign-off log

Updated as each screen is rebuilt and screenshot-verified.

| Screen | Status |
|---|---|
| Today | **signed off** |
| Break Moment | **signed off** |
| Onboarding | **signed off** |
| History | **signed off** |
| Stats | **signed off** |
| Wrapped | **signed off**, see note |
| Settings / Paywall | **signed off**, see note |

### Notes carried forward

**Wrapped** is the one screen that deliberately breaks the dark-canvas rule: full-bleed signature
gradient, oversized colour-blocked type, no chrome. It has to survive as a raw screenshot outside
the app, so it follows poster rules rather than screen rules. Its internal sizing scales off the
poster's own width, so the on-screen card and the 1080x1920 export are identical layouts.

Emoji have no glyph in a rounded black-weight system font and render as a missing-glyph box, so
the poster's reaction stat uses the plain system face.

**Paywall** currently shows fallback pricing and a disabled purchase button, with a visible note
saying so. That resolves itself the moment a RevenueCat offering exists; copy, plan order, and the
highlighted plan all read from Offering metadata.

### Resolved: Display split into hero and standard

The brief specified Display at 48–64pt and separately required that "the streak number and rings
dominate the screen." At 64pt those contradicted each other, because the rings are 132pt across.

Resolved by splitting the token. `displayHero` is 88pt and belongs to the Today streak count
alone. `display(_:)` stays in the 48–64 band for Stats, Wrapped, and ring initials, where a full
hero numeral would overpower the layout.

**Hierarchy rule for Today:** the numeral reads as subordinate to the rings and dominant over
everything else on screen.
