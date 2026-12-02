# Changelog

## Unreleased

### Live backend (Supabase)

- Real accounts with emailed six-digit sign-in codes
- Real invites: the server generates a code; join by typing it or opening `dyad://join/CODE`
- Partner check-ins, comments and joins arrive in real time
- Photo proofs stored in a private bucket that only the pairing's members can read
- Row level security on every table; the server rejects backdated check-ins
- Failed check-ins roll back and show a banner instead of silently disappearing
- Demo mode is unchanged and is still the default when no keys are configured

## 1.0.0 (submitted to the App Store, waiting for review)

- Shared streak rings with interlock animation on mutual check-in
- Photo proof check-ins with optional captions
- Break sequence with rank-scaled severity
- Five shared ranks: Spark, Steady, Locked In, Forged, Unbreakable
- At-risk countdown state
- Ephemeral reactions and persistent day comments
- History feed, Stats heatmap and Wrapped share cards
- Multiple pairings with merged Activity view
- Dyad Pro subscriptions via RevenueCat
- Sign in with Apple
- Full design system and unit tests for streak rules

### Fixes before submission

- History no longer labels today as "Broken" while the day is still open; it shows "In progress"
- Wrapped poster falls back to the latest day with a photo, so it never renders with an empty frame
- Wrapped uses "Day on" for a single day
- Demo profile name lives in one place (`AppConfig.demoUserName`) instead of three
