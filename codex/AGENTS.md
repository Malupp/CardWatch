# CardWatch — Codex Agent Guide

## What is this project
CardWatch is a virtual binder for trading cards, plus price tracking. The v2 rewrite lives on the `v2` branch.
See `progress.md` for phases and decisions, `architecture.md` for structure and rules, and the README for setup.

`features.md`, `api_integration.md`, `Backend.md` and `distribution.md` describe v1 and are kept only as reference.

## Hard rules
1. Follow the rules in `architecture.md`
2. Never put tokens or secrets in the app or in the repository
3. Do not introduce a dependency without adding it to `pubspec.yaml` and explaining why in the commit
4. Keep `progress.md` updated when work starts, finishes, or changes status
5. CI must pass: analysis without warnings, tests, Android build

## Skills index
| File | Topic |
|------|-------|
| `architecture.md` | Provider, LocalStorage, state patterns |
| `api_integration.md` | CardTrader API, Scryfall API, OAuth plan |
| `features.md` | Groups, deck builder, draft, price snapshots, game tools |
| `distribution.md` | APK, IPA, API token handling for public release |
| `Backend.md` | When and how to introduce a backend |
| `progress.md` | Current status, decisions, and next work queue |
