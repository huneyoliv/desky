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

- Country-scoped screens no longer come back empty. The offline country list
  shipped telephone calling codes instead of YPT's own ids (Portugal 351 rather
  than 104, Japan 81 rather than 2, Korea 82 rather than 1, Canada 2 rather than
  37, …; the United States' 1 even collided with South Korea). The ranking,
  group-discovery and category endpoints answer HTTP 500 to those ids, so with a
  saved country from that list the Daily/Weekly/Monthly rankings (and group
  discovery and the category picker) rendered nothing, while Brazil and Spain
  happened to work. The ids are correct now, and a saved wrong id is repaired by
  country code on read, so existing installs recover without picking again.
- Group member cards keep the accumulated study time. The row rendered only the
  running session (`dl.st`), so starting a new session after studying four hours
  put the member back at zero in the group. The accumulated total (`dl.sm`, which
  the API reports for finished sessions) is now the base the live counter adds to.
- Your own group card follows the local timer: stopping your session flips the
  status and stops the counter immediately instead of waiting for the next
  30-second poll that could keep showing you as studying, and the group data is
  refreshed as soon as the session ends.

- The 30 stats/error keys that lived only in the in-code fallback dictionary
  are now real locale entries — pt/en/es/ko/ja/zh-CN/zh-TW carry translations,
  and the other locales carry the English text they already displayed, so
  official-language users no longer see raw fallbacks in the Statistics UI.
- The three theme-picker keys (`theme_custom_*`) exist in all 28 locales
  instead of leaking Portuguese literal fallbacks; the empty Russian
  `phonelock_to_label` is filled and the UTF-8 BOM was removed from `pt.json`.

## Known Limitations

## Changed
