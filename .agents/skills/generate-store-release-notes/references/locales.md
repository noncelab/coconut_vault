# Store locale mapping

Use these seven localizations for every flavor (`mainnet`, `regtest`, and `liteMainnet`). They match the languages the app itself supports.

| Language | Source key | App Store locale | Play Store locale |
|---|---|---|---|
| Korean | `ko` | `ko` | `ko-KR` |
| English (US) | `en` | `en-US` | `en-US` |
| Japanese | `ja` | `ja` | `ja-JP` |
| Thai | `th` | `th` | `th` |
| Spanish (Spain) | `es` | `es-ES` | `es-ES` |
| German | `de` | `de-DE` | `de-DE` |
| Indonesian | `id` | `id` | `id` |

## Output patterns

For `<flavor>` equal to `mainnet`, `regtest`, or `liteMainnet`:

```text
fastlane/store_metadata/generated/ios/<flavor>/<app-store-locale>/release_notes.txt
fastlane/store_metadata/generated/android/<flavor>/<play-store-locale>/changelogs/<next-version-code>.txt
```

The next Android version code is the current `pubspec.yaml` value for `app_versions.aos_<android-version-key>` plus one, matching the existing Fastlane lane behavior. The Android version key is `fullMainnet` for `mainnet`, `fullRegtest` for `regtest`, and `liteMainnet` for `liteMainnet`.
