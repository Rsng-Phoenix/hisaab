# Hisaab

A simple money ledger for Android. *Every rupee, settled.*

Hisaab keeps track of what you spend, what is coming, and who owes whom. Everything stays on
your phone. No account, no server, no ads.

## What it does

- **Bank SMS** add payments on their own, with a small popup: what you spent and what is left today.
- **Monthly plan**: salary day, bills you pay every few months, budgets, goals and a safe-to-spend number.
- **Split bills** with friends or a group: paid by anyone, split by amount, share or percent.
  Settle up by UPI or cash. Only your share counts as your spending.
- **Free after everything**: money in the bank, plus what comes back, minus what you owe and what is
  set aside for bills.
- UPI QR, CSV import and export, PDF statement, backup and restore, app lock.

## Build

Flutter 3.41 (stable).

```
flutter pub get
flutter test
flutter build apk --release --target-platform android-arm64
```

Release builds are signed with a key kept outside the repo. Point `HISAAB_KEY_PROPS` at its
`key.properties`. Without it the release build is not signed.

## Data safety

- The ledger is append-only. An edit writes a new revision; nothing is deleted.
- Database changes only ever add. Before an upgrade the database is copied to `databases/safety/`.
- Money is stored as whole paise.

## Layout

- `lib/data` models, money formatting, SQLite store
- `lib/logic` periods, plan maths, split maths, SMS parsing
- `lib/state` app state
- `lib/ui` screens
- `test` unit and screen tests (screens render off-screen with `--update-goldens`)

© 2026 BlackWolf
