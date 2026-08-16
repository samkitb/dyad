# Dyad

A two-person accountability streak app. You pair with exactly one friend on a shared goal. If
either of you misses a day, **both** streaks reset to zero.

Built for the RevenueCat Shipaton 2026.

---

## Running it

```bash
xcodegen generate && open Dyad.xcodeproj
```

Requires Xcode 16+ and an iOS 17+ simulator. The `.xcodeproj` is generated from `project.yml`,
so edit that rather than the project file.

Command line:

```bash
xcodebuild -project Dyad.xcodeproj -scheme Dyad -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -derivedDataPath build build
```

No accounts, keys, or network required to run. See **What is stubbed** below.

---

## Demo controls

The break moment only happens naturally at midnight after a real miss, which makes it impossible
to film reliably. **Press and hold the goal name** at the top of the streak screen to open a
hidden panel:

- **Partner checks in now** — pushes a partner check-in through the same code path a Supabase
  Realtime event would arrive on, so what gets filmed is the real path and not a special case
- **Force the break** — wipes history and plays the full break sequence
- **Back to a 12 day streak** — resets between takes
- **Replay onboarding from the top** — clears the stored profile and returns to the welcome screen
- **Jump to any rank** — seeds a streak of the right length so every tier, and every severity of
  break, can be filmed without waiting weeks for the rings to level up

The invite waiting screen carries its own DEBUG-only **Simulate them accepting**, because without
a second device that screen is otherwise a dead end in the Simulator.

`AppConfig.demoControlsEnabled` is `#if DEBUG` only, so this cannot reach a release build.

---

## Architecture

```
App/
  Design/      Palette, Typography, Motion, Haptics, Components
  Models/      Person, Pairing, CheckIn, StreakDay, PairingClock, StreakTier
  Data/        StreakBackend + MockBackend, AuthProvider + Mock/Apple, ProofStore, StreakSession
  Features/    Onboarding/  welcome, goal, invite
               Streak/      rings, screen, confetti, proof camera
               Break/       shatter overlay
               History/     day-by-day proof feed
               Stats/       numbers and heatmap
               Settings/    the pairing itself
               AppTabBar    floating tab bar
  AppFlow      Routes welcome -> goal -> waiting -> active
```

Four tabs once you're in: **Today** (the streak screen), **History**, **Stats**, **You two**.

**`StreakSession`** owns every streak rule. Views only render it. **`StreakBackend`** is the one
seam between the app and a server:

```swift
protocol StreakBackend: AnyObject {
    func loadSnapshot() async throws -> SessionSnapshot
    func recordCheckIn(_ checkIn: CheckIn) async throws
    func partnerCheckIns() -> AsyncStream<CheckIn>
}
```

`MockBackend` implements it in-process today. `SupabaseBackend` implements the same three methods
later against `sm_pairings` / `sm_checkins` with a Realtime subscription on check-ins. Swapping
them is one line in `DyadApp.swift`. No screen changes.

### Streak rules

Decisions worth knowing, all enforced in `StreakSession` and covered by tests:

- **A day only counts when both partners check in.** One person checking in for five days
  straight is not a streak.
- **The pairing owns one timezone**, set by whoever created it. Both partners share that day
  boundary. Two friends in different timezones otherwise disagree about when today ended, and the
  whole product depends on them agreeing.
- **No grace period.** Midnight is midnight.
- **Today being incomplete does not break the streak.** The window is still open until midnight.
- Both partners' streak totals are mathematically identical (they rise together and reset
  together), so the shared number is printed once, above the rings, rather than twice.

Run the tests with `xcodebuild ... test`. 10 tests, all passing.

### The game layer

Dyad is co-op, not competitive, so none of the game mechanics compare the two players.
There are no points, no badges and no leaderboard. Rank is **shared**, because there is one streak
between two people, and competing with your partner would break the entire premise.

- **Rank** (`StreakTier`): Spark → Steady → Locked In → Forged → Unbreakable. The reward is not a
  trophy, it is that the rings themselves get better looking. Each rank adds an orbit, thickens
  the stroke and widens the glow; from Forged upward the orbits rotate, so a long streak is never
  completely still.
- **The interlock.** When both partners have checked in, the two rings slide together and overlap
  into the same mark used on the launch screen and the app icon. That is the day's actual reward,
  and it reuses the brand mark rather than inventing a new celebration.
- **At-risk state.** Inside the last three hours with someone still missing, the screen escalates:
  red vignette, pulsing track on the incomplete ring, countdown scaled up and recoloured. `Ink.danger`
  is the only colour in the app outside the warm gradient system, so it reads as an interruption.
- **Break severity scales with rank.** Shard count and travel distance come from `StreakTier`, so
  losing sixty days looks nothing like losing two.
- **Reactions.** Tap your partner's ring to throw 🔥 / 👀 / 💪 / 😤 / 🫡 at it. Never persisted;
  they exist for under two seconds, which is what makes sending one feel free.
- **Stakes** stay on screen under the goal at all times. A stake you cannot see is not a stake.

---

## What is stubbed, and why

Dyad currently runs with no external accounts. Everything below sits behind the same
protocol its real implementation will use, so wiring credentials later is swapping an
implementation, not rewriting screens.

| Piece | Blocked on | Stub in place |
|---|---|---|
| Sign in with Apple | App ID capability + Supabase provider config | `MockAuthProvider` (local profile). `AppleAuthProvider` is **written and compiling**, including nonce hashing; switching is one line. The welcome screen shows a stand-in button when `usesSystemSignIn` is false, because Apple's real sheet dead-ends on a Simulator with no iCloud account |
| APNs push (reminders, Nudge) | Paid program + APNs key | Local notifications, `simctl push` for demos |
| Supabase Realtime | Project provisioning | `MockBackend` with an `AsyncStream` |
| RevenueCat offerings | Products not yet created in dashboard | Paywall reads offerings when present, falls back to hardcoded display prices |
| TestFlight | Paid program | Simulator builds |

The signing team is currently a **free personal team** (`Z3SPS626MW`,
`isFreeProvisioningTeam = 1`). Sign in with Apple, push notifications, and TestFlight all require
the $99/year paid membership.

---

## Monetization reasoning (HAMM)

**The core loop is free forever.** One pairing, unlimited streak tracking, the full check-in and
break experience. No trial, no gate, no countdown.

That is a deliberate growth decision, not generosity. Dyad does not work with one user. The
product only exists once a second person accepts an invite, which means every install has to be
able to pull someone else in without friction. Putting a paywall in front of the core mechanic
would tax the exact action that grows the product.

**Pro monetizes expansion, not entry:**

- Unlimited simultaneous pairings across different friends and goals
- Custom stakes (loser buys coffee, etc.)
- Stats and history
- Custom app icons

Every one of those is something you only want *after* the core loop has already worked on you.
You are paying to deepen an engagement you already have, not to unlock the thing that made you
want the app. Monetize the power user, not the entry point.

**Entitlement gating rule:** creating a second pairing is gated on the *inviter's* entitlement.
An invitee joins free. A paying user can therefore pull in as many free friends as they like,
which keeps the viral loop intact while still charging the person getting the most value.

Pricing: $4.99/month or $29.99/year.

---

### Proof

Check-in captures a photo. That is the point: a button you can tap from bed proves nothing, and
the partner's ring should be a window onto a person rather than a progress meter.

- The photo fills the ring, replacing the initial.
- `ProofStore` writes JPEGs to Documents, downscaled to 1080px, with a small memory cache.
- Cancelling the camera cancels the check-in. Making proof optional would quietly make it
  meaningless.
- The Simulator reports a camera and shows a viewfinder, but its shutter never returns an image,
  so `ProofCamera` forces the photo library under `targetEnvironment(simulator)`.
- The mock partner's images are generated gradients, deliberately abstract so they read as
  placeholders rather than as a fake person's life. They render lazily on first display.

### Captions and comments

Check-in is photo, then one optional line. That line is what turns "checked in at 7:02" into
"barely made it", and it is the difference between a log entry and something a friend wants to
read.

Tapping any day in History opens it: both photos at full size, both captions, and a comment
thread. `Reaction` is deliberately ephemeral and `Comment` is deliberately not. Reactions are
free because they vanish; comments are what is still there tomorrow.

This is where the app's depth has to come from. Hevy-style depth falls out of workout data
(sets, reps, weight, PRs) and Dyad's data is one bit per person per day, so no amount of
charting will produce it. The relationship is the only thing here that can carry that weight.

## Still to build

- Real push delivery behind the Nudge button (the UI and haptics are in, delivery is local only)
- Stats and history (calendar heatmap, Pro)
- Paywall screen
- Custom app icon and animated launch screen
- `SupabaseBackend` and the break-detection Edge Function
