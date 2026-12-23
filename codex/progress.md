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
| 3a. Prices and value | In progress | Cardmarket daily price guide, collection value and history, two-step search. To be tried on a real device. |
| 3b. Wishlists | In progress | Several wishlists with total and missing cost, whole sets, target price, background check and notifications (Android only). To be tried on a real device. |
| 3c. Sale simulation and PDF | Planned | Adjustable discounts and fees; PDF of a binder, a wishlist, the collection or one card. |
| 4. Multi-TCG | Planned | Pokemon (TCGdex), then CardTrader catalog. |

Rules for v2:
- Money is stored as integer cents.
- `owned_cards.slot` is an absolute index, so changing the page format keeps the order.
- Copies of the same card share one pocket through `quantity`.
- A binder holds a single game.
- The v1 import only reads `shared_preferences`; it never deletes old data.
- The Cardmarket guide is one compact file next to the database, not a table: only owned and tracked cards get a daily row in `market_history`.
- Trend is the main price; 30-day and overall averages and the lowest offer are always shown with their source. Foil cards never fall back to the normal price.
- Wishlists replaced v1 tracking in schema 3. v1 price snapshots were CardTrader offers, so they are not imported.
- `wishlist_cards.alerted` prevents repeated notifications until the price goes back above the target.
- The background task must not close the database: Android shares the connection with the app.
- Check Cardmarket's terms for the price guide before publishing the app.
- `sqflite` was chosen over `drift` to avoid code generation.
