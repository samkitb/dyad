# Monetization

## Principle

Monetize expansion, not entry. Dyad needs two people to exist, so every install must be able to
pull a friend in without friction.

## Free forever

One pairing, unlimited streak tracking, the full check-in and break experience, reactions and
comments. No trial, no countdown.

## Dyad Pro

- Unlimited simultaneous pairings across different friends and goals
- Custom stakes
- Extended stats and history
- Alternate app icons

| Plan | Price |
|---|---|
| Monthly | $4.99 |
| Annual | $29.99 |

## Entitlement rule

Creating an additional pairing is gated on the **inviter's** entitlement. An invitee joins free, so
a paying user can bring in unlimited free friends while the person receiving the most value pays.

## Implementation

RevenueCat handles offerings, purchases and entitlement state (`premium`). The paywall reads plan
order, copy and highlighted plan from offering metadata and falls back to local display prices when
no offering is available.
