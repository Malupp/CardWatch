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
| 2. Magic binders | Done | Home, binders, search, add card, review of imported printings, backup screen. v1 screens removed. Tried on a phone; v1 import and offline use still untested there. |
| 3a. Prices and value | Done | Cardmarket daily price guide, collection value and history, two-step search. Tried on a phone; history chart needs a second day of prices. |
| 3b. Wishlists | In progress | Several wishlists with total and missing cost, whole sets, target price, background check and notifications (Android only). Tried on a phone except notifications. |
| 3c. Sale simulation and PDF | In progress | Adjustable discounts, fees and bulk price; PDF of a binder, a wishlist, the collection or one card. Sale and wishlist PDF tried on a phone; PDF layout to be reviewed. |
| 3d. Scan and playtest cards | Done | Photo of one card or a whole page, on-device OCR (ML Kit): set code and number first (footer re-read enlarged), then name plus partial text and image comparison to pick the version. Text-only playtest sheets. Scan tried with real cards; print size of the sheets still to be checked. |
| 3e. GitHub releases | Done | Signed APK on tag, update dialog, automatic backup in Download/CardWatch. 2.0.0 is the first release; the update dialog can only be tried with the next one. See `distribution.md`. |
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
- The price guide is about 27 MB: automatic downloads wait for Wi-Fi unless the user allows mobile data.
- Playtest cards never include official art, mana symbols or logos: Wizards' fan content policy forbids proxies, but tolerates playtest cards for personal use.
- Before publishing: written permission from Cardmarket for the price guide, release signing key, privacy policy (ML Kit sends usage metrics to Google), Wizards disclaimer.
- iOS needs deployment target 15 and the ML Kit linker flags before the scan can work there.
- Default sale terms are assumptions, not market data, and the UI says so.
- Check Cardmarket's terms for the price guide before publishing the app.
- `sqflite` was chosen over `drift` to avoid code generation.
- R8 stays off: with it the scan failed in release builds only. Any change to the build needs a scan on a real phone.
- Card changes patch the in-memory lists instead of re-reading the database; quantities change on screen before they are saved, so quick taps add up.
