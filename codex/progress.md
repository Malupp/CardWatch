# CardWatch Progress

Last updated: 2026-12-23

## Working rule
- Update this file whenever Codex starts or completes meaningful work.
- Keep statuses short and practical: `Done`, `In progress`, `Planned`, `Blocked`, `Needs investigation`.
- Do not store secrets, tokens, or `.env` values here.

## CardWatch v2 (branch `v2`)

Virtual binder for owned cards plus price tracking, for any TCG. Black and yellow theme.

| Phase | Status | Notes |
|-------|--------|-------|
| 1. Data layer | Done | SQLite schema, repositories, JSON backup, v1 import, tests, CI. |
| 2. Magic binders | In progress | Home, binders, search, add card, review of imported printings, backup screen. v1 screens removed. To be tried on a real device. |
| 3. Tracking | Planned | The tab only lists imported cards. Daily check, retries, notifications without duplicates. |
| 4. Multi-TCG | Planned | Pokemon (TCGdex), then CardTrader catalog. |

Rules for v2:
- Money is stored as integer cents.
- `owned_cards.slot` is an absolute index, so changing the page format keeps the order.
- Copies of the same card share one pocket through `quantity`.
- A binder holds a single game.
- The v1 import only reads `shared_preferences`; it never deletes old data.
- `sqflite` was chosen over `drift` to avoid code generation.
