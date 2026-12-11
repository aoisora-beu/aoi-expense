# Aoi Expense

Offline-first personal and family expense tracker built with Flutter, Drift (SQLite), Riverpod, and GoRouter.

## Features

- **Dual Profiles**: Switch between **Student Mode** (daily safe-to-spend allowance and remaining cycle days) and **Family Mode** (monthly household category budgets).
- **Transaction Logging**: Log expenses, income, lent, and borrowed entries across UPI, Cash, and Card, with custom categories and an inline amount calculator.
- **Splits & Contacts Ledger**: Track multi-person splits (equal or custom shares), pick from device contacts or create contacts manually, attach chat-style notes per contact, share summaries, and settle balances without distorting personal spending charts.
- **Insights & Exports**: Category breakdown and 7-day trend charts (`fl_chart`), interactive monthly spending calendar, and `.csv` export.
- **Backup, Sync & Security**: Local 4-digit PIN app lock, audit log history, HMAC-SHA256 tamper-proof `.aoibackup` export/import, and optional Google Drive AppData sync.

## Tech Stack

- **State & Navigation**: `flutter_riverpod`, `go_router`
- **Local Storage**: `drift`, `sqlite3_flutter_libs`, `path_provider`
- **Charts & UI**: `fl_chart`, Material 3 (Light/Dark + selectable color themes)
- **Sync & Utilities**: `google_sign_in`, `file_picker`, `flutter_contacts`, `share_plus`, `crypto`

## Getting Started

1. Install dependencies and generate Drift code:

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
```

2. (Optional) Configure Google Sign-In for Android cloud sync by copying `.env.example.json` to `.env.json` and setting your Web application OAuth Client ID:

```json
{
  "GOOGLE_SERVER_CLIENT_ID": "your-web-client-id.apps.googleusercontent.com"
}
```

3. Run or build the app:

```bash
flutter run --dart-define-from-file=.env.json
# or without cloud sync config:
flutter run
```

4. Run static analysis and tests:

```bash
flutter analyze
flutter test
```
