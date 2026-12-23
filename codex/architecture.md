# Architecture (v2)

- `lib/domain`: plain Dart models. No Flutter, no I/O.
- `lib/data`: `AppDatabase` (schema), repositories (SQL), `Library` (observable state), `ScryfallClient`, `MarketPrices` (Cardmarket guide), `BackupService`.
- `lib/export`: PDF layout. Plain Dart plus the `pdf` package, built in an isolate.
- `lib/app`: theme, app root, background price check and notifications.
- `lib/legacy`: v1 models and import. Only reads `shared_preferences`.
- `lib/ui`: pages and widgets. They read `Library` with `context.watch` and change data only through its methods.

## Rules

- `Library` reloads from the database after every change. Do not keep copies of its lists in widgets.
- Wrap user actions in `guard(...)`, so a failure is always shown.
- After an `await` in a widget check `mounted` before using `context`.
- HTTP calls live in `lib/data`, never in widgets.
- Schema changes need a new `schemaVersion` and an `onUpgrade` step. Backups carry their own version.
- Printing ids are `scryfall:<set>/<collector number>`, so they are the same in every language.
- Conditions are stored with their full English name (`Near Mint`), languages as two-letter codes.
- Import widgets from `package:material_ui/material_ui.dart`, not `package:flutter/material.dart`.

## Tests

- Database tests use an in-memory SQLite database (`test/data/test_database.dart`).
- Widget tests run the whole app through `test/ui/app_harness.dart`, with a fake Scryfall.
- `test/ui/screenshots_test.dart` saves the main screens in `build/screenshots`.
