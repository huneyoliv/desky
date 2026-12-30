# Pending Changelog

Entries staged here are moved into `CHANGELOG.md` under `## [Unreleased]`
during development and into a numbered section when a release is cut (see the
release checklist in `CHANGELOG.md`). **This file is tracked in git.**

Add new entries below the appropriate heading.

## Added

## Fixed

- Login on Windows no longer fails with `HandshakeException: unable to get local
  issuer certificate` when the OS has not lazily fetched the Amazon root CA
  (dart-lang/sdk#52266): the API and Google OAuth clients now additionally
  trust the bundled Amazon Root CA 3 / CA 1 anchors, keeping full chain and
  hostname verification (#34).
- Google sign-in no longer shows "Account not found" when the existence check
  failed because of a network or TLS error; the error is surfaced instead (#34).
- TLS handshake failures in the login flow now show a localized, actionable
  message (check date/time and Windows certificate updates) instead of the raw
  `DioException` dump (#34).
- The study day no longer resets at 11 AM local time for users who picked a
  non-Brazil region (Store review: "I set my location to Turkey and my day
  reset to 5:00 AM, it resets at 11:00 AM instead"): `splash-login` always
  registered the Brazil timezone on the server, so the account's day flipped
  at 5 AM BRT; it now sends the selected country's timezone, and e-mail
  sign-up forwards the picked country/category (they were silently dropped,
  landing every account in the Brazil board) and persists the region on the
  device.
- Subjects appear right after the first login instead of only after
  restarting the app: the timer notifier is created before authentication,
  its initial load ran without a JWT, and nothing reloaded once the session
  became authenticated.
- The statistics page no longer shows Portuguese text under other interface
  languages: 70 in-code dictionary entries carried only the Portuguese value
  (all statistics empty-states, best-day/week/month labels, timer buttons,
  settings rows and auth errors) and 56 keys were missing from the shared
  locale key set; every entry gained an English value, the missing keys were
  added to all 28 locale files, and Turkish got native translations for the
  statistics UI (requested by the same review).

## Known Limitations

## Changed
