# Hisaab

A simple money ledger for Android. *Every rupee, settled.*

Hisaab keeps track of what you spend, what is coming, and who owes whom. Everything stays on
your phone. No account, no server, no ads.

https://github.com/user-attachments/assets/55cfe3c5-8d09-4293-a323-236787dd980e

*Real app screens with sample data. Turn the sound on for the voiceover.*

## What it does

- **Bank SMS** add payments on their own, with a small popup: what you spent and what is left today.
- **Monthly plan**: salary day, bills you pay every few months, budgets, goals and a safe-to-spend number.
- **Split bills** with friends or a group: paid by anyone, split by amount, share or percent.
  Settle up by UPI or cash. Only your share counts as your spending.
- **Free after everything**: money in the bank, plus what comes back, minus what you owe and what is
  set aside for bills.
- UPI QR, CSV import and export, PDF statement, backup and restore, app lock.

## Install

Needs Android 9 or newer.

1. Download the `.apk` from the [latest release](https://github.com/Rsng-Phoenix/hisaab/releases/latest) on your phone and open it.
2. Android asks to allow installs from your browser or file app. Allow it once.
3. Reading bank SMS is optional. Turn it on in Settings > Bank SMS when you want it.

Your ledger is stored on the phone, and backups go only where you choose to save them. The installed app
does list internet permission: it comes with a bundled library, not from Hisaab's own code. This is an
early version: keep a backup, and check its numbers against your bank.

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
