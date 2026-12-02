# Architecture

## Layers

```
Views (SwiftUI)  ->  StreakSession / PairingHub (@Observable, @MainActor)  ->  StreakBackend (protocol)
```

- **Views** render state and forward intents. They contain no streak logic.
- **`StreakSession`** owns every rule: day boundaries, streak counting, remembered streak, longest
  streak, break detection, reactions and comments.
- **`PairingHub`** owns the user's pairings as a collection of whole sessions and builds the merged
  Activity timeline.
- **`StreakBackend`** is the only seam to a server.

## The backend seam

```swift
protocol StreakBackend: AnyObject {
    func loadSnapshot() async throws -> SessionSnapshot
    func recordCheckIn(_ checkIn: CheckIn) async throws
    func partnerCheckIns() -> AsyncStream<CheckIn>
}
```

Partner activity arrives as an `AsyncStream`, so the same code path handles a live update, a demo
injection and a test fixture. Swapping implementations is a one-line change in `DyadApp.swift`.

## Auth

`AuthProvider` abstracts identity. `AppleAuthProvider` implements Sign in with Apple including
nonce generation and SHA-256 hashing. A local provider backs simulators with no iCloud account.

## Proof storage

`ProofStore` writes JPEGs to Documents, downscaled to 1080px, behind a small memory cache. The
camera view falls back to the photo library on the Simulator, whose shutter never returns an image.

## Game layer

`StreakTier` maps streak length to rank (3 / 7 / 21 / 60 day thresholds) and drives ring line
width, orbit count, glow and rotation, plus break shard count and travel distance. Nothing in the
game layer compares the two players.

## Testing

`Tests/StreakLogicTests.swift` covers timezone day boundaries, month rollover, consecutive-day
math, both-partners-required streaks, open-day handling, missed-day reset, partner completion and
longest-streak persistence.
