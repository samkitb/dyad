<div align="center">

# Dyad

### Two people. One streak. Miss a day and you both lose it.

An accountability app for pairs, built natively in SwiftUI for iPhone.

![Platform](https://img.shields.io/badge/platform-iOS%2017%2B-black?logo=apple)
![Swift](https://img.shields.io/badge/Swift-6.0-FA7343?logo=swift&logoColor=white)
![UI](https://img.shields.io/badge/UI-SwiftUI-0A84FF)
![Tests](https://img.shields.io/badge/tests-10%20passing-34C759)
![App Store](https://img.shields.io/badge/App%20Store-submitted%20%C2%B7%20waiting%20for%20review-FFB020?logo=appstore&logoColor=white)
![License](https://img.shields.io/badge/license-MIT-lightgrey)

<p align="center">
  <img src="docs/screenshots/01-welcome.png" width="200" alt="Welcome" />
  <img src="docs/screenshots/03-today.png" width="200" alt="Today: shared streak rings" />
  <img src="docs/screenshots/04-history.png" width="200" alt="History: day-by-day photo proof" />
</p>
<p align="center">
  <img src="docs/screenshots/02-goal.png" width="200" alt="Goal setup" />
  <img src="docs/screenshots/05-stats.png" width="200" alt="Stats and heatmap" />
  <img src="docs/screenshots/06-wrapped.png" width="200" alt="Wrapped share card" />
</p>

</div>

---

## Status

**v1.0 is feature complete and has been submitted to the App Store. It is now waiting for review.**
This README will link to the live listing once Apple approves it.

| Milestone | State |
|---|---|
| Core streak loop, proof check-ins, break moment | Done |
| History, Stats, Wrapped share cards | Done |
| Multiple pairings, Activity view | Done |
| Paywall and subscriptions (RevenueCat) | Done |
| Design system sign-off on every screen | Done |
| Unit tests for the streak rules | Done |
| App Store submission | **Waiting for review** |

---

## The idea

Most habit apps fail because nobody is watching. Dyad fixes that with one rule:

> You pair with exactly one friend on a shared goal. If **either** of you misses a day,
> **both** streaks reset to zero.

You are no longer only letting yourself down. That is a much stronger reason to go to the gym at
6am.

Dyad is **co-op, not competitive**. There are no points, no badges and no leaderboard, because
competing with your partner would break the premise. Rank is shared. Pain is shared.

## Features

- **Shared streak rings.** Two rings, one per person. When both have checked in they slide together
  and interlock into the Dyad mark, which is the day's reward.
- **Proof, not a checkbox.** Check-in captures a photo and an optional one-line caption, so your
  partner's ring is a window onto a person rather than a progress meter. Cancelling the camera
  cancels the check-in.
- **The break.** Miss a day and the rings shatter. Shard count and travel scale with the rank you
  lost, so losing sixty days feels nothing like losing two.
- **Shared rank.** Spark → Steady → Locked In → Forged → Unbreakable. The reward is that the rings
  themselves get better looking: extra orbits, thicker strokes, wider glow, rotation at high rank.
- **At-risk state.** In the last three hours with someone still missing, the screen escalates with
  a red vignette, a pulsing track and a scaled-up countdown.
- **Reactions.** Tap your partner's ring to throw 🔥 👀 💪 😤 🫡 at it. They vanish in two seconds,
  which is what makes sending one feel free.
- **History and comments.** Every day opens to both photos at full size, both captions and a
  comment thread. Reactions are ephemeral; comments are what is still there tomorrow.
- **Stats.** Calendar heatmap, current and longest streak.
- **Wrapped.** Poster-style share cards for milestones, exported at 1080×1920.
- **Multiple pairings (Pro).** Different friends, different goals, merged into one Activity view.
- **Stakes.** Always visible under the goal. A stake you cannot see is not a stake.

## Tech

| | |
|---|---|
| Language | Swift 6 with strict concurrency |
| UI | SwiftUI, Observation framework, no third-party UI code |
| Minimum OS | iOS 17 |
| Subscriptions | RevenueCat (`RevenueCat`, `RevenueCatUI`) |
| Auth | Sign in with Apple (nonce-hashed) behind an `AuthProvider` protocol |
| Media | AVFoundation camera, JPEG proof storage downscaled to 1080px with a memory cache |
| Project | Generated from `project.yml` with XcodeGen |
| Tests | XCTest, 10 tests over the streak rules |

About 5,800 lines of Swift, no force unwraps in the rules engine, and a design system enforced by
checklist on every screen ([docs/DESIGN_SYSTEM.md](docs/DESIGN_SYSTEM.md)).

## Architecture

```
App/
  Design/      Palette, Typography, Motion, Haptics, shared components
  Models/      Person, Pairing, CheckIn, StreakDay, StreakTier
  Data/        StreakBackend, AuthProvider, StreakSession, PairingHub, ProofStore, ProStore
  Features/    Onboarding · Streak · Break · History · Stats · Wrapped · Activity · Settings · Paywall
```

Two ideas hold the app together:

1. **`StreakSession` owns every streak rule and views only render it.** There is no streak logic
   in any view.
2. **`StreakBackend` is the single seam between the app and a server.**

```swift
protocol StreakBackend: AnyObject {
    func loadSnapshot() async throws -> SessionSnapshot
    func recordCheckIn(_ checkIn: CheckIn) async throws
    func partnerCheckIns() -> AsyncStream<CheckIn>
}
```

Changing the data layer is a one-line change in `DyadApp.swift` and touches no screen.
`PairingHub` holds a collection of whole sessions, so going from one pairing to many required no
changes to Today, History, Stats or Wrapped.

Full write-up: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

### Streak rules

All enforced in `StreakSession` and covered by tests.

- A day only counts when **both** partners check in.
- The pairing owns **one timezone**, so both partners share the same midnight.
- **No grace period.** Midnight is midnight.
- Today being incomplete does **not** break the streak. The window is open until midnight.
- Both totals are identical by construction, so the shared number is shown once.

## Monetization

**The core loop is free forever.** One pairing, unlimited streak tracking, the full check-in and
break experience. Dyad only exists once a second person joins, so gating entry would tax the one
action that grows the product.

**Pro monetizes expansion, not entry:** multiple pairings, custom stakes, extended stats and
history, alternate app icons. Creating an additional pairing is gated on the *inviter's*
entitlement, so invitees always join free.

$4.99 / month or $29.99 / year. Details in [docs/MONETIZATION.md](docs/MONETIZATION.md).

## Run it

Requires Xcode 16+ and an iOS 17+ simulator.

```bash
brew install xcodegen
xcodegen generate && open Dyad.xcodeproj
```

Run the tests:

```bash
xcodebuild -project Dyad.xcodeproj -scheme Dyad \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test
```

Install on a connected iPhone:

```bash
./tools/install-to-phone.sh
```

### Live backend (optional)

Out of the box the app runs on seeded demo data. Add a Supabase project URL and anon key to
`AppConfig.swift` and it switches to real accounts (emailed sign-in codes), real invites, and
live partner sync with photo proofs. All of it is protected by row level security. Setup takes
about five minutes: [docs/SUPABASE_SETUP.md](docs/SUPABASE_SETUP.md).

### Demo controls (DEBUG only)

Press and hold the goal name on the streak screen to open a hidden panel that lets you simulate a
partner check-in, force the break, reset to a 12-day streak, replay onboarding, or jump to any
rank. These are compiled out of release builds via `AppConfig.demoControlsEnabled`.

## Roadmap

Shipping next, after v1.0 clears review:

- Sign in with Apple on the live backend (email codes work today)
- Remote push delivery for reminders and the Nudge button
- Animated launch screen and alternate app icons
- Widgets and Live Activities for the at-risk countdown

## Docs

- [Architecture](docs/ARCHITECTURE.md)
- [Live backend setup](docs/SUPABASE_SETUP.md)
- [Design system](docs/DESIGN_SYSTEM.md)
- [Monetization](docs/MONETIZATION.md)
- [App Store submission](docs/APP_STORE.md)
- [Changelog](CHANGELOG.md)

## Author

Built by **Samkit Bothra**. Reach out on [GitHub](https://github.com/samkitb).

## License

MIT. See [LICENSE](LICENSE).
