# Budget Tracker (Flutter) — project rules

These are standing requirements from the owner. Follow them in every change.

## Stack
- **Flutter / Dart** (Android first). Not native Kotlin.
- Local storage: SQLite (`sqflite`). MVP is offline-only; Google Sheets sync comes later
  behind the `BudgetRepository` interface (add a sync implementation, don't touch views).

## Architecture: MVC
- `lib/models/` — **Model**: plain Dart data classes + pure calculators
  (`MonthSummary`, `InsightEngine`, `InvestmentSummary`). No Flutter imports, no I/O.
- `lib/data/` — persistence behind the abstract `BudgetRepository`
  (`SqfliteRepository` for the app, `MemoryRepository` for tests).
- `lib/controllers/` — **Controller**: `ChangeNotifier`s that own state, call the repository
  and expose ready-to-render values. No widgets here.
- `lib/views/` — **View**: widgets only. Views read controllers and call controller methods;
  they never touch the repository or compute money totals themselves.

## DRY rules
- Colours, radii, spacing, text styles: only in `lib/core/theme.dart` (`AppColors`, `AppSpace`).
- Money/date formatting: only `lib/core/format.dart` (`inr`, `inrShort`, `parsePaise`).
- Categories and their Need/Want tag: only `lib/models/categories.dart`.
- Repeated UI pieces live in `lib/views/widgets/` (AppCard, StatTile, ProgressRow,
  StatusChip, BarChart, CollapsibleSection, AmountField, PersonPicker…). Reuse before writing new.
- Amounts are stored as integer **paise** — never doubles for money.

## Product rules (from the design canvas)
- Repayment of a receivable is NOT real income; investment is "kept", not "spent".
- A day is "missed" (red) if it is past/today, has no entries and is not marked "no spend".
- Insights show what was put in, not daily market prices.

## Flutter version notes
- Flutter 3.50 (SDK at /opt/flutter). Material widgets come from
  `import 'package:material_ui/material_ui.dart';` — `package:flutter/material.dart` is deprecated.
- Run tools with `export PATH=/opt/flutter/bin:$PATH ANDROID_HOME=/opt/android-sdk`.
