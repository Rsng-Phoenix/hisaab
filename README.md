# Hisaab

Personal money ledger for Android. *Every rupee, settled.* © 2026 BlackWolf.

Flutter app, sideloaded (not on the Play Store). Data stays on the phone in SQLite.

## Data safety rules (do not break)
- **Signing key** lives outside the repo: a private folder (path in `HISAAB_KEY_PROPS`). Every build (debug and release)
  uses it. A different key = Android forces uninstall = data wiped.
- **Append-only ledger.** `entries` rows are never deleted or changed; SQLite triggers enforce it. Edits write a
  new revision (`gid` + `rev`), the old one gets `current = 0`. Void = new revision with `voided = 1`.
- **Schema changes are additive only** (`SqlLedgerStore._migrate`). Before any upgrade the DB file is copied to
  `databases/safety/`. A downgrade refuses to open instead of wiping.
- Money is integer paise everywhere.

## Layout
- `lib/data` - models, categories, money formatting, store (SQLite + in-memory)
- `lib/logic` - salary-day periods
- `lib/state` - `AppState` (ChangeNotifier) + `AppScope`
- `lib/ui` - shell (tabs + big +), home, activity, entry sheet/detail, onboarding, settings, widgets
- `test/logic_test.dart` - money, periods, ledger rules
- `test/screens_test.dart` - renders screens off-screen to `test/goldens/` (run with `--update-goldens`)

Build: `flutter build apk --release --target-platform android-arm64`.

## Roadmap
1. Foundation - ledger, add/edit/void with history, Home, Activity, onboarding, settings ✔
2. Plan - upcoming payments (save-up / prepaid covered), budget + safe-to-spend, goals, salary breakdown, reminders, close period ✔
3. People - lend/borrow, splits (equal/exact/%/shares), groups with simplify, settle up, share ✔
4. Payments & data - UPI QR hub, CSV import/export (+ sample), PDF statement, backup/restore, app lock, shortcuts + QS tile ✔
5. Polish + independent review - plain words ("month", "Saved", "Owed to you"), calmer + sheet ("More" chip), month-close card only early in the month with "Not now", bill editor order + icon from name ✔
