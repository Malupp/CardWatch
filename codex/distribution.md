# Distribution

The app is distributed as a signed APK on GitHub Releases. It uses no API tokens.

## First time: signing key

Android only accepts an update signed with the same key as the installed app. If the key is lost, users must uninstall, so keep a copy outside GitHub.

1. Run `tool/crea-chiave.ps1` on your own computer. It writes the key and the two secret values outside the repository.
2. Store `cardwatch.jks` and its password in a password manager.
3. On GitHub open Settings > Secrets and variables > Actions and add `CARDWATCH_KEY_PASSWORD` and `CARDWATCH_KEYSTORE`.
4. Delete `secrets-github.txt`.

## Every release

1. Raise `version` in `pubspec.yaml`, for example `2.1.0+1`. The part after `+` is ignored: the workflow sets it.
2. Add a `## 2.1.0` section to `CHANGELOG.md`, in Italian: the app shows it to users.
3. Push the tag: `git tag v2.1.0 && git push origin v2.1.0`.

`release.yml` checks the version, runs the tests, signs the APK and publishes it.

## Updates inside the app

- `AppUpdater` asks GitHub for the latest release at most once a day and shows a dialog. Preview builds have no `CARDWATCH_VERSION`, so they never check.
- Before installing, the app saves a backup in `Download/CardWatch`. Updates keep the data anyway.
- Never lower `AppDatabase.schemaVersion` or publish an older version: Android refuses downgrades.
- Google Play forbids apps that update themselves. A Play build must drop the updater and `REQUEST_INSTALL_PACKAGES`.

## v1 users

v1 has another signature, so the release cannot be installed over it, and v1 has no export.
