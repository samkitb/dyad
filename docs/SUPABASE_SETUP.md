# Connecting the live backend

Dyad runs in two modes, chosen by two constants in [`App/AppConfig.swift`](../App/AppConfig.swift):

| `supabaseURL` / `supabaseAnonKey` | Mode | Sign-in | Data |
| --- | --- | --- | --- |
| empty (default) | Demo | Stand-in Apple button | Seeded 12-day streak, simulated partner |
| filled in | Live | Six-digit code by email | Real accounts, real partner, synced in real time |

Live mode needs no paid Apple Developer membership. Everything below is on Supabase's free tier.

## 1. Create the project

1. Sign in at [supabase.com](https://supabase.com) and create a new project. Any region works.
2. Wait for it to finish provisioning (about a minute).

## 2. Create the database

1. Open **SQL Editor → New query**.
2. Paste the whole of [`supabase/migrations/0001_init.sql`](../supabase/migrations/0001_init.sql)
   and press **Run**. It should finish with "Success. No rows returned".

This creates:

- **Tables:** `profiles`, `pairings`, `pairing_members`, `checkins`, `comments`, `reactions`.
- **Row level security on every table.** A user can only read pairings they belong to, and can
  only write rows as themselves.
- **A trigger that only accepts check-ins for today**, judged in the pairing's own timezone, so a
  missed day can't be backfilled.
- **Functions:** `create_pairing` (generates the invite code) and `join_pairing` (refuses a full
  pairing or an unknown code).
- **Realtime** on check-ins, comments and members, which is how a partner's check-in shows up
  instantly.
- **A private `proofs` storage bucket.** Photos are only readable by the two people in the
  pairing.

## 3. Make the email send a code, not a link

The app asks for a six-digit code, so the email has to contain one.

1. Go to **Authentication → Email Templates → Magic Link**.
2. Replace the body with something like:

   ```html
   <h2>Your Dyad code</h2>
   <p>Enter this code in the app: <strong>{{ .Token }}</strong></p>
   <p>It expires in an hour.</p>
   ```

3. Save.

Supabase's built-in email sender is rate limited to a few emails an hour. That is fine for
testing with a friend. For more, add your own SMTP provider (Resend, Postmark and others have
free tiers) under **Project Settings → Authentication → SMTP**.

## 4. Point the app at it

1. Go to **Project Settings → API** (or **Connect**).
2. Copy the **Project URL** and the **anon / publishable** key into `AppConfig.swift`:

   ```swift
   static let supabaseURL = "https://abcdefgh.supabase.co"
   static let supabaseAnonKey = "eyJhbGciOi..."
   ```

The anon key is designed to ship inside apps. Row level security is what protects the data.
**Never put the `service_role` key in the app.** It bypasses every policy above.

## 5. Try it with two people

1. Build to your phone with a free Apple ID (`./tools/install-to-phone.sh`) and to the simulator.
2. On the first device: enter an email, type the code, choose a name, name a goal. You land on the
   invite screen with a six-character code.
3. On the second device: sign in with a different email, tap **Have an invite code?**, and enter
   the code. Or open `dyad://join/CODE` from the invite message.
4. Both devices move to Today. A check-in on one shows up on the other within a second, photo
   included.

## How it maps onto the app

- `SupabaseBackend` implements the same `StreakBackend` protocol as `MockBackend`, so no screen
  knows which one it is talking to.
- **Streak math stays on the device in `StreakSession`.** The server stores raw check-ins and
  refuses backdated ones. The count is derived from those check-ins, so the two phones can never
  disagree.
- `EmailAuthProvider` implements `AuthProvider`. Moving to Sign in with Apple later means passing
  the Apple identity token to `client.auth.signInWithIdToken`. The Supabase user id stays the same
  shape, so nothing downstream changes.
