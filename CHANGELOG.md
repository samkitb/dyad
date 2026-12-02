# Changelog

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
