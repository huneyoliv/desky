# Pending Changelog

Entries staged here are moved into `CHANGELOG.md` under `## [Unreleased]`
during development and into a numbered section when a release is cut (see the
release checklist in `CHANGELOG.md`). **This file is tracked in git.**

Add new entries below the appropriate heading.

## Added

- Mechanical translation parity tests for all 28 locale files: every file
  parses, no empty values outside an explicit allowlist, pt and en stay in
  key parity, the shared non-pt key set stays uniform with en as a superset,
  and every locale provides a required floor key list (the stats/error family
  and the theme-picker keys).

## Fixed

- The 30 stats/error keys that lived only in the in-code fallback dictionary
  are now real locale entries — pt/en/es/ko/ja/zh-CN/zh-TW carry translations,
  and the other locales carry the English text they already displayed, so
  official-language users no longer see raw fallbacks in the Statistics UI.
- The three theme-picker keys (`theme_custom_*`) exist in all 28 locales
  instead of leaking Portuguese literal fallbacks; the empty Russian
  `phonelock_to_label` is filled and the UTF-8 BOM was removed from `pt.json`.

## Known Limitations

## Changed
